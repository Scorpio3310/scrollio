//
//  ButtonGesturesTests.swift
//  ScrollioTests
//
//  Gestures of a button's own (`ButtonGestures`): how they are stored in the button's
//  binding and what a binding from before reads and writes as, what keeps them and what
//  drops them, which gestures a hold begins with for which button and app in front, two
//  buttons held at once, and the sheet "Own Gestures…".
//  (The rows and menus that open the sheet are in PreferencesButtonsTests, TriggerChoiceTests
//  and ApplicationPageTests, the settings file in SettingsFileTests.)
//  Nothing is shown, and what a gesture runs goes to the executor's observers.
//

import XCTest
@testable import Scrollio_Debug

private let notesPath = "/Applications/Notes.app"
private let gestureNavigation = SystemShortcut.mouseGestureNavigation.identifier

/// The default actions with `up` up, one action per hold.
private func ownSet(up: SystemShortcut.Shortcut, mode: MouseGestureMode? = .discrete) -> ButtonGestures {
    var actions = GestureActions.default
    actions.up = GestureAction(up)
    return ButtonGestures(actions: actions, mode: mode, actionsFollowHand: false)
}

private func gestureBinding(
    _ code: UInt16, _ gestures: ButtonGestures? = nil, kind: ButtonPressKind = .click, action: String = gestureNavigation
) -> ButtonBinding {
    return ButtonBinding(
        triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: 0, deviceFilter: nil, pressKind: kind),
        systemShortcutName: action, gestures: gestures
    )
}

// MARK: - Storage

final class ButtonGesturesTests: XCTestCase {

    /// A binding as version 1.2.2 writes it, with a hole for what follows "createdAt".
    private static func stored(_ gestures: String = "") -> String {
        return #"{"createdAt":0,"# + gestures + #""id":"0B9C2C9E-6C51-4A57-9C2E-8E2B1E4C1A11","isEnabled":true,"#
            + #""systemShortcutName":"mouseGestureNavigation","triggerEvent":{"code":3,"modifiers":0,"type":"mouse"}}"#
    }

    private func read(_ json: String) throws -> ButtonBinding {
        return try JSONDecoder().decode(ButtonBinding.self, from: Data(json.utf8))
    }

