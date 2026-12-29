//
//  PreferencesRingTests.swift
//  ScrollioTests
//
//  The Shortcut Ring pane: its row for what opens the ring and its way to the Buttons
//  pane, the eight places with their pull-downs, what the pull-downs offer and store, the
//  drawing that follows the row pointed at and edits a place where it is drawn (its menu at
//  the drop, "Swap With" and "Clear"), "Reset to Defaults" with its Undo; and the
//  Buttons pane's side: the action in its menu, for a button and for a key. Nothing is
//  shown on screen (one test sends a click through a window that is out of sight, as the
//  Welcome Guide's tests do).
//

import XCTest
@testable import Scrollio_Debug

final class PreferencesRingTests: XCTestCase {

    private var savedRing = ShortcutRingSettings.default
    private var summary = ShortcutRingBindingSummary(triggerTitles: [])

    override func setUp() {
        super.setUp()
        savedRing = Options.shared.ring
        Options.shared.ring = .default
        summary = ShortcutRingBindingSummary(triggerTitles: [])
    }

    override func tearDown() {
        Options.shared.ring = savedRing
        super.tearDown()
    }

    private func makeController() -> RingPreferencesViewController {
        let controller = RingPreferencesViewController()
        controller.bindingSummary = { [unowned self] in self.summary }
        _ = controller.view
        return controller
    }

    /// The menu item of a listed action in a place's pull-down.
    private func item(_ identifier: String, in popUp: NSPopUpButton) -> NSMenuItem? {
        func find(_ menu: NSMenu?) -> NSMenuItem? {
            for item in menu?.items ?? [] {
                if (item.representedObject as? SystemShortcut.Shortcut)?.identifier == identifier { return item }
                if let found = find(item.submenu) { return found }
            }
            return nil
        }
        return find(popUp.menu)
    }

    /// "Open App or File…" or "Keyboard Shortcut…" of a place's pull-down.
    private func item(marked marker: String, in popUp: NSPopUpButton) -> NSMenuItem? {
        return popUp.menu?.items.first { $0.representedObject as? String == marker }
    }

    // MARK: The pane

    func testThePaneIsCalledShortcutRingAndIsAsWideAsTheOthers() {
        let controller = makeController()
        XCTAssertEqual(controller.title, "Shortcut Ring")
        XCTAssertEqual(RingPreferencesViewController.tabIdentifier, "ring")
        XCTAssertEqual(controller.view.frame.width, 520)
        XCTAssertFalse(controller.view.hasAmbiguousLayout)
        XCTAssertEqual(controller.sections.count, 4, "what opens the ring, the card, the freeze switch, the footer")
    }

    func testChoosingAnActionStoresItAndNoActionEmptiesThePlace() throws {
        let controller = makeController()
        let popUp = controller.pullDown(ofPlace: 1)
        popUp.shortcutSelected(try XCTUnwrap(item("undo", in: popUp)))
        XCTAssertEqual(Options.shared.ring[1].action, "undo")
        XCTAssertEqual(popUp.menu?.items.first?.title, "Undo")
        XCTAssertEqual(controller.face.places[1].title, "Undo", "the drawing follows")

        popUp.shortcutSelected(try XCTUnwrap(popUp.noActionItem))
        XCTAssertTrue(Options.shared.ring[1].isEmpty)
        XCTAssertEqual(popUp.menu?.items.first?.title, "No Action")
        XCTAssertTrue(controller.face.places[1].isEmpty)
        // The other places stay.
        XCTAssertEqual(Options.shared.ring[0].action, "missionControl")
        XCTAssertEqual(Options.shared.ring[2].action, "moveSpaceRight")
    }

    /// A place's menu is the Buttons row's menu with what a place can hold: the listed
    /// keyboard shortcuts by category, Back and Forward of the mouse buttons, "Open App or
    /// File…" and "Keyboard Shortcut…". Not: the left, right and middle click, what is
    /// only held, the Logitech actions, Gesture Navigation, the ring itself. ("Swap With",
    /// which ends the menu, is the pane's own: `RingPlaceMenu.swapItem`.)
    func testAPullDownOffersWhatAPlaceCanHoldAndNothingElse() throws {
        let controller = makeController()
        let menu = try XCTUnwrap(controller.pullDown(ofPlace: 0).menu)
        let top = menu.items.dropFirst().filter { !$0.isSeparatorItem && $0 !== controller.pullDown(ofPlace: 0).trailingItem }
        XCTAssertEqual(top.first?.title, "No Action")
        // "Run Shortcut" holds the shortcuts of the Shortcuts app, no category.
        let run = try XCTUnwrap(top.first { $0.representedObject as? String == ShortcutManager.MenuMarker.runShortcut })
        XCTAssertTrue(run.submenu is RunShortcutMenu)
        let categories = top.filter { $0.submenu != nil && $0 !== run }
        XCTAssertEqual(
            categories.map { $0.title },
            SystemShortcut.shortcutsByCategory.map { SystemShortcut.localizedCategoryName($0.category) } + ["Mouse Buttons"]
        )
        let offered = categories.flatMap { $0.submenu?.items ?? [] }.compactMap { ($0.representedObject as? SystemShortcut.Shortcut)?.identifier }
        XCTAssertTrue(offered.contains("copy"))
        XCTAssertTrue(offered.contains("screenshotSelection"))
        for identifier in offered {
            XCTAssertTrue(ShortcutRingPlace(action: identifier).runs, identifier)
        }
        let mouse = try XCTUnwrap(categories.last?.submenu)
        XCTAssertEqual(mouse.items.compactMap { ($0.representedObject as? SystemShortcut.Shortcut)?.identifier }, ["mouseBackClick", "mouseForwardClick"])
        let leaves = top.filter { $0.submenu == nil }.map { $0.title }
        XCTAssertEqual(leaves, ["No Action", "Open App or File…", "Open Web Address…", "Keyboard Shortcut…"])
    }

    // MARK: A key combination and an app in a place

    /// "Keyboard Shortcut…" records a key combination with the Buttons pane's recorder;
    /// the place stores it as a button does, the pull-down shows its keys and the drawing
    /// writes them in the place.
    func testKeyboardShortcutRecordsACombinationIntoThePlace() throws {
        let controller = makeController()
        controller.startShortcutRecorder = { _ in }
        let popUp = controller.pullDown(ofPlace: 7)
        XCTAssertNotNil(popUp.startShortcutRecorder, "the pane's recorder seam reaches every pull-down")
        popUp.shortcutSelected(try XCTUnwrap(item(marked: ShortcutManager.MenuMarker.keyboardShortcut, in: popUp)))
        XCTAssertEqual(popUp.actionState, .recordingPrompt)
        XCTAssertEqual(Options.shared.ring[7].action, "showDesktop", "nothing is stored until a key is pressed")

        // ⇧⌘K was pressed: what the recorder hands the pull-down, and the pull-down the pane.
        let shiftCommand = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | CGEventFlags.maskShift.rawValue)
        let pressed = InputEvent(type: .keyboard, code: 40, modifiers: shiftCommand, phase: .down, source: .hidPP, device: nil)
        let name = ButtonActionPullDown.bindingName(forRecorded: pressed)
        XCTAssertEqual(name, "custom::40:1179648")
        popUp.onEventRecorded(KeyRecorder(), didRecordEvent: pressed, isDuplicate: false)
        RunLoop.main.run(until: Date().addingTimeInterval(KeyRecorder.recordingFeedbackDelay(isDuplicate: false) + 0.2))
        XCTAssertEqual(Options.shared.ring[7], ShortcutRingPlace(action: name))
        XCTAssertEqual(controller.shownPlace, 7)
        let face = controller.face.places[7]
        XCTAssertFalse(face.isEmpty)
        XCTAssertEqual(face.glyphs.joined(), face.title)
        XCTAssertTrue(face.title.hasPrefix("⇧⌘"))
        XCTAssertEqual(popUp.menu?.items.first?.title, "Keyboard Shortcut", "the pull-down says what it is")
        XCTAssertEqual(controller.editor.labelEditor.keysField.content, .keys(face.title), "and the field under it the keys")

