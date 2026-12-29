//
//  ShortcutRingCardTests.swift
//  ScrollioTests
//
//  The ring's card in Settings (`ShortcutRingCardView`): the one place where the ring is
//  edited. A place opens beside the ring and closes again, by pointer, keyboard and
//  VoiceOver; dragging swaps; the colors paint one place or all of them; nothing ever
//  changes its height. Its pictures, light and dark.
//

import XCTest
@testable import Scrollio_Debug

final class ShortcutRingCardTests: XCTestCase {

    private var savedRing = ShortcutRingSettings.default
    private static let keys = "custom::4:1179648"
    private static let blue = ShortcutRingColor(red: 0x2F, green: 0x7B, blue: 0xFF)

    override func setUp() {
        super.setUp()
        savedRing = Options.shared.ring
        Options.shared.ring = .default
    }

    override func tearDown() {
        Options.shared.ring = savedRing
        super.tearDown()
    }

    private func makePane() -> (RingPreferencesViewController, UndoManager, NSWindow) {
        let pane = RingPreferencesViewController()
        pane.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: ["Gesture button"]) }
        pane.mouseSource = { .mxMaster3 }
        let undo = UndoManager()
        undo.groupsByEvent = false
        pane.paneUndoManager = undo
        _ = pane.view
        pane.cardView.prefersReducedMotion = { true }
        // (Every color of the panel is stored at once; one test looks at the wait.)
        pane.colorPanel.after = { _, block in block() }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 700), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentViewController = pane
        window.contentView?.layoutSubtreeIfNeeded()
        addTeardownBlock { window.close() }
        return (pane, undo, window)
    }

    private func step(_ undo: UndoManager, _ body: () throws -> Void) rethrows {
        undo.beginUndoGrouping()
        try body()
        undo.endUndoGrouping()
    }

    private func mouse(_ type: NSEvent.EventType, at point: NSPoint, in view: NSView) throws -> NSEvent {
        return try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    private func key(_ code: UInt16, in window: NSWindow) throws -> NSEvent {
        return try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
        ))
    }

    private func middle(_ place: Int) -> NSPoint {
        return RingEditorStageView.middle(ofPlace: place)
    }

    private func click(_ place: Int, on stage: RingEditorStageView) throws {
        stage.mouseDown(with: try mouse(.leftMouseDown, at: middle(place), in: stage))
        stage.mouseUp(with: try mouse(.leftMouseUp, at: middle(place), in: stage))
    }

    // MARK: Opening and closing

    /// A click on a drop opens its place, one on another switches, the same drop, "Done" and
    /// Esc close; the middle and beside the ring is no place.
    func testAClickOpensAPlaceAndClosesIt() throws {
        let (pane, _, _) = makePane()
        let stage = pane.cardView.stage
        XCTAssertTrue(pane.cardView.editor.isHiddenOrHasHiddenAncestor)
        try click(1, on: stage)
        XCTAssertEqual(pane.editedPlace, 1)
        XCTAssertEqual(pane.editor.titleLabel.stringValue, "Top right")
        XCTAssertFalse(pane.editor.isHiddenOrHasHiddenAncestor)
        XCTAssertEqual(stage.litPlaces, [1])
        try click(5, on: stage)
        XCTAssertEqual(pane.editedPlace, 5)
        XCTAssertEqual(pane.editor.titleLabel.stringValue, "Bottom left")
        try click(5, on: stage)
        XCTAssertNil(pane.editedPlace)
        XCTAssertTrue(pane.editor.isHiddenOrHasHiddenAncestor)

        try click(2, on: stage)
        pane.editor.doneButton.performClick(nil)
        XCTAssertNil(pane.editedPlace)
        try click(2, on: stage)
        pane.cancelOperation(nil)
        XCTAssertNil(pane.editedPlace)

        XCTAssertNil(stage.place(at: NSPoint(x: RingEditorStageView.side / 2, y: RingEditorStageView.side / 2)))
        XCTAssertNil(stage.place(at: NSPoint(x: 1, y: 1)))
        pane.cardView.labels[7].onPress?()
        XCTAssertEqual(pane.editedPlace, 7, "its name is the drop's too")
    }

    /// Every drop is an element: its place, what it holds, and a press; the arrows go round,
    /// Return and Space open, and while a place is open an arrow opens the next one.
    func testTheDropsAreElementsForTheKeyboardAndVoiceOver() throws {
        Options.shared.ring[3] = .empty
        let (pane, _, window) = makePane()
        let drops = pane.cardView.stage.drops
        XCTAssertEqual(drops.map { $0.accessibilityLabel() }, [
            "Top", "Top right", "Right", "Bottom right", "Bottom", "Bottom left", "Left", "Top left",
        ])
        XCTAssertTrue(drops.allSatisfy { $0.isAccessibilityElement() && $0.accessibilityRole() == .button })
        XCTAssertEqual(drops[0].accessibilityValue() as? String, "Mission Control")
        XCTAssertEqual(drops[3].accessibilityValue() as? String, "No Action")
        XCTAssertEqual(pane.cardView.labels[3].stringValue, "Add…")
        XCTAssertFalse(pane.cardView.labels[0].cell?.isAccessibilityElement() ?? true, "the drop says it already")
        XCTAssertEqual(drops[0].accessibilityFrame().width, drops[0].circle.width, accuracy: 0.5)
        XCTAssertTrue(drops[4].accessibilityPerformPress())
        XCTAssertEqual(pane.editedPlace, 4)
        pane.close(animated: false)

        XCTAssertEqual(drops.filter(\.isTabStop).map(\.place), [4], "Tab stops at the ring once")
        pane.cardView.stage.focus(7)
        window.firstResponder?.keyDown(with: try key(124, in: window))
        XCTAssertTrue(window.firstResponder === drops[0], "round, clockwise")
        window.firstResponder?.keyDown(with: try key(123, in: window))
        XCTAssertTrue(window.firstResponder === drops[7])
        window.firstResponder?.keyDown(with: try key(36, in: window))
        XCTAssertEqual(pane.editedPlace, 7)
        window.firstResponder?.keyDown(with: try key(126, in: window))
        XCTAssertEqual(pane.editedPlace, 6)
        XCTAssertTrue(window.firstResponder === drops[6])
    }

    /// Dragging a drop onto another swaps the two, their colors too; let go anywhere else,
    /// everything stays. A short movement is a click.
    func testDraggingADropOntoAnotherSwapsThem() throws {
        Options.shared.ring[1] = Options.shared.ring[1].colored(Self.blue)
        let (pane, undo, _) = makePane()
        let stage = pane.cardView.stage
        let before = Options.shared.ring
        func drag(_ from: Int, to point: NSPoint) throws {
            stage.mouseDown(with: try mouse(.leftMouseDown, at: middle(from), in: stage))
            stage.mouseDragged(with: try mouse(.leftMouseDragged, at: NSPoint(x: middle(from).x + 8, y: middle(from).y), in: stage))
            stage.mouseDragged(with: try mouse(.leftMouseDragged, at: point, in: stage))
        }
        try drag(1, to: middle(4))
        XCTAssertEqual(stage.dragged, 1)
        XCTAssertEqual(stage.target, 4)
        XCTAssertTrue(stage.drops[4].isDropTarget)
        try step(undo) { stage.mouseUp(with: try mouse(.leftMouseUp, at: middle(4), in: stage)) }
        XCTAssertNil(stage.dragged)
        XCTAssertEqual(Options.shared.ring[4], before[1])
        XCTAssertEqual(Options.shared.ring[1], before[4])
        XCTAssertNil(pane.editedPlace, "a drag opens nothing")
        undo.undo()
        XCTAssertEqual(Options.shared.ring, before)

        try drag(1, to: NSPoint(x: RingEditorStageView.side / 2, y: RingEditorStageView.side / 2))
        XCTAssertNil(stage.target)
        stage.mouseUp(with: try mouse(.leftMouseUp, at: NSPoint(x: 108, y: 108), in: stage))
        XCTAssertEqual(Options.shared.ring, before)

        // The open place stays open where it went.
        pane.open(1, animated: false)
        try step(undo) { pane.swapPlace(1, with: 2) }
        XCTAssertEqual(pane.editedPlace, 2)
        XCTAssertEqual(pane.editor.color, Self.blue)
    }

    // MARK: The fields

    /// Only what the action needs: nothing under a listed action but its color, the keys, the
    /// name and the icons of a key combination, the file, the address, the shortcut; and the
    /// pull-down says the kind where a field says the rest.
    func testTheFieldsAreWhatTheActionNeeds() throws {
        let label = try XCTUnwrap(ShortcutLabel(name: "Lasso", icon: .symbol("lasso")))
        var ring = ShortcutRingSettings.default
        ring[1] = ShortcutRingPlace(action: Self.keys, label: label)
        ring[2] = .empty
        ring[3] = ShortcutRingPlace(openTarget: OpenTargetPayload(
            path: "/System/Applications/Calculator.app", bundleID: "com.apple.calculator", arguments: "", kind: .application
        ))
        ring[4] = ShortcutRingPlace(openTarget: .address(try XCTUnwrap(URL(string: "https://example.com"))))
        ring[5] = ShortcutRingPlace(openTarget: .shortcut(named: "Resize Images"))
        Options.shared.ring = ring
        let (pane, _, _) = makePane()
        let editor = pane.editor
        func shown(_ place: Int) -> (RingPlaceEditorView.Fields, String?) {
            pane.open(place, animated: false)
            return (editor.fields, editor.pullDown.menu?.items.first?.title)
        }
        XCTAssertTrue(shown(0) == (.listed, "Mission Control"))
        XCTAssertNotNil(editor.pullDown.menu?.items.first?.image)
        XCTAssertFalse(editor.plainColorRow.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(shown(1) == (.keys, "Keyboard Shortcut"))
        XCTAssertEqual(editor.labelEditor.keysField.content, .keys("⇧⌘H"))
        XCTAssertEqual(editor.labelEditor.nameField.stringValue, "Lasso")
        XCTAssertEqual(editor.labelEditor.iconChooser.icon, .symbol("lasso"))
        XCTAssertFalse(editor.labelEditor.iconChooser.isHiddenOrHasHiddenAncestor, "always in sight")
        XCTAssertFalse(editor.keysColorRow.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(editor.plainColorRow.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(shown(2) == (.empty, "No Action"))
        XCTAssertTrue(editor.plainColorRow.isHiddenOrHasHiddenAncestor)
        XCTAssertFalse(editor.emptyNote.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(shown(3) == (.file, "Open App or File"))
        XCTAssertEqual(editor.opensField.content, .keys("Calculator"))
        XCTAssertTrue(shown(4) == (.address, "Open Web Address"))
        XCTAssertEqual(editor.addressField.stringValue, "https://example.com")
        XCTAssertTrue(shown(5) == (.shortcut, "Run Shortcut"))
        XCTAssertEqual(editor.runsField.content, .keys("Resize Images"))

        // Another action keeps the place's color.
        pane.open(1, animated: false)
        pane.paintPlace(Self.blue)
        editor.pullDown.onShortcutSelected?(SystemShortcut.copy)
        XCTAssertEqual(Options.shared.ring[1], ShortcutRingPlace(SystemShortcut.copy).colored(Self.blue))
        XCTAssertEqual(editor.fields, .listed)
    }

    /// A name is stored when its field is left or the place closes, an icon at once; each is
    /// one step to undo. What is typed goes to the place it was typed for.
    func testTheNameAndTheIconAreStoredAndUndone() throws {
        Options.shared.ring[1] = ShortcutRingPlace(action: Self.keys)
        let (pane, undo, _) = makePane()
        pane.open(1, animated: false)
        let fields = pane.editor.labelEditor
        step(undo) {
            fields.iconChooser.search("lasso")
            fields.iconChooser.chooseMarked()
        }
        XCTAssertEqual(Options.shared.ring[1].label, ShortcutLabel(name: nil, icon: .symbol("lasso")))
        fields.nameField.stringValue = "Lasso"
        step(undo) { pane.open(2, animated: false) }
        XCTAssertEqual(Options.shared.ring[1].label, ShortcutLabel(name: "Lasso", icon: .symbol("lasso")))
        XCTAssertEqual(Options.shared.ring[2], ShortcutRingSettings.default[2])
        XCTAssertEqual(pane.cardView.labels[1].stringValue, "Lasso")
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Rename")
        undo.undo()
        XCTAssertEqual(Options.shared.ring[1].label, ShortcutLabel(name: nil, icon: .symbol("lasso")))
        XCTAssertEqual(pane.editedPlace, 1, "the place that changed is the open one")
        undo.undo()
        XCTAssertNil(Options.shared.ring[1].label)
    }

    /// While keys are recorded beside the ring the recording ends as soon as the window loses
    /// the keyboard: it swallows every key of the Mac, and these fields do not close.
    func testARecordingInTheFieldsEndsWithTheWindowsKeyboard() throws {
        let (pane, _, window) = makePane()
        pane.open(1, animated: false)
        let inline = try XCTUnwrap(pane.editor.pullDown.inlineKeys as? InlineKeyPopover)
        inline.announce = { _ in }
        var ended = 0
        inline.onEndRecording = { ended += 1 }
        inline.show(at: pane.editor.pullDown, waitingHint: "")
        XCTAssertEqual(pane.editor.fields, .keys)
        XCTAssertTrue(pane.editor.labelEditor.isRecording)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: NSWindow())
        XCTAssertEqual(ended, 0, "another window's")
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        XCTAssertEqual(ended, 1)
        inline.hide()
        XCTAssertEqual(pane.editor.fields, .listed, "nothing was caught: the place is as it was")
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        XCTAssertEqual(ended, 1, "nothing listens any more")
    }

    /// What fades while a place is open takes no click: the row that paints the whole ring
    /// lies under the fields. And whatever ends in the fields, Esc still closes the place: the
    /// keyboard is never left with the window alone.
    func testNothingUnderTheFieldsTakesAClickAndEscAlwaysCloses() throws {
        let (pane, _, window) = makePane()
        let card = try XCTUnwrap(pane.cardView)
        func hit(_ view: NSView) -> NSView? {
            let middle = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: card.superview)
            return card.hitTest(middle)
        }
        XCTAssertTrue(hit(card.colorRow.dots[2]) === card.colorRow.dots[2])
        for reducesMotion in [true, false] {
            card.prefersReducedMotion = { reducesMotion }
            pane.open(3)
            for dot in card.colorRow.dots {
                XCTAssertFalse(hit(dot) is ShortcutRingColorDot, "\(dot.kind), motion \(!reducesMotion)")
            }
            // (The slide ends: 0.3 s.)
            RunLoop.main.run(until: Date().addingTimeInterval(reducesMotion ? 0 : 0.6))
            for dot in card.colorRow.dots {
                XCTAssertFalse(hit(dot) is ShortcutRingColorDot, "\(dot.kind), after the slide")
            }
            pane.close()
            RunLoop.main.run(until: Date().addingTimeInterval(reducesMotion ? 0 : 0.6))
            XCTAssertTrue(hit(card.colorRow.dots[2]) === card.colorRow.dots[2], "motion \(!reducesMotion)")
        }

        card.prefersReducedMotion = { true }
        pane.open(3)
        let inline = try XCTUnwrap(pane.editor.pullDown.inlineKeys)
        inline.announce = { _ in }
        inline.show(at: pane.editor.pullDown, waitingHint: "")
        inline.hide()
        XCTAssertTrue(window.firstResponder === card.stage.drops[3], "not the window")
    }

    // MARK: Colors

    /// The row under the ring paints every place in one step, and Undo brings back each
    /// place's own color; the row beside a place paints that one. The row shows what all
    /// places agree on.
    func testTheRowsOfColorsPaintTheRingOrOnePlace() throws {
        let (pane, undo, _) = makePane()
        let row = pane.cardView.colorRow
        func dot(_ kind: ShortcutRingColorDot.Kind, _ row: ShortcutRingColorRow) throws -> ShortcutRingColorDot {
            return try XCTUnwrap(row.dots.first { $0.kind == kind })
        }
        XCTAssertEqual(row.dots.count, 11)
        XCTAssertTrue(try dot(.none, row).isChosen)
        pane.open(5, animated: false)
        XCTAssertEqual(pane.editor.plainColorRow.dots.count, 10, "no color for each beside one place")
        try step(undo) { try dot(.color(Self.blue), pane.editor.plainColorRow).performClick(nil) }
        XCTAssertEqual(Options.shared.ring.places.map(\.color), [nil, nil, nil, nil, nil, Self.blue, nil, nil])
        XCTAssertTrue(try dot(.color(Self.blue), pane.editor.plainColorRow).isChosen)
        XCTAssertTrue(row.dots.allSatisfy { !$0.isChosen }, "the places do not agree")
        XCTAssertEqual(pane.face.places[5].color, Self.blue.nsColor)

        let purple = ShortcutRingColor.offered[1].color
        try step(undo) { try dot(.color(purple), row).performClick(nil) }
        XCTAssertTrue(Options.shared.ring.places.allSatisfy { $0.color == purple })
        XCTAssertTrue(try dot(.color(purple), row).isChosen)
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Change Color")
        undo.undo()
        XCTAssertEqual(Options.shared.ring.places.map(\.color), [nil, nil, nil, nil, nil, Self.blue, nil, nil])
        try step(undo) { try dot(.each, row).performClick(nil) }
        XCTAssertEqual(Options.shared.ring.places.map(\.color), ShortcutRingColor.offered.map(\.color))
        XCTAssertTrue(try dot(.each, row).isChosen)
        try step(undo) { try dot(.none, row).performClick(nil) }
        XCTAssertEqual(Options.shared.ring, .default)
        XCTAssertFalse(pane.resetToDefaultsButton.isEnabled)
    }

    /// "Other Color…": all the colors the panel goes through are one step, and end with the
    /// place that is open.
    func testOtherColorIsOneStep() throws {
        let (pane, undo, _) = makePane()
        var opened: [NSColor?] = []
        pane.colorPanel.open = { color, _ in opened.append(color) }
        pane.open(0, animated: false)
        try XCTUnwrap(pane.editor.plainColorRow.dots.last).performClick(nil)
        XCTAssertEqual(opened.count, 1)
        step(undo) { pane.colorPanel.take(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)) }
        pane.colorPanel.take(NSColor(srgbRed: 0, green: 0.2, blue: 0, alpha: 0.5))
        let last = ShortcutRingColor(red: 0, green: 51, blue: 0)
        XCTAssertEqual(Options.shared.ring[0].color, last)
        XCTAssertEqual(pane.editor.plainColorRow.dots.last?.otherColor, last)
        XCTAssertEqual(pane.editor.plainColorRow.dots.last?.isChosen, true)
        undo.undo()
        XCTAssertNil(Options.shared.ring[0].color)
        XCTAssertFalse(undo.canUndo)
        // The panel is still up: what it brings after the Undo is a step of its own.
        step(undo) { pane.colorPanel.take(NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)) }
        undo.undo()
        XCTAssertNil(Options.shared.ring[0].color)
        pane.close(animated: false)
        pane.colorPanel.take(.red)
        XCTAssertNil(Options.shared.ring[0].color, "the panel changes nothing once the place is closed")
    }

    /// "Other Color…" of the whole ring, for which no place is open, ends when the pane is
    /// left or reset, as one place's does: nothing goes on painting unseen.
    func testOtherColorOfTheWholeRingEndsWithThePane() throws {
        let (pane, undo, _) = makePane()
        pane.colorPanel.open = { _, _ in }
        let other = try XCTUnwrap(pane.cardView.colorRow.dots.last)
        let leaves: [(String, () -> Void)] = [
            ("left", { pane.viewDidDisappear() }), ("ended", { pane.endEditing() }),
            ("reset", { self.step(undo) { pane.resetToDefaultsButton.performClick(nil) } }),
            ("another place opened", { pane.open(2, animated: false) }),
        ]
        for (name, leave) in leaves {
            other.performClick(nil)
            step(undo) { pane.colorPanel.take(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)) }
            XCTAssertEqual(Options.shared.ring[7].color, ShortcutRingColor(red: 255, green: 0, blue: 0), name)
            leave()
            XCTAssertNil(pane.colorPanel.onColor, name)
            let left = Options.shared.ring
            pane.colorPanel.take(NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
            XCTAssertEqual(Options.shared.ring, left, name)
        }
    }

    /// A place that is dragged while the colors of macOS are open for it is painted where it
    /// went, and "Open App or File" follows it too.
    func testOtherColorFollowsTheOpenPlace() throws {
        let (pane, undo, _) = makePane()
        pane.colorPanel.open = { _, _ in }
        var popover: OpenTargetConfigPopover?
        pane.presentOpenTarget = { shown, _, _ in popover = shown }
        pane.open(0, animated: false)
        try XCTUnwrap(pane.editor.plainColorRow.dots.last).performClick(nil)
        step(undo) { pane.colorPanel.take(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)) }
        step(undo) { pane.swapPlace(0, with: 3) }
        XCTAssertEqual(pane.editedPlace, 3)
        step(undo) { pane.colorPanel.take(NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)) }
        XCTAssertNil(Options.shared.ring[0].color, "what stands in the old place now keeps its look")
        XCTAssertEqual(Options.shared.ring[3].color, ShortcutRingColor(red: 0, green: 0, blue: 255))
        undo.undo()
        XCTAssertEqual(Options.shared.ring[3].color, ShortcutRingColor(red: 255, green: 0, blue: 0), "a step of its own after the swap")

        pane.editor.pullDown.onOpenTargetSelectionRequested?()
        step(undo) { pane.swapPlace(3, with: 5) }
        step(undo) { popover?.onCommit?(OpenTargetPayload.address(URL(string: "https://example.com")!)) }
        XCTAssertNotNil(Options.shared.ring[5].openTarget)
        XCTAssertNil(Options.shared.ring[3].openTarget)
    }

    /// Edit › Undo and Redo reach a change of color from a drop, from a color's button and
    /// from the colors of macOS, a window of their own.
    func testUndoAndRedoReachTheColorsFromEverywhere() throws {
        let (pane, _, window) = makePane()
        pane.colorPanel.open = { _, _ in }
        // (The window's own manager, as in the app.)
        pane.paneUndoManager = nil
        let undo = try XCTUnwrap(window.undoManager)
        undo.groupsByEvent = false
        let row = pane.cardView.colorRow
        let undoes = Selector(("undo:")), redoes = Selector(("redo:"))
        for start in [pane.cardView.stage.drops[2], row.dots[1], pane.cardView.stage] as [NSResponder] {
            step(undo) { row.dots[1].performClick(nil) }
            XCTAssertEqual(Options.shared.ring[2].color, Self.blue)
            XCTAssertEqual(undo.undoMenuItemTitle, "Undo Change Color")
            XCTAssertTrue(start.tryToPerform(undoes, with: nil))
            XCTAssertNil(Options.shared.ring[2].color, "\(start)")
            XCTAssertTrue(start.tryToPerform(redoes, with: nil))
            XCTAssertEqual(Options.shared.ring[2].color, Self.blue, "\(start)")
            XCTAssertTrue(start.tryToPerform(undoes, with: nil))
        }
        try XCTUnwrap(row.dots.last).performClick(nil)
        XCTAssertTrue(pane.colorPanel.windowWillReturnUndoManager(NSWindow()) === undo)
        let items = try XCTUnwrap(NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items).filter { [undoes, redoes].contains($0.action) })
        XCTAssertEqual(items.map(\.keyEquivalent), ["z", "z"])
        XCTAssertEqual(items.map(\.keyEquivalentModifierMask), [.command, [.command, .shift]])
        XCTAssertTrue(items.allSatisfy { $0.target == nil }, "whoever has the keyboard")
    }

    /// VoiceOver goes round the ring in the same order whatever is grown over its neighbours.
    func testVoiceOverGoesRoundInOneOrder() throws {
        let (pane, _, _) = makePane()
        let stage = pane.cardView.stage
        let places: ([Any]?) -> [Int] = { ($0 ?? []).compactMap { ($0 as? RingDropView)?.place } }
        for lit in [nil, 2, 5, 0] as [Int?] {
            stage.point(at: lit)
            if let lit { XCTAssertTrue(stage.subviews.last === stage.drops[lit], "it lies over the others") }
            XCTAssertEqual(places(stage.accessibilityChildren()), Array(0..<8))
            XCTAssertEqual(places(stage.accessibilityChildrenInNavigationOrder()), Array(0..<8))
        }
    }

    /// "Keyboard Shortcut…" starts the recorder a moment after its menu: not any more when
    /// the place was closed or another one opened meanwhile.
    func testACancelledRecordingDoesNotStart() throws {
        let (pane, _, _) = makePane()
        var starts = 0
        pane.startShortcutRecorder = { _ in starts += 1 }
        let wait = {
            let done = self.expectation(description: "the recorder's moment is over")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { done.fulfill() }
            self.wait(for: [done], timeout: 5)
        }
        pane.open(1, animated: false)
        pane.editor.pullDown.beginCustomShortcutSelection()
        pane.close(animated: false)
        wait()
        XCTAssertEqual(starts, 0, "closed")
        pane.open(1, animated: false)
        pane.editor.pullDown.beginCustomShortcutSelection()
        pane.open(4, animated: false)
        wait()
        XCTAssertEqual(starts, 0, "another place")
        pane.editor.pullDown.beginCustomShortcutSelection()
        pane.editor.pullDown.beginCustomShortcutSelection()
        wait()
        XCTAssertEqual(starts, 1, "once, for the last")
        pane.close(animated: false)
    }

    /// A picture that is still read when its place is closed, or another one opened, goes
    /// nowhere.
    func testAPictureThatIsReadTooLongIsNotStored() throws {
        Options.shared.ring[1] = ShortcutRingPlace(action: Self.keys)
        Options.shared.ring[2] = ShortcutRingPlace(action: Self.keys)
        let (pane, _, _) = makePane()
        let icons = pane.editor.labelEditor.iconChooser
        var answers: [(ShortcutPictureMaker.Outcome) -> Void] = []
        icons.makePicture = { _, done in answers.append(done) }
        let picture = try XCTUnwrap(ShortcutPictureTests.picture())
        let before = Options.shared.ring
        let leaves: [(String, () -> Void)] = [
            ("closed", { pane.close(animated: false) }), ("another place", { pane.open(2, animated: false) }),
            ("the pane left", { pane.endEditing() }),
        ]
        for (name, leave) in leaves {
            pane.open(1, animated: false)
            icons.take(URL(fileURLWithPath: "/nowhere/logo.png"))
            leave()
            answers.last?(.picture(picture))
            XCTAssertEqual(Options.shared.ring, before, name)
        }
        pane.open(1, animated: false)
        icons.take(URL(fileURLWithPath: "/nowhere/logo.png"))
        answers.last?(.picture(picture))
        XCTAssertEqual(Options.shared.ring[1].label?.icon, .picture(picture))
        pane.close(animated: false)
    }

    /// A drag in the colors of macOS shows every color at once and stores a few of them, the
    /// last one always, all as one step; and the faces kept for other rings stay.
    func testADragThroughTheColorsIsStoredNowAndThenAndIsOneStep() throws {
        ShortcutRingController.forgetPreparedFaces()
        addTeardownBlock { ShortcutRingController.forgetPreparedFaces() }
        let opens = ShortcutRingPlace(openTarget: OpenTargetPayload(
            path: "/System/Applications/Calculator.app", bundleID: "com.apple.calculator", arguments: "", kind: .application
        ))
        var others: [ShortcutRingSettings] = []
        for place in 1..<5 {
            var ring = ShortcutRingSettings.default
            ring[place] = opens
            others.append(ring)
            ShortcutRingController.prepare(ShortcutRingFace(ring, looksOnDisk: false), for: ring)
        }
        Options.shared.ring[0] = opens
        let (pane, undo, _) = makePane()
        pane.colorPanel.open = { _, _ in }
        var turns: [() -> Void] = []
        pane.colorPanel.after = { _, block in turns.append(block) }
        var stores = 0
        pane.onPlaceChange = { stores += 1 }
        func drag(_ blues: ClosedRange<Int>) -> ShortcutRingColor {
            for blue in blues { pane.colorPanel.take(NSColor(srgbRed: 1, green: 0, blue: CGFloat(blue) / 255, alpha: 1)) }
            return ShortcutRingColor(red: 255, green: 0, blue: UInt8(blues.upperBound))
        }
        let shown = { pane.cardView.stage.drops[3].content.color.flatMap { ShortcutRingColor($0) } }

        try XCTUnwrap(pane.cardView.colorRow.dots.last).performClick(nil)
        var last = ShortcutRingColor(red: 0, green: 0, blue: 0)
        step(undo) { last = drag(1...60) }
        XCTAssertEqual(stores, 1, "the first")
        XCTAssertEqual(Options.shared.ring[3].color, ShortcutRingColor(red: 255, green: 0, blue: 1))
        XCTAssertEqual(shown(), last, "what the pointer is at")
        XCTAssertEqual(pane.cardView.colorRow.dots.last?.otherColor, last)
        turns.removeFirst()()
        XCTAssertEqual(stores, 2)
        XCTAssertEqual(Options.shared.ring[3].color, last)
        turns.removeFirst()()
        XCTAssertEqual(stores, 2, "nothing waits any more")
        last = drag(61...120)
        XCTAssertEqual(stores, 3)
        pane.endEditing()
        XCTAssertEqual(Options.shared.ring[3].color, last, "the last one is never lost")
        undo.undo()
        XCTAssertTrue(Options.shared.ring.places.allSatisfy { $0.color == nil }, "one step")
        XCTAssertFalse(undo.canUndo)

        for ring in others { XCTAssertNotNil(ShortcutRingController.preparedFace(for: ring), "not pushed out") }
        // One face for the same places in any colors, painted for whoever asks.
        var red = Options.shared.ring
        red[3] = red[3].colored(Self.blue)
        XCTAssertEqual(ShortcutRingController.preparedFace(for: red)?.places[3].color, Self.blue.nsColor)
        XCTAssertNil(ShortcutRingController.preparedFace(for: Options.shared.ring)?.places[3].color)

        // An Undo while a color still waits takes that one along.
        try XCTUnwrap(pane.cardView.colorRow.dots.last).performClick(nil)
        turns = []
        step(undo) { last = drag(1...10) }
        undo.undo()
        turns.forEach { $0() }
        XCTAssertTrue(Options.shared.ring.places.allSatisfy { $0.color == nil })
        XCTAssertNil(shown())
    }

    // MARK: What is typed

    private func type(_ text: String, _ editor: RingPlaceEditorView) {
        editor.addressField.stringValue = text
        editor.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: editor.addressField))
    }

    private func command(_ selector: Selector, _ editor: RingPlaceEditorView) -> Bool {
        return editor.control(editor.addressField, textView: NSTextView(), doCommandBy: selector)
    }

    /// A whole address goes to the place when the field is left, whatever for, as a typed name
    /// does, with an Undo; Esc never stores one.
    func testAWholeAddressIsStoredWhenItIsLeftAndNotByEsc() throws {
        let (pane, undo, _) = makePane()
        let editor = pane.editor
        for (name, leave) in [
            ("another drop", { try self.click(4, on: pane.cardView.stage) }), ("the same drop", { try self.click(1, on: pane.cardView.stage) }),
            ("the pane", { pane.viewWillDisappear() }), ("Tab", {
                editor.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification, object: editor.addressField))
            }),
        ] as [(String, () throws -> Void)] {
            for (typed, stored) in [("example.com/a", "https://example.com/a"), ("mailto:a@example.com", "mailto:a@example.com")] {
                pane.open(1, animated: false)
                editor.pullDown.onWebAddressRequested?()
                type(typed, editor)
                try step(undo) { try leave() }
                XCTAssertEqual(Options.shared.ring[1].openTarget, .address(URL(string: stored)!), name)
                XCTAssertFalse(editor.hasTypedAddress, name)
                pane.close(animated: false)
                undo.undo()
                XCTAssertEqual(Options.shared.ring, .default, "\(name): one step")
                XCTAssertFalse(undo.canUndo, name)
            }
        }
        for typed in ["example.com/a", "https://example.com"] {
            pane.open(1, animated: false)
            editor.pullDown.onWebAddressRequested?()
            type(typed, editor)
            XCTAssertTrue(command(#selector(NSResponder.cancelOperation(_:)), editor))
            XCTAssertNil(pane.editedPlace)
            // The same with the keyboard elsewhere in the card.
            pane.open(1, animated: false)
            editor.pullDown.onWebAddressRequested?()
            type(typed, editor)
            pane.cardView.keyDown(with: try key(53, in: try XCTUnwrap(pane.view.window)))
            XCTAssertNil(pane.editedPlace)
            XCTAssertEqual(Options.shared.ring, .default)
        }
        XCTAssertEqual(OpenTargetPayload.complete(typedAddress: " example.com "), URL(string: "https://example.com"))
        for half in ["", "exam", "example.", ".com", "http://", "a b.com", "localhost"] {
            XCTAssertNil(OpenTargetPayload.complete(typedAddress: half), half)
        }
    }

    /// Half an address is stored by Return and "Done" alone, with an Undo; everything else that
    /// closes the fields is a Cancel. Leaving the field stores nothing and loses nothing.
    func testHalfAnAddressIsStoredByReturnOrDoneAlone() throws {
        let (pane, undo, window) = makePane()
        let editor = pane.editor
        let address = URL(string: "https://example")!
        let ends: [(String, () -> Void)] = [
            ("Esc", { XCTAssertTrue(self.command(#selector(NSResponder.cancelOperation(_:)), editor)) }),
            ("the same drop", { pane.placePressed(1) }), ("another drop", { pane.placePressed(4) }),
            ("the pane", { pane.viewWillDisappear(); pane.viewDidDisappear() }),
            ("a reset", { pane.endEditing(isPartOfAChange: true) }),
        ]
        for (name, end) in ends {
            pane.open(1, animated: false)
            editor.pullDown.onWebAddressRequested?()
            XCTAssertEqual(editor.fields, .address)
            type("example", editor)
            end()
            XCTAssertEqual(Options.shared.ring, .default, name)
            XCTAssertFalse(undo.canUndo, name)
            XCTAssertFalse(editor.hasTypedAddress, name)
        }
        for (name, end) in [
            ("Return", { XCTAssertTrue(self.command(#selector(NSResponder.insertNewline(_:)), editor)) }),
            ("Done", { editor.doneButton.performClick(nil) }),
        ] as [(String, () -> Void)] {
            pane.open(1, animated: false)
            editor.pullDown.onWebAddressRequested?()
            type("example", editor)
            // Tab to somewhere else in the fields, and a color: the address still waits.
            editor.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification, object: editor.addressField))
            step(undo) { pane.paintPlace(Self.blue) }
            XCTAssertEqual(editor.addressField.stringValue, "example")
            XCTAssertEqual(Options.shared.ring[1].action, ShortcutRingSettings.default[1].action)
            step(undo) { end() }
            XCTAssertNil(pane.editedPlace, name)
            XCTAssertEqual(Options.shared.ring[1].openTarget, .address(address), name)
            XCTAssertEqual(Options.shared.ring[1].color, Self.blue, name)
            undo.undo()
            undo.undo()
            XCTAssertEqual(Options.shared.ring, .default, name)
        }
        // What is no address keeps the fields open and says why.
        pane.open(1, animated: false)
        editor.pullDown.onWebAddressRequested?()
        type("no address", editor)
        editor.doneButton.performClick(nil)
        XCTAssertEqual(pane.editedPlace, 1)
        XCTAssertFalse(editor.addressNote.isHidden)
        window.close()
    }

    /// Dragging the open drop elsewhere takes a half typed address along; dragging others
    /// leaves it alone.
    func testAHalfTypedAddressGoesWithItsDrop() throws {
        let (pane, undo, _) = makePane()
        let editor = pane.editor
        pane.open(1, animated: false)
        editor.pullDown.onWebAddressRequested?()
        type("example.com", editor)
        step(undo) { pane.swapPlace(5, with: 6) }
        XCTAssertEqual(editor.addressField.stringValue, "example.com")
        step(undo) { pane.swapPlace(1, with: 3) }
        XCTAssertEqual(pane.editedPlace, 3)
        XCTAssertEqual(editor.fields, .address)
        XCTAssertEqual(editor.addressField.stringValue, "example.com")
        XCTAssertEqual(Options.shared.ring[3], ShortcutRingSettings.default[1], "nothing is stored yet")
        step(undo) { editor.doneButton.performClick(nil) }
        XCTAssertEqual(Options.shared.ring[3].openTarget, .address(URL(string: "https://example.com")!))
        XCTAssertEqual(Options.shared.ring[1], ShortcutRingSettings.default[3])
    }

    /// A name that is still typed when the pane is left is kept, as ever, and has its Undo.
    func testANameThatIsStoredAsThePaneIsLeftHasItsUndo() throws {
        Options.shared.ring[1] = ShortcutRingPlace(action: Self.keys)
        let (pane, undo, _) = makePane()
        pane.open(1, animated: false)
        pane.editor.labelEditor.nameField.stringValue = "Lasso"
        step(undo) { pane.viewWillDisappear() }
        XCTAssertEqual(Options.shared.ring[1].label?.name, "Lasso")
        undo.undo()
        XCTAssertNil(Options.shared.ring[1].label)
        // Before a reset it is part of what the reset's Undo brings back.
        pane.close(animated: false)
        pane.open(1, animated: false)
        pane.editor.labelEditor.nameField.stringValue = "Lasso"
        step(undo) { pane.resetToDefaultsButton.performClick(nil) }
        XCTAssertEqual(Options.shared.ring, .default)
        undo.undo()
        XCTAssertEqual(Options.shared.ring[1].label?.name, "Lasso")
    }

    /// The settings were replaced while a place is open (an import in the Welcome Guide): the
    /// fields close without writing anything of the ring before into the new one.
    func testAnImportWhileAPlaceIsOpenStaysWhole() throws {
        Options.shared.ring[1] = ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: "Before", icon: .symbol("lasso")))
        let (pane, _, _) = makePane()
        pane.open(1, animated: false)
        pane.editor.labelEditor.nameField.stringValue = "Before it"
        var imported = ShortcutRingSettings.default
        imported[1] = ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: "Imported", icon: nil))
        Options.shared.ring = imported
        pane.viewWillDisappear()
        pane.viewDidDisappear()
        XCTAssertEqual(Options.shared.ring, imported)
        pane.viewWillAppear()
        pane.open(1, animated: false)
        XCTAssertEqual(pane.editor.labelEditor.nameField.stringValue, "Imported")
        pane.close(animated: false)
        XCTAssertEqual(Options.shared.ring, imported)
    }

    /// The rest of a double-click goes nowhere: the ring moved under the pointer, and another
    /// drop, a name or a field would take it. The next click counts again.
    func testTheRestOfADoubleClickGoesNowhere() throws {
        let (pane, _, _) = makePane()
        let card = pane.cardView!
        func click(_ count: Int) throws -> NSEvent {
            return try XCTUnwrap(NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                eventNumber: 0, clickCount: count, pressure: 1
            ))
        }
        // As AppKit does it: the second click goes to the view that got the first.
        func click(_ count: Int, on view: NSView, at point: NSPoint) throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(
                    with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: 0,
                    context: nil, eventNumber: 0, clickCount: count, pressure: 1
                ))
                if type == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
            }
        }
        try click(1, on: card.stage, at: middle(6))
        XCTAssertEqual(pane.editedPlace, 6)
        try click(2, on: card.stage, at: middle(1))
        XCTAssertEqual(pane.editedPlace, 6, "another drop under the pointer")
        pane.close(animated: false)
        try click(1, on: card.labels[1], at: NSPoint(x: 2, y: 2))
        try click(2, on: card.labels[1], at: NSPoint(x: 2, y: 2))
        XCTAssertEqual(pane.editedPlace, 1, "opened, and not closed again")
        pane.close(animated: false)

        let spot = card.convert(NSPoint(x: card.stage.frame.midX, y: card.stage.frame.midY), to: card.superview)
        func hit(_ count: Int) throws -> NSView? {
            let event = try click(count)
            card.currentEvent = { event }
            return card.hitTest(spot)
        }
        XCTAssertFalse(try hit(1) === card)
        XCTAssertFalse(try hit(2) === card, "nothing moved")
        for change in [{ pane.open(2, animated: false) }, { pane.open(6, animated: false) }, { pane.close(animated: false) }] {
            _ = try hit(1)
            change()
            XCTAssertTrue(try hit(2) === card)
            XCTAssertTrue(try hit(3) === card)
            card.mouseDown(with: try click(2))
            let open = pane.editedPlace
            XCTAssertFalse(try hit(1) === card)
            XCTAssertFalse(try hit(2) === card, "a double-click that begins now")
            XCTAssertEqual(pane.editedPlace, open)
        }
    }

    /// While keys are recorded into a place that holds none, no name and no icon of the place
    /// that was open before stand in the fields; other keys for a shortcut keep its own.
    func testARecordingShowsNothingOfThePlaceBefore() throws {
        let label = try XCTUnwrap(ShortcutLabel(name: "Before", icon: .symbol("lasso")))
        Options.shared.ring[1] = ShortcutRingPlace(action: Self.keys, label: label)
        let (pane, _, _) = makePane()
        let fields = pane.editor.labelEditor
        let inline = try XCTUnwrap(pane.editor.pullDown.inlineKeys as? InlineKeyPopover)
        inline.announce = { _ in }
        pane.open(1, animated: false)
        inline.show(at: pane.editor.pullDown, waitingHint: "")
        XCTAssertEqual(fields.label, label, "its own")
        inline.hide()
        pane.open(4, animated: false)
        inline.show(at: pane.editor.pullDown, waitingHint: "")
        XCTAssertTrue(fields.isRecording)
        XCTAssertNil(fields.label)
        inline.hide()
        XCTAssertEqual(Options.shared.ring[1].label, label)
        XCTAssertEqual(Options.shared.ring[4], ShortcutRingSettings.default[4])
        pane.close(animated: false)
    }

    /// "(unavailable)" stays in sight behind a name that has no room, beside its drop and in
    /// "Opens"; the tool tips have it all.
    func testWhatIsGoneSaysSoHoweverLongItsNameIs() throws {
        let long = "A Quarterly Report With A Very Long Name Indeed That No Card Has Room For 2026.pages"
        for place in [0, 2, 3, 4, 6] {
            Options.shared.ring[place] = ShortcutRingPlace(openTarget: OpenTargetPayload(
                path: "/nowhere/\(place) \(long)", bundleID: nil, arguments: "", kind: .file
            ))
        }
        let (pane, _, window) = makePane()
        for place in [0, 2, 3, 4, 6] {
            let label = pane.cardView.labels[place]
            XCTAssertTrue(label.stringValue.hasSuffix("… (unavailable)"), label.stringValue)
            XCTAssertTrue(label.stringValue.hasPrefix("\(place) A Quar"))
            XCTAssertEqual(label.toolTip, "\(place) \(long) (unavailable)")
            XCTAssertLessThanOrEqual(
                label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: label.frame.width, height: 1000)).height ?? 100,
                label.frame.height + 1, "nothing of it is cut"
            )
            XCTAssertTrue(pane.cardView.bounds.contains(label.frame))
        }
        pane.open(2, animated: false)
        window.contentView?.layoutSubtreeIfNeeded()
        let field = pane.editor.opensField
        XCTAssertEqual(field.markLabel.stringValue, " (unavailable)")
        XCTAssertEqual(field.toolTip, "2 \(long) (unavailable)")
        XCTAssertGreaterThanOrEqual(field.markLabel.frame.width, field.markLabel.intrinsicContentSize.width - 0.5)
        XCTAssertLessThanOrEqual(field.markLabel.frame.maxX, field.hintLabel.frame.minX)
        Options.shared.ring[5] = ShortcutRingPlace(openTarget: .shortcut(named: "Make GIF"))
        pane.reload()
        pane.open(5, animated: false)
        XCTAssertEqual(pane.editor.runsField.toolTip, "Make GIF")
        XCTAssertEqual(pane.editor.runsField.markLabel.stringValue, "")
        pane.close(animated: false)
    }

    /// "Change" and "Choose…" are small text: 4.5:1 on the field, whatever the accent colour.
    func testChangeCanBeRead() {
        let accents: [NSColor] = [.systemBlue, .systemPurple, .systemPink, .systemRed, .systemOrange, .systemYellow, .systemGreen, .systemGray]
        for name in [NSAppearance.Name.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua] {
            NSAppearance(named: name)?.performAsCurrentDrawingAppearance {
                let dark = ShortcutRingArtwork.isDark()
                for accent in accents + [.controlAccentColor] {
                    let shown = ShortcutKeysField.legible(accent, dark: dark)
                    XCTAssertGreaterThanOrEqual(ShortcutRingArtwork.contrast(shown, ShortcutKeysField.farthestGround(dark: dark)), 4.5)
                    XCTAssertGreaterThanOrEqual(ShortcutRingArtwork.contrast(shown, dark ? .black : .white), 4.5)
                }
                XCTAssertGreaterThanOrEqual(
                    ShortcutRingArtwork.contrast(ShortcutKeysField.hintColour, ShortcutKeysField.farthestGround(dark: dark)), 4.5, name.rawValue
                )
            }
        }
    }

    /// The colors of macOS open beside the window, on its screen.
    func testTheColorPanelOpensBesideTheWindow() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 870), size = NSSize(width: 230, height: 400)
        let place = { (window: NSRect) in NSRect(origin: ShortcutRingColorPanel.origin(of: size, beside: window, in: screen), size: size) }
        let left = NSRect(x: 100, y: 100, width: 720, height: 640), right = NSRect(x: 700, y: 100, width: 720, height: 640)
        XCTAssertEqual(place(left).origin, NSPoint(x: 832, y: 340), "right of it, their tops in line")
        XCTAssertEqual(place(right).maxX, 688, "left of it where there is no room at the right")
        for window in [left, right, NSRect(x: 0, y: 0, width: 1440, height: 870), NSRect(x: 200, y: -100, width: 1100, height: 300)] {
            XCTAssertTrue(screen.contains(place(window)), "\(window)")
        }
    }

    /// After a drag nothing stays lit but what the pointer is at; and a lit drop leaves the
    /// names above and below it alone.
    func testAfterADragOnlyThePlaceUnderThePointerIsLit() throws {
        let (pane, _, _) = makePane()
        let stage = pane.cardView.stage
        let ends: [(to: NSPoint, lit: Set<Int>)] = [(middle(5), [5]), (NSPoint(x: 2, y: 2), []), (middle(1), [1])]
        for (to, lit) in ends {
            stage.point(at: 1)
            stage.mouseDown(with: try mouse(.leftMouseDown, at: middle(1), in: stage))
            stage.mouseDragged(with: try mouse(.leftMouseDragged, at: NSPoint(x: middle(1).x + 20, y: middle(1).y - 20), in: stage))
            stage.mouseDragged(with: try mouse(.leftMouseDragged, at: to, in: stage))
            stage.mouseUp(with: try mouse(.leftMouseUp, at: to, in: stage))
            XCTAssertEqual(stage.litPlaces, lit)
        }
        stage.drops.forEach { $0.lit = 1 }
        for place in 0..<8 {
            let drop = stage.drops[place]
            let circle = pane.cardView.convert(drop.convert(drop.circle, to: stage), from: stage)
            XCTAssertFalse(circle.intersects(pane.cardView.labels[place].frame.insetBy(dx: 0, dy: 1)) && [0, 4].contains(place), "\(place)")
        }
    }

    /// A shortcut with a name of its own has its keys in the tool tip and for VoiceOver.
    func testANamedShortcutSaysItsKeysToo() throws {
        Options.shared.ring[1] = ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: "Copy PNG", icon: nil))
        Options.shared.ring[2] = ShortcutRingPlace(action: Self.keys)
        let (pane, _, _) = makePane()
        let keys = pane.face.places[1].keys
        XCTAssertFalse(keys.isEmpty)
        XCTAssertEqual(pane.cardView.labels[1].stringValue, "Copy PNG")
        XCTAssertEqual(pane.cardView.labels[1].toolTip, "Copy PNG \(keys)")
        XCTAssertEqual(pane.cardView.stage.drops[1].accessibilityValue() as? String, "Copy PNG \(keys)")
        XCTAssertEqual(pane.cardView.labels[2].toolTip, keys, "once")
        XCTAssertEqual(pane.cardView.labels[0].toolTip, pane.cardView.labels[0].stringValue)
    }

    /// Both ways to use the ring stand under "Button or key", within its two lines.
    func testBothWaysToUseTheRingAreSaid() {
        let summary = ShortcutRingBindingSummary(triggerTitles: ["Gesture button"])
        XCTAssertEqual(
            summary.explanation(fittingTwoLinesOf: 300),
            "Hold it, move towards a shortcut and let go. Or press and let go, then click one."
        )
        XCTAssertEqual(summary.explanation(fittingTwoLinesOf: 130), "Hold it, move towards a shortcut and let go.")
        let (pane, _, _) = makePane()
        XCTAssertTrue(pane.triggerRow.explanation?.hasSuffix("then click one.") ?? false, pane.triggerRow.explanation ?? "")
    }

    // MARK: Rules from before the card

    /// The place's menu ends with "Swap With", never ticked; no other pull-down has it.
    func testTheMenuOfAPlaceEndsWithSwapWith() throws {
        let (pane, _, _) = makePane()
        for place in [0, 3] {
            pane.open(place, animated: false)
            let pullDown = pane.editor.pullDown
            let menu = try XCTUnwrap(pullDown.menu), last = try XCTUnwrap(menu.items.last)
            XCTAssertEqual(last.title, "Swap With")
            XCTAssertTrue(last === pullDown.trailingItem)
            XCTAssertTrue(menu.items[menu.items.count - 2].isSeparatorItem)
            pullDown.menuWillOpen(menu)
            XCTAssertEqual(last.state, .off)
        }
        let trigger = RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil)
        let row = ButtonActionPullDown(binding: ButtonBinding(triggerEvent: trigger, systemShortcutName: "copy"))
        XCTAssertEqual(row.menu?.items.contains { $0.title == "Swap With" }, false)
    }

    /// Another mouse redraws the small picture before "Button or key" and nothing else: no
    /// reload, no face made again.
    func testAMouseChangeRedrawsThePictureAlone() throws {
        let (pane, _, _) = makePane()
        let picture = try XCTUnwrap(pane.triggerPicture)
        let before = picture.image
        var reloads = 0
        pane.bindingSummary = { reloads += 1; return ShortcutRingBindingSummary(triggerTitles: ["Gesture button"]) }
        pane.mouseSource = { .mxMaster4 }
        NotificationCenter.default.post(name: LogiCenter.sessionChanged, object: nil)
        let drawn = expectation(description: "on the main queue")
        DispatchQueue.main.async { drawn.fulfill() }
        wait(for: [drawn], timeout: 5)
        XCTAssertFalse(picture.image === before)
        XCTAssertEqual(reloads, 0)
    }

    /// The app's icon in the middle of its own ring is faint, but whole under "Reduce
    /// transparency".
    func testTheAppsIconInTheMiddleIsFaint() throws {
        let stage = RingEditorStageView()
        stage.appearance = NSAppearance(named: .aqua)
        let black = NSImage(size: NSSize(width: 40, height: 40), flipped: false) { rect in
            NSColor.black.setFill()
            rect.fill()
            return true
        }
        var reduces = false
        stage.reducesTransparency = { reduces }
        func middle() throws -> CGFloat {
            stage.subviews.forEach { $0.needsDisplay = true }
            let rep = try XCTUnwrap(stage.bitmapImageRepForCachingDisplay(in: stage.bounds))
            stage.cacheDisplay(in: stage.bounds, to: rep)
            return try XCTUnwrap(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)?.usingColorSpace(.sRGB)).brightnessComponent
        }
        let empty = try middle()
        stage.appIcon = black
        let faint = try middle()
        reduces = true
        let whole = try middle()
        XCTAssertLessThan(faint, empty - 0.2, "it is there")
        XCTAssertGreaterThan(faint, whole + 0.2, "and faint")
        XCTAssertLessThan(whole, 0.1)
    }

    // MARK: One height

    /// The pane and the card are as high in every state: closed, with each kind of place
    /// open, while keys are recorded, and with nothing that opens the ring.
    func testNothingChangesItsHeight() throws {
        let label = try XCTUnwrap(ShortcutLabel(name: "Lasso", icon: .symbol("lasso")))
        var ring = ShortcutRingSettings.default
        ring[1] = ShortcutRingPlace(action: Self.keys, label: label)
        ring[2] = .empty
        ring[4] = ShortcutRingPlace(openTarget: .address(try XCTUnwrap(URL(string: "https://example.com"))))
        Options.shared.ring = ring
        let (pane, _, _) = makePane()
        pane.view.layoutSubtreeIfNeeded()
        let height = pane.view.fittingSize.height
        func check(_ state: String) {
            pane.view.layoutSubtreeIfNeeded()
            XCTAssertEqual(pane.view.fittingSize.height, height, accuracy: 0.5, state)
            XCTAssertEqual(pane.cardView.frame.height, ShortcutRingCardView.height, state)
            XCTAssertFalse(pane.view.hasAmbiguousLayout, state)
            for view in [pane.editor.labelEditor, pane.editor.doneButton, pane.editor.pullDown] as [NSView] where pane.editedPlace != nil && !view.isHidden {
                XCTAssertTrue(pane.editor.bounds.insetBy(dx: -1, dy: -1).contains(view.convert(view.bounds, to: pane.editor)), "\(state): \(view)")
            }
        }
        for place in 0..<8 {
            pane.open(place, animated: false)
            check("place \(place)")
        }
        pane.open(1, animated: false)
        XCTAssertGreaterThan(pane.editor.labelEditor.iconChooser.scrollView.frame.height, 90, "three rows of icons and more")
        let inline = try XCTUnwrap(pane.editor.pullDown.inlineKeys)
        inline.announce = { _ in }
        inline.show(at: pane.editor.pullDown, waitingHint: "")
        check("recording")
        inline.showRefusalHint("A place takes a shortcut or a key")
        check("refused")
        inline.hide()
        pane.close(animated: false)
        check("closed")
        pane.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: []) }
        pane.reload()
        check("nothing opens the ring")
    }

    /// A name too long for the room beside its drop takes a second line, inside the card and
    /// clear of the names over and under it.
    func testALongNameTakesTwoLinesInsideTheCard() throws {
        let long = ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: "Paste Unformatted Text X", icon: nil))
        Options.shared.ring = ShortcutRingSettings(places: Array(repeating: long, count: 8))
        let (pane, _, _) = makePane()
        let labels = pane.cardView.labels, card = pane.cardView.bounds.insetBy(dx: 8, dy: 2)
        for (place, label) in labels.enumerated() {
            XCTAssertTrue(card.contains(label.frame), "\(place): \(label.frame)")
            for (other, second) in labels.enumerated() where other > place {
                XCTAssertFalse(label.frame.intersects(second.frame), "\(place) and \(other)")
            }
        }
        XCTAssertGreaterThan(labels[2].frame.height, labels[0].frame.height)
        XCTAssertFalse(labels[4].frame.intersects(pane.cardView.tipLabel.frame))
    }

    // MARK: Pictures

    /// The pane in its states, light and dark: at rest, a key combination open, one color,
    /// one place's color, a color for each with a place pointed at, and an app's own ring.
    func testRenderTheCard() throws {
        guard let folder = ProcessInfo.processInfo.environment["SCROLLIO_SHOTS_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCROLLIO_SHOTS_DIR to draw the pictures")
        }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let purple = ShortcutRingColor.offered[1].color, green = ShortcutRingColor.offered[6].color
        let named = ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: "Lasso", icon: .symbol("lasso")))
        let states: [(String, (RingPreferencesViewController) -> Void)] = [
            ("1-rest", { _ in }),
            ("2-keys", { Options.shared.ring[1] = named; $0.reload(); $0.open(1, animated: false) }),
            ("2b-listed", { $0.open(5, animated: false) }),
            ("2c-empty", { Options.shared.ring[2] = .empty; $0.reload(); $0.open(2, animated: false) }),
            ("2d-gap", { Options.shared.ring[2] = .empty; $0.reload() }),
            ("2e-address", {
                Options.shared.ring[4] = ShortcutRingPlace(openTarget: .address(URL(string: "https://figma.com")!))
                $0.reload(); $0.open(4, animated: false)
            }),
            ("2f-recording", { pane in
                Options.shared.ring[1] = named; pane.reload(); pane.open(1, animated: false)
                pane.editor.pullDown.inlineKeys?.announce = { _ in }
                pane.editor.pullDown.inlineKeys?.show(at: pane.editor.pullDown, waitingHint: "")
            }),
            ("3-one-color", { $0.paint(.one(purple)) }),
            ("4-place-color", { $0.open(5, animated: false); $0.paintPlace(green) }),
            ("6-each", { $0.paint(.each); $0.cardView.stage.point(at: 1) }),
        ]
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for (state, prepare) in states {
                Options.shared.ring = .default
                let (pane, _, window) = makePane()
                window.appearance = NSAppearance(named: appearance)
                prepare(pane)
                pane.view.layoutSubtreeIfNeeded()
                pane.view.displayIfNeeded()
                let bitmap = try XCTUnwrap(pane.view.bitmapImageRepForCachingDisplay(in: pane.view.bounds))
                window.effectiveAppearance.performAsCurrentDrawingAppearance {
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                    NSColor.windowBackgroundColor.setFill()
                    pane.view.bounds.fill()
                    NSGraphicsContext.restoreGraphicsState()
                    pane.view.cacheDisplay(in: pane.view.bounds, to: bitmap)
                }
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: folder).appendingPathComponent("card-\(state)-\(name).png"))
            }
        }
    }
}