    private func written(_ binding: ButtonBinding) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(binding), as: UTF8.self)
    }

    func testABindingFromBeforeHasNoSetAndIsWrittenAsItWas() throws {
        let old = try read(Self.stored())
        XCTAssertNil(old.gestures)
        XCTAssertEqual(try written(old), Self.stored(), "byte for byte")
        XCTAssertEqual(try written(old.withGestures(ownSet(up: SystemShortcut.copy)).withGestures(nil)), Self.stored(), "taken back: as before")
    }

    /// The names and values are frozen (never derive them from production code): the
    /// general entry's own, inside the binding.
    func testASetIsStoredInItsBindingInTheNamesOfTheGeneralGestures() throws {
        let json = Self.stored(
            #""gestures":{"actionsFollowHand":true,"clickAction":"","downAction":"custom::46:1048576","#
                + #""downLabel":{"name":"Minimize"},"leftAction":"windowLeftHalf","mode":"interactive","#
                + #""rightAction":"windowRightHalf","upAction":"windowFill"},"#
        )
        let binding = try read(json)
        let own = try XCTUnwrap(binding.gestures)
        XCTAssertEqual(own.actions.up.action, "windowFill")
        XCTAssertEqual(own.actions.down, GestureAction(action: "custom::46:1048576", label: ShortcutLabel(name: "Minimize", icon: nil)))
        XCTAssertEqual(own.actions.down.keys, GestureAction.Keys(code: 46, modifiers: 1048576), "prepared when read")
        XCTAssertEqual(own.actions.left.action, "windowLeftHalf")
        XCTAssertEqual(own.actions.right.action, "windowRightHalf")
        XCTAssertTrue(own.actions.click.isEmpty)
        XCTAssertEqual(own.mode, .interactive)
        XCTAssertEqual(own.actionsFollowHand, true)
        XCTAssertEqual(try written(binding), json)
        XCTAssertEqual(try read(json), binding)
        XCTAssertNotEqual(binding, binding.withGestures(nil), "the set is part of the binding")
    }

    /// Read as the general gestures are: one value that cannot be read never takes the set
    /// with it, and what is no set never takes the binding with it.
    func testAMissingOrUnreadableValueIsTheSharedOneAndNoObjectIsNoSet() throws {
        var shared = MouseGestureSettings.default
        shared.mode = .interactive
        shared.actionsFollowHand = true
        for rest in ["", #""mode":"sideways","actionsFollowHand":"on","#, #""mode":7,"actionsFollowHand":1,"#] {
            let own = try XCTUnwrap(try read(Self.stored(#""gestures":{"# + rest + #""upAction":"copy","downAction":7},"#)).gestures, rest)
            XCTAssertNil(own.mode, rest)
            XCTAssertNil(own.actionsFollowHand, rest)
            XCTAssertEqual(own.actions.up.action, "copy", rest)
            XCTAssertEqual(own.actions.down, GestureActions.default.down, "no text: the default action")
            XCTAssertEqual(own.settings(over: shared).mode, .interactive, "whatever the shared one is at the time")
            XCTAssertTrue(own.settings(over: shared).actionsFollowHand)
            XCTAssertEqual(own.settings(over: .default).mode, .discrete)
        }
        for nothing in ["7", #""own""#, "[]", "null", "true"] {
            let binding = try read(Self.stored(#""gestures":"# + nothing + ","))
            XCTAssertNil(binding.gestures, nothing)
            XCTAssertEqual(binding.systemShortcutName, gestureNavigation, nothing)
            XCTAssertEqual(try written(binding), Self.stored(), nothing)
        }
        XCTAssertEqual(try read(Self.stored(#""gestures":{},"#)).gestures?.actions, .default, "an empty set has the default actions")
    }

    /// A set is the actions, the mode and "Up and Down follow the hand too"; the rest is
    /// what every button shares, and a new set runs what the button ran before.
    func testASetGoesOverTheSharedGesturesAndLeavesTheRest() {
        var shared = MouseGestureSettings.default
        shared.invertHorizontal = true
        shared.freezePointer = false
        shared.trackingSpeed = 2.5
        shared.deviceTracking = true
        shared.hapticFeedback = false
        shared.mode = .interactive
        shared.actionsFollowHand = true
        shared.upAction = "paste"
        XCTAssertEqual(ButtonGestures(copying: shared).settings(over: shared), shared)
        XCTAssertEqual(ButtonGestures(copying: shared).mode, .interactive, "said, so that a later change of the pane leaves it")

        var expected = shared
        expected.actions = ownSet(up: SystemShortcut.copy).actions
        expected.mode = .discrete
        expected.actionsFollowHand = false
        XCTAssertEqual(ownSet(up: SystemShortcut.copy).settings(over: shared), expected)
    }

    /// Only a binding that runs Gesture Navigation has a set. It stays with the binding
    /// when its button, its press or a name changes and when a duplicate merges, and goes
    /// with the action.
    func testTheSetGoesWithTheBindingAndWithItsAction() {
        let set = ownSet(up: SystemShortcut.copy)
        let binding = gestureBinding(3, set)
        XCTAssertEqual(ButtonGestures.kept(set, for: gestureNavigation), set)
        for action in ["copy", "", "shortcutRing", "custom::15:1179648", ButtonBinding.openTargetSentinel] {
            XCTAssertNil(ButtonGestures.kept(set, for: action), action)
            XCTAssertNil(gestureBinding(3, set, action: action).gestures, action)
        }
        XCTAssertNil(gestureBinding(3, action: "copy").withGestures(set).gestures)
        let opening = ButtonBinding(
            triggerEvent: binding.triggerEvent, openTarget: OpenTargetPayload(path: notesPath, bundleID: nil, arguments: "", kind: .application)
        )
        XCTAssertEqual(opening.withGestures(set), opening)

        let moved = binding.replacingTriggerEvent(RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil))
        XCTAssertEqual(moved.gestures, set)
        XCTAssertEqual(moved.id, binding.id)
        XCTAssertEqual(binding.labelled(nil).gestures, set)

        // "Use Standard Button" onto a button that has a row: an empty row takes its action, the set with it.
        let empty = ButtonBinding(triggerEvent: binding.triggerEvent, systemShortcutName: "", isEnabled: false)
        let merged = ButtonBindingReplacement.replacing(empty, in: [binding, empty])
        XCTAssertEqual(merged.map(\.id), [empty.id])
        XCTAssertEqual(merged.first?.gestures, set)
    }

    /// Version 1.2.2 and before read the binding, field by field, without the set: the
    /// button runs the shared gestures there, and the set is gone once they store it.
    func testAnOlderVersionReadsTheBindingWithoutTheSet() throws {
        struct Older: Codable {
            let id: UUID
            let triggerEvent: RecordedEvent
            let systemShortcutName: String
            let isEnabled: Bool
            let createdAt: Date
            let openTarget: OpenTargetPayload?
            let label: ShortcutLabel?
        }
        let newer = try written(try read(Self.stored()).withGestures(ownSet(up: SystemShortcut.copy)))
        let older = try JSONDecoder().decode(Older.self, from: Data(newer.utf8))
        XCTAssertEqual(older.systemShortcutName, gestureNavigation)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        XCTAssertEqual(String(decoding: try encoder.encode(older), as: UTF8.self), Self.stored())
    }
}

// MARK: - A hold

final class ButtonGesturesHoldTests: XCTestCase {

    private typealias FrontApp = ShortcutRingChoice.FrontApp

    private static let notesInFront = FrontApp(bundlePath: notesPath, executablePath: notesPath + "/Contents/MacOS/Notes")
    private static let own = ", the button has its own gestures"
    private static let apps = ", the app in front has its own gestures"

    private var savedGesture = MouseGestureSettings.default
    private var savedBindings: [ButtonBinding] = []
    private var savedApplications: EnhanceArray<Application>!
    private var savedPost: ((CGEvent) -> Void)!
    private var savedFront: (() -> FrontApp?)!
    private var logLines: [String] = []
    private var pulses: [UInt16] = []
    private var front: FrontApp?
    private var notes: Application!
    /// What reached the desktops' swipe ("Follow the hand").
    private var swipe: [String] = []
    private var now: TimeInterval = 1000

    override func setUp() {
        super.setUp()
        savedGesture = Options.shared.gesture
        savedBindings = Options.shared.buttons.binding
        savedApplications = Options.shared.application.applications
        savedPost = ShortcutExecutor.shared.post
        savedFront = ButtonUtils.shared.frontApplication
        logLines = []
        pulses = []
        swipe = []
        now = 1000
        front = nil
        ShortcutExecutor.shared.post = { _ in }
        ShortcutExecutor.shared.setTestingMouseEventObserver()
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver()
        MouseInteractionSessionController.shared.setTestingMotionTapHooks()
        MouseInteractionSessionController.shared.clearAllSessions()
        DockSwipeSynthesizer.shared.setTestingDriver(DockSwipeDriver(
            isAvailable: { true },
            begin: { [weak self] _ in self?.swipe.append("begin") },
            update: { _ in },
            end: { [weak self] _ in self?.swipe.append("end") },
            cancel: { [weak self] in self?.swipe.append("cancel") }
        ))
        // The hand's movement goes to the swipe at once, not with the next frame.
        InputProcessor.shared.setTestingInteractiveGestureEnvironment(InteractiveGestureEnvironment(
            screen: { InteractiveGestureScreen(width: 1000, spaceCount: nil, frameDuration: 1.0 / 60.0) },
            now: { [weak self] in self?.now ?? 0 },
            schedule: { _, work in work() }
        ))
        InputProcessor.shared.setTestingMouseGestureLog { [weak self] in self?.logLines.append($0) }
        InputProcessor.shared.setTestingGestureHapticPlayer { [weak self] _, code in self?.pulses.append(code) }
        InputProcessor.shared.setTestingMouseGestureFrontApplication { [weak self] in self?.front }
        // (An app's own binding is found by the app in front, too.)
        ButtonUtils.shared.frontApplication = { [weak self] in self?.front }
        InputProcessor.shared.clearActiveBindings()
        // The pointer stays free: nothing here locks the real one.
        var gesture = MouseGestureSettings.default
        gesture.freezePointer = false
        gesture.hapticFeedback = false
        Options.shared.gesture = gesture
        // Notes: its own gestures, Paste up.
        let notes = Application(path: notesPath)
        notes.setUsesGeneralGestures(false, general: gesture)
        notes.changeOwnGestures { $0.actions.up = GestureAction(SystemShortcut.paste) }
        self.notes = notes
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [notes], matchKey: "path")
        ButtonUtils.shared.invalidateCache()
    }

    override func tearDown() {
        waitForMainQueue()
        InputProcessor.shared.clearActiveBindings()
        InputProcessor.shared.setTestingPressKindTiming(clock: nil)
        InputProcessor.shared.setTestingPressKindLog(nil)
        InputProcessor.shared.setTestingMouseGestureLog(nil)
        InputProcessor.shared.clearTestingGestureHapticPlayer()
        InputProcessor.shared.setTestingMouseGestureFrontApplication(nil)
        InputProcessor.shared.clearTestingInteractiveGestureEnvironment()
        DockSwipeSynthesizer.shared.clearTestingDriver()
        MouseInteractionSessionController.shared.clearAllSessions()
        MouseInteractionSessionController.shared.clearTestingMotionTapHooks()
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        ShortcutExecutor.shared.clearTestingKeyboardShortcutObserver()
        ShortcutExecutor.shared.post = savedPost
        ButtonUtils.shared.frontApplication = savedFront
        Options.shared.gesture = savedGesture
        Options.shared.buttons.binding = savedBindings
        Options.shared.application.applications = savedApplications
        ButtonUtils.shared.invalidateCache()
        savedApplications = nil
        notes = nil
        super.tearDown()
    }

    // MARK: Helpers

    private func waitForMainQueue() {
        let done = expectation(description: "main queue")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 1)
    }

    private func use(_ bindings: [ButtonBinding]) {
        Options.shared.buttons.binding = bindings
        ButtonUtils.shared.invalidateCache()
    }

    private func button(_ code: UInt16, _ phase: InputPhase, tracked: Bool = false) {
        XCTAssertEqual(InputProcessor.shared.process(InputEvent(
            type: .mouse, code: code, modifiers: [], phase: phase, source: .hidPP, device: nil, tracksMovementOnDevice: tracked
        )), .consumed, "button \(code) \(phase)")
    }

    private func move(_ x: CGFloat, _ y: CGFloat) {
        now += 0.02
        InputProcessor.shared.handleMouseGestureMovement(deltaX: x, deltaY: y)
    }

    /// One hold of `code`; without a movement a click.
    private func hold(_ code: UInt16, _ x: CGFloat = 0, _ y: CGFloat = 0) {
        button(code, .down)
        if x != 0 || y != 0 { move(x, y) }
        button(code, .up)
        waitForMainQueue()
    }

    /// What the log says ran since the last question.
    private func ran() -> [String] {
        waitForMainQueue()
        defer { logLines = [] }
        return logLines
    }

    // MARK: Which gestures

    func testEachButtonRunsItsOwnGestures() {
        var own = ownSet(up: SystemShortcut.copy)
        own.actions.click = .none
        own.actions.right = GestureAction(action: "custom::15:1179648", label: ShortcutLabel(name: "Reload", icon: nil))
        use([gestureBinding(3, own), gestureBinding(4)])
        hold(3, 0, -45)
        hold(4, 0, -45)
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own, "Gestures: up ran missionControl"])
        hold(3, 45, 0)
        hold(4, 45, 0)
        XCTAssertEqual(ran(), ["Gestures: right ran a recorded key combination" + Self.own, "Gestures: right ran moveSpaceRight"])
        hold(3)
        hold(4)
        XCTAssertEqual(ran(), ["Gestures: click ran missionControl"], "\"No Action\" for the click of button 3")
    }

    /// The binding the press goes by, then its own set, then the app's own gestures, then
    /// the general ones; what a set does not hold comes from the app or the pane.
    func testTheButtonsOwnGoBeforeTheAppsAndTheAppsBeforeTheGeneral() {
        use([gestureBinding(3, ownSet(up: SystemShortcut.copy)), gestureBinding(4)])
        front = Self.notesInFront
        hold(3, 0, -45)
        hold(4, 0, -45)
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own, "Gestures: up ran paste" + Self.apps])
        front = nil
        hold(3, 0, -45)
        hold(4, 0, -45)
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own, "Gestures: up ran missionControl"])

        // The app gives button 3 Gesture Navigation without a set: there it runs the app's.
        front = Self.notesInFront
        notes.setOwnButtonBindings([gestureBinding(3)])
        ButtonUtils.shared.invalidateCache()
        hold(3, 0, -45)
        XCTAssertEqual(ran(), ["Gestures: up ran paste" + Self.apps])
        // And with a set of its own for the app.
        notes.setOwnButtonBindings([gestureBinding(3, ownSet(up: SystemShortcut.undo))])
        ButtonUtils.shared.invalidateCache()
        hold(3, 0, -45)
        XCTAssertEqual(ran(), ["Gestures: up ran undo" + Self.own])
        front = nil
        hold(3, 0, -45)
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own], "Buttons' one in every other app")
    }

    /// "Invert left and right", the swipe speed, the freeze and a Logitech mouse's switches
    /// are the app's under a button's set, as under its own.
    func testTheSharedRestIsThatOfTheAppInFront() {
        notes.changeOwnGestures {
            $0.invertHorizontal = true
            $0.trackingSpeed = 2.5
            $0.freezePointer = true
            $0.deviceTracking = true
            $0.hapticFeedback = false
            $0.mode = .interactive
        }
        let set = ownSet(up: SystemShortcut.copy)
        func choice(_ front: FrontApp?) -> MouseGestureChoice {
            return .make(front: front, applications: Options.shared.application.applications, general: .default, button: set)
        }
        let inNotes = choice(Self.notesInFront)
        XCTAssertEqual(inNotes.settings, set.settings(over: notes.gesturesThatRun(general: .default)))
        XCTAssertEqual(inNotes.settings.trackingSpeed, 2.5)
        XCTAssertTrue(inNotes.settings.invertHorizontal)
        XCTAssertEqual(inNotes.settings.mode, .discrete, "the button's")
        XCTAssertTrue(inNotes.isButtonsOwn)
        XCTAssertFalse(inNotes.isAppsOwn)
        XCTAssertEqual(choice(nil).settings, set.settings(over: .default))
        XCTAssertEqual(
            MouseGestureChoice.make(front: nil, applications: Options.shared.application.applications, general: .default), .general(.default)
        )
    }

    func testAHoldKeepsTheSetItBeganWith() {
        use([gestureBinding(3, ownSet(up: SystemShortcut.copy))])
        button(3, .down)
        use([gestureBinding(3, ownSet(up: SystemShortcut.paste))])
        move(0, -45)
        button(3, .up)
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own])
        button(3, .down)
        use([])
        move(0, -45)
        button(3, .up)
        XCTAssertEqual(ran(), ["Gestures: up ran paste" + Self.own], "the binding is gone meanwhile")
    }

    /// Click and Hold of one button are two bindings, each with gestures of its own.
    func testTheClickAndTheHoldOfAButtonHaveTheirOwnEach() {
        InputProcessor.shared.setTestingPressKindTiming(clock: { [unowned self] in self.now }, doubleClickInterval: 0.5)
        InputProcessor.shared.setTestingPressKindLog { _ in }
        use([
            gestureBinding(3, ownSet(up: SystemShortcut.copy)),
            gestureBinding(3, ownSet(up: SystemShortcut.paste), kind: .hold),
        ])
        // Kept still past the hold time, then moved: the Hold's.
        button(3, .down)
        now += ButtonPressKind.holdTime + 0.01
        InputProcessor.shared.firePendingPressTimersForTests()
        move(0, -45)
        button(3, .up)
        XCTAssertEqual(ran(), ["Gestures: up ran paste" + Self.own])
        // A flick let go before it: the Click's. (While the press waits for its kind, the
        // pointer-movement tap keeps the movement for it.)
        button(3, .down)
        for _ in 0..<10 {
            InputProcessor.shared.handlePointerMovement(deltaX: 0, deltaY: -6, location: CGPoint(x: 100, y: 100))
        }
        button(3, .up)
        waitForMainQueue()
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own])
    }

    /// A hold the mouse tracks itself has the button's set too: only the source of the
    /// movement is another.
    func testAHoldTheMouseTracksItselfRunsTheButtonsOwn() {
        use([gestureBinding(1000, ownSet(up: SystemShortcut.copy)), gestureBinding(1001)])
        let counts = Int((MouseGestureRecognizer.defaultActivationDistance / MouseGestureDeviceTracking.pointsPerCount).rounded(.up)) + 1
        for code: UInt16 in [1000, 1001] {
            button(code, .down, tracked: true)
            InputProcessor.shared.handleDeviceGestureMovement(code: code, countsX: 0, countsY: -counts)
            button(code, .up)
        }
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own, "Gestures: up ran missionControl"])
    }

    // MARK: Two buttons at once

    /// One movement runs one gesture: that of the button pressed first. Regression: of two
    /// that locked in at once the one ran that the table of held buttons happened to list
    /// first (its order changes from run to run), and after a hand that moved a little
    /// between the presses both ran, one after the other.
    func testOfSeveralHeldButtonsTheOnePressedFirstRuns() {
        let actions: [UInt16: SystemShortcut.Shortcut] = [
            3: SystemShortcut.copy, 4: SystemShortcut.paste, 5: SystemShortcut.undo, 6: SystemShortcut.cut,
        ]
        Options.shared.gesture.hapticFeedback = true
        use(actions.map { gestureBinding($0.key, ownSet(up: $0.value)) })
        let orders: [[UInt16]] = [[3, 4], [4, 3], [5, 6], [6, 5], [3, 4, 5, 6], [6, 5, 4, 3], [4, 6, 3, 5], [5, 3, 6, 4]]
        // Between the presses the hand rests, goes on its way already, or a little back.
        for (order, between) in orders.flatMap({ order in [0, -3, 3].map { (order, CGFloat($0)) } }) {
            pulses = []
            let what = "\(order), \(between) pt between"
            for code in order {
                button(code, .down)
                move(0, between)
            }
            for _ in 0..<30 { move(0, -3) }
            for code in order { button(code, .up) }
            XCTAssertEqual(ran(), ["Gestures: up ran \(actions[order[0]]!.identifier)" + Self.own], what)
            XCTAssertEqual(pulses, [order[0]], "only the button whose gesture ran, \(what)")
        }
    }

    /// The first button lets the movement go when it is up before anything ran; a button
    /// pressed after the first one's gesture has a gesture of its own.
    func testASecondButtonRunsItsOwnOnceTheFirstIsDone() {
        use([gestureBinding(3, ownSet(up: SystemShortcut.copy)), gestureBinding(4, ownSet(up: SystemShortcut.paste))])
        button(3, .down)
        button(4, .down)
        button(3, .up)
        move(0, -45)
        button(4, .up)
        XCTAssertEqual(ran(), ["Gestures: click ran missionControl" + Self.own, "Gestures: up ran paste" + Self.own])

        button(3, .down)
        move(0, -45)
        button(4, .down)
        move(0, -45)
        button(4, .up)
        button(3, .up)
        XCTAssertEqual(ran(), ["Gestures: up ran copy" + Self.own, "Gestures: up ran paste" + Self.own])
    }

    /// The same while the mouse tracks the holds itself: it hands its movement to every
    /// tracked button that is down.
    func testOfTwoHeldButtonsTheMouseTracksTheOnePressedFirstRuns() {
        use([gestureBinding(1000, ownSet(up: SystemShortcut.copy)), gestureBinding(1001, ownSet(up: SystemShortcut.paste))])
        let step = Int(3 / MouseGestureDeviceTracking.pointsPerCount)
        for (first, second, action) in [(1000, 1001, "copy"), (1001, 1000, "paste")] as [(UInt16, UInt16, String)] {
            for between in [0, -step, step] {
                button(first, .down, tracked: true)
                InputProcessor.shared.handleDeviceGestureMovement(code: first, countsX: 0, countsY: between)
                button(second, .down, tracked: true)
                for _ in 0..<30 {
                    for code in [first, second] {
                        InputProcessor.shared.handleDeviceGestureMovement(code: code, countsX: 0, countsY: -step)
                    }
                }
                button(second, .up)
                button(first, .up)
                XCTAssertEqual(ran(), ["Gestures: up ran \(action)" + Self.own], "\(first) first, \(between) counts between")
            }
        }
    }

    /// "Follow the hand" is part of a set: one button slides the desktops while another
    /// moves windows. Held together the one pressed first has the movement, whichever that is.
    func testOneButtonFollowsTheHandWhileAnotherRunsOneActionPerHold() {
        Options.shared.gesture.mode = .interactive
        var windows = ownSet(up: SystemShortcut.copy)
        windows.actions.left = GestureAction(SystemShortcut.paste)
        use([gestureBinding(3, windows), gestureBinding(4)])
        hold(4, -60, 0)
        XCTAssertEqual(swipe.first, "begin")
        XCTAssertEqual(swipe.count, 2, "begun and ended: \(swipe)")
        XCTAssertEqual(ran(), [])
        swipe = []
        hold(3, -60, 0)
        XCTAssertEqual(swipe, [])
        XCTAssertEqual(ran(), ["Gestures: left ran paste" + Self.own])

        for between: CGFloat in [0, -3, 3] {
            swipe = []
            button(4, .down)
            move(between, 0)
            button(3, .down)
            for _ in 0..<20 { move(-3, 0) }
            XCTAssertEqual(swipe, ["begin"], "4 first, \(between) pt between")
            button(3, .up)
            button(4, .up)
            XCTAssertEqual(ran(), [], "4 first, \(between) pt between")

            swipe = []
            button(3, .down)
            move(between, 0)
            button(4, .down)
            for _ in 0..<20 { move(-3, 0) }
            button(4, .up)
            button(3, .up)
            XCTAssertEqual(ran(), ["Gestures: left ran paste" + Self.own], "3 first, \(between) pt between")
            XCTAssertEqual(swipe, [], "3 first, \(between) pt between")
        }

        // The other way round: the pane's mode is "One action per hold", the button's follows.
        Options.shared.gesture.mode = .discrete
        use([gestureBinding(3, ownSet(up: SystemShortcut.copy, mode: .interactive)), gestureBinding(4)])
        swipe = []
        hold(3, -60, 0)
        XCTAssertEqual(swipe.first, "begin")
        hold(4, -60, 0)
        XCTAssertEqual(ran(), ["Gestures: left ran moveSpaceLeft"])
    }
}