        // A recorded combination that is a listed action is stored as that action.
        let command = InputEvent(type: .keyboard, code: 8, modifiers: .maskCommand, phase: .down, source: .hidPP, device: nil)
        popUp.onCustomShortcutRecorded?(ButtonActionPullDown.bindingName(forRecorded: command), nil)
        XCTAssertEqual(Options.shared.ring[7].action, "copy")
    }

    /// The recorder of a place asks for what a place takes and refuses the rest when it
    /// is pressed: a mouse button other than Back and Forward, a modifier key by itself.
    /// (It used to invite "a mouse button", show it as recorded and then drop it.)
    func testTheRecorderOfAPlaceSaysWhatItTakesAndRefusesTheRest() {
        let controller = makeController()
        let popUp = controller.pullDown(ofPlace: 2)
        let recorder = KeyRecorder()
        XCTAssertEqual(popUp.waitingHint(recorder, mode: .adaptive), "Press a shortcut or a key")
        func event(_ type: EventType, _ code: UInt16, _ modifiers: CGEventFlags = []) -> InputEvent {
            return InputEvent(type: type, code: code, modifiers: modifiers, phase: .down, source: .hidPP, device: nil)
        }
        for refused in [event(.mouse, 2), event(.mouse, 5), event(.keyboard, KeyCode.shiftL)] {
            XCTAssertFalse(popUp.validateRecordedEvent(recorder, event: refused), "\(refused.type) \(refused.code)")
            XCTAssertEqual(popUp.refusalHint(recorder, event: refused), "A place takes a shortcut or a key")
        }
        let shiftCommand = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | CGEventFlags.maskShift.rawValue)
        for taken in [event(.keyboard, 40, shiftCommand), event(.keyboard, 96), event(.mouse, 3), event(.mouse, 4)] {
            XCTAssertTrue(popUp.validateRecordedEvent(recorder, event: taken), "\(taken.type) \(taken.code)")
            XCTAssertNil(popUp.refusalHint(recorder, event: taken))
        }
        // A row of the Buttons pane keeps the recorder's own words and takes a mouse button.
        let trigger = RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil)
        let button = ButtonActionPullDown(binding: ButtonBinding(triggerEvent: trigger, systemShortcutName: "copy"))
        XCTAssertNil(button.waitingHint(recorder, mode: .adaptive))
        XCTAssertTrue(button.validateRecordedEvent(recorder, event: event(.mouse, 2)))
        XCTAssertNil(button.refusalHint(recorder, event: event(.mouse, 2)))
    }

    /// What a place cannot hold is not stored when the recorder hands it over: a mouse
    /// button (a click) and a modifier key by itself. The place keeps what it had.
    func testARecordedMouseButtonOrModifierIsNotStored() {
        let controller = makeController()
        let popUp = controller.pullDown(ofPlace: 2)
        for name in ["custom::mouse:5:0", "modifierShift", "mouseLeftClick", "custom::56:0"] {
            popUp.onCustomShortcutRecorded?(name, nil)
            XCTAssertEqual(Options.shared.ring[2].action, "moveSpaceRight", name)
            XCTAssertEqual(popUp.menu?.items.first?.title, SystemShortcut.moveSpaceRight.localizedName, name)
        }
    }

    /// "Open App or File…" opens the Buttons pane's popover at the place's pull-down, with
    /// what the place opens now; the app that is chosen is stored as a button stores it,
    /// its icon stands in the place and its name in the middle of the ring.
    func testOpenAppOrFilePutsAnAppIntoThePlace() throws {
        let controller = makeController()
        var shown: [(anchor: NSView, existing: OpenTargetPayload?)] = []
        controller.presentOpenTarget = { _, anchor, existing in shown.append((anchor, existing)) }
        let popUp = controller.pullDown(ofPlace: 4)
        popUp.shortcutSelected(try XCTUnwrap(item(marked: ShortcutManager.MenuMarker.openTarget, in: popUp)))
        XCTAssertEqual(shown.count, 1)
        XCTAssertTrue(shown.first?.anchor === popUp)
        XCTAssertNil(shown.first?.existing)
        XCTAssertEqual(Options.shared.ring[4].action, "appExpose", "nothing is stored until an app is chosen")

        let calculator = OpenTargetPayload(
            path: "/System/Applications/Calculator.app", bundleID: "com.apple.calculator", arguments: "", kind: .application
        )
        try XCTUnwrap(controller.openTargetPopover).onCommit?(calculator)
        XCTAssertNil(controller.openTargetPopover)
        XCTAssertEqual(Options.shared.ring[4], ShortcutRingPlace(openTarget: calculator))
        XCTAssertEqual(Options.shared.ring[4].action, "openTarget")
        // (The app's name is the system's, in the language of whoever runs the tests.)
        let face = controller.face.places[4]
        XCTAssertFalse(face.title.isEmpty)
        XCTAssertFalse(face.title.contains("/"), "its name, not its path")
        XCTAssertNotNil(face.image, "the app's icon")
        XCTAssertEqual(popUp.menu?.items.first?.title, "Open App or File")
        XCTAssertEqual(controller.editor.opensField.content, .keys(face.title), "the field and the ring name it alike")
        // The pane hands the face on to the ring on screen: no look on disk at a press.
        XCTAssertTrue(ShortcutRingController.preparedFace?.ring == Options.shared.ring)
        XCTAssertNotNil(ShortcutRingController.preparedFace?.face.places[4].image)

        // Asked again, the popover starts from what the place opens; Cancel changes nothing.
        popUp.shortcutSelected(try XCTUnwrap(item(marked: ShortcutManager.MenuMarker.openTarget, in: popUp)))
        XCTAssertEqual(shown.last?.existing, calculator)
        try XCTUnwrap(controller.openTargetPopover).onCancel?()
        XCTAssertNil(controller.openTargetPopover)
        XCTAssertEqual(Options.shared.ring[4], ShortcutRingPlace(openTarget: calculator))
    }

    // MARK: What opens the ring

    func testWithNothingBoundTheRowOffersToSetOneUp() {
        let controller = makeController()
        XCTAssertEqual(controller.triggerRow.title, "Button or key")
        XCTAssertEqual(controller.triggerRow.explanation,
                       "Nothing opens the ring yet. A key combination works too, even one that Logi Options+ sends for a button.")
        XCTAssertEqual(controller.triggerButton.shownTitle, "Choose")
        XCTAssertEqual(controller.triggerButton.accessibilityLabel(), "Button or key", "named by the row")
        var opened = 0
        controller.openButtonsPane = { opened += 1 }
        XCTAssertTrue(controller.triggerButton.chooseItemForTests(TriggerChooser.Identifier.showInButtons))
        XCTAssertEqual(opened, 1)
    }

    /// Two triggers: the pull-down says so and offers "Show in Buttons" only (which one
    /// stays is decided there).
    func testWithTwoTriggersTheRowNamesThemAndOffersOnlyShowInButtons() {
        summary = ShortcutRingBindingSummary(triggerTitles: ["Thumb panel", "⌃⌥ Space"])
        let controller = makeController()
        XCTAssertEqual(controller.triggerRow.explanation,
                       "Thumb panel and ⌃⌥ Space. A key combination works too, even one that Logi Options+ sends for a button.")
        XCTAssertEqual(controller.triggerButton.shownTitle, "Multiple")
        XCTAssertEqual(controller.triggerButton.menu?.items.dropFirst().map(\.title), ["Show in Buttons"])
        var opened = 0
        controller.openButtonsPane = { opened += 1 }
        XCTAssertTrue(controller.triggerButton.chooseItemForTests(TriggerChooser.Identifier.showInButtons))
        XCTAssertEqual(opened, 1)
    }

    // MARK: Folded while nothing opens the ring

    private func rect(_ view: NSView, in controller: NSViewController) -> NSRect {
        return controller.view.convert(view.alignmentRect(forFrame: view.frame), from: view.superview)
    }

    /// Edit › Undo or Redo of a change made elsewhere (an app's Buttons part, the Buttons
    /// pane) can change what opens the ring while the pane shows: the pane shows it at
    /// once, and its button does what it says.
    func testAnUndoThatChangesWhatOpensTheRingShowsOnThePane() throws {
        summary = ShortcutRingBindingSummary(triggerTitles: [])
        let controller = makeController()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 900), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        addTeardownBlock { window.close() }
        XCTAssertEqual(controller.triggerButton.shownTitle, "Choose")

        let notes = ApplicationTriggers(applicationNames: ["Notes"], triggerTitles: ["Back button"], path: "/System/Applications/Notes.app")
        let opens = ShortcutRingBindingSummary(triggerTitles: [], onlyInApps: notes)
        let none = ShortcutRingBindingSummary(triggerTitles: [])
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        undo.registerUndo(withTarget: self) { [weak undo] test in
            test.summary = opens
            undo?.registerUndo(withTarget: test) { $0.summary = none }
        }
        undo.endUndoGrouping()
        undo.undo()
        XCTAssertEqual(controller.triggerRow.explanation, "Only in Notes: Back button. A key combination works too.")
        XCTAssertEqual(controller.triggerButton.shownTitle, "Choose", "nothing of Buttons opens it")
        undo.redo()
        XCTAssertTrue(controller.triggerRow.explanation?.hasPrefix("Nothing opens the ring yet.") == true)

        // "Show in Buttons" goes where the row says, also when the bindings changed unseen.
        var opened = 0
        controller.openButtonsPane = { opened += 1 }
        controller.openApplicationButtons = { _ in XCTFail("the row says that nothing opens the ring") }
        summary = opens
        XCTAssertTrue(controller.triggerButton.chooseItemForTests(TriggerChooser.Identifier.showInButtons))
        XCTAssertEqual(opened, 1)
    }

    /// The drawing of an app's own ring shows the app's icon in its middle, as the ring on
    /// screen does; the pane's drawing of the general ring never does. The page makes the
    /// mark once, and hands it to the ring on screen only when that app's own ring can
    /// open (a page that is only looked at pushes out no other app's mark).
    func testTheDrawingOfAnAppsOwnRingShowsTheAppsIcon() throws {
        ShortcutRingController.forgetPreparedFaces()
        defer { ShortcutRingController.forgetPreparedFaces() }
        let savedBindings = Options.shared.buttons.binding
        let savedApplications = Options.shared.application.applications
        defer {
            Options.shared.buttons.binding = savedBindings
            Options.shared.application.applications = savedApplications
        }
        Options.shared.buttons.binding = []
        let path = "/System/Applications/Notes.app"
        let notes = Application(path: path)
        notes.setUsesGeneralRing(false, general: .default)
        Options.shared.application.applications = EnhanceArray(withArray: [notes], matchKey: "path")

        var made: [String] = []
        func page(_ application: Application?) -> RingPreferencesViewController {
            let page = RingPreferencesViewController(application: application)
            page.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: []) }
            page.makeAppMark = { path in
                made.append(path)
                return RingHarness.mark(named: "Notes")
            }
            _ = page.view
            return page
        }
        let own = page(notes)
        let icon = try XCTUnwrap(own.cardView.stage.appIcon, "the app's own ring")
        XCTAssertEqual(made, [path])
        XCTAssertNil(ShortcutRingController.preparedAppMark(forPath: path), "nothing opens its ring: not handed on")
        own.setPlace(ShortcutRingPlace(SystemShortcut.copy), at: 0)
        XCTAssertTrue(own.cardView.stage.appIcon === icon)
        XCTAssertEqual(made, [path], "made once")

        XCTAssertNil(page(nil).cardView.stage.appIcon, "the pane's general ring")
        let usesGeneral = Application(path: "/System/Applications/Maps.app")
        XCTAssertNil(page(usesGeneral).cardView.stage.appIcon, "an app that uses the general ring")
        XCTAssertEqual(made, [path])

        // Something opens the ring: the page hands the mark on to the ring on screen, and a
        // page that comes later takes that one.
        Options.shared.buttons.binding = [ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil),
            systemShortcutName: SystemShortcut.shortcutRing.identifier, isEnabled: true
        )]
        let second = page(notes)
        XCTAssertEqual(made, [path, path])
        let handedOn = try XCTUnwrap(ShortcutRingController.preparedAppMark(forPath: path))
        XCTAssertTrue(second.cardView.stage.appIcon === handedOn.icon)
        XCTAssertTrue(page(notes).cardView.stage.appIcon === handedOn.icon)
        XCTAssertEqual(made, [path, path], "the ring's mark is taken, not made again")
    }

    /// The row answers "can a key open it?" whether or not something opens the ring yet:
    /// yes; while nothing does, also a keystroke that Logi Options+ sends for a button. (With
    /// one that opens it the line has both ways to use the ring instead; the pull-down offers
    /// "Record a Button or Key…".)
    func testTheRowSaysThatAKeyCombinationWorks() {
        for titles in [[], ["Thumb panel", "Back"]] {
            summary = ShortcutRingBindingSummary(triggerTitles: titles)
            let explanation = makeController().triggerRow.explanation ?? ""
            XCTAssertTrue(explanation.contains("key combination works too"), explanation)
            XCTAssertTrue(!titles.isEmpty || explanation.contains("Logi Options+"), explanation)
        }
    }

    /// What opens the ring: enabled bindings with its action, a button or a key that can
    /// run; each named once, as the Buttons pane names it.
    func testTheSummaryCountsButtonsAndKeysThatCanRun() {
        func binding(_ type: EventType, _ code: UInt16, modifiers: UInt = 0, action: String = "shortcutRing", enabled: Bool = true) -> ButtonBinding {
            return ButtonBinding(
                triggerEvent: RecordedEvent(type: type, code: code, modifiers: modifiers, deviceFilter: nil),
                systemShortcutName: action, isEnabled: enabled
            )
        }
        let control = UInt(CGEventFlags.maskControl.rawValue)
        let bindings = [
            binding(.mouse, 4),
            binding(.keyboard, 49, modifiers: control),
            binding(.mouse, 3, action: "copy"),
            binding(.mouse, 5, enabled: false),
            binding(.keyboard, 0),                      // a plain letter never runs
        ]
        let summary = ShortcutRingBindingSummary(bindings: bindings, titles: { $0.map { "\($0.type.rawValue) \($0.code)" } })
        XCTAssertEqual(summary.triggerTitles, ["mouse 4", "keyboard 49"])
        XCTAssertTrue(summary.hasTrigger)
        XCTAssertFalse(ShortcutRingBindingSummary(bindings: [binding(.mouse, 3, action: "copy")]).hasTrigger)
    }

    /// The mouse never tracks what opens the ring (that button always has another job
    /// than Gesture Navigation), so the ring's own Freeze switch decides for every hold:
    /// "Let the mouse track the gesture" changes nothing about it, in the pane or in an
    /// app's own ring.
    func testTheRingsFreezeIgnoresTracking() throws {
        let savedGesture = Options.shared.gesture
        let savedBindings = Options.shared.buttons.binding
        defer {
            Options.shared.gesture = savedGesture
            Options.shared.buttons.binding = savedBindings
        }
        func binding(_ code: UInt16, _ action: String, modifiers: UInt = 0) -> ButtonBinding {
            return ButtonBinding(
                triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: modifiers, deviceFilter: nil),
                systemShortcutName: action, isEnabled: true
            )
        }
        let ring = SystemShortcut.shortcutRing.identifier
        let gestures = SystemShortcut.mouseGestureNavigation.identifier
        let gestureButton = LogiCenter.shared.scrollioCode(for: .gesture)
        let thumbPanel = LogiCenter.shared.scrollioCode(for: .thumbPanel)
        let option = UInt(CGEventFlags.maskAlternate.rawValue)
        // The ring on its own button, and on the gesture button with ⌥.
        let bindings = [binding(gestureButton, gestures), binding(thumbPanel, ring)]
        let shared = [binding(gestureButton, gestures), binding(gestureButton, ring, modifiers: option)]
        XCTAssertEqual(
            LogiUsageBootstrap.gestureTrackingCodes(deviceTracking: true, bindings: bindings, scrollHotkeyCodes: []), [gestureButton],
            "never the button that opens the ring"
        )
        XCTAssertEqual(LogiUsageBootstrap.gestureTrackingCodes(deviceTracking: true, bindings: shared, scrollHotkeyCodes: []), [])

        Options.shared.gesture.deviceTracking = true
        Options.shared.buttons.binding = bindings
        Options.shared.ring.freezePointer = false
        let controller = makeController()
        let toggle = try XCTUnwrap(controller.freezeToggle as? NSSwitch)
        XCTAssertEqual(toggle.state, .off, "the stored value")
        XCTAssertTrue(toggle.isEnabled)
        XCTAssertTrue(controller.freezeRow.isEnabled)
        XCTAssertEqual(controller.freezeRow.explanation, NSLocalizedString("ring-freeze-pointer-hint", comment: ""))
        toggle.state = .on
        controller.freezeToggled(toggle)
        XCTAssertTrue(Options.shared.ring.freezePointer)

        // An app's own ring: its own switch, the same.
        let notes = Application(path: "/System/Applications/Notes.app")
        notes.setUsesGeneralRing(false, general: Options.shared.ring)
        notes.setOwnRingFreezePointer(false)
        let own = RingPreferencesViewController(application: notes)
        own.bindingSummary = { [unowned self] in self.summary }
        _ = own.view
        let ownToggle = try XCTUnwrap(own.freezeToggle as? NSSwitch)
        XCTAssertEqual(ownToggle.state, .off)
        XCTAssertTrue(ownToggle.isEnabled)
        XCTAssertTrue(own.freezeRow.isEnabled)
        XCTAssertEqual(own.freezeRow.explanation, NSLocalizedString("ring-freeze-pointer-hint", comment: ""))
    }

    // MARK: Texts

    /// "Freeze pointer while the ring is held open": a switch under what opens the ring, off for
    /// a new ring, that shows and stores the ring's own setting (Gestures keeps its own).
    func testTheFreezeSwitchShowsAndStoresTheRingsOwnSetting() throws {
        let gestureFreeze = Options.shared.gesture.freezePointer
        let controller = makeController()
        XCTAssertEqual(controller.freezeRow.title, "Freeze pointer while the ring is held open")
        XCTAssertEqual(controller.freezeRow.explanation,
                       "The pointer stays where it is while you hold the button or key. The way your hand moves still chooses.")
        XCTAssertTrue(controller.freezeRow.accessory === controller.freezeToggle)
        let toggle = try XCTUnwrap(controller.freezeToggle as? NSSwitch)
        XCTAssertEqual(toggle.state, .off, "a new ring leaves the pointer alone")

        toggle.state = .on
        controller.freezeToggled(toggle)
        XCTAssertTrue(Options.shared.ring.freezePointer)
        XCTAssertEqual(Options.shared.ring.places, ShortcutRingSettings.default.places, "the places stay")
        XCTAssertEqual(Options.shared.gesture.freezePointer, gestureFreeze, "Gestures keeps its own switch")
        XCTAssertNil(ShortcutRingController.preparedFace(for: Options.shared.ring),
                     "a ring that opens nothing keeps no face: at a press it is whole without a look on disk")
        XCTAssertEqual((makeController().freezeToggle as? NSSwitch)?.state, .on, "a pane made later shows it")

        toggle.state = .off
        controller.freezeToggled(toggle)
        XCTAssertFalse(Options.shared.ring.freezePointer)
        XCTAssertEqual(Options.shared.ring, .default)
    }

    /// The lines "Only in …" of both panes name up to three apps and count the rest of four
    /// or more ("Figma, Safari and 2 more"), as "Different in" does; in the room of the
    /// row (350 pt beside "Choose"; 274 beside the ring's large mouse) long names are cut short so that the line keeps to two
    /// lines, in Shortcut Ring to three. Regression: every app was named whole, and two long names took three lines.
    func testTheOnlyInLinesCountTheAppsAndCutLongNamesToTheirLines() {
        let one = ApplicationTriggers(applicationNames: ["Figma", "Safari", "Notes"], triggerTitles: ["Thumb panel"])
        XCTAssertEqual(one.text, InterfaceList.joined(["Only in Figma", "Safari", "Notes: Thumb panel"]), "three: all named")
        let four = ApplicationTriggers(applicationNames: ["Figma", "Safari", "Notes", "Xcode"], triggerTitles: ["Thumb panel"])
        XCTAssertEqual(four.text, InterfaceList.joined(["Only in Figma", "Safari", "2 more: Thumb panel"]), "four: two named, never \"1 more\"")
        let each = ApplicationTriggers(
            applicationNames: ["Figma", "Safari", "Notes", "Xcode", "Mail"], triggerTitles: ["Thumb panel", "Back button", "Middle button"],
            ownOnly: .shortcutRing,
            appTriggerTitles: [["Thumb panel"], ["Back button"], ["Thumb panel"], ["Middle button"], ["Back button"]]
        )
        XCTAssertEqual(
            each.text,
            InterfaceList.joined(["Only in Figma (Thumb panel)", "Safari (Back button)", "3 more"]) + ", each with its own ring",
            "each with its own, the rest counted"
        )

        // In the row's room, whatever the names.
        let lines = ApplicationPagePart.LineCount(width: 350, font: PreferencesGroupedForm.explanationFont)
        let ringLines = ApplicationPagePart.LineCount(width: 274, font: PreferencesGroupedForm.explanationFont)
        let long = ["DaVinci Resolve Studio", "Adobe Premiere Pro 2026", "Microsoft Visual Studio Code Insiders", "Final Cut Pro Trial"]
        let cases: [(String, ApplicationTriggers)] = [
            ("two long names, each with its own ring",
             ApplicationTriggers(applicationNames: ["DaVinci Resolve Studio Project Server", long[2]], triggerTitles: ["Thumb panel"], ownOnly: .shortcutRing)),
            ("three long names",
             ApplicationTriggers(applicationNames: Array(long.prefix(3)), triggerTitles: ["Thumb panel", "Back button"])),
            ("four apps with different buttons", ApplicationTriggers(
                applicationNames: long, triggerTitles: ["Thumb panel", "Back button", "Gesture button (button 6)", "Forward button"],
                ownOnly: .gestureNavigation,
                appTriggerTitles: [["Thumb panel"], ["Back button"], ["Gesture button (button 6)"], ["Forward button"]]
            )),
        ]
        for (label, apps) in cases {
            let ring = ShortcutRingBindingSummary(triggerTitles: [], onlyInApps: apps)
            XCTAssertGreaterThan(ringLines.of(ring.explanation), 3, "\(label): whole, it does not fit (the case is one)")
            let ringLine = ring.explanation(fittingRowOf: 274)
            XCTAssertLessThanOrEqual(ringLines.of(ringLine), 3, "\(label): \(ringLine)")
            XCTAssertTrue(ringLine.hasPrefix("Only in DaVinci") && ringLine.contains("…"), "\(label): cut, not dropped: \(ringLine)")
            XCTAssertTrue(ringLine.hasSuffix(". A key combination works too."), ringLine)
            let gestures = MouseGestureBindingSummary(hasGestureButton: false, hasLogitechGestureButton: false, onlyInApps: apps)
            let gesturesLine = gestures.gestureButtonExplanation(fittingTwoLinesOf: 350)
            XCTAssertLessThanOrEqual(lines.of(gesturesLine), 2, "\(label): \(gesturesLine)")
            XCTAssertTrue(gesturesLine.hasSuffix("."), gesturesLine)
        }
        // Names that fit stay whole, and a width that is not known cuts nothing.
        let short = ShortcutRingBindingSummary(triggerTitles: [], onlyInApps: one)
        XCTAssertEqual(short.explanation(fittingRowOf: 350), short.explanation)
        XCTAssertFalse(short.explanation.contains("…"))

        // In the pane, as it lays the row out: three lines, and the row as tall as ever.
        let reference = makeController()
        reference.view.layoutSubtreeIfNeeded()
        summary = ShortcutRingBindingSummary(triggerTitles: [], onlyInApps: cases[0].1)
        let controller = makeController()
        controller.view.layoutSubtreeIfNeeded()
        let label = controller.triggerRow.explanationLabel
        XCTAssertTrue(label.stringValue.contains("…"), label.stringValue)
        XCTAssertLessThanOrEqual(
            ApplicationPagePart.LineCount(width: label.frame.width, font: PreferencesGroupedForm.explanationFont).of(label.stringValue), 3,
            "\(label.stringValue) in \(label.frame.width) pt"
        )
        XCTAssertEqual(controller.triggerRow.frame.height, reference.triggerRow.frame.height, accuracy: 0.5)
    }

    /// "A key combination works too." is left out where a key combination is among what
    /// the line names: only in an app with a key, or several triggers of Buttons with a
    /// key among them. With buttons alone it stays.
    func testTheLineDoesNotAddThatAKeyWorksWhereAKeyIsNamed() {
        let space = RecordedEvent(type: .keyboard, code: 49, modifiers: UInt(CGEventFlags.maskControl.rawValue), deviceFilter: nil)
        let back = RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil)
        let middle = RecordedEvent(type: .mouse, code: 2, modifiers: 0, deviceFilter: nil)
        let ring = SystemShortcut.shortcutRing.identifier
        func binding(_ event: RecordedEvent) -> ButtonBinding {
            return ButtonBinding(triggerEvent: event, systemShortcutName: ring, isEnabled: true)
        }
        let titles: ([RecordedEvent]) -> [String] = { $0.map { $0.type == .keyboard ? "⌃ Space" : "Button \($0.code)" } }

        // Only in an app.
        let figma = Application(path: "/Applications/Figma.app")
        figma.displayName = "Figma"
        figma.setOwnButtonBindings([binding(space)])
        var summary = ShortcutRingBindingSummary(bindings: [], applications: [figma], titles: titles)
        XCTAssertEqual(summary.onlyInApps?.namesAKey, true)
        XCTAssertEqual(summary.explanation, "Only in Figma: ⌃ Space.")
        figma.setOwnButtonBindings([binding(back)])
        summary = ShortcutRingBindingSummary(bindings: [], applications: [figma], titles: titles)
        XCTAssertEqual(summary.onlyInApps?.namesAKey, false)
        XCTAssertEqual(summary.explanation, "Only in Figma: Button 3. A key combination works too.")

        // Several of Buttons ("Multiple" in the pull-down).
        summary = ShortcutRingBindingSummary(bindings: [binding(space), binding(back)], titles: titles)
        XCTAssertTrue(summary.namesAKey)
        XCTAssertEqual(summary.explanation, InterfaceList.joined(["⌃ Space", "Button 3"]) + ".")
        summary = ShortcutRingBindingSummary(bindings: [binding(middle), binding(back)], titles: titles)
        XCTAssertFalse(summary.namesAKey)
        XCTAssertEqual(
            summary.explanation,
            InterfaceList.joined(["Button 2", "Button 3"]) + ". A key combination works too, even one that Logi Options+ sends for a button."
        )
        // One key: what to do with it, as before.
        summary = ShortcutRingBindingSummary(bindings: [binding(space)], titles: titles)
        XCTAssertEqual(summary.explanation, "Hold it, move towards a shortcut and let go. Or press and let go, then click one.")
    }

    /// Every explanation of the pane is plain sentences that fit where it stands: the row's
    /// beside its button in three lines, the hint across the box in two.
    func testEveryExplanationFitsItsLines() throws {
        let font = PreferencesGroupedForm.explanationFont
        let line = ceil(font.ascender - font.descender + font.leading)
        let twoLines = 2 * line + 2, threeLines = 3 * line + 3
        func height(_ text: String, width: CGFloat) -> CGFloat {
            return (text as NSString).boundingRect(
                with: NSSize(width: width, height: 1000), options: [.usesLineFragmentOrigin], attributes: [.font: font]
            ).height
        }
        // Also while only apps' own buttons open it ("Only in Figma: Thumb panel.").
        let onlyInApps: [ApplicationTriggers?] = [
            nil, nil, nil,
            ApplicationTriggers(applicationNames: ["Figma"], triggerTitles: ["Thumb panel"]),
            ApplicationTriggers(applicationNames: ["Figma", "Safari"], triggerTitles: ["Thumb panel", "⌃⌥ Space"]),
        ]
        for (titles, apps) in zip([[], ["Thumb panel", "⌃⌥ Space"], ["Middle button", "Thumb panel", "⌃⌥ Space"], [], []], onlyInApps) {
            summary = ShortcutRingBindingSummary(triggerTitles: titles, onlyInApps: apps)
            let controller = makeController()
            controller.view.layoutSubtreeIfNeeded()
            let label = controller.triggerRow.explanationLabel
            let text = label.stringValue
            XCTAssertTrue(text.hasSuffix("."), text)
            XCTAssertGreaterThan(label.frame.width, 200)
            XCTAssertLessThanOrEqual(height(text, width: label.frame.width), threeLines, "\(text) in \(label.frame.width) pt")
            XCTAssertEqual(controller.triggerRow.frame.height, RingPreferencesViewController.triggerRowHeight, accuracy: 0.5, text)
        }
        let controller = makeController()
        controller.view.layoutSubtreeIfNeeded()
        let freeze = controller.freezeRow.explanationLabel
        XCTAssertGreaterThan(freeze.frame.width, 200)
        XCTAssertLessThanOrEqual(height(freeze.stringValue, width: freeze.frame.width), twoLines, freeze.stringValue)
        // An app's own ring has the same switch and line on the app's page.
        let calculator = Application(path: "/System/Applications/Calculator.app")
        calculator.setUsesGeneralRing(false, general: .default)
        let own = RingPreferencesViewController(application: calculator)
        own.view.layoutSubtreeIfNeeded()
        let ownFreeze = try XCTUnwrap(own.freezeRow?.explanationLabel)
        XCTAssertEqual(ownFreeze.stringValue, freeze.stringValue)
        XCTAssertGreaterThan(ownFreeze.frame.width, 200)
        XCTAssertLessThanOrEqual(height(ownFreeze.stringValue, width: ownFreeze.frame.width), twoLines, "on an app's page")
    }

    // MARK: The secondary click

    /// The pane in a window that is never shown, laid out.
    private func show(_ controller: NSViewController) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 900), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        addTeardownBlock { window.close() }
        controller.view.layoutSubtreeIfNeeded()
        return window
    }

    private func middle(ofPlace place: Int, in preview: RingEditorStageView) -> NSPoint {
        let drop = preview.dropRect(ofPlace: place)
        return NSPoint(x: drop.midX, y: drop.midY)
    }

    private func mouse(
        _ type: NSEvent.EventType, at point: NSPoint, in view: NSView, flags: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        return try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: view.window?.windowNumber ?? 0, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    /// The items of "Swap With", filled as AppKit fills them before the submenu shows.
    private func swaps(of item: NSMenuItem?) throws -> [NSMenuItem] {
        let submenu = try XCTUnwrap(item?.submenu)
        submenu.delegate?.menuNeedsUpdate?(submenu)
        return submenu.items
    }

    private func choose(_ item: NSMenuItem) throws {
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
    }

    private func picture(of view: NSView) throws -> Data {
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }

    /// What "Swap With" and "Clear" offer, from a ring and a place alone: the seven other
    /// places clockwise from the top, named in Title Case with what each holds ("No Action"
    /// for none); a swap that would show nothing new is off, and so is Clear on a place
    /// that holds nothing.
    func testTheMenuModelNamesTheSevenOtherPlacesAndKnowsWhatChangesNothing() {
        var ring = ShortcutRingSettings(places: [])
        ring[0] = ShortcutRingPlace(SystemShortcut.copy)
        ring[3] = ShortcutRingPlace(SystemShortcut.copy)
        ring[4] = ShortcutRingPlace(action: "somethingNewer")
        ring[7] = ShortcutRingPlace(SystemShortcut.paste)
        let names: (ShortcutRingPlace) -> String? = { $0.runs ? $0.action.uppercased() : nil }

        let top = RingPlaceMenuModel.make(for: 0, in: ring, name: names)
        XCTAssertEqual(top.place, 0)
        XCTAssertEqual(top.swaps.map(\.place), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(top.swaps.map(\.title), [
            "Top Right (No Action)", "Right (No Action)", "Bottom Right (COPY)", "Bottom (No Action)",
            "Bottom Left (No Action)", "Left (No Action)", "Top Left (PASTE)",
        ])
        XCTAssertEqual(top.swaps.map(\.isEnabled), [true, true, false, true, true, true, true], "Bottom Right holds the same")
        XCTAssertTrue(top.canClear)

        let empty = RingPlaceMenuModel.make(for: 1, in: ring, name: names)
        XCTAssertEqual(empty.swaps.map(\.place), [0, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(empty.swaps.first?.title, "Top (COPY)")
        XCTAssertEqual(empty.swaps.map(\.isEnabled), [true, false, true, false, false, false, true], "only with a place that holds something")
        XCTAssertFalse(empty.canClear)
        XCTAssertFalse(RingPlaceMenuModel.make(for: 4, in: ring, name: names).canClear, "what this version does not run shows as nothing")

        XCTAssertEqual((0..<8).map(RingPlaceMenuModel.menuTitle(ofPlace:)), [
            "Top", "Top Right", "Right", "Bottom Right", "Bottom", "Bottom Left", "Left", "Top Left",
        ])
        // What a row shows: the action's name, a named shortcut's name without its keys.
        XCTAssertEqual(RingPlaceMenuModel.shownName(of: ring[0]), "Copy")
        XCTAssertNil(RingPlaceMenuModel.shownName(of: .empty))
        XCTAssertNil(RingPlaceMenuModel.shownName(of: ring[4]))
        let named = ShortcutRingPlace(action: "custom::1:1048576", label: ShortcutLabel(name: "Save All", icon: nil))
        XCTAssertEqual(RingPlaceMenuModel.shownName(of: named), "Save All")
    }

    /// A secondary click on a drop offers "Swap With" (the seven other places clockwise
    /// from the top, each with what its row shows) and "Clear". A swap that would show
    /// nothing new is disabled, and so is Clear on a place that holds nothing. A
    /// Control-click that arrives as a click shows the same menu, never the place's own.
    func testASecondaryClickOffersSwapWithAndClear() throws {
        var ring = ShortcutRingSettings.default
        ring[2] = .empty
        ring[4] = ShortcutRingPlace(action: "somethingNewer")
        ring[5] = ShortcutRingPlace(
            action: "custom::1:1048576", label: try XCTUnwrap(ShortcutLabel(name: "Save All", icon: .symbol("square.and.arrow.down")))
        )
        ring[6] = ShortcutRingPlace(SystemShortcut.missionControl)
        Options.shared.ring = ring
        let controller = makeController()
        _ = show(controller)
        let preview = controller.cardView.stage
        func menu(ofPlace place: Int) throws -> NSMenu {
            return try XCTUnwrap(preview.menu(for: try mouse(.rightMouseDown, at: middle(ofPlace: place, in: preview), in: preview)))
        }

        let top = try menu(ofPlace: 0)
        XCTAssertEqual(top.items.map(\.title), ["Swap With", "Clear"])
        XCTAssertNil(controller.editedPlace, "nothing opens for a secondary click")
        let offered = try swaps(of: top.items.first)
        XCTAssertEqual(offered.map(\.title), [
            "Top Right (Screenshot Selection)", "Right (No Action)", "Bottom Right (Paste)", "Bottom (No Action)",
            "Bottom Left (Save All)", "Left (Mission Control)", "Top Left (Show Desktop)",
        ], "Title Case, what the row shows; a named shortcut without its keys")
        XCTAssertEqual(offered.map(\.isEnabled), [true, true, true, true, true, false, true], "Left holds the same")
        XCTAssertTrue(offered.allSatisfy { $0.state == .off })
        XCTAssertEqual(top.items.last?.isEnabled, true)

        // An empty place: nothing to clear, and no swap with a place that shows as empty.
        let right = try menu(ofPlace: 2)
        XCTAssertEqual(right.items.last?.isEnabled, false, "Clear")
        let fromEmpty = try swaps(of: right.items.first)
        XCTAssertEqual(fromEmpty.map(\.title).first, "Top (Mission Control)")
        XCTAssertEqual(fromEmpty.map(\.isEnabled), [true, true, true, false, true, true, true], "Bottom shows as empty too")
        // A place whose action this version does not run holds nothing either.
        let bottom = try menu(ofPlace: 4)
        XCTAssertEqual(bottom.items.last?.isEnabled, false)
        XCTAssertEqual(try swaps(of: bottom.items.first).map(\.isEnabled), [true, true, false, true, true, true, true])

        // Control held: the same menu, through the click.
        var shown: [NSMenu] = []
        preview.presentContextMenu = { menu, _, view in
            XCTAssertTrue(view === preview)
            shown.append(menu)
        }
        preview.mouseDown(with: try mouse(.leftMouseDown, at: middle(ofPlace: 3, in: preview), in: preview, flags: .control))
        XCTAssertEqual(shown.count, 1)
        XCTAssertEqual(shown.first?.items.map(\.title), ["Swap With", "Clear"])
        XCTAssertEqual(try swaps(of: shown.first?.items.first).first?.title, "Top (Mission Control)")
        XCTAssertNil(controller.editedPlace)

        // The items do what they say.
        try choose(offered[0])
        XCTAssertEqual(Options.shared.ring[0], ring[1])
        XCTAssertEqual(Options.shared.ring[1], ring[0])
        try choose(try XCTUnwrap(shown.first?.items.last))
        XCTAssertTrue(Options.shared.ring[3].isEmpty, "Clear")
    }

    /// "Clear" empties the place as "No Action" of its menu does, with the same Undo; on a
    /// place that holds nothing it writes nothing and leaves no step.
    func testClearEmptiesThePlaceAsNoActionDoes() throws {
        Options.shared.ring[2] = .empty
        let controller = makeController()
        _ = show(controller)
        let preview = controller.cardView.stage
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        var writes = 0
        let observers = Options.shared.observerCountForTests
        Options.shared.observe([.ring]) { _ in writes += 1 }
        defer { Options.shared.removeNewestObserversForTests(Options.shared.observerCountForTests - observers) }
        func clear(_ place: Int) throws {
            let menu = try XCTUnwrap(preview.menu(for: try mouse(.rightMouseDown, at: middle(ofPlace: place, in: preview), in: preview)))
            try choose(try XCTUnwrap(menu.items.last))
        }

        // (The manager would take a step here by itself: an empty group of the test's is one.)
        undo.groupsByEvent = true
        try clear(2)
        XCTAssertEqual(writes, 0, "nothing to clear")
        XCTAssertFalse(undo.canUndo)
        XCTAssertEqual(undo.groupingLevel, 0, "no step")
        undo.groupsByEvent = false

        undo.beginUndoGrouping()
        try clear(3)
        undo.endUndoGrouping()
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(Options.shared.ring[3], .empty)
        XCTAssertEqual(controller.pullDown(ofPlace: 3).menu?.items.first?.title, "No Action")
        XCTAssertTrue(controller.face.places[3].isEmpty)
        XCTAssertEqual(controller.shownPlace, 3)
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Change Action", "as No Action of its menu")
        undo.undo()
        XCTAssertEqual(Options.shared.ring[3], ShortcutRingSettings.default[3])
        XCTAssertFalse(undo.canUndo)
    }

    // MARK: The picture of what opens it

    private static let notes = "/System/Applications/Notes.app"

    private func logitech(_ role: LogiControlRole, modifiers: UInt = 0) -> RecordedEvent {
        return RecordedEvent(type: .mouse, code: LogiCenter.shared.scrollioCode(for: role), modifiers: modifiers, deviceFilter: nil)
    }

    private func ringBinding(_ event: RecordedEvent, action: String = "shortcutRing") -> ButtonBinding {
        return ButtonBinding(triggerEvent: event, systemShortcutName: action, isEnabled: true)
    }

    /// The row has the mouse a row of Buttons has, larger, before its words; a key shows a
    /// keyboard, and nothing the mouse with nothing lit.
    func testTheRowShowsTheMouseWithWhatOpensTheRing() throws {
        func picture(_ event: RecordedEvent?) throws -> Data? {
            summary = ShortcutRingBindingSummary(
                triggerTitles: event == nil ? [] : ["The trigger"], picture: TriggerPictureSource(event: event)
            )
            let controller = RingPreferencesViewController()
            controller.bindingSummary = { [unowned self] in self.summary }
            controller.mouseSource = { .mxMaster3 }
            controller.view.layoutSubtreeIfNeeded()
            let view = try XCTUnwrap(controller.triggerPicture)
            XCTAssertLessThan(view.frame.maxX, controller.triggerRow.titleLabel.frame.minX)
            XCTAssertEqual(view.frame.size, ButtonsMouseMiniature.largeSize)
            // The mouse, the texts together and the pull-down stand on one line, in the row's
            // middle: as much room over the texts as under them.
            let row = try XCTUnwrap(controller.triggerRow), title = row.titleLabel.frame, line = row.explanationLabel.frame
            let menu = try XCTUnwrap(row.accessory).frame
            XCTAssertEqual(row.frame.height, RingPreferencesViewController.triggerRowHeight, accuracy: 0.5)
            XCTAssertEqual(view.frame.midY, row.bounds.midY, accuracy: 0.5)
            XCTAssertEqual(title.union(line).midY, row.bounds.midY, accuracy: 0.6)
            XCTAssertEqual(menu.midY, row.bounds.midY, accuracy: 1)
            return view.image?.tiffRepresentation
        }
        let pictures = try [
            nil, logitech(.gesture), logitech(.back), RecordedEvent(type: .keyboard, code: 49, modifiers: 0, deviceFilter: nil),
        ].map { try picture($0) }
        XCTAssertEqual(Set(pictures).count, 4)
    }

    /// The mouse before "Button or key" was 22 points long and hard to see (issue 23): in
    /// either view it is whole and as large as its picture.
    func testTheMouseFillsItsPicture() {
        let picture = NSRect(origin: .zero, size: ButtonsMouseMiniature.largeSize)
        for mouse in MouseArtworkModel.allCases {
            for part in [nil] + MouseArtworkPart.allCases.map(Optional.some) where part.map(mouse.has) ?? true {
                let drawn = ButtonsMouseMiniature.largeBounds(of: mouse, lighting: part, in: picture)
                let what = "\(mouse), \(part.map { "\($0)" } ?? "nothing") lit: \(drawn)"
                XCTAssertTrue(picture.contains(drawn), what)
                XCTAssertTrue(drawn.width > picture.width - 3 || drawn.height > picture.height - 3, what)
            }
        }
    }

    /// With the large mouse the pane still fits the window at its first height: nothing
    /// scrolls. The row is as tall with a key, with nothing and with a long name.
    func testThePaneFitsTheWindowAtItsFirstHeight() {
        let titleBar: CGFloat = 52
        let events: [(String?, RecordedEvent?)] = [
            (nil, nil), ("Gesture button (button 6)", logitech(.gesture)),
            ("⌃⌥ Space", RecordedEvent(type: .keyboard, code: 49, modifiers: 0, deviceFilter: nil)),
        ]
        for (title, event) in events {
            summary = ShortcutRingBindingSummary(triggerTitles: title.map { [$0] } ?? [], picture: TriggerPictureSource(event: event))
            let controller = makeController()
            controller.view.layoutSubtreeIfNeeded()
            XCTAssertLessThanOrEqual(controller.view.fittingSize.height, PreferencesWindowLayout.defaultContentHeight - titleBar)
            XCTAssertEqual(controller.triggerRow.frame.height, RingPreferencesViewController.triggerRowHeight, accuracy: 0.5)
        }
    }

    /// The summary's picture is of the first trigger that can run, or of the first app's own
    /// while only apps' own open the ring.
    func testTheSummaryPicturesTheFirstTriggerThatRuns() {
        let control = UInt(CGEventFlags.maskControl.rawValue)
        let panel = ringBinding(logitech(.thumbPanel))
        let bindings = [
            ringBinding(logitech(.middle), action: "copy"),
            ringBinding(RecordedEvent(type: .keyboard, code: 0, modifiers: 0, deviceFilter: nil)),  // a plain letter never runs
            panel,
            ringBinding(RecordedEvent(type: .keyboard, code: 49, modifiers: control, deviceFilter: nil)),
        ]
        XCTAssertEqual(ShortcutRingBindingSummary(bindings: bindings).picture, TriggerPictureSource(event: panel.triggerEvent))
        XCTAssertEqual(ShortcutRingBindingSummary(bindings: []).picture, .none)

        let notes = Application(path: Self.notes)
        notes.setOwnButtonBindings([panel])
        XCTAssertEqual(ShortcutRingBindingSummary(bindings: [], applications: [notes]).picture,
                       TriggerPictureSource(event: panel.triggerEvent, onlyInAppPath: Self.notes))
        XCTAssertEqual(ShortcutRingBindingSummary(bindings: [panel], applications: [notes]).picture,
                       TriggerPictureSource(event: panel.triggerEvent), "Buttons' own: no app")
    }

    /// The drawing's face was made again at every reload (twice when the pane opened, then
    /// at every switch and Undo), each place with its look on disk and its icon drawn, on
    /// the thread the event taps wait on. Now a place that holds what it held keeps what
    /// was looked up for it.
    func testAPlaceIsLookedUpAgainOnlyWhenItChanged() throws {
        ShortcutRingController.forgetPreparedFaces()
        defer { ShortcutRingController.forgetPreparedFaces() }
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("ScrollioTests-ring-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? files.removeItem(at: folder) }
        let info = folder.appendingPathComponent("Sample.app/Contents/Info.plist")
        try files.createDirectory(at: info.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("1".utf8).write(to: info)
        let sample = OpenTargetPayload(
            path: folder.appendingPathComponent("Sample.app").path, bundleID: nil, arguments: "", kind: .application
        )
        Options.shared.ring[4] = ShortcutRingPlace(openTarget: sample)

        var made: [ShortcutRingPlace] = []
        func makePane() -> RingPreferencesViewController {
            let pane = RingPreferencesViewController()
            pane.bindingSummary = { [unowned self] in self.summary }
            pane.makePlace = {
                made.append($0)
                return ShortcutRingFace.place($0)
            }
            _ = pane.view
            return pane
        }
        let pane = makePane()
        XCTAssertEqual(made, Options.shared.ring.places, "nobody has made this ring's face yet")
        let icon = try XCTUnwrap(pane.face.places[4].image)

        made = []
        pane.viewWillAppear()
        pane.reload()
        let toggle = try XCTUnwrap(pane.freezeToggle as? NSSwitch)
        toggle.state = .on
        pane.freezeToggled(toggle)
        XCTAssertEqual(made, [], "the pane appears, a reload, the freeze switch: nothing to look up")
        XCTAssertTrue(pane.face.places[4].image === icon)
        XCTAssertTrue(ShortcutRingController.preparedFace?.ring == Options.shared.ring, "handed on for the ring as it is stored now")

        pane.setPlace(ShortcutRingPlace(action: "undo"), at: 0)
        XCTAssertEqual(made, [ShortcutRingPlace(action: "undo")], "the place that changed, and no other")
        XCTAssertEqual(pane.face.places[0].title, "Undo")

        // The app is updated: the pane shows what it is now.
        made = []
        try Data("2".utf8).write(to: info, options: .atomic)
        pane.viewWillAppear()
        XCTAssertEqual(made, [ShortcutRingPlace(openTarget: sample)])
        XCTAssertFalse(pane.face.places[4].image === icon)

        // A pane made later takes the face that is there.
        made = []
        let later = makePane()
        XCTAssertEqual(made, [])
        XCTAssertTrue(later.face.places[4].image === pane.face.places[4].image)
        XCTAssertEqual(later.face.places.map(\.title), pane.face.places.map(\.title))
    }

    /// On another keyboard layout the keys have other names: the drawing is made again.
    func testAnotherKeyboardLayoutMakesTheDrawingAgain() {
        let savedLayoutID = ShortcutRingSuggestions.layoutID
        defer { ShortcutRingSuggestions.layoutID = savedLayoutID }
        ShortcutRingSuggestions.layoutID = { "US" }
        let pane = RingPreferencesViewController()
        pane.bindingSummary = { [unowned self] in self.summary }
        var made = 0
        pane.makePlace = {
            made += 1
            return ShortcutRingFace.place($0)
        }
        _ = pane.view
        made = 0
        pane.reload()
        XCTAssertEqual(made, 0)
        ShortcutRingSuggestions.layoutID = { "another" }
        pane.reload()
        XCTAssertEqual(made, ShortcutRingSettings.placeCount)
    }

    // MARK: Reset to Defaults

    private func send(_ control: NSControl) {
        XCTAssertTrue(control.sendAction(control.action, to: control.target))
    }

    /// A ring that differs from a new one: another action, an empty place, an app, a
    /// recorded key combination, and the pointer frozen.
    private var changedRing: ShortcutRingSettings {
        var ring = ShortcutRingSettings.default
        ring[0] = ShortcutRingPlace(action: "undo")
        ring[3] = .empty
        ring[4] = ShortcutRingPlace(openTarget: OpenTargetPayload(
            path: "/System/Applications/Calculator.app", bundleID: "com.apple.calculator", arguments: "", kind: .application
        ))
        ring[7] = ShortcutRingPlace(action: "custom::40:1179648")
        ring.freezePointer = true
        return ring
    }

    /// What the pull-downs show, top and clockwise.
    private func shownActions(_ controller: RingPreferencesViewController) -> [String?] {
        return controller.cardView.content.names.map { $0 ?? "No Action" }
    }

    /// A pane whose reset has an Undo to register. The offer lasts until the test ends it.
    private func makeControllerWithUndo() -> (RingPreferencesViewController, UndoManager) {
        let controller = makeController()
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        controller.resetToDefaults.undoOfferDuration = 60
        return (controller, undo)
    }

    /// A click that resets, as one event: its Undo is one group.
    private func click(_ button: NSButton, _ undo: UndoManager) {
        undo.beginUndoGrouping()
        send(button)
        undo.endUndoGrouping()
    }

    /// The button is the Scrolling pane's: the same title, in a footer under the last box,
    /// at the right edge and at the same distances.
    func testResetToDefaultsSitsUnderTheBoxesAsInScrolling() throws {
        let controller = makeController()
        controller.view.layoutSubtreeIfNeeded()
        let button = controller.resetToDefaultsButton
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertEqual(button.identifier, RingPreferencesViewController.Identifier.reset)
        let footer = try XCTUnwrap(controller.sections.last as? PreferencesGroupFooter)
        XCTAssertTrue(footer.views.count == 1 && footer.views.first === button)

        func frame(_ view: NSView, in pane: NSViewController) -> NSRect {
            return pane.view.convert(view.alignmentRect(forFrame: view.frame), from: view.superview)
        }
        let places = frame(controller.sections[2], in: controller)
        // The root view is not flipped: lower on screen is a smaller y.
        XCTAssertEqual(places.minY - frame(footer, in: controller).maxY, PreferencesGroupedForm.sectionSpacing, accuracy: 0.5)
        XCTAssertEqual(frame(footer, in: controller).minY, PreferencesGroupedForm.margin, accuracy: 0.5, "the last thing in the pane")
        XCTAssertEqual(frame(button, in: controller).maxX, places.maxX, accuracy: 0.5, "at the boxes' right edge")
        XCTAssertEqual(controller.view.frame.size, controller.view.fittingSize)
        XCTAssertFalse(controller.view.hasAmbiguousLayout)

        // Side by side with the Scrolling pane's button.
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesScrollingViewController.self))
        let scrolling = try XCTUnwrap(
            storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.scrolling) as? PreferencesScrollingViewController
        )
        scrolling.uiStateDefaults = TestDefaults.make(for: self)
        scrolling.view.layoutSubtreeIfNeeded()
        let model = try XCTUnwrap(scrolling.resetToDefaultsButton)
        XCTAssertEqual(button.title, model.title)
        XCTAssertEqual(button.bezelStyle, model.bezelStyle)
        XCTAssertEqual(button.controlSize, model.controlSize)
        XCTAssertEqual(button.font, model.font)
        let mine = frame(button, in: controller)
        let its = frame(model, in: scrolling)
        XCTAssertEqual(mine.size.width, its.size.width, accuracy: 0.5)
        XCTAssertEqual(mine.size.height, its.size.height, accuracy: 0.5)
        XCTAssertEqual(mine.maxX, its.maxX, accuracy: 0.5)
        XCTAssertEqual(mine.minY, its.minY, accuracy: 0.5, "as far from the pane's lower edge")
    }

    func testResetIsOnlyOfferedWhenTheRingDiffers() throws {
        let controller = makeController()
        let button = controller.resetToDefaultsButton
        XCTAssertFalse(controller.resetToDefaults.hasSettingsToReset)
        XCTAssertFalse(button.isEnabled, "a new ring has nothing to reset")

        let popUp = controller.pullDown(ofPlace: 1)
        popUp.shortcutSelected(try XCTUnwrap(item("undo", in: popUp)))
        XCTAssertTrue(controller.resetToDefaults.hasSettingsToReset)
        XCTAssertTrue(button.isEnabled)
        popUp.shortcutSelected(try XCTUnwrap(item(SystemShortcut.screenshotSelection.identifier, in: popUp)))
        XCTAssertFalse(button.isEnabled, "the place holds again what a new ring holds there")

        let toggle = try XCTUnwrap(controller.freezeToggle as? NSSwitch)
        toggle.state = .on
        send(toggle)
        XCTAssertTrue(button.isEnabled, "the switch counts")
        toggle.state = .off
        send(toggle)
        XCTAssertFalse(button.isEnabled)

        // A ring that changed while the pane was away (a settings file was imported).
        Options.shared.ring = changedRing
        controller.viewWillAppear()
        XCTAssertTrue(button.isEnabled)
        XCTAssertEqual(button.title, "Reset to Defaults")
    }

    /// The reset is the ring of a new installation, its eight places and the switch, shown
    /// at once in the rows and the drawing. What opens the ring is a binding of the Buttons
    /// pane: it stays, and the first row still names it.
    func testResetPutsBackTheNewRingAndLeavesWhatOpensIt() throws {
        let savedBindings = Options.shared.buttons.binding
        defer {
            Options.shared.buttons.binding = savedBindings
            ButtonUtils.shared.invalidateCache()
        }
        func binding(_ type: EventType, _ code: UInt16, modifiers: UInt = 0, action: String) -> ButtonBinding {
            return ButtonBinding(
                triggerEvent: RecordedEvent(type: type, code: code, modifiers: modifiers, deviceFilter: nil),
                systemShortcutName: action, isEnabled: true
            )
        }
        let ringAction = SystemShortcut.shortcutRing.identifier
        let bindings = [
            binding(.mouse, 4, action: ringAction),
            binding(.keyboard, 49, modifiers: UInt(CGEventFlags.maskControl.rawValue), action: ringAction),
            binding(.mouse, 3, action: "copy"),
        ]
        Options.shared.buttons.binding = bindings
        Options.shared.ring = changedRing
        // The pane as the window has it: the first row reads the stored bindings.
        let controller = RingPreferencesViewController()
        _ = controller.view
        let opens = try XCTUnwrap(controller.triggerRow.explanation)
        XCTAssertEqual(controller.triggerButton.shownTitle, "Multiple")
        XCTAssertEqual(shownActions(controller)[0], "Undo")
        XCTAssertEqual(shownActions(controller)[3], "No Action")
        XCTAssertEqual((controller.freezeToggle as? NSSwitch)?.state, .on)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)
        XCTAssertNotNil(ShortcutRingController.preparedFace(for: changedRing)?.places[4].image,
                        "the pane made the face of a ring that opens an app, its icon in")

        send(controller.resetToDefaultsButton)

        let ring = Options.shared.ring
        XCTAssertEqual(ring, .default)
        XCTAssertEqual(ring.places.map(\.action), [
            SystemShortcut.missionControl, SystemShortcut.screenshotSelection, SystemShortcut.moveSpaceRight,
            SystemShortcut.paste, SystemShortcut.appExpose, SystemShortcut.copy,
            SystemShortcut.moveSpaceLeft, SystemShortcut.showDesktop,
        ].map(\.identifier), "the eight places of a new ring, clockwise from the top")
        XCTAssertTrue(ring.places.allSatisfy { $0.openTarget == nil })
        XCTAssertFalse(ring.freezePointer, "and its switch: off")

        // The rows and the drawing follow at once.
        XCTAssertEqual(shownActions(controller), [
            SystemShortcut.missionControl, SystemShortcut.screenshotSelection, SystemShortcut.moveSpaceRight,
            SystemShortcut.paste, SystemShortcut.appExpose, SystemShortcut.copy,
            SystemShortcut.moveSpaceLeft, SystemShortcut.showDesktop,
        ].map(\.localizedName))
        XCTAssertEqual((controller.freezeToggle as? NSSwitch)?.state, .off)
        XCTAssertEqual(controller.face.places.map(\.title), ShortcutRingFace(.default).places.map(\.title))
        XCTAssertEqual(controller.face.filled, Array(repeating: true, count: 8))
        XCTAssertNil(controller.face.places[4].image, "the app's icon is gone from the drawing")
        XCTAssertNil(ShortcutRingController.preparedFace(for: .default),
                     "the new ring opens nothing: no face is kept, at a press it is whole without a look on disk")

        // What opens the ring: as it was.
        XCTAssertEqual(Options.shared.buttons.binding, bindings)
        XCTAssertEqual(controller.triggerRow.explanation, opens)
        XCTAssertEqual(controller.triggerButton.shownTitle, "Multiple")

        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled, "nothing differs any more")
        XCTAssertEqual(controller.resetToDefaultsButton.title, "Reset to Defaults", "in no window there is no Undo to offer")
    }

    /// After a reset the button reads "Undo Reset" and brings back exactly the ring that
    /// was there, places and switch; Edit › Undo and Redo ("Reset Shortcut Ring") do the
    /// same. A change, or the pane going away, makes it "Reset to Defaults" again.
    func testAfterAResetTheButtonOffersToUndoItAndUndoBringsBackTheRing() throws {
        Options.shared.ring = changedRing
        let before = Options.shared.ring
        let (controller, undo) = makeControllerWithUndo()
        let button = controller.resetToDefaultsButton
        let shownBefore = shownActions(controller)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertTrue(button.isEnabled)
        XCTAssertFalse(controller.resetToDefaults.offersUndo)

        click(button, undo)
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertTrue(controller.resetToDefaults.offersUndo)
        XCTAssertEqual(button.title, "Undo Reset")
        XCTAssertTrue(button.isEnabled, "not greyed out although nothing differs")
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Reset Shortcut Ring")

        // "Undo Reset": every place and the switch are back, and shown.
        send(button)
        XCTAssertEqual(Options.shared.ring, before)
        XCTAssertEqual(Options.shared.ring[4].openTarget?.path, "/System/Applications/Calculator.app")
        XCTAssertTrue(Options.shared.ring.freezePointer)
        XCTAssertEqual(shownActions(controller), shownBefore)
        XCTAssertEqual((controller.freezeToggle as? NSSwitch)?.state, .on)
        XCTAssertEqual(controller.face.places[0].title, "Undo")
        XCTAssertTrue(controller.face.places[3].isEmpty)
        XCTAssertFalse(controller.resetToDefaults.offersUndo)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertTrue(button.isEnabled)
        XCTAssertTrue(undo.canRedo)
        XCTAssertEqual(undo.redoMenuItemTitle, "Redo Reset Shortcut Ring")

        // Edit › Redo resets again, Edit › Undo takes that back too.
        undo.redo()
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertEqual(shownActions(controller)[0], "Mission Control")
        XCTAssertFalse(button.isEnabled)
        undo.undo()
        XCTAssertEqual(Options.shared.ring, before)
        XCTAssertTrue(button.isEnabled)

        // A change after a reset ends the offer: the next click resets, it does not undo.
        click(button, undo)
        XCTAssertTrue(controller.resetToDefaults.offersUndo)
        let popUp = controller.pullDown(ofPlace: 2)
        popUp.shortcutSelected(try XCTUnwrap(item("undo", in: popUp)))
        XCTAssertFalse(controller.resetToDefaults.offersUndo)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertTrue(button.isEnabled)
        click(button, undo)
        XCTAssertEqual(Options.shared.ring, .default, "a reset")
        XCTAssertTrue(controller.resetToDefaults.offersUndo)

        // The ring changed behind the pane's back: the click still resets.
        Options.shared.ring.freezePointer = true
        click(button, undo)
        XCTAssertEqual(Options.shared.ring, .default, "a reset, not an Undo of the one before")

        // The pane goes away: the offer goes with it.
        XCTAssertTrue(controller.resetToDefaults.offersUndo)
        controller.viewDidDisappear()
        XCTAssertFalse(controller.resetToDefaults.offersUndo)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertFalse(button.isEnabled)
    }

    /// The offer lasts a moment (eight seconds, as in Scrolling) and ends by itself; the
    /// reset stays under Edit › Undo.
    func testTheUndoOfferEndsByItselfAndEditUndoStillWorks() {
        Options.shared.ring = changedRing
        let before = Options.shared.ring
        XCTAssertEqual(makeController().resetToDefaults.undoOfferDuration, 8)
        XCTAssertEqual(PreferencesScrollingViewController().undoOfferDuration, 8, "the same moment")
        let (controller, undo) = makeControllerWithUndo()
        controller.resetToDefaults.undoOfferDuration = 0.05
        let button = controller.resetToDefaultsButton

        click(button, undo)
        XCTAssertEqual(button.title, "Undo Reset")
        let deadline = Date().addingTimeInterval(10)
        while controller.resetToDefaults.offersUndo, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertFalse(controller.resetToDefaults.offersUndo)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertFalse(button.isEnabled, "nothing differs from a new ring")
        XCTAssertEqual(Options.shared.ring, .default, "the reset stays")

        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Reset Shortcut Ring")
        undo.undo()
        XCTAssertEqual(Options.shared.ring, before)
        XCTAssertTrue(button.isEnabled)
    }

    /// In no window there is no undo manager and so no Undo to offer: the button stays
    /// "Reset to Defaults", greyed out after a reset. In the window, the window's takes it.
    func testWithoutUndoTheButtonOffersNoneAndInTheWindowTheWindowsTakesIt() {
        Options.shared.ring = changedRing
        let controller = makeController()
        XCTAssertNil(controller.undoTarget)
        send(controller.resetToDefaultsButton)
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertFalse(controller.resetToDefaults.offersUndo)
        XCTAssertEqual(controller.resetToDefaultsButton.title, "Reset to Defaults")
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 800), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(controller.view)
        XCTAssertTrue(controller.undoTarget === window.undoManager)
        controller.view.removeFromSuperview()
        window.close()
    }

    /// "Undo Reset" takes back only the reset: with something else on top of the Undo stack
    /// (a button removed under Buttons, in the same window) it does nothing.
    func testUndoResetLeavesAnotherUndoAlone() {
        Options.shared.ring = changedRing
        let (controller, undo) = makeControllerWithUndo()
        let button = controller.resetToDefaultsButton
        click(button, undo)
        XCTAssertTrue(controller.resetToDefaults.offersUndo)

        var otherUndone = false
        undo.beginUndoGrouping()
        undo.registerUndo(withTarget: self) { _ in otherUndone = true }
        undo.setActionName("Remove Button")
        undo.endUndoGrouping()

        send(button)
        XCTAssertFalse(otherUndone, "not its Undo to take")
        XCTAssertEqual(Options.shared.ring, .default, "the reset stays")
        XCTAssertFalse(controller.resetToDefaults.offersUndo)
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Remove Button")
    }
}

