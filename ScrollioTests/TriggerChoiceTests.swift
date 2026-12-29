//
//  TriggerChoiceTests.swift
//  ScrollioTests
//
//  The pull-down that chooses the button to hold (Gestures) and what opens the ring
//  (Shortcut Ring) in place: what its menu lists and says, what a choice writes into
//  Buttons' bindings (the one place they are stored), its Undo and Redo, "Record a
//  Button…" and that both panes do the same. No menu is opened, no recorder taps the
//  system's events, nothing is shown on screen and no HID device is touched.
//

import XCTest
@testable import Scrollio_Debug

extension NSPopUpButton {
    /// Sends the action of the item with `identifier`, as a click on it does (the menu is
    /// never opened: it would wait for the user).
    @discardableResult
    func chooseItemForTests(_ identifier: NSUserInterfaceItemIdentifier) -> Bool {
        guard let menu, let index = menu.items.firstIndex(where: { $0.identifier == identifier }) else { return false }
        menu.performActionForItem(at: index)
        return true
    }
}

final class TriggerChoiceTests: XCTestCase {

    private let gestures = SystemShortcut.mouseGestureNavigation.identifier
    /// The line under the pull-down while one button or key does it: what to do with it.
    private static let gesturesOne = "Hold it and move the mouse."
    /// Both ways to use the ring, where two lines have room for them.
    private static let ringBothWays = "Hold it, move towards a shortcut and let go. Or press and let go, then click one."
    private static let ringOneButton = "Hold it, move towards a shortcut and let go. A key combination works too."
    private static let ringOneKey = "Hold it, move towards a shortcut and let go."
    private let ring = SystemShortcut.shortcutRing.identifier
    private var savedBindings: [ButtonBinding] = []
    private var savedApplications: EnhanceArray<Application>!