// MARK: - The sheet "Own Gestures…"

final class ButtonGesturesSheetTests: XCTestCase {

    private var savedGesture = MouseGestureSettings.default
    /// What "Done" handed over, once each.
    private var stored: [ButtonGestures?] = []

    override func setUp() {
        super.setUp()
        savedGesture = Options.shared.gesture
        stored = []
    }

    override func tearDown() {
        Options.shared.gesture = savedGesture
        super.tearDown()
    }

    private func makeSheet(
        _ own: ButtonGestures?, shared: MouseGestureSettings = .default, application: String? = nil, appHasOwnGestures: Bool = false
    ) -> ButtonGesturesSheetViewController {
        let sheet = ButtonGesturesSheetViewController(
            binding: gestureBinding(3, own), title: "Back button", shared: shared, application: application,
            appHasOwnGestures: appHasOwnGestures, isInteractiveAvailable: { true }, followAvailability: { .live }
        )
        sheet.onDone = { [unowned self] in self.stored.append($0) }
        _ = sheet.view
        return sheet
    }

    private func turnShared(_ on: Bool, in sheet: ButtonGesturesSheetViewController) {
        sheet.sharedRow.toggle.state = on ? .on : .off
        XCTAssertTrue(sheet.sharedRow.toggle.sendAction(sheet.sharedRow.toggle.action, to: sheet.sharedRow.toggle.target))
    }