/// A window that exists for the system and is never seen: clear, far off every screen,
/// behind everything, taking no click of the user's and never the key or main window (as
/// the Welcome Guide's tests have one for their real clicks).
private final class OutOfSightWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }

    override var canBecomeKey: Bool { return false }
    override var canBecomeMain: Bool { return false }

    func putOutOfSight() {
        alphaValue = 0
        ignoresMouseEvents = true
        setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
        orderBack(nil)
    }
}

// MARK: - The Buttons pane's side

final class ShortcutRingButtonsTests: XCTestCase {

    private var savedBindings: [ButtonBinding] = []

    override func setUp() {
        super.setUp()
        savedBindings = Options.shared.buttons.binding
        Options.shared.buttons.binding = []
    }

    override func tearDown() {
        Options.shared.buttons.binding = savedBindings
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    private func makePane(_ bindings: [ButtonBinding] = []) -> PreferencesButtonsViewController {
        Options.shared.buttons.binding = bindings
        let pane = PreferencesButtonsViewController()
        pane.deviceSource = ButtonsDeviceSource(
            captureStatus: { _ in .normal }, deviceName: { nil }, isBusy: { false }, refresh: {}, warnBluetoothButton: { _ in }
        )
        pane.scrollHoldKeys = { [] }
        pane.startRecording = { _ in }
        pane.stopRecording = {}
        pane.presentOpenTarget = { _, _, _ in }
        pane.openActionMenu = { _ in }
        pane.showPane = { _ in }
        pane.paneUndoManager = UndoManager()
        _ = pane.view
        return pane
    }

    private func binding(_ type: EventType, _ code: UInt16, modifiers: UInt = 0, action: String = "") -> ButtonBinding {
        return ButtonBinding(
            triggerEvent: RecordedEvent(type: type, code: code, modifiers: modifiers, deviceFilter: nil),
            systemShortcutName: action, isEnabled: !action.isEmpty
        )
    }

    private func ringItem(of pullDown: ButtonActionPullDown) -> NSMenuItem? {
        return pullDown.menu?.items.first {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == SystemShortcut.shortcutRing.identifier
        }
    }

    /// The action menu lists the ring on its own, next to Gesture Navigation, with its
    /// name and symbol, for a mouse button and for a key (a key can open it).
    func testTheActionMenuOffersTheRingToAButtonAndToAKey() throws {
        let control = UInt(CGEventFlags.maskControl.rawValue)
        for trigger in [binding(.mouse, 4), binding(.keyboard, 49, modifiers: control)] {
            let pullDown = ButtonActionPullDown(binding: trigger)
            let item = try XCTUnwrap(ringItem(of: pullDown))
            XCTAssertEqual(item.title, "Shortcut Ring")
            XCTAssertFalse(item.isHidden)
            XCTAssertNotNil(item.image)
            XCTAssertFalse(item.toolTip?.isEmpty ?? true)
            let items = pullDown.menu?.items ?? []
            let gesture = try XCTUnwrap(items.firstIndex { $0 === pullDown.gestureNavigationItem })
            XCTAssertGreaterThan(try XCTUnwrap(items.firstIndex { $0 === item }), gesture)

            var chosen: [SystemShortcut.Shortcut?] = []
            pullDown.onShortcutSelected = { chosen.append($0) }
            pullDown.shortcutSelected(item)
            XCTAssertEqual(chosen.first??.identifier, "shortcutRing")
            XCTAssertEqual(pullDown.binding.systemShortcutName, "shortcutRing")
            XCTAssertTrue(pullDown.binding.isEnabled)
            XCTAssertEqual(pullDown.menu?.items.first?.title, "Shortcut Ring")
        }
    }

    /// Under a row with the ring, a line says what it does and where its shortcuts are.
    func testARowWithTheRingSaysWhereItsShortcutsAre() throws {
        let ring = binding(.mouse, 4, action: "shortcutRing")
        let pane = makePane([ring, binding(.mouse, 3, action: "copy")])
        let row = try XCTUnwrap(pane.rows.first { $0.binding.id == ring.id })
        XCTAssertEqual(row.explanation, "Opens the ring. Set its shortcuts under Shortcut Ring.")
        XCTAssertEqual(pane.ringTriggerBinding?.id, ring.id)
        XCTAssertTrue(pane.selectRingTrigger())
        XCTAssertFalse(makePane([binding(.mouse, 3, action: "copy")]).selectRingTrigger(), "nothing opens the ring")
    }

    /// "Change" selects what the Shortcut Ring pane names first and draws: a key that never
    /// runs (a plain letter) is passed over.
    func testTheRingsTriggerIsTheFirstThatCanRun() {
        let letter = binding(.keyboard, 0, action: "shortcutRing")
        let ring = binding(.mouse, 4, action: "shortcutRing")
        let pane = makePane([letter, ring])
        XCTAssertEqual(pane.ringTriggerBinding?.id, ring.id)
        XCTAssertNil(makePane([letter]).ringTriggerBinding)
    }

    /// Shortcut Ring › Set Up…: what is recorded gets the ring, a mouse button or a key
    /// (Gesture Navigation refuses a key; the ring does not).
    func testSetUpGivesTheRecordedButtonOrKeyTheRing() throws {
        let pane = makePane()
        pane.beginAddingBinding(action: SystemShortcut.shortcutRing)
        let control = CGEventFlags.maskControl
        let key = InputEvent(type: .keyboard, code: 49, modifiers: control, phase: .down, source: .hidPP, device: nil)
        XCTAssertTrue(pane.validateRecordedEvent(KeyRecorder(), event: key), "a key can open the ring")
        XCTAssertNil(pane.refusalHint(KeyRecorder(), event: key))
        XCTAssertFalse(PreferencesButtonsViewController.needsMouseButton(SystemShortcut.shortcutRing))

        let trigger = RecordedEvent(type: .keyboard, code: 49, modifiers: UInt(control.rawValue), deviceFilter: nil)
        pane.addBinding(for: trigger, action: SystemShortcut.shortcutRing)
        let stored = try XCTUnwrap(Options.shared.buttons.binding.first)
        XCTAssertEqual(stored.systemShortcutName, "shortcutRing")
        XCTAssertEqual(stored.triggerEvent.type, .keyboard)
        XCTAssertTrue(stored.isEnabled)
        XCTAssertTrue(StoredAction.isKnown(stored))
    }
}

// MARK: - Undo of a place

/// Edit › Undo and Redo of a place of the ring, the pane's and an app's own: the place as it
/// was (with the name and icon of its keys), named as Buttons names it; the pane, or the
/// app's page on its Shortcut Ring part, comes forward with the place's row selected, also
/// from another pane and after the page closed; in order with a change in Buttons, whose
/// Undo brings its pane forward too. The window as the app makes it, never shown.
final class RingPlaceUndoTests: XCTestCase {