    override func setUp() {
        super.setUp()
        savedBindings = Options.shared.buttons.binding
        savedApplications = Options.shared.application.applications
        Options.shared.buttons.binding = []
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [], matchKey: "path")
    }

    override func tearDown() {
        Options.shared.buttons.binding = savedBindings
        Options.shared.application.applications = savedApplications
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    // MARK: - Fixtures

    private func logi(_ role: LogiControlRole) -> UInt16 {
        return LogiCenter.shared.scrollioCode(for: role)
    }

    private func event(_ code: UInt16, modifiers: UInt = 0, type: EventType = .mouse) -> RecordedEvent {
        return RecordedEvent(type: type, code: code, modifiers: modifiers, deviceFilter: nil)
    }

    private func binding(_ code: UInt16, _ action: String, modifiers: UInt = 0, type: EventType = .mouse) -> ButtonBinding {
        return ButtonBinding(triggerEvent: event(code, modifiers: modifiers, type: type), systemShortcutName: action, isEnabled: true)
    }

    /// What "+" records for a button of an MX Master 3S: the standard buttons as such, the
    /// others as their Logitech controls.
    private func recordedTrigger(_ part: ButtonsMousePart) -> RecordedEvent {
        switch part {
        case .middle: return event(2)
        case .back: return event(3)
        case .forward: return event(4)
        default: return event(logi(part.logitechRole ?? .gesture))
        }
    }

    /// An MX Master 3S, as the Buttons pane reads it.
    private func source(_ name: String? = "MX Master 3S") -> ButtonsDeviceSource {
        return ButtonsDeviceSource(
            captureStatus: { _ in .normal }, deviceName: { name }, isBusy: { false }, refresh: {},
            warnBluetoothButton: { _ in }, recordedTrigger: { [unowned self] in self.recordedTrigger($0) }
        )
    }

    private func menu(_ rule: ApplicationTriggerRule, titles: [String], bindings: [ButtonBinding]) -> TriggerChoiceMenu {
        return TriggerChoiceMenu.make(
            rule: rule, triggerTitles: titles, bindings: bindings, mouse: .mxMaster3,
            recordedTrigger: recordedTrigger, actionName: { ActionDisplayResolver().actionName(of: $0) }
        )
    }

    // MARK: - The menu

    /// The buttons of the mouse in the order they sit on it, each with what it does now:
    /// the one that does it ticked, one with another action "will be replaced", one
    /// without "Default".
    func testTheMenuListsTheMouseButtonsInTheirOrderWithWhatEachDoes() {
        let bindings = [binding(3, SystemShortcut.copy.identifier), binding(logi(.gesture), gestures)]
        let model = menu(.gestureNavigation, titles: ["Gesture button"], bindings: bindings)
        XCTAssertEqual(model.title, .trigger("Gesture button"))
        XCTAssertTrue(model.offersChoice)
        XCTAssertEqual(model.items.map(\.part), [.middle, .modeShift, .forward, .back, .gesture], "the MX Master 3S's order")
        let back = model.items[3]
        XCTAssertEqual(back.title, "Back button")
        XCTAssertEqual(back.action, SystemShortcut.copy.localizedName)
        XCTAssertTrue(back.replacesAction)
        XCTAssertEqual(back.trigger, event(3), "its row's trigger")
        let gesture = model.items[4]
        XCTAssertTrue(gesture.isChosen)
        XCTAssertFalse(gesture.replacesAction)
        XCTAssertEqual(gesture.trigger, event(logi(.gesture)))
        let forward = model.items[2]
        XCTAssertNil(forward.action, "Default")
        XCTAssertFalse(forward.isChosen)
        XCTAssertEqual(forward.trigger, event(4), "what + records for it")
    }

    func testTheTitleSaysChooseOneOrMultipleAndTwoOfferOnlyShowInButtons() {
        XCTAssertEqual(menu(.shortcutRing, titles: [], bindings: []).title, .choose)
        XCTAssertEqual(menu(.shortcutRing, titles: [], bindings: []).items.count, 5, "every button of the MX Master 3S")
        let two = menu(.shortcutRing, titles: ["Thumb panel", "⌃⌥ Space"], bindings: [binding(3, ring), binding(4, ring)])
        XCTAssertEqual(two.title, .several)
        XCTAssertFalse(two.offersChoice)
        XCTAssertEqual(two.items, [])
        // Without a drawing of its own the mouse has no buttons to list.
        let generic = TriggerChoiceMenu.make(
            rule: .shortcutRing, triggerTitles: [], bindings: [], mouse: .generic,
            recordedTrigger: recordedTrigger, actionName: { _ in nil }
        )
        XCTAssertEqual(generic.items, [])
    }

    // MARK: - What a choice writes

    /// A button without a binding gets one, of what "+" records for it; the binding that
    /// did it goes (one button does it, as the title says).
    func testChoosingAButtonWithoutAnActionMovesItThere() throws {
        let old = binding(logi(.gesture), gestures)
        let copy = binding(4, SystemShortcut.copy.identifier, modifiers: UInt(CGEventFlags.maskAlternate.rawValue))
        let after = try XCTUnwrap(TriggerChoiceEdit.choosing(event(3), for: .gestureNavigation, in: [old, copy], mouse: .mxMaster3))
        XCTAssertEqual(after.count, 2)
        XCTAssertEqual(after[0], copy, "the others stay as they are")
        XCTAssertEqual(after[1].triggerEvent, event(3))
        XCTAssertEqual(after[1].systemShortcutName, gestures)
        XCTAssertTrue(after[1].isEnabled)
        XCTAssertFalse(after.contains { $0.id == old.id }, "the gesture button is Default again")
    }

    /// A button with another action keeps its binding (its id) and gets the action, as its
    /// row in Buttons does; the one that did it is chosen again: nothing changes.
    func testChoosingAButtonWithAnActionReplacesItAndTheChosenOneChangesNothing() throws {
        let back = binding(3, SystemShortcut.copy.identifier)
        let old = binding(4, ring)
        let after = try XCTUnwrap(TriggerChoiceEdit.choosing(event(3), for: .shortcutRing, in: [back, old], mouse: .mxMaster3))
        XCTAssertEqual(after.count, 1)
        XCTAssertEqual(after[0].id, back.id)
        XCTAssertEqual(after[0].systemShortcutName, ring)
        XCTAssertEqual(after[0].createdAt, back.createdAt)
        XCTAssertNil(TriggerChoiceEdit.choosing(event(4), for: .shortcutRing, in: [back, old], mouse: .mxMaster3))
    }

    /// The ring takes a key combination, recorded or stored; the gestures never take a key.
    func testAKeyOpensTheRingButNeverRunsTheGestures() throws {
        let control = UInt(CGEventFlags.maskControl.rawValue)
        let space = event(49, modifiers: control, type: .keyboard)
        XCTAssertNil(TriggerChoiceEdit.choosing(space, for: .gestureNavigation, in: [], mouse: .mxMaster3))
        let added = try XCTUnwrap(TriggerChoiceEdit.choosing(space, for: .shortcutRing, in: [], mouse: .mxMaster3))
        XCTAssertEqual(added.map(\.triggerEvent), [space])
        XCTAssertEqual(added.first?.systemShortcutName, ring)
        // A key that is a binding already gets the action in it.
        let stored = binding(49, SystemShortcut.copy.identifier, modifiers: control, type: .keyboard)
        let replaced = try XCTUnwrap(TriggerChoiceEdit.choosing(space, for: .shortcutRing, in: [stored], mouse: .mxMaster3))
        XCTAssertEqual(replaced.map(\.id), [stored.id])
        // A key that cannot run (no modifier, no F-key) is not taken.
        XCTAssertNil(TriggerChoiceEdit.choosing(event(49, type: .keyboard), for: .shortcutRing, in: [], mouse: .mxMaster3))
    }

    // MARK: - Undo

    /// Undo puts back exactly what the choice changed, by id; a change made meanwhile to
    /// another binding stays; Redo does it again.
    func testThePatchUndoesOnlyWhatTheChoiceChanged() throws {
        let back = binding(3, SystemShortcut.copy.identifier)
        let old = binding(logi(.gesture), gestures)
        let middle = binding(2, SystemShortcut.missionControl.identifier)
        let before = [old, back, middle]
        let after = try XCTUnwrap(TriggerChoiceEdit.choosing(event(3), for: .gestureNavigation, in: before, mouse: .mxMaster3))
        let patch = ButtonBindingsPatch(from: before, to: after)
        XCTAssertEqual(patch.removed.map(\.binding), [old])
        XCTAssertEqual(patch.changed.map(\.old), [back])
        XCTAssertTrue(patch.inserted.isEmpty)
        XCTAssertEqual(patch.inverse.applied(to: after), before)
        XCTAssertEqual(patch.applied(to: before), after)
        // Meanwhile the middle button got another action under Buttons: it keeps it.
        var meanwhile = after
        meanwhile[1] = binding(2, SystemShortcut.paste.identifier)
        let undone = patch.inverse.applied(to: meanwhile)
        XCTAssertEqual(undone.map(\.id), [old.id, back.id, meanwhile[1].id])
        XCTAssertEqual(undone[1], back)
        XCTAssertEqual(undone[2].systemShortcutName, SystemShortcut.paste.identifier)
    }

    // MARK: - In the panes

    /// The two panes and their choosers, made as the window makes them.
    private func gesturesPane(undo: UndoManager) -> GesturesPreferencesViewController {
        let pane = GesturesPreferencesViewController(isInteractiveAvailable: { true })
        pane.deviceSource = MouseGestureDeviceSource(support: { .none }, refresh: {})
        pane.paneUndoManager = undo
        _ = pane.view
        pane.triggerChooser.deviceSource = source()
        pane.reload()
        return pane
    }

    private func ringPane(undo: UndoManager) -> RingPreferencesViewController {
        let pane = RingPreferencesViewController()
        pane.paneUndoManager = undo
        _ = pane.view
        pane.triggerChooser?.deviceSource = source()
        pane.reload()
        return pane
    }

    private func undoManager() -> UndoManager {
        let undo = UndoManager()
        undo.groupsByEvent = false
        return undo
    }

    /// A click on an item, as one event: its Undo is one group.
    private func choose(_ identifier: NSUserInterfaceItemIdentifier, in pullDown: NSPopUpButton, _ undo: UndoManager) {
        undo.beginUndoGrouping()
        XCTAssertTrue(pullDown.chooseItemForTests(identifier), "\(identifier.rawValue) is offered")
        undo.endUndoGrouping()
    }

    /// The menu in the pane: the title item, "Your Mouse", the five buttons with what each
    /// does in grey (the plain title holds it all, for VoiceOver), "Record a Button…" and
    /// "Show in Buttons".
    func testTheGesturesMenuSaysWhatEachButtonDoesInGrey() throws {
        Options.shared.buttons.binding = [binding(3, SystemShortcut.copy.identifier)]
        let pane = gesturesPane(undo: undoManager())
        let items = try XCTUnwrap(pane.gestureButtonButton.menu?.items)
        // The Logitech buttons are named as Buttons names them; without an action what the
        // row says, "will be replaced" where what it does by itself is certain.
        let byDefault = { (part: ButtonsMousePart) in "\(ButtonTriggerNaming.title(for: self.recordedTrigger(part))) — Default" }
        XCTAssertEqual(items.map(\.title), [
            "Choose",
            "Your Mouse",
            "Middle button — Default (Middle Click), will be replaced",
            "\(ButtonTriggerNaming.title(for: recordedTrigger(.modeShift))) — Default (Switch Wheel Mode), will be replaced",
            "Forward button — Default (Forward), will be replaced",
            "Back button — \(SystemShortcut.copy.localizedName), will be replaced",
            byDefault(.gesture),
            "",
            "Record a Button…",
            "",
            "Show in Buttons",
        ])
        XCTAssertEqual(byDefault(.gesture), "Gesture button — Default")
        XCTAssertEqual(
            items[2...6].map(\.identifier),
            [ButtonsMousePart.middle, .modeShift, .forward, .back, .gesture].map { Optional(TriggerChooser.Identifier.item($0)) },
            "each row is its button"
        )
        XCTAssertTrue(items[7].isSeparatorItem)
        let back = items[5]
        XCTAssertEqual(back.identifier, TriggerChooser.Identifier.item(.back))
        let attributed = try XCTUnwrap(back.attributedTitle)
        let nameColour = attributed.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        let detailColour = attributed.attribute(.foregroundColor, at: attributed.length - 1, effectiveRange: nil) as? NSColor
        XCTAssertEqual(nameColour, .labelColor)
        XCTAssertEqual(detailColour, .secondaryLabelColor, "what it does now, in grey")
        XCTAssertFalse(items.contains { $0.state == .on }, "nothing does it yet")
    }

    /// Same in both panes: a choice writes the binding into Buttons, the row, the title
    /// and the picture show it at once and the folded sections open; Edit › Undo puts back
    /// what was there, Redo does it again.
    func testChoosingAButtonInEitherPaneWritesItShowsItAtOnceAndUndoes() throws {
        for rule in [ApplicationTriggerRule.gestureNavigation, .shortcutRing] {
            let back = binding(3, SystemShortcut.copy.identifier)
            Options.shared.buttons.binding = [back]
            let undo = undoManager()
            let gesturesController = rule == .gestureNavigation ? gesturesPane(undo: undo) : nil
            let ringController = rule == .shortcutRing ? ringPane(undo: undo) : nil
            let pullDown: TriggerChoicePullDown = try XCTUnwrap(gesturesController?.gestureButtonButton ?? ringController?.triggerButton)
            let explanation = { gesturesController?.gestureButtonRow.explanation ?? ringController?.triggerRow.explanation }
            let folded = { gesturesController?.foldingSections.allSatisfy(\.isCollapsible) }
            let picture = { gesturesController?.previewView.picture ?? ringController?.bindingSummary().picture }
            XCTAssertEqual(pullDown.shownTitle, "Choose", "\(rule)")
            XCTAssertNotEqual(folded(), false)

            choose(TriggerChooser.Identifier.item(.back), in: pullDown, undo)
            XCTAssertEqual(Options.shared.buttons.binding.map(\.id), [back.id], "the Back button's binding")
            XCTAssertEqual(Options.shared.buttons.binding.first?.systemShortcutName, rule.action.identifier)
            XCTAssertEqual(pullDown.shownTitle, "Back button")
            XCTAssertEqual(explanation(), rule == .shortcutRing ? Self.ringBothWays : Self.gesturesOne, "what to do, not the name again")
            XCTAssertNotEqual(folded(), true, "the sections open")
            XCTAssertEqual(picture(), TriggerPictureSource(event: event(3)), "the picture lights it at once")
            XCTAssertEqual(pullDown.menu?.item(withIdentifierForTests: TriggerChooser.Identifier.item(.back))?.state, .on)
            XCTAssertEqual(undo.undoActionName, rule == .shortcutRing ? "Change What Opens the Ring" : "Change Button to Hold")

            // Another button: it does it now, and the Back button has its action no more
            // (Default: its binding goes, as Default in Buttons takes it).
            choose(TriggerChooser.Identifier.item(.forward), in: pullDown, undo)
            XCTAssertEqual(Options.shared.buttons.binding.map(\.triggerEvent), [event(4)])
            XCTAssertEqual(pullDown.shownTitle, "Forward button")

            undo.undo()
            XCTAssertEqual(Options.shared.buttons.binding.map(\.id), [back.id])
            XCTAssertEqual(Options.shared.buttons.binding.first?.systemShortcutName, rule.action.identifier)
            XCTAssertEqual(pullDown.shownTitle, "Back button", "the pane follows the Undo")
            undo.undo()
            XCTAssertEqual(Options.shared.buttons.binding, [back], "as it was")
            XCTAssertEqual(pullDown.shownTitle, "Choose")
            XCTAssertNotEqual(folded(), false)
            undo.redo()
            XCTAssertEqual(Options.shared.buttons.binding.first?.systemShortcutName, rule.action.identifier)
            undo.redo()
            XCTAssertEqual(Options.shared.buttons.binding.map(\.triggerEvent), [event(4)])
            XCTAssertFalse(undo.canRedo)
        }
    }

    /// While two of Buttons' buttons do it, none can be chosen here: the menu offers "Show in
    /// Buttons", and in Gestures above it gestures of its own for each of them.
    func testWithTwoButtonsBothPanesOfferOnlyShowInButtons() throws {
        let undo = undoManager()
        Options.shared.buttons.binding = [binding(3, gestures), binding(4, gestures), binding(2, ring), binding(logi(.gesture), ring)]
        let gesturesController = gesturesPane(undo: undo)
        let ringController = ringPane(undo: undo)
        for pullDown in [gesturesController.gestureButtonButton, try XCTUnwrap(ringController.triggerButton)] {
            XCTAssertEqual(pullDown.shownTitle, "Multiple")
        }
        XCTAssertEqual(ringController.triggerButton.menu?.items.map(\.title), ["Multiple", "Show in Buttons"])
        XCTAssertEqual(gesturesController.gestureButtonButton.menu?.items.map(\.title), [
            "Multiple", "Own Gestures for Back button…", "Own Gestures for Forward button…", "", "Show in Buttons",
        ])
    }

    // MARK: - Gestures of a button's own

    private func ownGestures(up: SystemShortcut.Shortcut) -> ButtonGestures {
        var set = ButtonGestures(copying: .default)
        set.actions.up = GestureAction(up)
        return set
    }

    /// "Own Gestures for …" opens the sheet of that button; what "Done" hands over is stored
    /// in its binding, the pane says so at once, and Undo and Redo take it away and bring it
    /// back. A single button has the item while it has its own gestures.
    func testOwnGesturesForAButtonOpensItsSheetWithUndo() throws {
        let undo = undoManager()
        let bindings = [binding(3, gestures), binding(4, gestures)]
        Options.shared.buttons.binding = bindings
        let pane = gesturesPane(undo: undo)
        var sheets: [ButtonGesturesSheetViewController] = []
        pane.presentOwnGestures = { sheet, on in
            XCTAssertTrue(on === pane)
            sheets.append(sheet)
        }
        func ownItems() -> [NSMenuItem] {
            return pane.gestureButtonButton.menu?.items.filter { $0.title.hasPrefix("Own Gestures") } ?? []
        }
        XCTAssertEqual(ownItems().map(\.state), [.off, .off])
        let menu = try XCTUnwrap(pane.gestureButtonButton.menu)
        menu.performActionForItem(at: menu.index(of: ownItems()[1]))
        let sheet = try XCTUnwrap(sheets.first)
        _ = sheet.view
        XCTAssertEqual(sheet.titleLabel.stringValue, "Gestures for Forward button")
        XCTAssertNil(sheet.draft.result)
        XCTAssertEqual(Options.shared.buttons.binding, bindings)

        let set = ownGestures(up: SystemShortcut.copy)
        undo.beginUndoGrouping()
        sheet.onDone?(set)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.buttons.binding, [bindings[0], bindings[1].withGestures(set)])
        XCTAssertEqual(ownItems().map(\.state), [.off, .on])
        XCTAssertEqual(pane.gestureButtonRow.explanation, "Back button and Forward button. Forward button has its own gestures.")
        XCTAssertFalse(pane.directionsSection.isCollapsible, "Back button runs them")
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Change Own Gestures")
        undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding, bindings)
        XCTAssertEqual(ownItems().map(\.state), [.off, .off])
        undo.redo()
        XCTAssertEqual(Options.shared.buttons.binding.last?.gestures, set)
        // Handed over unchanged: no step.
        undo.removeAllActions()
        pane.triggerChooser.setOwnGestures(set, of: bindings[1].id)
        XCTAssertFalse(undo.canUndo)

        // Alone.
        Options.shared.buttons.binding = [bindings[0]]
        pane.reload()
        XCTAssertTrue(ownItems().isEmpty, "one button without its own: the pane's directions are its gestures")
        XCTAssertFalse(pane.directionsSection.isCollapsible)
        Options.shared.buttons.binding = [bindings[1].withGestures(set)]
        pane.reload()
        XCTAssertEqual(ownItems().map(\.title), ["Own Gestures for Forward button…"])
        XCTAssertTrue(pane.triggerChooser.menuModel.offersChoice, "another button can be chosen as ever")
        XCTAssertTrue(pane.directionsSection.isCollapsible, "no button runs the pane's directions")
    }

    /// Another button to hold: the gestures of the one before go to it, as what it does;
    /// Undo gives them back. The ring's triggers never have any.
    func testChoosingAnotherButtonTakesTheOwnGesturesAlong() throws {
        let set = ownGestures(up: SystemShortcut.copy)
        let before = [binding(3, gestures).withGestures(set), binding(4, "copy")]
        func after(_ code: UInt16) throws -> [ButtonBinding] {
            return try XCTUnwrap(TriggerChoiceEdit.choosing(event(code), for: .gestureNavigation, in: before, mouse: .mxMaster3))
        }
        let replaced = try after(4)
        XCTAssertEqual(replaced.map(\.id), [before[1].id], "Back button is \"Default\" again")
        XCTAssertEqual(replaced.first?.gestures, set)
        let added = try after(2)
        XCTAssertEqual(added.map(\.triggerEvent), [event(4), event(2)])
        XCTAssertEqual(added.last?.gestures, set)
        XCTAssertNil(try XCTUnwrap(TriggerChoiceEdit.choosing(event(2), for: .shortcutRing, in: before, mouse: .mxMaster3)).last?.gestures)

        let undo = undoManager()
        Options.shared.buttons.binding = before
        let pane = gesturesPane(undo: undo)
        choose(TriggerChooser.Identifier.item(.forward), in: pane.gestureButtonButton, undo)
        XCTAssertEqual(Options.shared.buttons.binding, replaced)
        XCTAssertEqual(pane.gestureButtonRow.explanation, "Hold it and move the mouse. It has its own gestures.")
        undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding, before)
    }

    /// The preview holds the button that runs the pane's gestures: one with its own comes
    /// last, whatever the order of the rows.
    func testThePictureIsOfAButtonThatRunsThePanesGestures() {
        let own = binding(3, gestures).withGestures(ownGestures(up: SystemShortcut.copy))
        func picture(_ general: [ButtonBinding]) -> RecordedEvent? {
            return TriggerPictureSource.make(rule: .gestureNavigation, general: general, onlyInApps: nil).event
        }
        XCTAssertEqual(picture([own, binding(4, gestures)]), event(4))
        XCTAssertEqual(picture([own, binding(4, "copy")]), event(3))
        XCTAssertEqual(picture([binding(4, gestures), own]), event(4))
    }

    /// With one button or key chosen the pull-down names it, and the line under it says
    /// what to do instead of the name again, in two lines at most; with two or more (the
    /// pull-down says "Multiple") the line names them. Regression: "Gesture button ⌄" over
    /// "Gesture button.", and "A key combination works too" under a key.
    func testWithOneTriggerTheLineSaysWhatToDoInTwoLines() throws {
        let font = PreferencesGroupedForm.explanationFont
        let twoLines = 2 * ceil(font.ascender - font.descender + font.leading) + 2
        func fits(_ row: PreferencesGroupRow, _ label: String) {
            let text = row.explanationLabel.stringValue
            let width = row.explanationLabel.frame.width
            XCTAssertGreaterThan(width, 100, label)
            let height = (text as NSString).boundingRect(
                with: NSSize(width: width, height: 1000), options: [.usesLineFragmentOrigin], attributes: [.font: font]
            ).height
            XCTAssertLessThanOrEqual(height, twoLines, "\(label): \(text) in \(width) pt")
        }
        let control = UInt(CGEventFlags.maskControl.rawValue)
        for (bindings, ringLine) in [
            ([binding(3, gestures), binding(3, ring, modifiers: control)], Self.ringBothWays),
            ([binding(3, gestures), binding(49, ring, modifiers: control, type: .keyboard)], Self.ringBothWays),
        ] {
            Options.shared.buttons.binding = bindings
            let gesturesController = gesturesPane(undo: undoManager())
            let ringController = ringPane(undo: undoManager())
            gesturesController.view.layoutSubtreeIfNeeded()
            ringController.view.layoutSubtreeIfNeeded()
            XCTAssertEqual(gesturesController.gestureButtonButton.shownTitle, "Back button")
            XCTAssertEqual(gesturesController.gestureButtonRow.explanation, Self.gesturesOne)
            fits(gesturesController.gestureButtonRow, "Gestures")
            XCTAssertEqual(ringController.triggerRow.explanation, ringLine)
            fits(ringController.triggerRow, "Shortcut Ring")
        }
        Options.shared.buttons.binding = [binding(3, gestures), binding(4, gestures), binding(3, ring, modifiers: control), binding(2, ring)]
        let two = gesturesPane(undo: undoManager())
        two.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(two.gestureButtonRow.explanation, "Back button and Forward button. The menu can give each its own gestures.")
        fits(two.gestureButtonRow, "Gestures, two buttons")
        XCTAssertEqual(ringPane(undo: undoManager()).triggerRow.explanation?.hasPrefix("⌃ Back button and Middle button."), true)
    }

    /// How many lines the row's explanation takes where it stands, by its height.
    private func explanationLines(of row: PreferencesGroupRow) -> Int {
        let font = PreferencesGroupedForm.explanationFont
        let line = ceil(font.ascender - font.descender + font.leading)
        let height = (row.explanationLabel.stringValue as NSString).boundingRect(
            with: NSSize(width: row.explanationLabel.frame.width, height: 1000),
            options: [.usesLineFragmentOrigin], attributes: [.font: font]
        ).height
        return Int((height / line).rounded())
    }

    /// The Shortcut Ring pane with one button that opens the ring, named `name`.
    private func ringPane(naming name: String) -> RingPreferencesViewController {
        let pane = ringPane(undo: undoManager())
        pane.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: [name]) }
        pane.reload()
        pane.view.layoutSubtreeIfNeeded()
        return pane
    }

    /// A long name in "Button or key" (the MX Vertical's "Pointer speed button", a button
    /// told where it is, one with modifier keys) stays whole, and the line beside it keeps
    /// to two lines: where both ways to use the ring have no room it says the first, and
    /// leaves out that a key combination works too where that has none either. The row is as tall as with a short name, so
    /// nothing under it moves. Regression: three lines beside every pull-down wider than
    /// 160 pt, and the room the row keeps for two lines was measured at three there.
    func testALongNameInTheRingsPullDownKeepsItsLineToTwoLines() throws {
        let short = ringPane(naming: "Back button")
        XCTAssertEqual(short.triggerRow.explanation, Self.ringBothWays, "beside a short name, all of it")
        XCTAssertEqual(explanationLines(of: short.triggerRow), 2)
        let height = short.triggerRow.frame.height
        XCTAssertGreaterThan(height, 0)
        let lines = { (text: String, width: CGFloat) in
            ApplicationPagePart.LineCount(width: width, font: PreferencesGroupedForm.explanationFont).of(text)
        }

        for name in [
            "Pointer speed button", "Gesture button (button 6)", "Thumb panel (button 5)", "Back button (Logitech)",
            "⌃⌥ Back button", "⌥ Mode shift button", "⌃⌥ Gesture button",
        ] {
            let pane = ringPane(naming: name)
            XCTAssertEqual(pane.triggerButton.shownTitle, name)
            XCTAssertNil(pane.triggerButton.toolTip, "\(name) is whole")
            XCTAssertLessThan(pane.triggerButton.frame.width, TriggerChoicePullDown.maxWidth, name)
            let room = pane.triggerRow.explanationLabel.preferredMaxLayoutWidth
            XCTAssertGreaterThan(room, 150, name)
            // Both ways where they have room in two lines, else what to do, with the word on
            // keys where that has.
            let line = [Self.ringBothWays, Self.ringOneButton].first { lines($0, room) <= 2 } ?? Self.ringOneKey
            XCTAssertEqual(pane.triggerRow.explanation, line, "\(name), \(room) pt")
            XCTAssertLessThanOrEqual(explanationLines(of: pane.triggerRow), 2, name)
            XCTAssertEqual(pane.triggerRow.frame.height, height, accuracy: 0.5, "\(name): the row is as tall as ever")
        }

        // A name no row has room for is cut short at its end, whole in the tooltip.
        let endless = "⌃⌥⇧⌘ Gesture button of the left hand (button 16)"
        let pane = ringPane(naming: endless)
        XCTAssertEqual(pane.triggerButton.shownTitle, endless)
        XCTAssertEqual(pane.triggerButton.frame.width, TriggerChoicePullDown.maxWidth, accuracy: 0.5)
        XCTAssertEqual(pane.triggerButton.toolTip, endless)
        XCTAssertEqual(pane.triggerRow.explanation, Self.ringOneKey)
        XCTAssertLessThanOrEqual(explanationLines(of: pane.triggerRow), 2)
        XCTAssertEqual(pane.triggerRow.frame.height, height, accuracy: 0.5)
        // Named anew, short: no tooltip stays behind.
        pane.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: ["Back button"]) }
        pane.reload()
        XCTAssertNil(pane.triggerButton.toolTip)
        XCTAssertEqual(pane.triggerRow.explanation, Self.ringBothWays)

        // The Gestures pane's pull-down is the same one: its short line has room beside
        // the widest.
        let gesturesController = gesturesPane(undo: undoManager())
        gesturesController.bindingSummary = {
            MouseGestureBindingSummary(hasGestureButton: true, hasLogitechGestureButton: false, buttonTitles: [endless])
        }
        gesturesController.reload()
        gesturesController.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(gesturesController.gestureButtonButton.frame.width, TriggerChoicePullDown.maxWidth, accuracy: 0.5)
        XCTAssertEqual(gesturesController.gestureButtonRow.explanation, Self.gesturesOne)
        XCTAssertLessThanOrEqual(explanationLines(of: gesturesController.gestureButtonRow), 2)
    }

    /// "Show in Buttons" says where it goes: the Buttons pane, or, while only an app's own
    /// button or key does it, that app's Buttons part ("Show in Notes › Buttons"), in both panes.
    func testTheShowItemSaysWhereItGoes() throws {
        let notes = ApplicationTriggers(applicationNames: ["Notes", "Safari"], triggerTitles: ["Back button"], path: "/System/Applications/Notes.app")
        let gesturesController = gesturesPane(undo: undoManager())
        let ringController = ringPane(undo: undoManager())
        let pullDowns = { [gesturesController.gestureButtonButton, ringController.triggerButton] as [NSPopUpButton?] }
        func showTitles() -> [String?] {
            return pullDowns().map { $0?.menu?.items.first { $0.identifier == TriggerChooser.Identifier.showInButtons }?.title }
        }
        XCTAssertEqual(showTitles(), ["Show in Buttons", "Show in Buttons"], "nothing does it yet: Buttons")

        gesturesController.bindingSummary = { MouseGestureBindingSummary(hasGestureButton: false, hasLogitechGestureButton: false, onlyInApps: notes) }
        ringController.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: [], onlyInApps: notes) }
        gesturesController.reload()
        ringController.reload()
        XCTAssertEqual(showTitles(), ["Show in Notes › Buttons", "Show in Notes › Buttons"], "the first app's Buttons part")
        var opened: [String] = []
        gesturesController.openApplicationButtons = { opened.append($0.applicationNames[0]) }
        ringController.openApplicationButtons = { opened.append($0.applicationNames[0]) }
        for pullDown in pullDowns() {
            XCTAssertEqual(pullDown?.chooseItemForTests(TriggerChooser.Identifier.showInButtons), true)
        }
        XCTAssertEqual(opened, ["Notes", "Notes"], "it goes where it says")

        gesturesController.bindingSummary = { MouseGestureBindingSummary(hasGestureButton: true, hasLogitechGestureButton: false, buttonTitles: ["Back button"]) }
        ringController.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: ["Back button"]) }
        gesturesController.reload()
        ringController.reload()
        XCTAssertEqual(showTitles(), ["Show in Buttons", "Show in Buttons"], "a button of Buttons does it")
    }

    /// "Record a Button or Key…" in the Shortcut Ring pane: the recorder opens at the
    /// pull-down; a key combination pressed opens the ring from then on.
    func testRecordAButtonOrKeyInTheRingPaneTakesAKey() throws {
        let undo = undoManager()
        let pane = ringPane(undo: undo)
        let chooser = try XCTUnwrap(pane.triggerChooser)
        var anchors: [NSView] = []
        let recording = expectation(description: "the recorder starts")
        chooser.startRecording = {
            anchors.append($0)
            recording.fulfill()
        }
        XCTAssertEqual(pane.triggerButton.menu?.item(withIdentifierForTests: TriggerChooser.Identifier.record)?.title, "Record a Button or Key…")
        XCTAssertTrue(pane.triggerButton.chooseItemForTests(TriggerChooser.Identifier.record))
        wait(for: [recording], timeout: 5)
        XCTAssertTrue(anchors.first === pane.triggerButton, "in place")

        let recorder = KeyRecorder()
        let key = InputEvent(type: .keyboard, code: 49, modifiers: [.maskControl, .maskAlternate], phase: .down, source: .hidPP, device: nil)
        XCTAssertNil(chooser.waitingHint(recorder, mode: .combination), "the recorder's own: a button or a key")
        chooser.onRecordingStarted(recorder)
        XCTAssertTrue(chooser.validateRecordedEvent(recorder, event: key))
        chooser.onEventRecorded(recorder, didRecordEvent: key, isDuplicate: false)
        undo.beginUndoGrouping()
        chooser.onRecordingStopped(recorder, didRecord: true)
        undo.endUndoGrouping()
        let stored = try XCTUnwrap(Options.shared.buttons.binding.first)
        XCTAssertEqual(stored.triggerEvent.type, .keyboard)
        XCTAssertEqual(stored.systemShortcutName, ring)
        XCTAssertEqual(pane.triggerRow.explanation, Self.ringBothWays, "a key opens it: no word on keys")
        undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding, [])
    }

    /// "Record a Button…" that catches a button with another action replaces that action,
    /// as choosing it in the menu ("will be replaced") does, and Edit › Undo gives it back
    /// (owner, Q9).
    func testRecordingAButtonWithAnActionReplacesItAndUndoGivesItBack() throws {
        let back = binding(3, SystemShortcut.copy.identifier)
        Options.shared.buttons.binding = [back]
        let undo = undoManager()
        let pane = gesturesPane(undo: undo)
        let chooser = pane.triggerChooser!
        let recorder = KeyRecorder()
        let press = InputEvent(type: .mouse, code: 3, modifiers: [], phase: .down, source: .hidPP, device: nil)
        chooser.onRecordingStarted(recorder)
        XCTAssertTrue(chooser.validateRecordedEvent(recorder, event: press), "not refused as a duplicate")
        chooser.onEventRecorded(recorder, didRecordEvent: press, isDuplicate: false)
        undo.beginUndoGrouping()
        chooser.onRecordingStopped(recorder, didRecord: true)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.buttons.binding.map(\.id), [back.id], "its binding keeps its id")
        XCTAssertEqual(Options.shared.buttons.binding.first?.systemShortcutName, gestures)
        XCTAssertEqual(undo.undoActionName, "Change Button to Hold")
        undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding, [back], "Copy is back")
    }

    /// What "Record a Button…" says while its popover shows the caught button: what the
    /// button loses, in the menu's words ("Replaces: Copy", "Replaces: Default (Back)");
    /// nothing for the one that does it already, one whose effect is not certain, a key
    /// that has no action, and a key the gestures refuse.
    func testTheRecorderSaysWhatTheCaughtButtonLoses() throws {
        let copy = binding(3, SystemShortcut.copy.identifier)
        let doing = binding(logi(.gesture), gestures)
        let key = binding(40, SystemShortcut.paste.identifier, modifiers: UInt(CGEventFlags.maskControl.rawValue), type: .keyboard)
        let bindings = [copy, doing, key]
        func replaced(_ trigger: RecordedEvent, _ rule: ApplicationTriggerRule = .gestureNavigation) -> String? {
            return TriggerChoiceMenu.replaced(
                by: trigger, rule: rule, bindings: bindings, mouse: .mxMaster3,
                actionName: { ActionDisplayResolver().actionName(of: $0) }
            )
        }
        XCTAssertEqual(replaced(event(3)), "Copy")
        XCTAssertEqual(replaced(event(4)), "Default (Forward)", "what Forward does by itself")
        XCTAssertEqual(replaced(event(2)), "Default (Middle Click)")
        XCTAssertEqual(replaced(event(logi(.modeShift))), "Default (Switch Wheel Mode)")
        XCTAssertNil(replaced(event(logi(.gesture))), "it does it already")
        XCTAssertNil(replaced(event(6)), "a numbered button: nothing certain")
        XCTAssertNil(replaced(event(4, modifiers: UInt(CGEventFlags.maskAlternate.rawValue))), "⌥ Forward: nothing certain")
        let controlK = event(40, modifiers: UInt(CGEventFlags.maskControl.rawValue), type: .keyboard)
        XCTAssertNil(replaced(controlK), "the gestures take no key")
        XCTAssertEqual(replaced(controlK, .shortcutRing), "Paste")
        XCTAssertNil(replaced(event(41, modifiers: UInt(CGEventFlags.maskControl.rawValue), type: .keyboard), .shortcutRing))

        // The menu's items say the same, with "will be replaced".
        let model = menu(.gestureNavigation, titles: ["Gesture button"], bindings: bindings)
        let forward = try XCTUnwrap(model.items.first { $0.part == .forward })
        XCTAssertNil(forward.action)
        XCTAssertEqual(forward.defaultEffect, .forward)
        XCTAssertEqual(forward.shownAction, "Default (Forward)")
        XCTAssertTrue(forward.replacesAction)
        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.part == .gesture }).replacesAction)

        // The chooser's words, and the recorder's hook.
        Options.shared.buttons.binding = bindings
        let pane = gesturesPane(undo: undoManager())
        let chooser = try XCTUnwrap(pane.triggerChooser)
        XCTAssertEqual(chooser.replacedNote(for: event(3)), "Replaces: Copy")
        XCTAssertEqual(chooser.replacedNote(for: event(4)), "Replaces: Default (Forward)")
        XCTAssertNil(chooser.replacedNote(for: event(logi(.gesture))))
        let press = InputEvent(type: .mouse, code: 3, modifiers: [], phase: .down, source: .hidPP, device: nil)
        XCTAssertEqual(chooser.recordedNote(KeyRecorder(), event: press), "Replaces: Copy")
    }

    /// The menu and the recorder say what a press really does (round 2 fix Y1, Y2): a
    /// button Scrollio catches for another binding reads "No Action" and loses nothing; ⌥
    /// Back while Back runs Mission Control loses Mission Control; a Logitech key under
    /// Scrolling › While you hold a key catches its button, a standard one only listens.
    func testTheChooserSaysWhatAPressReallyDoes() throws {
        let control = UInt(CGEventFlags.maskControl.rawValue)
        let option = UInt(CGEventFlags.maskAlternate.rawValue)
        let resolve: (ButtonBinding) -> String? = { ActionDisplayResolver().actionName(of: $0) }
        func items(_ bindings: [ButtonBinding], holdKeys: [ScrollHotkey] = []) -> [ButtonsMousePart: TriggerChoiceMenu.Item] {
            let model = TriggerChoiceMenu.make(
                rule: .shortcutRing, triggerTitles: [], bindings: bindings, mouse: .mxMaster3,
                recordedTrigger: recordedTrigger, actionName: resolve, holdKeys: holdKeys
            )
            return Dictionary(uniqueKeysWithValues: model.items.map { ($0.part, $0) })
        }
        func replaced(_ trigger: RecordedEvent, _ bindings: [ButtonBinding], holdKeys: [ScrollHotkey] = []) -> String? {
            return TriggerChoiceMenu.replaced(
                by: trigger, rule: .shortcutRing, bindings: bindings, mouse: .mxMaster3, actionName: resolve, holdKeys: holdKeys
            )
        }

        let caughtForControl = [binding(logi(.gesture), SystemShortcut.copy.identifier, modifiers: control)]
        let gesture = try XCTUnwrap(items(caughtForControl)[.gesture])
        XCTAssertEqual(gesture.shownAction, "No Action")
        XCTAssertFalse(gesture.replacesAction, "a press does nothing: nothing is lost")
        XCTAssertNil(replaced(event(logi(.gesture)), caughtForControl))

        let missionControl = [binding(3, SystemShortcut.missionControl.identifier)]
        XCTAssertEqual(replaced(event(3, modifiers: option), missionControl), "Mission Control", "⌥ Back runs it now")

        let logitechKey = [ScrollHotkey(type: .mouse, code: logi(.back))]
        let caughtBack = try XCTUnwrap(items([], holdKeys: logitechKey)[.back])
        XCTAssertEqual(caughtBack.shownAction, "No Action")
        XCTAssertFalse(caughtBack.replacesAction)
        XCTAssertNil(replaced(event(3), [], holdKeys: logitechKey))

        let standardKey = [ScrollHotkey(type: .mouse, code: 3)]
        let back = try XCTUnwrap(items([], holdKeys: standardKey)[.back])
        XCTAssertEqual(back.shownAction, "Default (Back)")
        XCTAssertTrue(back.replacesAction)
        XCTAssertEqual(replaced(event(3), [], holdKeys: standardKey), "Default (Back)")
    }

    /// The recorder shows its delegate's note under the press it recorded, where the line
    /// is otherwise empty, and holds it as long as a refusal; a delegate without one leaves
    /// the line empty as before. A recorder that taps nothing and a popover never shown.
    func testTheRecorderShowsTheNoteUnderTheRecordedPress() throws {
        final class Tap: KeyRecordingTap {
            func stop() {}
        }
        final class Popover: KeyPopover {
            override func show(at sourceView: NSView, waitingHint: String) {
                announce = { _ in }
                testingPrepareContent(waitingHint: waitingHint)
            }
        }
        final class Noting: KeyRecorderDelegate {
            var note: String?
            var stopped = false
            func onEventRecorded(_ recorder: KeyRecorder, didRecordEvent event: InputEvent, isDuplicate: Bool) {}
            func onRecordingStopped(_ recorder: KeyRecorder, didRecord: Bool) { stopped = true }
            func recordedNote(_ recorder: KeyRecorder, event: InputEvent) -> String? { return note }
        }
        func record(note: String?) throws -> (Popover, Noting) {
            let recorder = KeyRecorder()
            let delegate = Noting()
            delegate.note = note
            let popover = Popover()
            recorder.delegate = delegate
            recorder.makePopover = { popover }
            recorder.makeEventTap = { _, _ in Tap() }
            recorder.startRecording(from: NSView(frame: NSRect(x: 0, y: 0, width: 24, height: 22)), mode: .combination)
            addTeardownBlock {
                recorder.stopRecording()
                RunLoop.main.run(until: Date().addingTimeInterval(KeyRecorder.restartDelay + 0.1))
            }
            let press = InputEvent(type: .mouse, code: 3, modifiers: [], phase: .down, source: .hidPP, device: nil)
            NotificationCenter.default.post(name: KeyRecorder.FINISH_NOTI_NAME, object: press)
            return (popover, delegate)
        }
        let (noted, noting) = try record(note: "Replaces: Copy")
        XCTAssertEqual(noted.testingHintText, "Replaces: Copy")
        XCTAssertTrue(noted.testingHintIsVisible)
        // Still there after the usual moment of a recorded press, gone with the popover.
        RunLoop.main.run(until: Date().addingTimeInterval(KeyRecorder.recordingFeedbackDelay(isDuplicate: false) + 0.05))
        XCTAssertFalse(noting.stopped, "a note is read as long as a refusal")
        RunLoop.main.run(until: Date().addingTimeInterval(
            KeyRecorder.recordingFeedbackDelay(isDuplicate: true) - KeyRecorder.recordingFeedbackDelay(isDuplicate: false) + 0.1
        ))
        XCTAssertTrue(noting.stopped)

        let (plain, _) = try record(note: nil)
        XCTAssertFalse(plain.testingHintIsVisible, "a recorded press leaves the line empty")
    }

    /// A recording that is closed without a press (Esc, the pane went away) chooses nothing.
    func testARecordingThatCaughtNothingChoosesNothing() throws {
        let pane = ringPane(undo: undoManager())
        let chooser = try XCTUnwrap(pane.triggerChooser)
        let recorder = KeyRecorder()
        chooser.onRecordingStarted(recorder)
        XCTAssertTrue(chooser.isRecorderOpen)
        chooser.onRecordingStopped(recorder, didRecord: false)
        XCTAssertFalse(chooser.isRecorderOpen)
        XCTAssertEqual(Options.shared.buttons.binding, [])
    }
}

private extension NSMenu {
    func item(withIdentifierForTests identifier: NSUserInterfaceItemIdentifier) -> NSMenuItem? {
        return items.first { $0.identifier == identifier }
    }
}