    private func choose(_ mode: MouseGestureMode, in sheet: ButtonGesturesSheetViewController) throws {
        let control = sheet.controls.modeControl
        control.selectedSegment = try XCTUnwrap(MouseGestureSettingsControls.modes.firstIndex(of: mode))
        XCTAssertTrue(control.sendAction(control.action, to: control.target))
    }

    /// A button without a set: the switch is on, the rows show the shared gestures, dimmed,
    /// and "Done" stores none.
    func testAButtonWithoutASetShowsTheSharedGesturesDimmed() {
        var shared = MouseGestureSettings.default
        shared.upAction = SystemShortcut.copy.identifier
        let sheet = makeSheet(nil, shared: shared)
        XCTAssertTrue(sheet.sharedRow.isOn)
        XCTAssertFalse(sheet.modeRow.isEnabled)
        XCTAssertFalse(sheet.controls.modeControl.isEnabled)
        XCTAssertFalse(sheet.controls.followToggle.isEnabled)
        XCTAssertEqual(sheet.directionRows.count, 5)
        for (row, popUp) in zip(sheet.directionRows, sheet.controls.actionPopUps) {
            XCTAssertFalse(row.isEnabled, row.title)
            XCTAssertFalse(popUp.isEnabled, row.title)
        }
        XCTAssertEqual(sheet.controls.actionPopUp(for: .up).binding.systemShortcutName, "copy")
        sheet.doneButton.performClick(nil)
        XCTAssertEqual(stored, [nil])
    }

