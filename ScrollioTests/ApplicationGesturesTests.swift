//
//  ApplicationGesturesTests.swift
//  ScrollioTests
//
//  Gestures of an app's own: how they are stored with the app's entry and what an entry
//  from before reads as, the switch "Use settings from Gestures", which gesture settings a
//  hold begins with for which app in front (the actions, the mode, the speed, the freeze
//  and a Logitech mouse's switches), and that a hold keeps them until it ends.
//  (The app's page is in ApplicationPageTests, the settings file in SettingsFileTests.)
//  Nothing is shown, and what a gesture runs goes to the executor's observers.
//

import XCTest
@testable import Scrollio_Debug

private let notesPath = "/Applications/Notes.app"
private let calculatorPath = "/System/Applications/Calculator.app"
private let calculatorProgram = "/System/Applications/Calculator.app/Contents/MacOS/Calculator"

private func list(_ applications: [Application]) -> EnhanceArray<Application> {
    return EnhanceArray<Application>(withArray: applications, matchKey: "path")
}

/// An app on the list whose own gestures are the defaults with `action` up.
private func application(_ path: String, up action: SystemShortcut.Shortcut) -> Application {
    let application = Application(path: path)
    application.setUsesGeneralGestures(false, general: .default)
    var actions = GestureActions.default
    actions.up = GestureAction(action)
    application.setOwnGestures(actions: actions, invertHorizontal: false)
    return application
}

// MARK: - Storage

final class ApplicationGesturesStorageTests: XCTestCase {