    private static let calculator = "/System/Applications/Calculator.app"
    /// A recorded key combination (⌘S as the settings store it).
    private static let keys = "custom::1:1048576"

    private var savedApplications: EnhanceArray<Application>!
    private var savedBindings: [ButtonBinding] = []
    private var savedRing = ShortcutRingSettings.default
    private var uiDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        savedApplications = Options.shared.application.applications
        savedBindings = Options.shared.buttons.binding
        savedRing = Options.shared.ring
        Options.shared.application.applications = EnhanceArray<Application>(
            withArray: [], matchKey: "path", forObserver: { Options.shared.markChanged(.application) }
        )
        Options.shared.buttons.binding = []
        Options.shared.ring = .default
        ButtonUtils.shared.invalidateCache()
        uiDefaults = TestDefaults.make(for: self)
    }

    override func tearDown() {
        Options.shared.application.applications = savedApplications
        Options.shared.buttons.binding = savedBindings
        Options.shared.ring = savedRing
        ShortcutRingController.forgetPreparedFaces()
        ButtonUtils.shared.invalidateCache()
        savedApplications = nil
        uiDefaults = nil
        super.tearDown()
    }

    private struct Window {
        let window: NSWindow
        let preferences: PreferencesSplitViewController
        let undo: UndoManager
        let ring: RingPreferencesViewController
        let buttons: PreferencesButtonsViewController
        let apps: PreferencesApplicationViewController
    }