    /// Turned off, the button's gestures start as a copy of the shared ones and are edited in
    /// the sheet alone: nothing else is changed before "Done", and the switch back and forth
    /// loses nothing.
    func testTurnedOffTheSetStartsAsACopyAndIsHandedOverWithDone() throws {
        var shared = MouseGestureSettings.default
        shared.mode = .interactive
        shared.clickAction = SystemShortcut.undo.identifier
        Options.shared.gesture = shared
        let sheet = makeSheet(nil, shared: shared)
        turnShared(false, in: sheet)
        XCTAssertEqual(sheet.draft.result, ButtonGestures(copying: shared))
        XCTAssertTrue(sheet.controls.modeControl.isEnabled)
        XCTAssertEqual(sheet.directionRows.map(\.isEnabled), [true, true, false, false, true], "Left and Right are the desktops'")

        try choose(.discrete, in: sheet)
        XCTAssertTrue(sheet.directionRows.allSatisfy(\.isEnabled))
        XCTAssertTrue(sheet.controls.actionPopUps.allSatisfy(\.isEnabled))
        XCTAssertFalse(sheet.controls.followToggle.isEnabled, "only used in \"Follow the hand\"")
        sheet.controls.store(GestureAction(SystemShortcut.copy), in: .left)

        turnShared(true, in: sheet)
        XCTAssertEqual(sheet.controls.modeControl.selectedSegment, 1, "the shared mode again")
        XCTAssertNil(sheet.draft.result)
        turnShared(false, in: sheet)
        XCTAssertEqual(sheet.controls.actionPopUp(for: .left).binding.systemShortcutName, "copy", "as it was left")

        XCTAssertTrue(stored.isEmpty)
        sheet.doneButton.performClick(nil)
        let own = try XCTUnwrap(try XCTUnwrap(stored.first))
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(own.mode, .discrete)
        XCTAssertEqual(own.actionsFollowHand, false)
        XCTAssertEqual(own.actions.left, GestureAction(SystemShortcut.copy))
        XCTAssertEqual(own.actions.click, GestureAction(SystemShortcut.undo), "copied")
        XCTAssertEqual(Options.shared.gesture, shared, "the shared gestures stay")
    }