    private func storedKeys(of application: Application) throws -> Set<String> {
        let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(application)) as? [String: Any]
        return Set(try XCTUnwrap(object).keys)
    }

    /// An entry from before an app could have gestures of its own: it uses the general
    /// gestures, and nothing is added to what is stored for it.
    func testAnEntryFromBeforeUsesTheGeneralGesturesAndIsStoredAsBefore() throws {
        let old = try JSONDecoder().decode(
            Application.self, from: Data(#"{"path":"/Applications/Notes.app","displayName":"","inherit":true}"#.utf8)
        )
        XCTAssertNil(old.gestures)
        XCTAssertTrue(old.usesGeneralGestures)
        XCTAssertNil(old.ownGestures)
        var general = MouseGestureSettings.default
        general.upAction = SystemShortcut.copy.identifier
        general.invertHorizontal = true
        XCTAssertEqual(old.gesturesThatRun(general: general), general)
        XCTAssertEqual(try storedKeys(of: old), ["path", "displayName", "inherit", "scroll"])
        XCTAssertEqual(try storedKeys(of: Application(path: notesPath)), ["path", "displayName", "inherit", "scroll"])
    }

    /// The app's own set is stored with its entry, in the names of the general gesture
    /// settings (the five actions, a label only where there is one, the invert switch, the
    /// mode, the speed, the freeze and a Logitech mouse's two switches) beside the switch,
    /// and comes back as it was stored, its recorded keys prepared.
    func testAnAppsOwnGesturesAreStoredWithItsEntryAndComeBack() throws {
        let notes = Application(path: notesPath)
        notes.setUsesGeneralGestures(false, general: .default)
        notes.changeOwnGestures { own in
            own.mode = .interactive
            own.trackingSpeed = 2.5
            own.freezePointer = false
        }
        var actions = GestureActions.default
        let reload = ShortcutLabel(name: "Reload", icon: .symbol("arrow.clockwise"))
        actions.up = GestureAction(action: "custom::15:1179648", label: reload)
        actions.left = GestureAction(SystemShortcut.navigateBack)
        actions.click = .none
        notes.setOwnGestures(actions: actions, invertHorizontal: true)

        let data = try XCTUnwrap(list([notes, Application(path: calculatorPath)]).json())
        let stored = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let gestures = try XCTUnwrap(stored[0]["gestures"] as? [String: Any])
        XCTAssertEqual(Set(gestures.keys), [
            "inherit", "upAction", "upLabel", "downAction", "leftAction", "rightAction", "clickAction", "invertHorizontal",
            "mode", "trackingSpeed", "freezePointer", "deviceTracking", "hapticFeedback", "actionsFollowHand",
        ])
        XCTAssertEqual(gestures["actionsFollowHand"] as? Bool, false, "copied from the general gestures")
        XCTAssertEqual(gestures["mode"] as? String, "interactive")
        XCTAssertEqual(gestures["trackingSpeed"] as? Double, 2.5)
        XCTAssertEqual(gestures["freezePointer"] as? Bool, false)
        XCTAssertEqual(gestures["deviceTracking"] as? Bool, false, "copied from the general gestures")
        XCTAssertEqual(gestures["hapticFeedback"] as? Bool, true, "copied from the general gestures")
        XCTAssertEqual(gestures["inherit"] as? Bool, false)
        XCTAssertEqual(gestures["upAction"] as? String, "custom::15:1179648")
        XCTAssertEqual(gestures["leftAction"] as? String, "navigateBack")
        XCTAssertEqual(gestures["clickAction"] as? String, "")
        XCTAssertEqual(gestures["invertHorizontal"] as? Bool, true)
        XCTAssertNil(stored[1]["gestures"], "an app without gestures of its own stores none")

        let loaded = try EnhanceArray<Application>(withData: data, matchKey: "path")
        let back = try XCTUnwrap(loaded.get(by: notesPath))
        XCTAssertEqual(back.gestures, notes.gestures)
        XCTAssertFalse(back.usesGeneralGestures)
        XCTAssertEqual(back.ownGestures?.actions.up.label, reload)
        XCTAssertEqual(back.ownGestures?.actions.up.keys, GestureAction.Keys(code: 15, modifiers: 1179648), "prepared when read")
        XCTAssertTrue(try XCTUnwrap(loaded.get(by: calculatorPath)).usesGeneralGestures)

        // What runs: all of the app's own set, whatever the general gestures say now.
        var general = MouseGestureSettings.default
        general.mode = .discrete
        general.trackingSpeed = 0.5
        general.freezePointer = true
        general.deviceTracking = true
        general.hapticFeedback = false
        let runs = back.gesturesThatRun(general: general)
        XCTAssertEqual(runs.actions, actions)
        XCTAssertTrue(runs.invertHorizontal)
        XCTAssertEqual(runs.action(for: .right), GestureAction(SystemShortcut.navigateBack), "inverted")
        XCTAssertEqual(runs.mode, .interactive)
        XCTAssertEqual(runs.trackingSpeed, 2.5)
        XCTAssertFalse(runs.freezePointer)
        XCTAssertFalse(runs.deviceTracking)
        XCTAssertTrue(runs.hapticFeedback)
    }

    /// A set stored before the mode, the speed, the freeze and a Logitech mouse's switches
    /// were an app's reads as it ran until now: each is the general value, whatever that is
    /// at the time, and the set is written as it was. A value the app's page sets becomes
    /// the app's, alone; one that cannot be read is the general one, a speed out of range is
    /// kept in it.
    func testASetFromBeforeRunsTheGeneralRestUntilThePageSetsIt() throws {
        let json = #"{"path":"/Applications/Notes.app","gestures":{"inherit":false,"upAction":"copy","invertHorizontal":true}}"#
        let notes = try JSONDecoder().decode(Application.self, from: Data(json.utf8))
        var general = MouseGestureSettings.default
        general.mode = .interactive
        general.trackingSpeed = 2
        general.freezePointer = false
        general.deviceTracking = true
        general.hapticFeedback = false
        var expected = general
        expected.upAction = SystemShortcut.copy.identifier
        expected.invertHorizontal = true
        XCTAssertEqual(notes.gesturesThatRun(general: general), expected, "the general rest, as before")
        general.mode = .discrete
        expected.mode = .discrete
        XCTAssertEqual(notes.gesturesThatRun(general: general), expected, "and it follows the general gestures")
        let stored = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(notes)) as? [String: Any])
        XCTAssertEqual(Set(try XCTUnwrap(stored["gestures"] as? [String: Any]).keys), [
            "inherit", "upAction", "downAction", "leftAction", "rightAction", "clickAction", "invertHorizontal",
        ], "written as before")

        notes.changeOwnGestures { $0.freezePointer = true }
        XCTAssertTrue(notes.gesturesThatRun(general: general).freezePointer)
        XCTAssertEqual(notes.ownGestures?.mode, nil, "only what was set")
        XCTAssertEqual(notes.gesturesThatRun(general: general).trackingSpeed, 2)

        func set(_ gestures: String) throws -> ApplicationGestures {
            let json = #"{"path":"/Applications/Notes.app","gestures":"# + gestures + "}"
            return try XCTUnwrap(try JSONDecoder().decode(Application.self, from: Data(json.utf8)).gestures)
        }
        let odd = try set(#"{"inherit":false,"mode":"sideways","trackingSpeed":"fast","freezePointer":1,"deviceTracking":"on","hapticFeedback":null}"#)
        XCTAssertFalse(odd.inherit, "the set is read")
        XCTAssertNil(odd.mode)
        XCTAssertNil(odd.trackingSpeed)
        XCTAssertNil(odd.freezePointer)
        XCTAssertNil(odd.deviceTracking)
        XCTAssertNil(odd.hapticFeedback)
        XCTAssertEqual(try set(#"{"trackingSpeed":40}"#).trackingSpeed, MouseGestureSettings.trackingSpeedRange.upperBound)
        XCTAssertEqual(try set(#"{"trackingSpeed":-1}"#).trackingSpeed, MouseGestureSettings.trackingSpeedRange.lowerBound)
        XCTAssertEqual(try set(#"{"mode":"interactive","hapticFeedback":false}"#).mode, .interactive)
    }

    /// Off: a copy of the general actions and invert switch as they are at that moment,
    /// for an app that never had a set. On: the app's set is kept and not used. Off again:
    /// it comes back as it was left, as an app's own ring does.
    func testTheSwitchStartsFromTheGeneralGesturesAndKeepsTheAppsOwnForLater() {
        var general = MouseGestureSettings.default
        general.downAction = SystemShortcut.copy.identifier
        general.invertHorizontal = true
        let notes = Application(path: notesPath)
        notes.setUsesGeneralGestures(true, general: general)
        XCTAssertNil(notes.gestures, "already on: nothing is stored")
        var unused = GestureActions.default
        unused.up = .none
        notes.setOwnGestures(actions: unused, invertHorizontal: false)
        XCTAssertNil(notes.gestures, "no set of its own to change")

        general.mode = .interactive
        general.trackingSpeed = 1.75
        general.freezePointer = false
        general.deviceTracking = true
        general.hapticFeedback = false
        notes.setUsesGeneralGestures(false, general: general)
        XCTAssertEqual(notes.ownGestures?.actions, general.actions)
        XCTAssertEqual(notes.ownGestures?.invertHorizontal, true)
        XCTAssertEqual(notes.ownGestures, ApplicationGestures(inherit: false, copying: general), "all of it, copied")
        XCTAssertEqual(notes.gesturesThatRun(general: .default), general, "the copy runs, not the general gestures of later")
        var own = general.actions
        own.up = GestureAction(SystemShortcut.paste)
        notes.setOwnGestures(actions: own, invertHorizontal: false)
        // The general gestures change afterwards: the app's own do not follow.
        general.downAction = SystemShortcut.undo.identifier
        XCTAssertEqual(notes.ownGestures?.actions.down.action, "copy")
        XCTAssertEqual(notes.gesturesThatRun(general: general).actions.up.action, "paste")

        notes.setUsesGeneralGestures(true, general: general)
        XCTAssertTrue(notes.usesGeneralGestures)
        XCTAssertNil(notes.ownGestures)
        XCTAssertEqual(notes.gesturesThatRun(general: general), general)
        XCTAssertEqual(notes.gestures?.actions.up.action, "paste", "kept in storage")

        notes.changeOwnGestures { $0.mode = .discrete }
        XCTAssertEqual(notes.gestures?.mode, .interactive, "nothing changes a set kept for later")
        notes.setUsesGeneralGestures(false, general: .default)
        XCTAssertEqual(notes.ownGestures?.actions.up.action, "paste", "its own set as it was left")
        XCTAssertEqual(notes.ownGestures?.actions.down.action, "copy", "not a new copy of the general gestures")
        XCTAssertEqual(notes.ownGestures?.invertHorizontal, false)
        XCTAssertEqual(notes.ownGestures?.mode, .interactive)
        XCTAssertEqual(notes.ownGestures?.trackingSpeed, 1.75)
        XCTAssertEqual(notes.ownGestures?.freezePointer, false)
    }

    /// A stored set is read as the general gestures are; what is no set does not take the
    /// app's entry with it: the app then uses the general gestures.
    func testAStoredSetIsReadAsTheGeneralOneAndWhatIsNoSetLeavesTheAppItsEntry() throws {
        func entry(_ gestures: String) throws -> Application {
            let json = #"{"path":"/Applications/Notes.app","inherit":false,"gestures":"# + gestures + "}"
            return try JSONDecoder().decode(Application.self, from: Data(json.utf8))
        }
        // A missing action is the default one, and so is one that is no text (it took the
        // app's whole set with it before); a label that cannot be read is none, a missing
        // invert switch is off.
        let patchy = try entry(
            #"{"inherit":false,"upAction":"copy","downLabel":7,"leftAction":"custom::15:1179648","leftLabel":"x","rightAction":7}"#
        )
        XCTAssertEqual(patchy.ownGestures?.actions.up, GestureAction(SystemShortcut.copy))
        XCTAssertEqual(patchy.ownGestures?.actions.down, GestureActions.default.down)
        XCTAssertEqual(patchy.ownGestures?.actions.left, GestureAction(action: "custom::15:1179648"))
        XCTAssertEqual(patchy.ownGestures?.actions.right, GestureActions.default.right)
        XCTAssertEqual(patchy.ownGestures?.actions.click, GestureActions.default.click)
        XCTAssertEqual(patchy.ownGestures?.invertHorizontal, false)
        // Without the switch the set is kept and not used.
        let unsaid = try entry(#"{"upAction":"copy","invertHorizontal":true}"#)
        XCTAssertTrue(unsaid.usesGeneralGestures)
        XCTAssertEqual(unsaid.gestures?.actions.up.action, "copy")
        XCTAssertEqual(unsaid.gestures?.invertHorizontal, true)
        XCTAssertTrue(try entry(#"{"inherit":"no","invertHorizontal":"yes"}"#).usesGeneralGestures)
        XCTAssertEqual(try entry(#"{"inherit":false,"invertHorizontal":"yes"}"#).ownGestures?.invertHorizontal, false)
        // No object at all: no set, and the entry is read.
        for broken in [#""copy""#, "[1,2]", "null"] {
            let application = try entry(broken)
            XCTAssertNil(application.gestures, broken)
            XCTAssertTrue(application.usesGeneralGestures, broken)
            XCTAssertEqual(application.path, notesPath)
            XCTAssertFalse(application.inherit, "the rest of the entry is as stored")
        }
    }

    /// Undo of an app's removal brings its gestures back with the rest of its settings.
    func testTheSettingsUndoMovesCarryTheGestures() {
        let notes = application(notesPath, up: SystemShortcut.copy)
        let again = Application(path: notesPath)
        ApplicationSettings(of: notes).apply(to: again)
        XCTAssertEqual(again.gestures, notes.gestures)
        XCTAssertFalse(again.usesGeneralGestures)
    }

    // MARK: "Up and Down follow the hand too"

    private func storedGestures(of application: Application) throws -> [String: Any] {
        let stored = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(application)) as? [String: Any])
        return try XCTUnwrap(stored["gestures"] as? [String: Any])
    }

    /// A set from before the switch has none: it runs the general choice, whatever that is
    /// at the time, and is written as it was. Nothing changes for it with the update.
    func testASetFromBeforeTheFollowSwitchRunsTheGeneralChoiceAndIsWrittenAsBefore() throws {
        let json = #"{"path":"/Applications/Notes.app","gestures":{"inherit":false,"upAction":"copy","invertHorizontal":true,"#
            + #""mode":"interactive","trackingSpeed":2,"freezePointer":true,"deviceTracking":false,"hapticFeedback":true}}"#
        let notes = try JSONDecoder().decode(Application.self, from: Data(json.utf8))
        XCTAssertNil(notes.ownGestures?.actionsFollowHand)
        var general = MouseGestureSettings.default
        XCTAssertFalse(notes.gesturesThatRun(general: general).actionsFollowHand, "off, as the update leaves everybody")
        general.actionsFollowHand = true
        XCTAssertTrue(notes.gesturesThatRun(general: general).actionsFollowHand, "the general choice, live")
        XCTAssertTrue(notes.gesturesThatRun(general: general).actionsFollowNow, "in the app's own mode")
        XCTAssertEqual(Set(try storedGestures(of: notes).keys), [
            "inherit", "upAction", "downAction", "leftAction", "rightAction", "clickAction", "invertHorizontal",
            "mode", "trackingSpeed", "freezePointer", "deviceTracking", "hapticFeedback",
        ], "written as before")
    }

    /// The app's own switch is a JSON boolean beside the others: on or off is the app's
    /// (an off under a general on must be storable), and it comes back as it was stored.
    func testAnAppsOwnFollowSwitchIsStoredOnOrOffAndComesBack() throws {
        var general = MouseGestureSettings.default
        general.mode = .interactive
        general.actionsFollowHand = true
        let notes = Application(path: notesPath)
        notes.setUsesGeneralGestures(false, general: general)
        XCTAssertEqual(notes.ownGestures?.actionsFollowHand, true, "a set the switch makes copies it, as the rest")
        XCTAssertEqual(notes.ownGestures, ApplicationGestures(inherit: false, copying: general))
        XCTAssertEqual(notes.gesturesThatRun(general: .default), general, "the copy runs, not the general gestures of later")

        notes.changeOwnGestures { $0.actionsFollowHand = false }
        XCTAssertFalse(notes.gesturesThatRun(general: general).actionsFollowHand, "the app's off under the general on")
        let off = try storedGestures(of: notes)
        let storedOff = try XCTUnwrap(off["actionsFollowHand"] as? NSNumber)
        XCTAssertEqual(CFGetTypeID(storedOff), CFBooleanGetTypeID(), "a JSON boolean")
        XCTAssertFalse(storedOff.boolValue)

        let data = try XCTUnwrap(list([notes]).json())
        let back = try XCTUnwrap(try EnhanceArray<Application>(withData: data, matchKey: "path").get(by: notesPath))
        XCTAssertEqual(back.gestures, notes.gestures)
        XCTAssertEqual(back.ownGestures?.actionsFollowHand, false)

        back.changeOwnGestures { $0.actionsFollowHand = true }
        XCTAssertEqual(try storedGestures(of: back)["actionsFollowHand"] as? Bool, true)
        XCTAssertTrue(back.gesturesThatRun(general: .default).actionsFollowHand, "the app's on under the general off")
        XCTAssertTrue(back.gesturesThatRun(general: .default).actionsFollowNow, "in the app's own mode")

        // A copy of the general gestures with the switch off says off, and keeps saying so.
        let calculator = Application(path: calculatorPath)
        calculator.setUsesGeneralGestures(false, general: .default)
        XCTAssertEqual(calculator.ownGestures?.actionsFollowHand, false)
        XCTAssertFalse(calculator.gesturesThatRun(general: general).actionsFollowHand)
    }

    /// One value that cannot be read is the general one; it never takes the set with it.
    func testAnAppsFollowSwitchThatIsNoBooleanIsTheGeneralChoice() throws {
        for value in [#""on""#, "1", "null", "{}", "[]"] {
            let json = #"{"path":"/Applications/Notes.app","gestures":{"inherit":false,"upAction":"copy","mode":"interactive","#
                + #""actionsFollowHand":"# + value + "}}"
            let notes = try JSONDecoder().decode(Application.self, from: Data(json.utf8))
            let own = try XCTUnwrap(notes.ownGestures, value)
            XCTAssertNil(own.actionsFollowHand, value)
            XCTAssertEqual(own.mode, .interactive, value)
            XCTAssertEqual(own.actions.up.action, "copy", value)
            var general = MouseGestureSettings.default
            general.actionsFollowHand = true
            XCTAssertTrue(notes.gesturesThatRun(general: general).actionsFollowHand, value)
            XCTAssertNil(try storedGestures(of: notes)["actionsFollowHand"], "\(value): not written until the app's page sets one")
        }
    }
}

// MARK: - Which gestures a hold runs

final class MouseGestureChoiceTests: XCTestCase {

    private typealias FrontApp = ShortcutRingChoice.FrontApp

    private var general = MouseGestureSettings.default
    private var applications = list([])

    override func setUp() {
        super.setUp()
        general = .default
        general.clickAction = SystemShortcut.undo.identifier
        general.mode = .interactive
        let usesGeneral = Application(path: "/Applications/Safari.app")
        // A set of its own that is switched off again.
        let keptForLater = application("/Applications/Mail.app", up: SystemShortcut.paste)
        keptForLater.setUsesGeneralGestures(true, general: general)
        applications = list([
            application(notesPath, up: SystemShortcut.copy),
            application(calculatorProgram, up: SystemShortcut.paste),
            usesGeneral, keptForLater,
        ])
    }

    private func choice(_ front: FrontApp?) -> MouseGestureChoice {
        return MouseGestureChoice.make(front: front, applications: applications, general: general)
    }

    /// The app in front has gestures of its own: all of its set runs, its mode, speed,
    /// freeze and a Logitech mouse's switches too. The entry is found by the bundle's path,
    /// then by the program's, as the ring's is.
    func testAnAppWithGesturesOfItsOwnGetsThem() throws {
        let notes = choice(FrontApp(bundlePath: notesPath, executablePath: notesPath + "/Contents/MacOS/Notes"))
        XCTAssertTrue(notes.isAppsOwn)
        XCTAssertEqual(notes.settings.actions.up.action, "copy")
        XCTAssertEqual(notes.settings.actions.click, GestureActions.default.click, "the app's own click, not the general one")
        XCTAssertEqual(notes.settings.mode, .discrete, "the app's own mode, copied from the defaults")

        let entry = try XCTUnwrap(applications.get(by: notesPath))
        entry.changeOwnGestures { own in
            own.mode = .interactive
            own.trackingSpeed = 3
            own.freezePointer = false
            own.deviceTracking = true
            own.hapticFeedback = false
        }
        let own = choice(FrontApp(bundlePath: notesPath, executablePath: nil)).settings
        XCTAssertEqual(own.mode, .interactive)
        XCTAssertEqual(own.trackingSpeed, 3)
        XCTAssertFalse(own.freezePointer)
        XCTAssertTrue(own.deviceTracking)
        XCTAssertFalse(own.hapticFeedback)
        XCTAssertEqual(choice(nil).settings, general, "another app: the general ones")

        let calculator = choice(FrontApp(bundlePath: calculatorPath, executablePath: calculatorProgram))
        XCTAssertTrue(calculator.isAppsOwn, "stored by its program, as a running app is added")
        XCTAssertEqual(calculator.settings.actions.up.action, "paste")
    }

    /// "Up and Down follow the hand too" is the app's own for its holds: off in the app
    /// under a general on, and the other way round; another app gets the general choice.
    func testAnAppsOwnFollowSwitchCountsForItsHolds() throws {
        general.actionsFollowHand = true
        let notesInFront = FrontApp(bundlePath: notesPath, executablePath: nil)
        XCTAssertEqual(try XCTUnwrap(applications.get(by: notesPath)).ownGestures?.actionsFollowHand, false,
                       "copied when the set was made, from the defaults")
        XCTAssertFalse(choice(notesInFront).settings.actionsFollowHand)
        XCTAssertTrue(choice(nil).settings.actionsFollowHand, "another app: the general choice")
        XCTAssertTrue(choice(nil).settings.actionsFollowNow)

        general.actionsFollowHand = false
        let entry = try XCTUnwrap(applications.get(by: notesPath))
        entry.changeOwnGestures { own in
            own.mode = .interactive
            own.actionsFollowHand = true
        }
        XCTAssertTrue(choice(notesInFront).settings.actionsFollowNow)
        XCTAssertFalse(choice(nil).settings.actionsFollowHand)
    }

    func testEveryOtherAppGetsTheGeneralGestures() {
        let cases: [(String, FrontApp?)] = [
            ("uses the general gestures", FrontApp(bundlePath: "/Applications/Safari.app", executablePath: nil)),
            ("its own set is switched off", FrontApp(bundlePath: "/Applications/Mail.app", executablePath: nil)),
            ("not on the list", FrontApp(bundlePath: "/Applications/Preview.app", executablePath: "/Applications/Preview.app/Contents/MacOS/Preview")),
            ("no paths", FrontApp(bundlePath: nil, executablePath: nil)),
            ("no app in front", nil),
        ]
        for (name, front) in cases {
            XCTAssertEqual(choice(front), MouseGestureChoice(settings: general, isAppsOwn: false), name)
        }
    }

    /// With Scrollio itself in front (its Settings) the general gestures run, even when
    /// Scrollio stands on the list with gestures of its own.
    func testScrollioItselfGetsTheGeneralGestures() throws {
        let own = try XCTUnwrap(FrontApp.current(NSRunningApplication.current))
        XCTAssertTrue(own.isScrollio)
        let bundle = try XCTUnwrap(own.bundlePath)
        applications = list([application(bundle, up: SystemShortcut.copy)])
        XCTAssertEqual(choice(own), .general(general))
        // The same paths as another process would get the app's set: it is the process that counts.
        XCTAssertTrue(choice(FrontApp(bundlePath: bundle, executablePath: own.executablePath)).isAppsOwn)
    }
}

// MARK: - A hold

final class ApplicationGesturesHoldTests: XCTestCase {

    private typealias FrontApp = ShortcutRingChoice.FrontApp

    /// ⇧⌘R, as the recorder stores it.
    private static let shiftCommandR = "custom::15:1179648"
    private static let notes = FrontApp(bundlePath: notesPath, executablePath: notesPath + "/Contents/MacOS/Notes")
    private static let textEdit = FrontApp(
        bundlePath: "/System/Applications/TextEdit.app", executablePath: "/System/Applications/TextEdit.app/Contents/MacOS/TextEdit"
    )

    private var savedGesture = MouseGestureSettings.default
    private var savedBindings: [ButtonBinding] = []
    private var savedApplications: EnhanceArray<Application>!
    private var savedPost: ((CGEvent) -> Void)!
    private var posted: [CGEvent] = []
    /// The keys sent as one press (a recorded combination, a listed shortcut).
    private var keys: [(code: CGKeyCode, flags: UInt64)] = []
    private var logLines: [String] = []
    private var front: FrontApp?
    private var notes: Application!

    override func setUp() {
        super.setUp()
        savedGesture = Options.shared.gesture
        savedBindings = Options.shared.buttons.binding
        savedApplications = Options.shared.application.applications
        savedPost = ShortcutExecutor.shared.post
        posted = []
        keys = []
        logLines = []
        front = nil
        ShortcutExecutor.shared.post = { [weak self] in self?.posted.append($0) }
        ShortcutExecutor.shared.setTestingMouseEventObserver()
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver { [weak self] code, flags, _ in
            self?.keys.append((code, flags))
        }
        MouseInteractionSessionController.shared.setTestingMotionTapHooks()
        MouseInteractionSessionController.shared.clearAllSessions()
        InputProcessor.shared.setTestingMouseGestureLog { [weak self] in self?.logLines.append($0) }
        InputProcessor.shared.setTestingMouseGestureFrontApplication { [weak self] in self?.front }
        InputProcessor.shared.clearActiveBindings()
        // The pointer stays free: nothing here locks the real one.
        var gesture = MouseGestureSettings.default
        gesture.freezePointer = false
        gesture.hapticFeedback = false
        gesture.upAction = SystemShortcut.copy.identifier
        Options.shared.gesture = gesture
        Options.shared.buttons.binding = [ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: SystemShortcut.mouseGestureNavigation.identifier,
            isEnabled: true
        )]
        // Notes: a recorded ⇧⌘R up, Paste on the right, Undo on a click.
        let notes = Application(path: notesPath)
        notes.setUsesGeneralGestures(false, general: gesture)
        var own = gesture.actions
        own.up = GestureAction(action: Self.shiftCommandR, label: ShortcutLabel(name: "Reload Notes", icon: .symbol("arrow.clockwise")))
        own.right = GestureAction(SystemShortcut.paste)
        own.click = GestureAction(SystemShortcut.undo)
        notes.setOwnGestures(actions: own, invertHorizontal: false)
        self.notes = notes
        Options.shared.application.applications = EnhanceArray<Application>(
            withArray: [notes, Application(path: "/Applications/Safari.app")], matchKey: "path"
        )
        ButtonUtils.shared.invalidateCache()
    }

    override func tearDown() {
        waitForMainQueue()
        InputProcessor.shared.clearActiveBindings()
        InputProcessor.shared.setTestingMouseGestureLog(nil)
        InputProcessor.shared.setTestingMouseGestureFrontApplication(nil)
        MouseInteractionSessionController.shared.clearAllSessions()
        MouseInteractionSessionController.shared.clearTestingMotionTapHooks()
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        ShortcutExecutor.shared.clearTestingKeyboardShortcutObserver()
        ShortcutExecutor.shared.post = savedPost
        Options.shared.gesture = savedGesture
        Options.shared.buttons.binding = savedBindings
        Options.shared.application.applications = savedApplications
        ButtonUtils.shared.invalidateCache()
        savedApplications = nil
        notes = nil
        super.tearDown()
    }

    private func button(_ phase: InputPhase) -> InputEvent {
        return InputEvent(type: .mouse, code: 3, modifiers: [], phase: phase, source: .hidPP, device: nil)
    }

    private func waitForMainQueue() {
        let done = expectation(description: "main queue")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 1)
    }

    /// One hold: the button goes down with `pressed` in front, `meanwhile` comes to the
    /// front, the hand moves by `delta` (none: a click), the button goes up.
    private func hold(_ pressed: FrontApp?, then meanwhile: FrontApp?, moving delta: CGPoint?) {
        front = pressed
        XCTAssertEqual(InputProcessor.shared.process(button(.down)), .consumed)
        front = meanwhile
        if let delta {
            InputProcessor.shared.handleMouseGestureMovement(deltaX: delta.x, deltaY: delta.y)
        }
        XCTAssertEqual(InputProcessor.shared.process(button(.up)), .consumed)
        waitForMainQueue()
    }

    private static let up = CGPoint(x: 0, y: -45)
    private static let right = CGPoint(x: 45, y: 0)

    /// The app in front at the press decides, and the hold keeps that set to its end:
    /// another app that comes to the front meanwhile changes nothing. The recorded key
    /// combination of the app's set is sent as one of the general set is; the log says the
    /// set was the app's own, and never names the app.
    func testAHoldKeepsTheSetItBeganWithWhenAnotherAppComesToTheFront() {
        hold(Self.notes, then: Self.textEdit, moving: Self.up)
        XCTAssertEqual(keys.map(\.code), [15], "Notes' ⇧⌘R, one press")
        let shiftCommand = UInt64(CGEventFlags.maskShift.rawValue | CGEventFlags.maskCommand.rawValue)
        XCTAssertEqual((keys.first?.flags ?? 0) & shiftCommand, shiftCommand)
        XCTAssertEqual(logLines, ["Gestures: up ran a recorded key combination, the app in front has its own gestures"])

        keys = []
        logLines = []
        hold(Self.textEdit, then: Self.notes, moving: Self.up)
        XCTAssertFalse(keys.contains { $0.code == 15 }, "no ⇧⌘R")
        XCTAssertEqual(logLines, ["Gestures: up ran copy"], "the general set, kept while Notes came to the front")

        logLines = []
        hold(Self.notes, then: nil, moving: Self.right)
        hold(Self.notes, then: Self.textEdit, moving: nil)
        hold(nil, then: Self.notes, moving: nil)
        XCTAssertEqual(logLines, [
            "Gestures: right ran paste, the app in front has its own gestures",
            "Gestures: click ran undo, the app in front has its own gestures",
            "Gestures: click ran missionControl",
        ])
        for line in logLines {
            XCTAssertFalse(line.contains("Notes") || line.contains("Reload") || line.contains("/"), line)
        }
    }

    /// The app's own "Freeze pointer during a gesture" and "Pulse when a gesture locks in"
    /// count for a hold that began with the app in front, to its end, also when another
    /// app comes forward meanwhile; a hold begun with another app in front, or with
    /// Scrollio itself, has the general ones (here both off).
    func testTheAppsFreezeAndPulseCountForItsHoldsToTheirEnd() throws {
        MouseGesturePointerLock.shared.setTestingDriver(MouseGesturePointerDriver(
            currentLocation: { CGPoint(x: 400, y: 300) }, setAssociated: { _ in }, warp: { _ in }
        ))
        var pulses: [MouseGestureHapticCue] = []
        InputProcessor.shared.setTestingGestureHapticPlayer { cue, _ in pulses.append(cue) }
        defer {
            InputProcessor.shared.clearTestingGestureHapticPlayer()
            MouseGesturePointerLock.shared.clearTestingDriver()
        }
        notes.changeOwnGestures { own in
            own.freezePointer = true
            own.hapticFeedback = true
        }
        var lockedMeanwhile: [Bool] = []
        func hold(_ pressed: FrontApp?, then meanwhile: FrontApp?) {
            front = pressed
            XCTAssertEqual(InputProcessor.shared.process(button(.down)), .consumed)
            front = meanwhile
            lockedMeanwhile.append(MouseGesturePointerLock.shared.isLocked)
            InputProcessor.shared.handleMouseGestureMovement(deltaX: Self.up.x, deltaY: Self.up.y)
            XCTAssertEqual(InputProcessor.shared.process(button(.up)), .consumed)
            waitForMainQueue()
            XCTAssertFalse(MouseGesturePointerLock.shared.isLocked, "free again at the up")
        }
        hold(Self.notes, then: Self.textEdit)
        XCTAssertEqual(lockedMeanwhile, [true], "Notes' freeze, kept while TextEdit came forward")
        XCTAssertEqual(pulses, [.lockIn], "Notes' pulse")

        pulses = []
        hold(Self.textEdit, then: Self.notes)
        let scrollio = try XCTUnwrap(FrontApp.current(NSRunningApplication.current))
        hold(scrollio, then: Self.notes)
        XCTAssertEqual(lockedMeanwhile, [true, false, false], "the general freeze, off")
        XCTAssertEqual(pulses, [], "the general pulse, off")
    }

    /// An app's "Invert left and right" counts for its holds, the general one for every
    /// other app; with the switch on again the app runs the general set.
    func testTheAppsInvertSwitchCountsAndTheGeneralSwitchTakesItsSetOutOfUse() {
        notes.setOwnGestures(actions: try! XCTUnwrap(notes.ownGestures).actions, invertHorizontal: true)
        hold(Self.notes, then: nil, moving: CGPoint(x: -45, y: 0))
        XCTAssertEqual(logLines, ["Gestures: left ran paste, the app in front has its own gestures"], "moving left runs its Right")

        logLines = []
        hold(Self.textEdit, then: nil, moving: CGPoint(x: -45, y: 0))
        XCTAssertEqual(logLines, ["Gestures: left ran moveSpaceLeft"])

        logLines = []
        notes.setUsesGeneralGestures(true, general: Options.shared.gesture)
        hold(Self.notes, then: nil, moving: Self.up)
        XCTAssertEqual(logLines, ["Gestures: up ran copy"])
    }
}

// MARK: - The words of an app's Gestures part

/// One vocabulary (round 2, proposal 22): the switch follows the Gestures pane by its
/// name, its lines say what follows what "in Calculator", and the first row says "as in
/// other apps". No line says "general", "everywhere" or "while … is in front".
final class ApplicationGesturesWordsTests: XCTestCase {

    private var savedApplications: EnhanceArray<Application>!
    private var savedBindings: [ButtonBinding] = []
    private var savedGesture = MouseGestureSettings.default

    override func setUp() {
        super.setUp()
        savedApplications = Options.shared.application.applications
        savedBindings = Options.shared.buttons.binding
        savedGesture = Options.shared.gesture
        Options.shared.buttons.binding = []
        Options.shared.gesture = .default
    }

    override func tearDown() {
        Options.shared.application.applications = savedApplications
        Options.shared.buttons.binding = savedBindings
        Options.shared.gesture = savedGesture
        savedApplications = nil
        super.tearDown()
    }

    private func binding(_ code: UInt16) -> ButtonBinding {
        return ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: 0, deviceFilter: nil),
            systemShortcutName: SystemShortcut.mouseGestureNavigation.identifier
        )
    }

    func testTheSwitchIsNamedAfterThePaneAndItsLinesSayInTheApp() {
        let calculator = Application(path: calculatorPath)
        calculator.displayName = "Calculator"
        Options.shared.application.applications = list([calculator])
        let part = ApplicationGesturesPartViewController(application: calculator)
        _ = part.view
        XCTAssertEqual(part.generalGesturesRow.title, "Use settings from Gestures")
        XCTAssertEqual(part.generalGesturesRow.explanation, "Changes under Gestures apply to Calculator too.")
        part.generalGesturesSwitch.state = .off
        part.generalGesturesClick(part.generalGesturesSwitch)
        XCTAssertFalse(calculator.usesGeneralGestures, "the switch does what it did")
        XCTAssertEqual(part.generalGesturesRow.explanation, "Calculator keeps its own gestures below.")
        XCTAssertEqual(
            ApplicationDetailViewController.generalGesturesExplanation(on: true, name: "Safari"),
            "Changes under Gestures apply to Safari too."
        )
    }

    /// "Button to hold": Buttons' button "as in other apps", with one of the app's own
    /// "only in" it.
    func testTheFirstRowSaysAsInOtherApps() {
        let calculator = Application(path: calculatorPath)
        calculator.displayName = "Calculator"
        let general = [binding(5)]
        let titles: ([RecordedEvent]) -> [String] = { $0.map { $0.code == 5 ? "Forward button" : "Back button" } }
        XCTAssertEqual(
            ApplicationTriggerRow.make(.gestureNavigation, application: calculator, general: general, titles: titles).text,
            "Forward button, as in other apps"
        )
        calculator.setOwnButtonBindings([binding(4)])
        XCTAssertEqual(
            ApplicationTriggerRow.make(.gestureNavigation, application: calculator, general: general, titles: titles).text,
            "Forward button as in other apps; Back button only in Calculator"
        )
    }

    /// The Apps pane's line under "Change scrolling only in these apps" names all three
    /// that work in every app.
    func testTheAllowlistLineSaysWhatWorksInEveryApp() {
        XCTAssertEqual(
            NSLocalizedString("apps-limit-hint", comment: ""),
            "Apps not on the list scroll the way macOS does. Buttons, gestures and the Shortcut Ring work in every app."
        )
    }

    /// The words AGENTS.md › "Words in the interface" leaves out are in none of these lines.
    func testNoLineOfTheVocabularySaysGeneralEverywhereOrInFront() {
        let keys = [
            "apps-detail-gestures-general", "apps-detail-gestures-general-on", "apps-detail-gestures-general-off",
            "apps-detail-ring-general", "apps-detail-ring-general-on", "apps-detail-ring-general-off",
            "apps-trigger-everywhere", "apps-trigger-mixed", "apps-limit-hint",
        ]
        for key in keys {
            let value = NSLocalizedString(key, comment: "").lowercased()
            for word in ["general", "everywhere", "in front", "pane", "part"] {
                XCTAssertFalse(value.contains(word), "\(key) says \"\(word)\": \(value)")
            }
        }
    }
}