    /// The window's panes (nothing remembered, no mouse), in a window of their own whose
    /// undo manager takes a group per step.
    private func makeWindow() throws -> Window {
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesSplitViewController.self))
        let preferences = PreferencesSplitViewController(storyboard: storyboard, uiStateDefaults: nil)
        let ring = try XCTUnwrap(preferences.controller(for: RingPreferencesViewController.tabIdentifier) as? RingPreferencesViewController)
        ring.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: []) }
        let buttons = try XCTUnwrap(preferences.controller(for: PANEL_IDENTIFIER.buttons) as? PreferencesButtonsViewController)
        buttons.deviceSource = ButtonsDeviceSource(
            captureStatus: { _ in .normal }, deviceName: { nil }, isBusy: { false }, refresh: {}, warnBluetoothButton: { _ in }
        )
        let apps = try XCTUnwrap(preferences.controller(for: PANEL_IDENTIFIER.application) as? PreferencesApplicationViewController)
        apps.uiStateDefaults = uiDefaults
        apps.runningApplications = { [] }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 700),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = preferences
        addTeardownBlock { window.close() }
        let undo = try XCTUnwrap(window.undoManager)
        undo.groupsByEvent = false
        return Window(window: window, preferences: preferences, undo: undo, ring: ring, buttons: buttons, apps: apps)
    }

    /// One user action: one group on the undo manager.
    private func step(_ undo: UndoManager, _ body: () throws -> Void) rethrows {
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        try body()
    }

    private func label(_ name: String) throws -> ShortcutLabel {
        return try XCTUnwrap(ShortcutLabel(name: name, icon: .symbol("square.and.arrow.down")))
    }

    /// The pane: Undo puts back the keys with their name and icon, selects the row and gives
    /// its pull-down the keyboard; Redo makes the change again. A new name alone is a rename.
    func testUndoPutsBackAPlaceWithItsNameAndIconAndRedoChangesItAgain() throws {
        let saved = ShortcutRingPlace(action: Self.keys, label: try label("Save All"))
        Options.shared.ring[2] = saved
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: RingPreferencesViewController.tabIdentifier))
        let popUp = w.ring.pullDown(ofPlace: 2)
        XCTAssertEqual(popUp.binding.label, saved.label)

        try step(w.undo) { popUp.onShortcutSelected?(SystemShortcut.paste) }
        XCTAssertEqual(Options.shared.ring[2], ShortcutRingPlace(SystemShortcut.paste))
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Change Action")
        w.ring.selectPlace(5)
        w.window.makeFirstResponder(nil)

        w.undo.undo()
        XCTAssertEqual(Options.shared.ring[2], saved, "the keys with their name and icon")
        XCTAssertEqual(popUp.binding.label, saved.label, "the row shows them")
        XCTAssertEqual(w.ring.shownPlace, 2, "the row is selected")
        XCTAssertEqual(w.undo.redoMenuItemTitle, "Redo Change Action")

        w.undo.redo()
        XCTAssertEqual(Options.shared.ring[2], ShortcutRingPlace(SystemShortcut.paste))
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Change Action")
        w.undo.undo()
        XCTAssertEqual(Options.shared.ring[2], saved)

        // Only another name for the same keys.
        let renamed = ShortcutRingPlace(action: Self.keys, label: try label("Keep"))
        try step(w.undo) { popUp.onCustomShortcutRecorded?(Self.keys, renamed.label) }
        XCTAssertEqual(Options.shared.ring[2], renamed)
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Rename", "as Buttons calls it")
        w.undo.undo()
        XCTAssertEqual(Options.shared.ring[2], saved)
        XCTAssertEqual(w.undo.redoMenuItemTitle, "Redo Rename")
    }

    private func escape(in window: NSWindow) throws {
        window.sendEvent(try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false, keyCode: 53
        )))
    }

    /// On an app's page the first Esc closes the open place, whatever of the card has the
    /// keyboard; the next one leaves the page.
    func testEscClosesTheOpenPlaceBeforeItLeavesTheAppsPage() throws {
        let app = Application(path: Self.calculator)
        app.setUsesGeneralRing(false, general: Options.shared.ring)
        Options.shared.application.applications.append(app)
        let w = try makeWindow()
        for responder in ["a drop", "Done", "the pull-down"] {
            let page = try XCTUnwrap(w.preferences.bringForward(pageOf: app, part: .ring))
            let ring = try XCTUnwrap(page.ringPart?.ringController)
            ring.open(3, animated: false)
            let target: NSView = responder == "a drop" ? ring.cardView.stage.drops[3] : responder == "Done" ? ring.editor.doneButton : ring.editor.pullDown
            XCTAssertTrue(w.window.makeFirstResponder(target), responder)
            try escape(in: w.window)
            XCTAssertNil(ring.editedPlace, responder)
            XCTAssertNotNil(ring.view.window, "\(responder): still on the page")
            w.window.makeFirstResponder(ring.cardView.stage.drops[3])
            try escape(in: w.window)
            XCTAssertNil(ring.view.window, "\(responder): the next one leaves it")
        }
    }

    /// "Use settings from Shortcut Ring" is a step of its own: an Undo never changes a ring
    /// that is not shown.
    func testTheSwitchOfAnAppsRingIsAStepOfItsOwn() throws {
        let app = Application(path: Self.calculator)
        app.setUsesGeneralRing(false, general: Options.shared.ring)
        Options.shared.application.applications.append(app)
        let w = try makeWindow()
        let page = try XCTUnwrap(w.preferences.bringForward(pageOf: app, part: .ring))
        let part = try XCTUnwrap(page.ringPart)
        let before = try XCTUnwrap(app.ring)
        step(w.undo) { part.ringController.paint(.one(ShortcutRingColor.offered[0].color)) }
        let painted = try XCTUnwrap(app.ring)
        let turn = { (on: Bool) in
            self.step(w.undo) {
                part.generalRingRow.toggle.state = on ? .on : .off
                part.generalRingClick(part.generalRingRow.toggle)
            }
        }
        turn(true)
        XCTAssertTrue(app.usesGeneralRing)
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Change Shortcut Ring in \(app.getName())")
        w.undo.undo()
        XCTAssertEqual(app.ring, painted, "the switch first")
        XCTAssertEqual(part.generalRingRow.toggle.state, .off)
        w.undo.undo()
        XCTAssertEqual(app.ring, before, "then the color, in sight")
        w.undo.redo()
        w.undo.redo()
        XCTAssertTrue(app.usesGeneralRing)
        XCTAssertEqual(app.ring?.places, painted.places)
        // Off again, and for an app that never had a ring of its own.
        turn(false)
        XCTAssertEqual(app.ring, painted)
        app.ring = nil
        part.syncViewWithOptions()
        turn(false)
        XCTAssertEqual(app.ownRingPlaces, Options.shared.ring.places)
        w.undo.undo()
        XCTAssertNil(app.ring)
        XCTAssertEqual(part.generalRingRow.toggle.state, .on)
    }

    /// From another pane: the Shortcut Ring pane comes forward, its folded places open and
    /// the row is selected. A pane on show stays where it is.
    func testUndoFromAnotherPaneShowsTheRingPaneWithTheRowSelected() throws {
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: RingPreferencesViewController.tabIdentifier))
        try step(w.undo) { w.ring.pullDown(ofPlace: 6).onShortcutSelected?(nil) }
        XCTAssertEqual(Options.shared.ring[6], .empty)

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        XCTAssertNil(w.ring.view.window, "the pane is out of the window")
        w.undo.undo()
        XCTAssertEqual(Options.shared.ring[6], ShortcutRingSettings.default[6])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier)
        XCTAssertEqual(w.ring.shownPlace, 6)
        XCTAssertEqual(w.ring.pullDown(ofPlace: 6).binding.systemShortcutName, ShortcutRingSettings.default[6].action)
    }

    /// An app's own ring, after its page closed and while General shows: Apps comes forward
    /// with the app's page on its Shortcut Ring part, the row selected; Redo too. The general
    /// ring is never touched.
    func testUndoOfAnAppsPlaceAfterItsPageClosedOpensThePageWithTheRowSelected() throws {
        let calculator = Application(path: Self.calculator)
        Options.shared.application.applications.append(calculator)
        calculator.setUsesGeneralRing(false, general: Options.shared.ring)
        let before = try XCTUnwrap(calculator.ownRingPlaces?[5])
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.application))
        w.apps.openApplication(withID: try XCTUnwrap(w.apps.rowID(for: calculator)), part: .ring)
        let ring = try XCTUnwrap(w.apps.detailController?.ringPart.ringController)
        try step(w.undo) { ring.pullDown(ofPlace: 5).onShortcutSelected?(SystemShortcut.paste) }
        XCTAssertEqual(calculator.ownRingPlaces?[5], ShortcutRingPlace(SystemShortcut.paste))
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Change Action")

        w.apps.showList(focusList: false)
        XCTAssertNil(w.apps.detailController, "the page closed")
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.undo()
        XCTAssertEqual(calculator.ownRingPlaces?[5], before)
        XCTAssertEqual(Options.shared.ring, .default, "the general ring is untouched")
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.application)
        let page = try XCTUnwrap(w.apps.detailController)
        XCTAssertTrue(page.application === calculator)
        XCTAssertEqual(page.shownPart, .ring)
        let shown = try XCTUnwrap(page.ringPart.ringController)
        XCTAssertEqual(shown.pullDown(ofPlace: 5).binding.systemShortcutName, before.action)
        XCTAssertEqual(shown.shownPlace, 5)

        w.undo.redo()
        XCTAssertEqual(calculator.ownRingPlaces?[5], ShortcutRingPlace(SystemShortcut.paste))
        XCTAssertEqual(shown.pullDown(ofPlace: 5).binding.systemShortcutName, SystemShortcut.paste.identifier, "the page on show follows")
        XCTAssertEqual(Options.shared.ring, .default)
    }

    /// A place of an app's own ring, changed, then "Use settings from Shortcut Ring" is on
    /// again: the ring is kept for later and its part shows the switch alone. Undo and Redo
    /// still reach the kept ring, and nothing comes forward, from another pane or on the
    /// app's page. Regression: the app's Shortcut Ring part came forward with nothing
    /// changed in sight.
    func testUndoOfAPlaceOfARingKeptForLaterBringsNothingForward() throws {
        let calculator = Application(path: Self.calculator)
        Options.shared.application.applications.append(calculator)
        calculator.setUsesGeneralRing(false, general: Options.shared.ring)
        let before = try XCTUnwrap(calculator.ownRingPlaces?[0])
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.application))
        w.apps.openApplication(withID: try XCTUnwrap(w.apps.rowID(for: calculator)), part: .ring)
        let page = try XCTUnwrap(w.apps.detailController)
        let ring = try XCTUnwrap(page.ringPart.ringController)
        try step(w.undo) { ring.pullDown(ofPlace: 0).onShortcutSelected?(SystemShortcut.paste) }
        calculator.setUsesGeneralRing(true, general: Options.shared.ring)
        page.ringPart.syncViewWithOptions()
        XCTAssertFalse(page.ringPart.ringController.isEditable, "the part shows the general ring")

        // On the app's page, another part on show: it stays.
        page.show(.scrolling)
        w.undo.undo()
        XCTAssertEqual(calculator.ring?.places[0], before, "the kept ring has its place back")
        XCTAssertTrue(calculator.usesGeneralRing)
        XCTAssertEqual(page.shownPart, .scrolling, "the part on show stays")

        // From another pane, the page closed: nothing comes forward.
        w.apps.showList(focusList: false)
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.redo()
        XCTAssertEqual(calculator.ring?.places[0], ShortcutRingPlace(SystemShortcut.paste))
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.general, "nothing comes forward")
        XCTAssertNil(w.apps.detailController)
        XCTAssertEqual(Options.shared.ring, .default, "the general ring is untouched")
    }

    /// A change in Buttons, then one in the ring: Undo takes back the ring's first and shows
    /// its pane, then the button's and shows Buttons with its row selected; Redo goes the
    /// other way.
    func testUndoTakesBackAPlaceAndAButtonsChangeInOrderEachInItsPane() throws {
        let copy = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil),
            systemShortcutName: SystemShortcut.copy.identifier, isEnabled: true
        )
        Options.shared.buttons.binding = [copy]
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.buttons))
        let row = try XCTUnwrap(w.buttons.row(for: copy.id))
        try step(w.undo) { row.pullDown.onShortcutSelected?(SystemShortcut.paste) }
        XCTAssertEqual(Options.shared.buttons.binding.first?.systemShortcutName, SystemShortcut.paste.identifier)
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: RingPreferencesViewController.tabIdentifier))
        try step(w.undo) { w.ring.pullDown(ofPlace: 1).onShortcutSelected?(SystemShortcut.copy) }
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))

        w.undo.undo()
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertEqual(Options.shared.buttons.binding.first?.systemShortcutName, SystemShortcut.paste.identifier, "not yet")
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier)
        w.undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding, [copy])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.buttons, "Buttons comes forward")
        XCTAssertEqual(w.buttons.list.selectedID, w.buttons.rowID(forBinding: copy.id))
        XCTAssertFalse(w.undo.canUndo)

        w.undo.redo()
        XCTAssertEqual(Options.shared.buttons.binding.first?.systemShortcutName, SystemShortcut.paste.identifier)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.buttons)
        w.undo.redo()
        XCTAssertEqual(Options.shared.ring[1], ShortcutRingPlace(SystemShortcut.copy))
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier)
    }

    // MARK: - Undo of a button or an app, shown where it acts too

    /// "Undo Remove Button" from another pane: Buttons comes forward with the row selected
    /// and the list has the keyboard; Redo removes it again, in sight too.
    func testUndoOfARemovedButtonFromAnotherPaneShowsButtonsWithTheRowSelected() throws {
        let copy = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil),
            systemShortcutName: SystemShortcut.copy.identifier, isEnabled: true
        )
        Options.shared.buttons.binding = [copy]
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.buttons))
        try step(w.undo) { w.buttons.removeBinding(id: copy.id) }
        XCTAssertEqual(Options.shared.buttons.binding, [])
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Remove Button")

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        XCTAssertNil(w.buttons.view.window, "the pane is out of the window")
        w.undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding, [copy])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.buttons, "Buttons comes forward")
        XCTAssertEqual(w.buttons.list.selectedID, w.buttons.rowID(forBinding: copy.id))
        XCTAssertTrue(w.window.firstResponder === w.buttons.list)

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.redo()
        XCTAssertEqual(Options.shared.buttons.binding, [])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.buttons)
    }

    /// A row of an app's own Buttons, removed; its page closed and General shows: Undo
    /// brings Apps forward with the app's page on its Buttons part and the row selected.
    /// Buttons is never touched.
    func testUndoOfAnAppsRemovedButtonAfterItsPageClosedOpensItsButtonsWithTheRowSelected() throws {
        let calculator = Application(path: Self.calculator)
        Options.shared.application.applications.append(calculator)
        let own = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil),
            systemShortcutName: SystemShortcut.copy.identifier, isEnabled: true
        )
        calculator.setOwnButtonBindings([own])
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.application))
        w.apps.openApplication(withID: try XCTUnwrap(w.apps.rowID(for: calculator)), part: .buttons)
        let part = try XCTUnwrap(w.apps.detailController?.buttonsPart)
        try step(w.undo) { part.removeOwnBinding(id: own.id) }
        XCTAssertTrue(calculator.ownButtonBindings.isEmpty)
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Remove Button")

        w.apps.showList(focusList: false)
        XCTAssertNil(w.apps.detailController, "the page closed")
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.undo()
        XCTAssertEqual(calculator.ownButtonBindings.map(\.id), [own.id])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.application, "Apps comes forward")
        let page = try XCTUnwrap(w.apps.detailController)
        XCTAssertTrue(page.application === calculator)
        XCTAssertEqual(page.shownPart, .buttons)
        XCTAssertEqual(page.buttonsPart.list.selectedID, AnyHashable(own.id), "the row is selected")
        XCTAssertEqual(Options.shared.buttons.binding, [], "Buttons is untouched")

        w.apps.showList(focusList: false)
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.redo()
        XCTAssertTrue(calculator.ownButtonBindings.isEmpty)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.application)
        XCTAssertEqual(w.apps.detailController?.shownPart, .buttons)
    }

    /// "Undo Remove App" from another pane: Apps comes forward with the list, the app back
    /// in its place and selected. Redo while another app's page shows: the list, without it.
    func testUndoOfARemovedAppFromAnotherPaneShowsAppsWithTheRowSelected() throws {
        let calculator = Application(path: Self.calculator)
        let textEdit = Application(path: "/System/Applications/TextEdit.app")
        Options.shared.application.applications.append(calculator)
        Options.shared.application.applications.append(textEdit)
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.application))
        let id = try XCTUnwrap(w.apps.rowID(for: calculator))
        try step(w.undo) { w.apps.removeApplication(withID: id) }
        XCTAssertEqual(w.apps.applications.map(\.path), [textEdit.path])
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Remove App")

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.undo()
        XCTAssertEqual(w.apps.applications.map(\.path), [calculator.path, textEdit.path])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.application, "Apps comes forward")
        XCTAssertNil(w.apps.detailController)
        XCTAssertEqual(w.apps.list.selectedID, AnyHashable(id), "the row is selected")
        XCTAssertTrue(w.window.firstResponder === w.apps.list)

        w.apps.openApplication(withID: try XCTUnwrap(w.apps.rowID(for: textEdit)))
        w.undo.redo()
        XCTAssertEqual(w.apps.applications.map(\.path), [textEdit.path])
        XCTAssertNil(w.apps.detailController, "the list, where the change is")
        XCTAssertNil(w.apps.list.rows.first { $0.id == AnyHashable(id) })
    }

    // MARK: - Undo of a step of the whole pane or part, shown where it acts too

    /// "Undo Reset Shortcut Ring" from another pane (⌘Z after a slider elsewhere, which
    /// registers nothing): the Shortcut Ring pane comes forward and shows the ring that is
    /// back; Redo too. The reset itself, clicked on the pane, moves nothing.
    func testUndoOfTheRingsResetFromAnotherPaneShowsTheRingPane() throws {
        Options.shared.ring[2] = ShortcutRingPlace(SystemShortcut.paste)
        let edited = Options.shared.ring
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: RingPreferencesViewController.tabIdentifier))
        step(w.undo) { w.ring.resetToDefaults.click(nil) }
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Reset Shortcut Ring")
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier)

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.undo()
        XCTAssertEqual(Options.shared.ring, edited)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier, "the pane comes forward")
        XCTAssertEqual(w.ring.pullDown(ofPlace: 2).binding.systemShortcutName, SystemShortcut.paste.identifier, "and shows the ring")

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.redo()
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier, "Redo too")
    }

    /// "Undo Change What Opens the Ring" from another pane: the binding of Buttons goes
    /// again, and the Shortcut Ring pane comes forward with its row saying so; Redo too.
    func testUndoOfWhatOpensTheRingFromAnotherPaneShowsTheRingPane() throws {
        let w = try makeWindow()
        w.ring.bindingSummary = { .current }
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: RingPreferencesViewController.tabIdentifier))
        let chooser = try XCTUnwrap(w.ring.triggerChooser)
        chooser.deviceSource = ButtonsDeviceSource(
            captureStatus: { _ in .normal }, deviceName: { nil }, isBusy: { false }, refresh: {}, warnBluetoothButton: { _ in }
        )
        let back = RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil)
        step(w.undo) { chooser.choose(back) }
        XCTAssertEqual(Options.shared.buttons.binding.map(\.triggerEvent), [back])
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Change What Opens the Ring")
        let name = ButtonTriggerNaming.title(for: back)
        XCTAssertEqual(w.ring.triggerButton.shownTitle, name)

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.scrolling))
        w.undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding, [])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier, "the pane comes forward")
        XCTAssertEqual(w.ring.triggerButton.shownTitle, "Choose", "its row says that nothing opens the ring")

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.scrolling))
        w.undo.redo()
        XCTAssertEqual(Options.shared.buttons.binding.map(\.triggerEvent), [back])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier, "Redo too")
        XCTAssertEqual(w.ring.triggerButton.shownTitle, name)
    }

    /// "Copy from Shortcut Ring" under an app's own ring, undone after its page closed and
    /// while General shows, and redone while the page shows another part: Apps comes
    /// forward with the app's page on its Shortcut Ring part. A ring kept for later (the
    /// switch on again) takes the Undo too, and nothing comes forward: the part would show
    /// the switch alone.
    func testUndoOfAnAppsRingResetShowsItsRingPartUnlessTheRingIsKeptForLater() throws {
        let calculator = Application(path: Self.calculator)
        Options.shared.application.applications.append(calculator)
        calculator.setUsesGeneralRing(false, general: Options.shared.ring)
        calculator.ring?[5] = ShortcutRingPlace(SystemShortcut.paste)
        let edited = try XCTUnwrap(calculator.ownRingPlaces)
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.application))
        w.apps.openApplication(withID: try XCTUnwrap(w.apps.rowID(for: calculator)), part: .ring)
        let part = try XCTUnwrap(w.apps.detailController?.ringPart)
        step(w.undo) { part.resetToDefaults.click(nil) }
        XCTAssertEqual(calculator.ownRingPlaces, ShortcutRingSettings.default.places)
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Copy from Shortcut Ring in Calculator")

        w.apps.showList(focusList: false)
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.undo()
        XCTAssertEqual(calculator.ownRingPlaces, edited)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.application, "Apps comes forward")
        let page = try XCTUnwrap(w.apps.detailController)
        XCTAssertTrue(page.application === calculator)
        XCTAssertEqual(page.shownPart, .ring)
        XCTAssertEqual(
            page.ringPart.ringController?.pullDown(ofPlace: 5).binding.systemShortcutName, SystemShortcut.paste.identifier,
            "the page shows the ring that is back"
        )

        page.show(.buttons)
        w.undo.redo()
        XCTAssertEqual(calculator.ownRingPlaces, ShortcutRingSettings.default.places)
        XCTAssertEqual(page.shownPart, .ring, "Redo shows its part too")

        // Kept for later: the Undo reaches it, out of sight as the ring is.
        calculator.setUsesGeneralRing(true, general: Options.shared.ring)
        w.apps.showList(focusList: false)
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.undo()
        XCTAssertEqual(calculator.ring?.places, edited, "the kept ring is back as it was")
        XCTAssertTrue(calculator.usesGeneralRing)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.general, "nothing comes forward")
    }

    // MARK: - Swap

    private func calculatorPlace() -> ShortcutRingPlace {
        return ShortcutRingPlace(openTarget: OpenTargetPayload(
            path: Self.calculator, bundleID: "com.apple.calculator", arguments: "", kind: .application
        ))
    }

    /// A swap exchanges two places whole, in one write: recorded keys with their name and
    /// icon change over with an app to open, nothing is recorded or typed again. The other
    /// six places and the freeze switch stay. An action this version does not run moves as
    /// it is stored. A swap that would change nothing writes nothing and leaves no step.
    func testSwapMovesANamedShortcutWithItsNameAndIcon() throws {
        let saved = ShortcutRingPlace(action: Self.keys, label: try label("Save All"))
        let opens = calculatorPlace()
        let newer = ShortcutRingPlace(action: "somethingNewer")
        var ring = ShortcutRingSettings.default
        ring[1] = saved
        ring[5] = opens
        ring[3] = newer
        ring[6] = .empty
        ring.freezePointer = true
        Options.shared.ring = ring
        let controller = RingPreferencesViewController()
        controller.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: []) }
        _ = controller.view
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        var writes = 0
        let observers = Options.shared.observerCountForTests
        Options.shared.observe([.ring]) { _ in writes += 1 }
        defer { Options.shared.removeNewestObserversForTests(Options.shared.observerCountForTests - observers) }

        step(undo) { controller.swapPlace(1, with: 5) }
        XCTAssertEqual(writes, 1, "one write")
        XCTAssertEqual(Options.shared.ring[1], opens)
        XCTAssertEqual(Options.shared.ring[5], saved, "the keys with their name and icon")
        var expected = ring
        expected[1] = opens
        expected[5] = saved
        XCTAssertEqual(Options.shared.ring, expected, "the other six places and the freeze switch stay")
        XCTAssertTrue(Options.shared.ring.freezePointer)
        XCTAssertEqual(controller.pullDown(ofPlace: 5).binding.label, saved.label, "the row shows them")
        XCTAssertEqual(controller.pullDown(ofPlace: 1).binding.openTarget, opens.openTarget)
        XCTAssertEqual(controller.face.places[5].title, "Save All", "and so does the drawing")
        XCTAssertEqual(controller.shownPlace, 1)
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Swap")

        // What this version does not run moves as stored, and shows as empty where it lands.
        step(undo) { controller.swapPlace(3, with: 0) }
        XCTAssertEqual(Options.shared.ring[0], newer)
        XCTAssertEqual(Options.shared.ring[3], ShortcutRingPlace(SystemShortcut.missionControl))
        XCTAssertEqual(controller.pullDown(ofPlace: 0).menu?.items.first?.title, "No Action")
        XCTAssertEqual(writes, 2)

        // Nothing to see: two places that show as empty, a place with itself, the same twice.
        Options.shared.ring[2] = ShortcutRingPlace(SystemShortcut.missionControl)
        controller.reload()
        writes = 0
        // (The manager would take a step here by itself: an empty group of the test's is one.)
        undo.groupsByEvent = true
        controller.swapPlace(0, with: 6)
        controller.swapPlace(4, with: 4)
        controller.swapPlace(2, with: 3)
        controller.swapPlace(1, with: 12)
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(undo.groupingLevel, 0, "no new step")
        undo.groupsByEvent = false
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Swap")
        undo.undo()
        XCTAssertEqual(Options.shared.ring[0], ShortcutRingPlace(SystemShortcut.missionControl), "the step before")
    }

    /// "Undo Swap" is one step that puts both places back, and "Redo Swap" swaps them again.
    /// It writes the two places as they were, whatever happened to the ring in between, as
    /// a place's Undo writes one.
    func testUndoSwapPutsBothPlacesBackAndRedoSwapsAgain() throws {
        let saved = ShortcutRingPlace(action: Self.keys, label: try label("Save All"))
        Options.shared.ring[1] = saved
        let before = Options.shared.ring
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: RingPreferencesViewController.tabIdentifier))
        // From the row's own menu, as the keyboard reaches it.
        let submenu = try XCTUnwrap(w.ring.pullDown(ofPlace: 1).trailingItem?.submenu)
        submenu.delegate?.menuNeedsUpdate?(submenu)
        let item = try XCTUnwrap(submenu.items.first { ($0.representedObject as? RingPlaceSwap)?.other == 4 })
        XCTAssertEqual(item.title, "Bottom (\(SystemShortcut.appExpose.localizedName))")
        try step(w.undo) { XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item)) }
        XCTAssertEqual(Options.shared.ring[4], saved)
        XCTAssertEqual(Options.shared.ring[1], before[4])
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Swap")

        w.ring.selectPlace(7)
        w.window.makeFirstResponder(nil)
        w.undo.undo()
        XCTAssertEqual(Options.shared.ring, before, "both places back")
        XCTAssertFalse(w.undo.canUndo, "one step")
        XCTAssertEqual(w.undo.redoMenuItemTitle, "Redo Swap")
        XCTAssertEqual(w.ring.pullDown(ofPlace: 1).binding.label, saved.label, "the rows show it")
        XCTAssertEqual(w.ring.shownPlace, 1, "the row of the place whose menu was used")

        w.undo.redo()
        XCTAssertEqual(Options.shared.ring[4], saved)
        XCTAssertEqual(Options.shared.ring[1], before[4])
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Swap")
        XCTAssertFalse(w.undo.canRedo)

        // The ring changed in between (an import, "Reset to Defaults"): the two remembered
        // places come back all the same, and Redo puts back what Undo found there.
        Options.shared.ring[1] = ShortcutRingPlace(SystemShortcut.copy)
        Options.shared.ring[6] = .empty
        w.undo.undo()
        XCTAssertEqual(Options.shared.ring[1], saved)
        XCTAssertEqual(Options.shared.ring[4], before[4])
        XCTAssertEqual(Options.shared.ring[6], .empty, "the others are left alone")
        w.undo.redo()
        XCTAssertEqual(Options.shared.ring[1], ShortcutRingPlace(SystemShortcut.copy))
        XCTAssertEqual(Options.shared.ring[4], saved)
    }

    /// From another pane: the Shortcut Ring pane comes forward, its folded places open and
    /// the row of the place whose menu was used is selected.
    func testUndoSwapFromAnotherPaneShowsTheRingPaneWithTheRowSelected() throws {
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: RingPreferencesViewController.tabIdentifier))
        try step(w.undo) { w.ring.swapPlace(6, with: 2) }
        XCTAssertEqual(Options.shared.ring[6], ShortcutRingSettings.default[2])

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        XCTAssertNil(w.ring.view.window, "the pane is out of the window")
        w.undo.undo()
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier)
        XCTAssertEqual(w.ring.shownPlace, 6)
        XCTAssertEqual(w.ring.pullDown(ofPlace: 2).binding.systemShortcutName, ShortcutRingSettings.default[2].action)

        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.redo()
        XCTAssertEqual(Options.shared.ring[6], ShortcutRingSettings.default[2])
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, RingPreferencesViewController.tabIdentifier)
        XCTAssertEqual(w.ring.shownPlace, 6)
    }

    /// A swap in an app's own ring changes that ring alone. Its Undo works after the page
    /// closed and shows the page on its Shortcut Ring part, the row selected; for an app
    /// that is no longer on the list it does nothing.
    func testSwapInAnAppsOwnRingLeavesTheGeneralRingAndUndoWorksAfterThePageClosed() throws {
        let calculator = Application(path: Self.calculator)
        Options.shared.application.applications.append(calculator)
        calculator.setUsesGeneralRing(false, general: Options.shared.ring)
        let saved = ShortcutRingPlace(action: Self.keys, label: try label("Save All"))
        calculator.ring?[5] = saved
        let before = try XCTUnwrap(calculator.ownRingPlaces)
        let w = try makeWindow()
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.application))
        w.apps.openApplication(withID: try XCTUnwrap(w.apps.rowID(for: calculator)), part: .ring)
        let ring = try XCTUnwrap(w.apps.detailController?.ringPart.ringController)
        let preview = ring.cardView.stage
        // The secondary click on the drop of "Bottom left", then "Swap With ▸ Top (…)".
        let drop = preview.dropRect(ofPlace: 5)
        let click = try XCTUnwrap(NSEvent.mouseEvent(
            with: .rightMouseDown, location: preview.convert(NSPoint(x: drop.midX, y: drop.midY), to: nil), modifierFlags: [],
            timestamp: 0, windowNumber: w.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        let menu = try XCTUnwrap(preview.menu(for: click))
        let submenu = try XCTUnwrap(menu.items.first?.submenu)
        submenu.delegate?.menuNeedsUpdate?(submenu)
        let item = try XCTUnwrap(submenu.items.first)
        XCTAssertEqual(item.title, "Top (Mission Control)")
        try step(w.undo) { XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item)) }
        XCTAssertEqual(calculator.ownRingPlaces?[0], saved, "with its name and icon")
        XCTAssertEqual(calculator.ownRingPlaces?[5], before[0])
        XCTAssertEqual(Options.shared.ring, .default, "the general ring is untouched")
        XCTAssertEqual(w.undo.undoMenuItemTitle, "Undo Swap")
        XCTAssertEqual(ring.pullDown(ofPlace: 0).binding.label, saved.label)

        w.apps.showList(focusList: false)
        XCTAssertNil(w.apps.detailController, "the page closed")
        XCTAssertTrue(w.preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        w.undo.undo()
        XCTAssertEqual(calculator.ownRingPlaces, before)
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertEqual(w.preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.application)
        let page = try XCTUnwrap(w.apps.detailController)
        XCTAssertTrue(page.application === calculator)
        XCTAssertEqual(page.shownPart, .ring)
        let shown = try XCTUnwrap(page.ringPart.ringController)
        XCTAssertEqual(shown.pullDown(ofPlace: 5).binding.label, saved.label)
        XCTAssertEqual(shown.shownPlace, 5, "the row of the place whose menu was used")

        w.undo.redo()
        XCTAssertEqual(calculator.ownRingPlaces?[0], saved)
        XCTAssertEqual(shown.pullDown(ofPlace: 0).binding.label, saved.label, "the page on show follows")
        XCTAssertEqual(Options.shared.ring, .default)

        // The app was removed: nothing happens, and nothing of another ring is touched.
        let swapped = calculator.ring
        Options.shared.application.applications = EnhanceArray<Application>(
            withArray: [], matchKey: "path", forObserver: { Options.shared.markChanged(.application) }
        )
        w.undo.undo()
        XCTAssertEqual(calculator.ring, swapped)
        XCTAssertEqual(Options.shared.ring, .default)
    }

    // MARK: - The drops in the window

    /// The pane on its own (no window's panes): Undo and Redo go to the pane's undo manager
    /// and show on the pane.
    func testThePaneOnItsOwnTakesUndoAndShowsIt() {
        let controller = RingPreferencesViewController()
        controller.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: []) }
        _ = controller.view
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        step(undo) { controller.pullDown(ofPlace: 0).onShortcutSelected?(SystemShortcut.paste) }
        XCTAssertEqual(Options.shared.ring[0], ShortcutRingPlace(SystemShortcut.paste))
        controller.selectPlace(4)
        undo.undo()
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertEqual(controller.pullDown(ofPlace: 0).binding.systemShortcutName, ShortcutRingSettings.default[0].action)
        XCTAssertEqual(controller.shownPlace, 0)
        XCTAssertFalse(undo.canUndo)
        undo.redo()
        XCTAssertEqual(Options.shared.ring[0], ShortcutRingPlace(SystemShortcut.paste))
    }
}