    func testAButtonWithASetShowsItAndCancelChangesNothing() throws {
        let own = ownSet(up: SystemShortcut.copy)
        let sheet = makeSheet(own)
        XCTAssertFalse(sheet.sharedRow.isOn)
        XCTAssertEqual(sheet.controls.actionPopUp(for: .up).binding.systemShortcutName, "copy")
        sheet.controls.store(GestureAction(SystemShortcut.paste), in: .up)
        XCTAssertEqual(sheet.draft.result?.actions.up.action, "paste")
        sheet.cancelButton.performClick(nil)
        sheet.cancelOperation(nil)
        XCTAssertTrue(stored.isEmpty)

        let again = makeSheet(own)
        turnShared(true, in: again)
        again.doneButton.performClick(nil)
        XCTAssertEqual(stored, [nil], "\"Use settings from Gestures\" takes the set away")
        XCTAssertEqual([again.cancelButton.keyEquivalent, again.doneButton.keyEquivalent], ["\u{1b}", "\r"])
    }

    /// A set without a mode of its own (one written by hand) follows the shared mode and
    /// stays so until the mode is chosen.
    func testASetWithoutAModeStaysWithoutOneUntilItIsChosen() throws {
        var shared = MouseGestureSettings.default
        shared.mode = .interactive
        let sheet = makeSheet(ButtonGestures(actions: .default), shared: shared)
        XCTAssertEqual(sheet.controls.modeControl.selectedSegment, 1)
        sheet.controls.store(GestureAction(SystemShortcut.copy), in: .up)
        XCTAssertNil(sheet.draft.result?.mode)
        try choose(.discrete, in: sheet)
        XCTAssertEqual(sheet.draft.result?.mode, .discrete)
    }

    /// One change in the sheet is no step of Edit › Undo: "Done" makes one of all of them.
    func testTheRowsOfTheSheetRegisterNoUndo() throws {
        let sheet = makeSheet(ownSet(up: SystemShortcut.copy))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = sheet.view
        let undo = try XCTUnwrap(sheet.controls.actionPopUp(for: .up).window?.undoManager)
        sheet.controls.store(GestureAction(SystemShortcut.paste), in: .up)
        XCTAssertEqual(sheet.draft.result?.actions.up.action, "paste")
        XCTAssertFalse(undo.canUndo)
    }

    /// The place the shared gestures are set in: the Gestures pane, or the app's own
    /// Gestures while that app has some.
    func testTheWordsNameTheButtonThePlaceAndTheApp() {
        let general = makeSheet(nil)
        XCTAssertEqual(general.titleLabel.stringValue, "Gestures for Back button")
        XCTAssertEqual(general.sharedRow.title, "Use settings from Gestures")
        XCTAssertEqual(general.sharedRow.explanation, "Changes under Gestures apply to this button too.")
        turnShared(false, in: general)
        XCTAssertEqual(general.sharedRow.explanation, "This button keeps its own gestures below.")
        XCTAssertTrue(texts(of: general).contains("The settings under Gestures › Behavior apply to every button."))
        XCTAssertEqual([general.cancelButton.title, general.doneButton.title], ["Cancel", "Done"])

        let plain = makeSheet(nil, application: "Figma")
        XCTAssertEqual(plain.titleLabel.stringValue, "Gestures for Back button in Figma")
        XCTAssertEqual(plain.sharedRow.title, "Use settings from Gestures", "Figma uses the pane's")

        let own = makeSheet(nil, application: "Figma", appHasOwnGestures: true)
        XCTAssertEqual(own.sharedRow.title, "Use settings from Figma › Gestures")
        XCTAssertEqual(own.sharedRow.explanation, "Changes under Figma › Gestures apply to this button too.")
        XCTAssertTrue(texts(of: own).contains("The settings under Figma › Gestures › Behavior apply to every button."))
    }

    private func texts(of sheet: ButtonGesturesSheetViewController) -> [String] {
        func views(in view: NSView) -> [NSView] {
            return [view] + view.subviews.flatMap(views)
        }
        return views(in: sheet.view).compactMap { ($0 as? NSTextField)?.stringValue }
    }

    /// The sheet keeps its size whatever the switch and the mode show. A long name of an app
    /// takes another line of the title instead of making it wider, and is cut short where it
    /// would push "› Gestures" out of the switch's title. Regression: the height was
    /// measured before the texts knew their width, and the title "Mode" gave way.
    func testTheSheetKeepsItsSize() throws {
        let sheet = makeSheet(nil)
        let size = sheet.preferredContentSize
        XCTAssertEqual(size.width, ButtonGesturesSheetViewController.paneWidth)
        turnShared(false, in: sheet)
        XCTAssertEqual(sheet.view.fittingSize, size)
        try choose(.interactive, in: sheet)
        XCTAssertEqual(sheet.view.fittingSize, size)
        for name in ["Figma", "Adobe Photoshop 2026", "Autodesk Fusion 360 for the Whole Family and Friends"] {
            let long = makeSheet(nil, application: name, appHasOwnGestures: true)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: long.preferredContentSize), styleMask: [.titled], backing: .buffered, defer: true
            )
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.contentView = long.view
            window.contentView?.layoutSubtreeIfNeeded()
            XCTAssertEqual(long.preferredContentSize.width, size.width, name)
            XCTAssertEqual(long.view.fittingSize, long.preferredContentSize, name)
            XCTAssertFalse(long.view.hasAmbiguousLayout, name)
            for row in [long.sharedRow, long.modeRow, long.followRow] + long.directionRows as [PreferencesGroupRow] {
                XCTAssertGreaterThanOrEqual(row.titleLabel.frame.height, row.titleLabel.intrinsicContentSize.height - 0.5, "\(name): \(row.title)")
                XCTAssertGreaterThanOrEqual(row.titleLabel.frame.width + 0.5, row.titleLabel.intrinsicContentSize.width, "\(name): \(row.title)")
            }
            XCTAssertTrue(long.sharedRow.title.hasSuffix(" › Gestures"), long.sharedRow.title)
            XCTAssertTrue(long.titleLabel.stringValue.hasSuffix(name), "whole in the sheet's title")
            XCTAssertEqual(long.sharedRow.title.contains("…"), name.count > 30, long.sharedRow.title)
        }
    }
}
