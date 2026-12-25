//
//  ButtonPressKindsTests.swift
//  ScrollioTests
//
//  Click, Double Click and Hold of a mouse button (`ButtonPressKinds.swift`): the timing
//  on its own clock, how the kind is stored (and read by an older version), what a press
//  runs through `InputProcessor`, and the Buttons lists.
//

import XCTest
@testable import Scrollio_Debug

// MARK: - The timing

final class ButtonPressSequenceTests: XCTestCase {

    private typealias Sequence = ButtonPressSequence

    private func sequence(doubleClick: Bool, hold: Bool, at time: TimeInterval = 10) -> Sequence {
        return Sequence(kinds: .init(doubleClick: doubleClick, hold: hold), pressedAt: time, doubleClickInterval: 0.5)
    }

    func testAHoldBindingMakesAPressHeldForTheHoldTimeAHold() {
        var press = sequence(doubleClick: false, hold: true)
        XCTAssertEqual(press.deadline, 10 + ButtonPressKind.holdTime)
        XCTAssertNil(press.advance(to: 10.349), "not yet")
        XCTAssertEqual(press.advance(to: 10.35), .hold)
        XCTAssertNil(press.deadline, "decided")
        XCTAssertNil(press.released(at: 10.5), "its release is the binding's")
    }

    func testWithOnlyAHoldBindingAReleaseBeforeTheHoldTimeIsAClickAtOnce() {
        var press = sequence(doubleClick: false, hold: true)
        XCTAssertNil(press.advance(to: 10.2))
        XCTAssertEqual(press.released(at: 10.2), .click(isHeld: false), "no wait for a second press")
        XCTAssertNil(press.advance(to: 20))
    }

    func testADoubleClickWithinTheDoubleClickTime() {
        var press = sequence(doubleClick: true, hold: false)
        XCTAssertNil(press.released(at: 10.1), "it waits for a second press")
        XCTAssertEqual(press.phase, .waitingForSecondPress(releasedAt: 10.1))
        XCTAssertEqual(press.deadline, 10.6, "the double-click time from the release")
        XCTAssertNil(press.advance(to: 10.55))
        XCTAssertEqual(press.pressedAgain(at: 10.55), .doubleClick)
        XCTAssertNil(press.pressedAgain(at: 10.7))
    }

    func testWithoutASecondPressItIsAClickAfterTheDoubleClickTime() {
        var press = sequence(doubleClick: true, hold: false)
        XCTAssertNil(press.released(at: 10.3))
        XCTAssertNil(press.advance(to: 10.79))
        XCTAssertEqual(press.advance(to: 10.8), .click(isHeld: false))
    }

    /// The first press of a double click is never held that long: held past the hold time
    /// with only a Double Click binding, it is a click whose action lasts until the release.
    func testWithOnlyADoubleClickBindingALongPressIsAHeldClick() {
        var press = sequence(doubleClick: true, hold: false)
        XCTAssertEqual(press.advance(to: 10.35), .click(isHeld: true))
    }

    func testBothKindsTogether() {
        var double = sequence(doubleClick: true, hold: true)
        XCTAssertNil(double.released(at: 10.1))
        XCTAssertEqual(double.pressedAgain(at: 10.3), .doubleClick)

        var hold = sequence(doubleClick: true, hold: true)
        XCTAssertEqual(hold.advance(to: 10.4), .hold)

        var click = sequence(doubleClick: true, hold: true)
        XCTAssertNil(click.released(at: 10.1))
        XCTAssertEqual(click.advance(to: 10.6), .click(isHeld: false))
    }

    /// Another press settles a click that waits for its second press, never a press that
    /// is still down.
    func testAnotherPressSettlesOnlyAWaitingClick() {
        var down = sequence(doubleClick: true, hold: true)
        XCTAssertNil(down.settle())
        XCTAssertNil(down.released(at: 10.1))
        XCTAssertEqual(down.settle(), .click(isHeld: false))
        XCTAssertNil(down.settle())
    }

    func testASecondDownWhileTheFirstIsDownChangesNothing() {
        var press = sequence(doubleClick: true, hold: false)
        XCTAssertNil(press.pressedAgain(at: 10.1))
        XCTAssertEqual(press.phase, .firstDown(since: 10))
    }

    /// The hand decides (only its caller knows whether it may): a click whose action lasts
    /// until the release, whatever kinds there are. Only while the first press is down.
    func testAHandThatMovedMakesThePressAHeldClickAtOnce() {
        for (doubleClick, hold) in [(true, false), (false, true), (true, true)] {
            var press = sequence(doubleClick: doubleClick, hold: hold)
            XCTAssertEqual(press.moved(), .click(isHeld: true))
            XCTAssertNil(press.deadline, "decided")
            XCTAssertNil(press.moved())
            XCTAssertNil(press.advance(to: 20))
        }
        var waiting = sequence(doubleClick: true, hold: false)
        XCTAssertNil(waiting.released(at: 10.1))
        XCTAssertNil(waiting.moved(), "the way to the second press means nothing")
        XCTAssertEqual(waiting.pressedAgain(at: 10.3), .doubleClick)
    }

    /// A press that moved is not the first of a double click: its release does not wait.
    func testAPressThatMovedDoesNotWaitForASecondOne() {
        var press = sequence(doubleClick: true, hold: true)
        XCTAssertEqual(press.released(at: 10.2, moved: true), .click(isHeld: false))
        XCTAssertNil(press.pressedAgain(at: 10.3))
    }

    func testADoubleClickTimeThatCannotBeReadStillLetsASecondPressCome() {
        let press = Sequence(kinds: .init(doubleClick: true, hold: false), pressedAt: 0, doubleClickInterval: 0)
        XCTAssertEqual(press.doubleClickInterval, 0.5)
    }
}

// MARK: - Stored

final class ButtonPressKindStorageTests: XCTestCase {

    private func trigger(_ code: UInt16 = 3, kind: ButtonPressKind = .click, type: EventType = .mouse) -> RecordedEvent {
        return RecordedEvent(type: type, code: code, modifiers: 0, deviceFilter: nil, pressKind: kind)
    }

    private func object(_ binding: ButtonBinding) throws -> [String: Any] {
        let data = try JSONEncoder().encode(binding)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// The stored text of a trigger, its names in order.
    private func text(_ trigger: RecordedEvent) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(trigger), as: UTF8.self)
    }

    /// A Click is written as every trigger was before, byte for byte: no new key and no
    /// new type, whatever else the trigger holds.
    func testAClickIsStoredAsBefore() throws {
        let binding = ButtonBinding(triggerEvent: trigger(), systemShortcutName: "copy", isEnabled: true)
        let stored = try XCTUnwrap(try object(binding)["triggerEvent"] as? [String: Any])
        XCTAssertEqual(Set(stored.keys), ["type", "code", "modifiers"])

        XCTAssertEqual(try text(trigger()), #"{"code":3,"modifiers":0,"type":"mouse"}"#)
        XCTAssertEqual(try text(trigger(96, type: .keyboard)), #"{"code":96,"modifiers":0,"type":"keyboard"}"#)
        let whole = RecordedEvent(
            type: .mouse, code: 5, modifiers: 1_048_576, deviceFilter: DeviceFilter(vendorId: 1133, productId: nil), mousePart: .backButton
        )
        XCTAssertEqual(
            try text(whole),
            #"{"code":5,"deviceFilter":{"vendorId":1133},"modifiers":1048576,"mousePart":""# + PlacedMousePart.backButton.rawValue
                + #"","type":"mouse"}"#
        )
        XCTAssertEqual(try text(trigger(kind: .hold).pressed(as: .click)), try text(trigger()), "made a Click again")
    }

    /// The names are stored forever: "pressKind", "doubleClick", "hold", and the type of a
    /// trigger that has a kind, "mousePress".
    func testTheKindIsStoredInsideTheTrigger() throws {
        XCTAssertEqual(try text(trigger(kind: .doubleClick)), #"{"code":3,"modifiers":0,"pressKind":"doubleClick","type":"mousePress"}"#)
        XCTAssertEqual(try text(trigger(kind: .hold)), #"{"code":3,"modifiers":0,"pressKind":"hold","type":"mousePress"}"#)
        XCTAssertEqual(
            try text(trigger(96, kind: .hold, type: .keyboard)), #"{"code":96,"modifiers":0,"pressKind":"hold","type":"keyboardPress"}"#,
            "no pane makes one; a stored one never runs, in an older version neither"
        )
        for (kind, name) in [(ButtonPressKind.doubleClick, "doubleClick"), (.hold, "hold")] {
            let binding = ButtonBinding(triggerEvent: trigger(kind: kind), systemShortcutName: "copy", isEnabled: true)
            let stored = try XCTUnwrap(try object(binding)["triggerEvent"] as? [String: Any])
            XCTAssertEqual(stored["pressKind"] as? String, name)
            let read = try JSONDecoder().decode(ButtonBinding.self, from: try JSONEncoder().encode(binding))
            XCTAssertEqual(read.triggerEvent.pressKind, kind)
            XCTAssertEqual(read, binding)
        }
        XCTAssertEqual(ButtonPressKind.allCases.map(\.rawValue), ["click", "doubleClick", "hold"])
    }

    /// Canary: what version 1.1.4 makes of a trigger, with its decoder's rule for "type" (the
    /// enum below is its `EventType`; it does not look at "pressKind"). A Double Click or a
    /// Hold is a trigger it cannot read, and it keeps such a binding as stored and runs
    /// nothing: one by one in Buttons and among an app's own buttons, and its Import… leaves
    /// it out. Stored as "mouse" it was a Click there: a Hold that empties the Trash ran at
    /// a single click, and the next save made it a Click for good.
    func testVersion114CannotReadADoubleClickOrAHoldAsAClick() throws {
        struct TriggerIn114: Decodable {
            enum EventType: String, Decodable { case keyboard, mouse }
            let type: EventType
            let code: UInt16
            let modifiers: UInt
            let deviceFilter: DeviceFilter?
        }
        func read(_ trigger: RecordedEvent) throws -> TriggerIn114 {
            return try JSONDecoder().decode(TriggerIn114.self, from: try JSONEncoder().encode(trigger))
        }
        XCTAssertEqual(try read(trigger()).type, .mouse)
        XCTAssertEqual(try read(trigger()).code, 3)
        XCTAssertEqual(try read(trigger(96, type: .keyboard)).type, .keyboard)
        for kind in ButtonPressKind.allCases where kind != .click {
            XCTAssertThrowsError(try read(trigger(kind: kind)), kind.rawValue)
            XCTAssertThrowsError(try read(trigger(96, kind: kind, type: .keyboard)), kind.rawValue)
        }
    }

    /// The two places that store bindings, and the file, all write the same form: Buttons,
    /// an app's own buttons, and what "Export…" makes of them.
    func testAnAppsOwnButtonsStoreTheKindTheSameWay() throws {
        let app = Application(path: "/Applications/Notes.app")
        app.setOwnButtonBindings([
            ButtonBinding(triggerEvent: trigger(), systemShortcutName: "copy", isEnabled: true),
            ButtonBinding(triggerEvent: trigger(kind: .hold), systemShortcutName: "paste", isEnabled: true),
        ])
        let data = try JSONEncoder().encode(app)
        let entry = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let stored = try XCTUnwrap((entry["buttons"] as? [String: Any])?["binding"] as? [[String: Any]])
        let triggers = stored.compactMap { $0["triggerEvent"] as? [String: Any] }
        XCTAssertEqual(triggers.map { $0["type"] as? String }, ["mouse", "mousePress"])
        XCTAssertEqual(triggers.map { $0["pressKind"] as? String }, [nil, "hold"])
        let back = try JSONDecoder().decode(Application.self, from: data)
        XCTAssertEqual(back.ownButtonBindings.map(\.triggerEvent.pressKind), [.click, .hold])
    }

    /// Canary: a binding of 1.1.4 (no kind) reads as a Click; one with a kind reads with it,
    /// in the form this version writes ("mousePress") and in the one the builds between 1.1.4
    /// and this version wrote ("mouse" with a kind beside it), which is written back in the
    /// new form.
    func testStoredBindingsOfBothVersionsRead() throws {
        let old = #"""
        [{"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0001","triggerEvent":{"type":"mouse","code":3,"modifiers":0},
          "systemShortcutName":"copy","isEnabled":true,"createdAt":700000000},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0002","triggerEvent":{"type":"mouse","code":3,"modifiers":0,"pressKind":"doubleClick"},
          "systemShortcutName":"paste","isEnabled":true,"createdAt":700000001},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0003","triggerEvent":{"type":"mouse","code":4,"modifiers":0,"pressKind":"hold"},
          "systemShortcutName":"missionControl","isEnabled":true,"createdAt":700000002},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0004","triggerEvent":{"type":"mouse","code":4,"modifiers":0,"pressKind":"click"},
          "systemShortcutName":"cut","isEnabled":true,"createdAt":700000003},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0007","triggerEvent":{"type":"mousePress","code":5,"modifiers":0,"pressKind":"doubleClick"},
          "systemShortcutName":"undo","isEnabled":true,"createdAt":700000004},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0008","triggerEvent":{"type":"mousePress","code":5,"modifiers":0,"pressKind":"hold"},
          "systemShortcutName":"redo","isEnabled":true,"createdAt":700000005}]
        """#
        let result = Options.decodeButtonBindingsWithUnknowns(from: Data(old.utf8))
        XCTAssertTrue(result.unknownElements.isEmpty)
        XCTAssertEqual(result.bindings.map(\.triggerEvent.pressKind), [.click, .doubleClick, .hold, .click, .doubleClick, .hold])
        XCTAssertEqual(result.bindings.map(\.triggerEvent.type), Array(repeating: .mouse, count: 6))
        XCTAssertEqual(result.bindings.map(\.systemShortcutName), ["copy", "paste", "missionControl", "cut", "undo", "redo"])
        XCTAssertEqual(
            try result.bindings.map { try (object($0)["triggerEvent"] as? [String: Any])?["type"] as? String },
            ["mouse", "mousePress", "mousePress", "mouse", "mousePress", "mousePress"]
        )
        // "click" written out is no key again.
        let written = try XCTUnwrap(try object(result.bindings[3])["triggerEvent"] as? [String: Any])
        XCTAssertNil(written["pressKind"])
    }

    /// A kind this version does not know is no Click, nor is a type that says there is a kind
    /// where none is: the binding is kept as stored and never runs (it is written back as it
    /// was).
    func testAKindThisVersionDoesNotKnowKeepsTheBindingAsStored() throws {
        let newer = #"""
        [{"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0005","triggerEvent":{"type":"mouse","code":3,"modifiers":0,"pressKind":"tripleClick"},
          "systemShortcutName":"copy","isEnabled":true,"createdAt":700000000},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0006","triggerEvent":{"type":"mouse","code":3,"modifiers":0,"pressKind":7},
          "systemShortcutName":"copy","isEnabled":true,"createdAt":700000000},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A0009","triggerEvent":{"type":"mousePress","code":3,"modifiers":0,"pressKind":"tripleClick"},
          "systemShortcutName":"copy","isEnabled":true,"createdAt":700000000},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A000A","triggerEvent":{"type":"mousePress","code":3,"modifiers":0},
          "systemShortcutName":"copy","isEnabled":true,"createdAt":700000000},
         {"id":"7D4D8E2E-6E41-4E0A-9B5C-2F1E5A1A000B","triggerEvent":{"type":"pedal","code":3,"modifiers":0},
          "systemShortcutName":"copy","isEnabled":true,"createdAt":700000000}]
        """#
        let result = Options.decodeButtonBindingsWithUnknowns(from: Data(newer.utf8))
        XCTAssertTrue(result.bindings.isEmpty)
        XCTAssertEqual(result.unknownElements.count, 5)
    }

    /// Two kinds of one button are two triggers: compared, as an app's binding replaces
    /// one of Buttons, and in the divert's merge.
    func testEachKindIsATriggerOfItsOwn() {
        XCTAssertNotEqual(trigger(kind: .click), trigger(kind: .doubleClick))
        XCTAssertEqual(trigger(kind: .hold), trigger(kind: .hold).placed(at: .backButton))
        XCTAssertNotEqual(ButtonBindingIdentity(trigger(kind: .click)), ButtonBindingIdentity(trigger(kind: .hold)))
        XCTAssertEqual(trigger(kind: .hold).placed(at: .backButton).pressKind, .hold, "a place keeps the kind")
        XCTAssertEqual(trigger().pressed(as: .doubleClick).pressKind, .doubleClick)

        let general = [
            ButtonBinding(triggerEvent: trigger(), systemShortcutName: "copy", isEnabled: true),
            ButtonBinding(triggerEvent: trigger(kind: .doubleClick), systemShortcutName: "paste", isEnabled: true),
        ]
        let own = [ButtonBinding(triggerEvent: trigger(kind: .doubleClick), systemShortcutName: "undo", isEnabled: true)]
        XCTAssertEqual(ApplicationButtons.merged(general: general, own: own).map(\.systemShortcutName), ["copy", "undo"])
        XCTAssertEqual(
            ApplicationButtons.generalBinding(for: trigger(kind: .hold), in: general)?.systemShortcutName, nil,
            "a Hold goes by Hold bindings only"
        )
        XCTAssertEqual(ApplicationButtons.generalBinding(for: trigger(), in: general)?.systemShortcutName, "copy")
    }

    /// Only a mouse button other than the left and the right one has kinds: a key, or the
    /// left button, stored with one is no trigger (kept, listed, never matched).
    func testOnlyAMouseButtonHasKinds() {
        XCTAssertTrue(ButtonPressKind.isOffered(for: trigger(3)))
        XCTAssertFalse(ButtonPressKind.isOffered(for: trigger(0)))
        XCTAssertFalse(ButtonPressKind.isOffered(for: trigger(1)))
        XCTAssertFalse(ButtonPressKind.isOffered(for: trigger(96, type: .keyboard)))
        XCTAssertTrue(ButtonUtils.isRunnable(trigger(96, type: .keyboard)), "F5")
        XCTAssertFalse(ButtonUtils.isRunnable(trigger(96, kind: .hold, type: .keyboard)))
        XCTAssertTrue(ButtonUtils.isRunnable(trigger(3, kind: .hold)))
    }

    /// The import reads a binding with a kind as the launch does: kept with its kind; one
    /// with a kind it does not know is left out.
    func testASettingsFileCarriesTheKind() throws {
        let binding = ButtonBinding(triggerEvent: trigger(kind: .hold), systemShortcutName: "copy", isEnabled: true)
        let unknown: [String: Any] = [
            "id": UUID().uuidString, "triggerEvent": ["type": "mouse", "code": 4, "modifiers": 0, "pressKind": "squeeze"],
            "systemShortcutName": "copy", "isEnabled": true, "createdAt": 700000000,
        ]
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode([binding]))
        let entries = try XCTUnwrap(encoded as? [Any]) + [unknown]
        let file: [String: Any] = [
            SettingsFile.Field.format: SettingsFile.formatName, SettingsFile.Field.formatVersion: 1,
            SettingsFile.Field.settings: [OptionItem.Button.Bindings: entries],
        ]
        let data = try JSONSerialization.data(withJSONObject: file)
        let contents = try SettingsFile.read(data).get()
        XCTAssertEqual(contents.bindings?.map(\.triggerEvent.pressKind), [.hold])
        XCTAssertEqual(contents.unreadableEntries, 1)
    }
}

// MARK: - What a press runs

final class ButtonPressKindInputTests: XCTestCase {

    private var now: TimeInterval = 1000
    private var keys: [CGKeyCode] = []
    private var mouseEvents: [(type: CGEventType, button: Int64, location: CGPoint)] = []
    private var lines: [String] = []
    private var logitechActions: [String] = []
    /// The mouse each of them was asked of.
    private var logitechOrigins: [InputEventOrigin?] = []
    private var savedLogitechPerformer: ((String, InputEventOrigin?) -> Void)!

    override func setUp() {
        super.setUp()
        now = 1000
        keys = []
        mouseEvents = []
        lines = []
        logitechActions = []
        logitechOrigins = []
        Options.shared.buttons.binding = []
        Options.shared.gesture = .default
        ButtonUtils.shared.invalidateCache()
        MouseGesturePointerLock.shared.setTestingDriver(MouseGesturePointerDriver(
            currentLocation: { CGPoint(x: 100, y: 100) }, setAssociated: { _ in }, warp: { _ in }
        ))
        MouseInteractionSessionController.shared.setTestingMotionTapHooks()
        MouseInteractionSessionController.shared.clearAllSessions()
        ShortcutExecutor.shared.setTestingMouseEventObserver { [unowned self] event in
            self.mouseEvents.append((event.type, event.getIntegerValueField(.mouseEventButtonNumber), event.location))
        }
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver { [unowned self] code, _, _ in
            self.keys.append(code)
        }
        savedLogitechPerformer = ShortcutExecutor.shared.logiActionPerformer
        ShortcutExecutor.shared.logiActionPerformer = { [unowned self] name, origin in
            self.logitechActions.append(name)
            self.logitechOrigins.append(origin)
        }
        ShortcutExecutor.shared.modifierFlagsProvider = InputProcessor.shared
        ScrollCore.posterInputObserverForTests = { _ in }
        InputProcessor.shared.setTestingPressKindTiming(clock: { [unowned self] in self.now }, doubleClickInterval: 0.5)
        InputProcessor.shared.setTestingPressKindLog { [unowned self] in self.lines.append($0) }
        InputProcessor.shared.clearActiveBindings()
    }

    override func tearDown() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 1)
        InputProcessor.shared.clearActiveBindings()
        InputProcessor.shared.setTestingPressKindTiming(clock: nil)
        InputProcessor.shared.setTestingPressKindLog(nil)
        ShortcutExecutor.shared.logiActionPerformer = savedLogitechPerformer
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        ShortcutExecutor.shared.clearTestingKeyboardShortcutObserver()
        ScrollCore.posterInputObserverForTests = nil
        MouseInteractionSessionController.shared.clearAllSessions()
        MouseInteractionSessionController.shared.clearTestingMotionTapHooks()
        MouseGesturePointerLock.shared.clearTestingDriver()
        ButtonUtils.shared.frontApplication = { .current() }
        Options.shared.gesture = .default
        Options.shared.buttons.binding = []
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    // MARK: Helpers

    private func binding(_ code: UInt16, _ kind: ButtonPressKind, _ action: String, modifiers: UInt = 0) -> ButtonBinding {
        return ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: modifiers, deviceFilter: nil, pressKind: kind),
            systemShortcutName: action, isEnabled: !action.isEmpty
        )
    }

    private func bind(_ bindings: [ButtonBinding]) {
        Options.shared.buttons.binding = bindings
        ButtonUtils.shared.invalidateCache()
    }

    /// A press of the Mac's own (the buttons tap), at (40, 40).
    private func native(_ code: Int64, _ phase: InputPhase) -> InputEvent {
        let event = CGEvent(
            mouseEventSource: nil, mouseType: phase == .down ? .otherMouseDown : .otherMouseUp,
            mouseCursorPosition: CGPoint(x: 40, y: 40), mouseButton: .center
        )!
        event.setIntegerValueField(.mouseEventButtonNumber, value: code)
        return InputEvent(fromCGEvent: event)
    }

    private func hidPP(_ code: UInt16, _ phase: InputPhase) -> InputEvent {
        return InputEvent(type: .mouse, code: code, modifiers: [], phase: phase, source: .hidPP, device: nil)
    }

    @discardableResult
    private func process(_ event: InputEvent) -> InputResult {
        return InputProcessor.shared.process(event)
    }

    /// The clock moves on and the timers that are due fire, as the run loop would.
    private func wait(_ seconds: TimeInterval) {
        now += seconds
        InputProcessor.shared.firePendingPressTimersForTests()
    }

    private func key(of shortcut: SystemShortcut.Shortcut) -> CGKeyCode {
        return (SystemShortcut.resolveSystemShortcut(shortcut.identifier) ?? (shortcut.code, 0)).0
    }

    private var copy: CGKeyCode { key(of: SystemShortcut.copy) }
    private var paste: CGKeyCode { key(of: SystemShortcut.paste) }
    private var cut: CGKeyCode { key(of: SystemShortcut.cut) }

    // MARK: A button with only a Click binding

    /// Exactly as before: no wait, no timer, no line.
    func testAButtonWithOnlyAClickBindingRunsAtOnce() {
        bind([binding(3, .click, "copy"), binding(4, .hold, "paste")])
        XCTAssertEqual(process(native(3, .down)), .consumed)
        XCTAssertEqual(keys, [copy], "at the press")
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
        XCTAssertEqual(process(native(3, .up)), .consumed)
        XCTAssertEqual(process(native(5, .down)), .passthrough, "a button without bindings")
        XCTAssertEqual(process(native(5, .up)), .passthrough)
        XCTAssertTrue(lines.isEmpty)
    }

    // MARK: Double Click

    func testADoubleClickRunsItsBindingAndNotTheClick() {
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, "paste")])
        XCTAssertEqual(process(native(3, .down)), .consumed)
        now += 0.08
        XCTAssertEqual(process(native(3, .up)), .consumed)
        XCTAssertTrue(keys.isEmpty, "it waits")
        now += 0.2
        XCTAssertEqual(process(native(3, .down)), .consumed)
        XCTAssertEqual(keys, [paste])
        XCTAssertEqual(process(native(3, .up)), .consumed, "its release is the binding's")
        wait(1)
        XCTAssertEqual(keys, [paste], "the click never runs")
        XCTAssertEqual(process(native(3, .up)), .passthrough, "the next release is the app's")
        XCTAssertEqual(lines, ["Buttons: a press of button 3 was a double click"])
    }

    func testASingleClickRunsTheClickBindingAfterTheDoubleClickTime() {
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, "paste")])
        process(native(3, .down))
        now += 0.08
        process(native(3, .up))
        wait(0.3)
        XCTAssertTrue(keys.isEmpty, "not yet")
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 1)
        wait(0.3)
        XCTAssertEqual(keys, [copy])
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
        XCTAssertEqual(lines, ["Buttons: a press of button 3 was a click, its Click binding ran"])
        XCTAssertTrue(mouseEvents.isEmpty)
    }

    /// Without a Click binding a single click is the button's own, sent again where it was
    /// pressed once the double-click time is over.
    func testASingleClickWithoutAClickBindingSendsTheButtonsOwnClick() {
        bind([binding(4, .doubleClick, "paste")])
        XCTAssertEqual(process(native(4, .down)), .consumed)
        XCTAssertEqual(process(native(4, .up)), .consumed)
        XCTAssertTrue(mouseEvents.isEmpty)
        wait(0.6)
        XCTAssertEqual(mouseEvents.map(\.type), [.otherMouseDown, .otherMouseUp])
        XCTAssertEqual(mouseEvents.map(\.button), [4, 4])
        XCTAssertEqual(mouseEvents.first?.location, CGPoint(x: 40, y: 40))
        XCTAssertEqual(lines, ["Buttons: a press of button 4 was a click, the button's own click sent"])
    }

    /// Held past the hold time with only a Double Click binding: the button's own press
    /// from then until the release (a drag with the middle button still works).
    func testALongPressWithOnlyADoubleClickBindingHoldsTheButtonItself() {
        bind([binding(2, .doubleClick, "paste")])
        process(native(2, .down))
        wait(0.2)
        XCTAssertTrue(mouseEvents.isEmpty)
        wait(0.2)
        XCTAssertEqual(mouseEvents.map(\.type), [.otherMouseDown], "held from the hold time")
        XCTAssertEqual(process(native(2, .up)), .consumed)
        XCTAssertEqual(mouseEvents.map(\.type), [.otherMouseDown, .otherMouseUp])
        XCTAssertEqual(lines, ["Buttons: a press of button 2 was a click held past the hold time, the button's own click sent"])
    }

    /// A held action of a Double Click lasts while the second press is held.
    func testAHeldActionOfADoubleClickLastsWhileTheSecondPressIsHeld() {
        bind([binding(3, .doubleClick, "modifierCommand")])
        process(native(3, .down))
        process(native(3, .up))
        now += 0.1
        process(native(3, .down))
        XCTAssertNotEqual(InputProcessor.shared.activeModifierFlags & CGEventFlags.maskCommand.rawValue, 0)
        wait(2)
        XCTAssertNotEqual(InputProcessor.shared.activeModifierFlags & CGEventFlags.maskCommand.rawValue, 0, "still held")
        process(native(3, .up))
        XCTAssertEqual(InputProcessor.shared.activeModifierFlags, 0)
    }

    // MARK: Hold

    func testAHoldRunsItsBindingAtTheHoldTime() {
        bind([binding(3, .click, "copy"), binding(3, .hold, "paste")])
        process(native(3, .down))
        wait(0.3)
        XCTAssertTrue(keys.isEmpty)
        wait(0.06)
        XCTAssertEqual(keys, [paste], "at the hold time, the button still down")
        XCTAssertEqual(process(native(3, .up)), .consumed)
        XCTAssertEqual(keys, [paste])
        XCTAssertEqual(lines, ["Buttons: a press of button 3 was a hold"])
    }

    /// With a Hold binding (and no Double Click one) a release before the hold time runs
    /// the Click binding at the release: no wait for a second press.
    func testAReleaseBeforeTheHoldTimeRunsTheClickBindingAtTheRelease() {
        bind([binding(3, .click, "copy"), binding(3, .hold, "paste")])
        process(native(3, .down))
        now += 0.2
        XCTAssertTrue(keys.isEmpty)
        XCTAssertEqual(process(native(3, .up)), .consumed)
        XCTAssertEqual(keys, [copy])
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
        XCTAssertEqual(process(native(3, .up)), .passthrough)
    }

    func testAReleaseBeforeTheHoldTimeWithoutAClickBindingIsTheButtonsClick() {
        bind([binding(4, .hold, "paste")])
        process(native(4, .down))
        now += 0.1
        process(native(4, .up))
        XCTAssertEqual(mouseEvents.map(\.type), [.otherMouseDown, .otherMouseUp])
        XCTAssertTrue(keys.isEmpty)
    }

    /// The time decides first: an event that comes after the hold time, before the timer
    /// fired, finds the press a hold already.
    func testATimerThatFiresLateDoesNotMakeAHoldAClick() {
        bind([binding(3, .click, "copy"), binding(3, .hold, "paste")])
        process(native(3, .down))
        now += 0.5
        XCTAssertEqual(process(native(3, .up)), .consumed)
        XCTAssertEqual(keys, [paste])
    }

    func testAHeldActionOfAHoldLastsUntilTheRelease() {
        bind([binding(3, .click, "copy"), binding(3, .hold, "modifierOption")])
        process(native(3, .down))
        wait(0.36)
        XCTAssertNotEqual(InputProcessor.shared.activeModifierFlags & CGEventFlags.maskAlternate.rawValue, 0)
        process(native(3, .up))
        XCTAssertEqual(InputProcessor.shared.activeModifierFlags, 0)
        XCTAssertTrue(keys.isEmpty)
    }

    /// A scroll key held as a Hold and let go without a scroll sends no click: the
    /// button's click is its Click binding's.
    func testAScrollKeyOnHoldSendsNoClickAtItsRelease() {
        bind([binding(3, .hold, "scrollDash")])
        process(native(3, .down))
        wait(0.4)
        process(native(3, .up))
        XCTAssertTrue(mouseEvents.isEmpty)
    }

    /// A scroll key on Click beside a Double Click binding: a single click is a tap of it,
    /// which sends the button's click as a scroll key's tap always did.
    func testAScrollKeyOnClickBesideADoubleClickTapsTheButtonsClick() {
        bind([binding(3, .click, "scrollDash"), binding(3, .doubleClick, "paste")])
        process(native(3, .down))
        process(native(3, .up))
        wait(0.6)
        XCTAssertEqual(mouseEvents.map(\.type), [.otherMouseDown, .otherMouseUp])
        XCTAssertEqual(mouseEvents.map(\.button), [3, 3])
    }

    // MARK: Another press, a lost release, a stop

    /// Another press settles a click that waits for its second press first: the two run
    /// in the order they came.
    func testAnotherPressRunsAWaitingClickFirst() {
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, "paste"), binding(4, .click, "cut")])
        process(native(3, .down))
        process(native(3, .up))
        process(native(4, .down))
        XCTAssertEqual(keys, [copy, cut])
        process(native(4, .up))
    }

    /// The mouse went away while the button was down: nothing runs.
    func testAMadeUpReleaseRunsNothing() {
        bind([binding(3, .click, "copy"), binding(3, .hold, "paste")])
        process(hidPP(3, .down))
        let madeUp = InputEvent(
            type: .mouse, code: 3, modifiers: [], phase: .up, source: .hidPP, device: nil, isSyntheticRelease: true
        )
        XCTAssertEqual(process(madeUp), .consumed)
        wait(1)
        XCTAssertTrue(keys.isEmpty)
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
    }

    /// The cores stop (Pause, sleep, a tap that started over): a press that waits runs
    /// nothing and its timer goes.
    func testStoppingTheCoresReleasesThePressesThatWaitAndTheirTimers() throws {
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, "paste")])
        process(native(3, .down))
        let timer = try XCTUnwrap(InputProcessor.shared.pendingPressTimers.first)
        XCTAssertTrue(timer.isValid)
        InputProcessor.shared.clearActiveBindings()
        XCTAssertFalse(timer.isValid)
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
        wait(1)
        XCTAssertEqual(process(native(3, .up)), .passthrough)
        XCTAssertTrue(keys.isEmpty)
        XCTAssertTrue(lines.isEmpty)
    }

    /// The real timer: a press that waits is decided by the run loop when no event comes.
    func testTheRunLoopsTimerDecidesAPressByItself() {
        InputProcessor.shared.setTestingPressKindTiming(clock: nil)
        bind([binding(3, .click, "copy"), binding(3, .hold, "paste")])
        process(hidPP(3, .down))
        let decided = expectation(description: "the hold time came")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { decided.fulfill() }
        wait(for: [decided], timeout: 5)
        XCTAssertEqual(keys, [paste])
        process(hidPP(3, .up))
    }

    // MARK: A Click that reads the hand

    /// Gesture Navigation whose Up pastes and whose click cuts; the pointer stays free.
    private func useGesture() {
        var gesture = MouseGestureSettings.default
        gesture.upAction = "paste"
        gesture.clickAction = "cut"
        gesture.freezePointer = false
        gesture.hapticFeedback = false
        Options.shared.gesture = gesture
    }

    private let gesture = SystemShortcut.mouseGestureNavigation.identifier

    /// The hand moves, as the pointer-movement tap tells it: in ten events.
    private func move(_ deltaX: CGFloat, _ deltaY: CGFloat) {
        for _ in 0..<10 {
            InputProcessor.shared.handlePointerMovement(
                deltaX: deltaX / 10, deltaY: deltaY / 10, location: CGPoint(x: 100, y: 100)
            )
        }
    }

    /// What the movement decided runs a turn later, a gesture's action one more.
    private func drainMainQueue() {
        for _ in 0..<2 {
            let drained = expectation(description: "main queue")
            DispatchQueue.main.async { drained.fulfill() }
            wait(for: [drained], timeout: 1)
        }
    }

    private var motionTapRuns: Bool { MouseInteractionSessionController.shared.isMotionTapRunning }

    /// A quick flick is the gesture, not its click, beside a Double Click and beside a Hold,
    /// also when the button is let go before the main queue's next turn.
    func testAFlickOnAClickThatIsAGestureRunsItsDirection() {
        useGesture()
        for kind in [ButtonPressKind.doubleClick, .hold] {
            for releasesAtOnce in [false, true] {
                let what = "\(kind.logName), at once: \(releasesAtOnce)"
                keys = []
                lines = []
                bind([binding(3, .click, gesture), binding(3, kind, "copy")])
                process(hidPP(3, .down))
                XCTAssertTrue(motionTapRuns, "the hand is read while the press waits: \(what)")
                now += 0.05
                move(0, -60)
                XCTAssertTrue(keys.isEmpty, "nothing runs inside the motion tap's callback")
                if !releasesAtOnce {
                    drainMainQueue()
                    XCTAssertTrue(InputProcessor.shared.hasActiveMouseGestureSessions, what)
                    XCTAssertEqual(keys, [paste], "at once: \(what)")
                }
                now += 0.1
                XCTAssertEqual(process(hidPP(3, .up)), .consumed)
                drainMainQueue()
                wait(1)
                drainMainQueue()
                XCTAssertEqual(keys, [paste], "once, and nothing else: \(what)")
                XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
                XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
                XCTAssertFalse(motionTapRuns, "over: \(what)")
                XCTAssertEqual(lines, ["Buttons: a press of button 3 was a click with a moving hand, its Click binding ran"])
            }
        }
    }

    /// Further than a click, not far enough for a direction: nothing, as for a gesture
    /// button without the other kinds.
    func testAShortMoveOnAClickThatIsAGestureRunsNothing() {
        useGesture()
        for kind in [ButtonPressKind.doubleClick, .hold] {
            bind([binding(3, .click, gesture), binding(3, kind, "copy")])
            process(hidPP(3, .down))
            move(0, -20)
            drainMainQueue()
            now += 0.1
            process(hidPP(3, .up))
            wait(1)
            drainMainQueue()
            XCTAssertTrue(keys.isEmpty, kind.logName)
        }
    }

    /// A small tremble is no movement: a click, a double click and a hold are what they were.
    func testASmallTrembleChangesNothing() {
        useGesture()
        bind([binding(3, .click, gesture), binding(3, .doubleClick, "copy"), binding(3, .hold, "paste")])
        process(hidPP(3, .down))
        move(3, -4)
        drainMainQueue()
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 1, "it still waits")
        now += 0.1
        process(hidPP(3, .up))
        XCTAssertFalse(motionTapRuns, "the way to the second press is not read")
        wait(0.6)
        drainMainQueue()
        XCTAssertEqual(keys, [cut], "the gesture's click")

        process(hidPP(3, .down))
        move(-4, 3)
        process(hidPP(3, .up))
        move(20, 0)
        now += 0.2
        process(hidPP(3, .down))
        XCTAssertEqual(keys, [cut, copy], "a double click")
        process(hidPP(3, .up))

        process(hidPP(3, .down))
        move(3, 4)
        wait(0.36)
        XCTAssertEqual(keys, [cut, copy, paste], "a hold")
        process(hidPP(3, .up))
        drainMainQueue()
        XCTAssertEqual(keys, [cut, copy, paste])
        XCTAssertFalse(motionTapRuns)
    }

    /// A Hold whose action needs the movement is not lost to an early click: until the hold
    /// time the hand decides nothing, whatever the Click is.
    func testAHoldThatReadsTheHandIsNotLostToTheClick() {
        useGesture()
        let world = PointerScrollTestWorld()
        let controller = PointerScrollController(environment: world.environment)
        PointerScrollController.setTestingShared(controller)
        defer {
            InputProcessor.shared.clearActiveBindings()
            PointerScrollController.setTestingShared(nil)
        }
        for click in ["copy", gesture] {
            keys = []
            bind([binding(3, .click, click), binding(3, .doubleClick, "cut"), binding(3, .hold, "scrollDrag")])
            process(hidPP(3, .down))
            now += 0.1
            move(0, -60)
            drainMainQueue()
            XCTAssertEqual(InputProcessor.shared.pendingPressCount, 1, "beside \(click)")
            XCTAssertFalse(controller.isDragging)
            wait(0.26)
            XCTAssertTrue(controller.isDragging, "the Hold, beside \(click)")
            world.now += 0.2
            process(hidPP(3, .up))
            drainMainQueue()
            XCTAssertFalse(controller.isActive)
            XCTAssertTrue(keys.isEmpty, "beside \(click)")
        }

        // Let go before the hold time, the flick is the Click's, without a wait for a second press.
        process(hidPP(3, .down))
        now += 0.1
        move(0, -60)
        now += 0.1
        process(hidPP(3, .up))
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
        drainMainQueue()
        XCTAssertEqual(keys, [paste], "its direction, not its click")

        bind([binding(3, .click, "copy"), binding(3, .hold, gesture)])
        process(hidPP(3, .down))
        move(0, -30)
        drainMainQueue()
        XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
        wait(0.36)
        XCTAssertTrue(InputProcessor.shared.hasActiveMouseGestureSessions, "Gesture Navigation on Hold")
        process(hidPP(3, .up))
    }

    /// Drag to Scroll on Click beside a Double Click: the page has followed the hand from
    /// the press on, and the button's click is not sent.
    func testADragOnClickBesideADoubleClickScrollsAtOnce() {
        let world = PointerScrollTestWorld()
        let controller = PointerScrollController(environment: world.environment)
        PointerScrollController.setTestingShared(controller)
        defer {
            InputProcessor.shared.clearActiveBindings()
            PointerScrollController.setTestingShared(nil)
        }
        bind([binding(2, .click, "scrollDrag"), binding(2, .doubleClick, "copy")])
        process(native(2, .down))
        now += 0.05
        move(0, 30)
        XCTAssertFalse(controller.isDragging)
        drainMainQueue()
        XCTAssertTrue(controller.isDragging, "before the hold time")
        world.now += 0.01
        controller.step()
        XCTAssertEqual(world.postedY, 30, accuracy: 1e-6, "the movement so far")
        move(0, 10)
        controller.step()
        XCTAssertEqual(world.postedY, 40, accuracy: 1e-6)
        world.now += 0.2
        XCTAssertEqual(process(native(2, .up)), .consumed)
        XCTAssertFalse(controller.isActive)
        wait(1)
        XCTAssertTrue(mouseEvents.isEmpty, "a drag is no click")
        XCTAssertTrue(keys.isEmpty)
    }

    /// A Click that has no use for the movement: a double click while the pointer moves is
    /// one, a hold too, and the motion tap does not run for it.
    func testAClickThatDoesNotReadTheHandIgnoresTheMovement() {
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, "paste"), binding(3, .hold, "cut")])
        process(native(3, .down))
        XCTAssertFalse(motionTapRuns)
        move(30, 0)
        drainMainQueue()
        process(native(3, .up))
        now += 0.2
        process(native(3, .down))
        XCTAssertEqual(keys, [paste])
        process(native(3, .up))
        process(native(3, .down))
        move(30, 0)
        drainMainQueue()
        wait(0.36)
        XCTAssertEqual(keys, [paste, cut])
        process(native(3, .up))
    }

    /// The middle button without a Click binding: beside a Double Click it can be dragged
    /// with at once; beside a Hold, the Hold comes also when the hand is not still.
    func testTheMiddleButtonsOwnDrag() {
        bind([binding(2, .doubleClick, "paste")])
        process(native(2, .down))
        XCTAssertTrue(motionTapRuns)
        move(30, 0)
        drainMainQueue()
        XCTAssertEqual(mouseEvents.map(\.type), [.otherMouseDown], "before the hold time")
        XCTAssertEqual(mouseEvents.map(\.button), [2])
        process(native(2, .up))
        XCTAssertEqual(mouseEvents.map(\.type), [.otherMouseDown, .otherMouseUp])
        XCTAssertFalse(motionTapRuns)

        mouseEvents = []
        bind([binding(2, .doubleClick, "paste"), binding(2, .hold, "copy")])
        process(native(2, .down))
        XCTAssertFalse(motionTapRuns)
        move(30, 0)
        drainMainQueue()
        XCTAssertTrue(mouseEvents.isEmpty)
        wait(0.36)
        XCTAssertEqual(keys, [copy])
        process(native(2, .up))
        XCTAssertTrue(mouseEvents.isEmpty)
    }

    /// The cores stop while such a press waits, also between the movement that decided it
    /// and the main queue's next turn: nothing runs, and the motion tap goes.
    func testAStopWhileTheHandIsRead() {
        useGesture()
        bind([binding(3, .click, gesture), binding(3, .doubleClick, "copy")])
        for distance: CGFloat in [-5, -60] {
            process(hidPP(3, .down))
            XCTAssertTrue(motionTapRuns)
            move(0, distance)
            InputProcessor.shared.clearActiveBindings()
            XCTAssertFalse(motionTapRuns)
            drainMainQueue()
            wait(1)
            drainMainQueue()
            XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
            XCTAssertTrue(keys.isEmpty)
        }
    }

    // MARK: The other held things

    /// A press that waited opens the ring where the pointer is by then, not where it was
    /// pressed; one that did not wait, where it was pressed.
    func testTheShortcutRingOfAPressThatWaitedOpensAtThePointer() {
        let harness = RingHarness()
        ShortcutRingController.setTestingController(harness.controller)
        defer {
            InputProcessor.shared.clearActiveBindings()
            ShortcutRingController.setTestingController(nil)
        }
        let ring = SystemShortcut.shortcutRing.identifier
        harness.pointer = CGPoint(x: 700, y: 500)
        bind([binding(3, .click, "copy"), binding(3, .hold, ring)])
        process(native(3, .down))
        wait(0.36)
        XCTAssertTrue(harness.controller.isOpen)
        XCTAssertEqual(harness.controller.session.centre, CGPoint(x: 700, y: 500))
        process(native(3, .up))
        harness.controller.cancel()

        bind([binding(3, .click, ring)])
        process(native(3, .down))
        XCTAssertTrue(harness.controller.isOpen)
        XCTAssertNotEqual(harness.controller.session.centre, CGPoint(x: 700, y: 500), "at the press, (40, 40)")
        process(native(3, .up))
        harness.controller.cancel()
    }

    func testTheShortcutRingOnHoldOpensAtTheHoldTime() {
        let harness = RingHarness()
        ShortcutRingController.setTestingController(harness.controller)
        defer { ShortcutRingController.setTestingController(nil) }
        bind([binding(3, .click, "copy"), binding(3, .hold, SystemShortcut.shortcutRing.identifier)])
        process(hidPP(3, .down))
        XCTAssertFalse(harness.controller.isOpen)
        wait(0.36)
        XCTAssertTrue(harness.controller.isOpen)
        XCTAssertEqual(process(hidPP(3, .up)), .consumed, "the ring's release")
        harness.controller.cancel()
        XCTAssertTrue(keys.isEmpty)
    }

    func testGestureNavigationOnHoldStartsAtTheHoldTime() {
        bind([binding(3, .click, "copy"), binding(3, .hold, SystemShortcut.mouseGestureNavigation.identifier)])
        process(hidPP(3, .down))
        XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
        wait(0.36)
        XCTAssertTrue(InputProcessor.shared.hasActiveMouseGestureSessions)
        XCTAssertEqual(process(hidPP(3, .up)), .consumed)
        XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
    }

    /// Smart Zoom is no key but a gesture event: each kind of press sends one, a click at
    /// once, and its release nothing.
    func testSmartZoomOnEveryKindOfPressIsSentOnce() {
        let saved = ShortcutExecutor.shared.post
        defer { ShortcutExecutor.shared.post = saved }
        var zooms = 0
        ShortcutExecutor.shared.post = { event in
            XCTAssertEqual(NSEvent(cgEvent: event)?.type, .smartMagnify)
            zooms += 1
        }
        bind([
            binding(2, .click, "smartZoom"),
            binding(3, .click, "copy"), binding(3, .doubleClick, "smartZoom"), binding(4, .hold, "smartZoom"),
        ])
        XCTAssertEqual(process(native(2, .down)), .consumed)
        XCTAssertEqual(zooms, 1, "a click, at the press")
        XCTAssertEqual(process(native(2, .up)), .consumed)
        XCTAssertEqual(zooms, 1)

        process(native(3, .down))
        now += 0.08
        process(native(3, .up))
        now += 0.2
        XCTAssertEqual(zooms, 1, "it waits for the second press")
        process(native(3, .down))
        XCTAssertEqual(zooms, 2, "a double click")
        process(native(3, .up))
        wait(1)

        process(native(4, .down))
        XCTAssertEqual(zooms, 2)
        wait(0.36)
        XCTAssertEqual(zooms, 3, "a hold, at the hold time")
        process(native(4, .up))
        wait(1)
        XCTAssertEqual(zooms, 3)
        XCTAssertTrue(keys.isEmpty, "and no key, not Copy of the single click either")
        XCTAssertTrue(mouseEvents.isEmpty, "nor the button's own click")
    }

    func testDragToScrollOnHoldAndPrecisePointerOnDoubleClick() {
        let world = PointerScrollTestWorld()
        let controller = PointerScrollController(environment: world.environment)
        PointerScrollController.setTestingShared(controller)
        let recorder = PrecisePointerRecorder()
        PrecisePointer.shared.setTestingEnvironment(recorder.environment())
        defer {
            InputProcessor.shared.clearActiveBindings()
            PointerScrollController.setTestingShared(nil)
            PrecisePointer.shared.clearTestingEnvironment()
        }
        bind([binding(2, .hold, "scrollDrag"), binding(2, .doubleClick, SystemShortcut.precisePointer.identifier)])

        process(hidPP(2, .down))
        XCTAssertFalse(controller.isDragging)
        wait(0.36)
        XCTAssertTrue(controller.isDragging, "Drag to Scroll from the hold time")
        process(hidPP(2, .up))
        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(mouseEvents.isEmpty, "no click at its release")

        process(hidPP(2, .down))
        process(hidPP(2, .up))
        process(hidPP(2, .down))
        XCTAssertTrue(PrecisePointer.shared.isActive, "Precise Pointer while the second press is held")
        process(hidPP(2, .up))
        XCTAssertFalse(PrecisePointer.shared.isActive)
    }

    // MARK: Whose bindings

    /// The app in front decides at the press: its own Double Click there, none elsewhere
    /// (where the button runs at once).
    func testAnAppsOwnDoubleClick() {
        let safari = ShortcutRingChoice.FrontApp(bundlePath: "/Applications/Safari.app", executablePath: nil)
        let textEdit = ShortcutRingChoice.FrontApp(bundlePath: "/System/Applications/TextEdit.app", executablePath: nil)
        let saved = Options.shared.application.applications
        defer {
            Options.shared.application.applications = saved
            ButtonUtils.shared.invalidateCache()
        }
        let entry = Application(path: "/Applications/Safari.app")
        entry.setOwnButtonBindings([binding(3, .doubleClick, "paste")])
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [entry], matchKey: "path")
        var front: ShortcutRingChoice.FrontApp? = textEdit
        ButtonUtils.shared.frontApplication = { front }
        bind([binding(3, .click, "copy")])

        process(native(3, .down))
        XCTAssertEqual(keys, [copy], "in other apps at once")
        process(native(3, .up))

        front = safari
        process(native(3, .down))
        process(native(3, .up))
        process(native(3, .down))
        XCTAssertEqual(keys, [copy, paste])
        process(native(3, .up))
        XCTAssertEqual(lines.last, "Buttons: a press of button 3 was a double click, by the app's own buttons")

        // The app's own "Default" of the Double Click: no double click there.
        entry.setOwnButtonBindings([binding(3, .doubleClick, "")])
        Options.shared.markChanged(.application)
        ButtonUtils.shared.invalidateCache()
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, "cut")])
        process(native(3, .down))
        XCTAssertEqual(keys, [copy, paste, copy], "at once")
        process(native(3, .up))
    }

    /// A Logitech button with a Double Click binding goes to InputProcessor, whatever its
    /// Click binding: the probe leaves it, and its Logitech action runs once it is known.
    func testALogitechActionOfAButtonWithKindsRunsOnceTheKindIsKnown() {
        bind([binding(3, .click, "logiSmartShiftToggle"), binding(3, .doubleClick, "paste")])
        XCTAssertTrue(InputProcessor.shared.pressWaitsForItsKind(hidPP(3, .down), scope: .general))
        XCTAssertEqual(LogiIntegrationBridge.shared.dispatchLogiButtonEvent(hidPP(3, .down)), .consumed)
        XCTAssertEqual(LogiIntegrationBridge.shared.dispatchLogiButtonEvent(hidPP(3, .up)), .consumed)
        wait(0.6)
        XCTAssertEqual(logitechActions, ["logiSmartShiftToggle"])

        bind([binding(3, .click, "logiSmartShiftToggle")])
        XCTAssertFalse(InputProcessor.shared.pressWaitsForItsKind(hidPP(3, .down), scope: .general))
        XCTAssertEqual(LogiIntegrationBridge.shared.dispatchLogiButtonEvent(hidPP(3, .down)), .logiAction(name: "logiSmartShiftToggle"))
        _ = LogiIntegrationBridge.shared.dispatchLogiButtonEvent(hidPP(3, .up))
    }

    /// A press of `origin`'s mouse, through the bridge as its session sends it.
    @discardableResult
    private func press(_ code: UInt16, _ phase: InputPhase, on origin: InputEventOrigin) -> LogiDispatchResult {
        return LogiIntegrationBridge.shared.dispatchLogiButtonEvent(
            InputEvent(type: .mouse, code: code, modifiers: [], phase: phase, source: .hidPP, device: nil, origin: origin)
        )
    }

    /// A Logitech action that had to wait ran on some connected mouse, not on the one whose
    /// button was pressed: every kind names that mouse, and on a receiver its slot.
    func testALogitechActionThatWaitedNamesTheMouseThatWasPressed() {
        let receiver = NSObject()
        let mouse = InputEventOrigin(session: ObjectIdentifier(receiver), slot: 2)
        bind([
            binding(3, .click, "logiSmartShiftToggle"), binding(3, .doubleClick, "logiDPICycleUp"), binding(3, .hold, "logiHost2"),
        ])
        press(3, .down, on: mouse)
        press(3, .up, on: mouse)
        wait(0.6)
        press(3, .down, on: mouse)
        press(3, .up, on: mouse)
        press(3, .down, on: mouse)
        press(3, .up, on: mouse)
        press(3, .down, on: mouse)
        wait(ButtonPressKind.holdTime + 0.01)
        press(3, .up, on: mouse)
        XCTAssertEqual(logitechActions, ["logiSmartShiftToggle", "logiDPICycleUp", "logiHost2"])
        XCTAssertEqual(logitechOrigins, [mouse, mouse, mouse])
    }

    /// The same button pressed on two mice at nearly the same time is two clicks, each on
    /// its own mouse, not a double click.
    func testPressesThatWaitOnTwoMiceDoNotMix() {
        let receiver = NSObject()
        let one = InputEventOrigin(session: ObjectIdentifier(receiver), slot: 1)
        let two = InputEventOrigin(session: ObjectIdentifier(receiver), slot: 2)
        bind([binding(3, .click, "logiSmartShiftToggle"), binding(3, .doubleClick, "logiDPICycleUp")])
        press(3, .down, on: one)
        press(3, .up, on: one)
        wait(0.1)
        press(3, .down, on: two)
        press(3, .up, on: two)
        wait(0.6)
        XCTAssertEqual(logitechActions, ["logiSmartShiftToggle", "logiSmartShiftToggle"])
        XCTAssertEqual(logitechOrigins, [one, two])
    }

    /// The bridge answers a press with a Logitech action before `process`: a click of
    /// another button that waits for its second press still runs first.
    func testAPressWithALogitechActionSettlesTheClickThatWaits() {
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, "paste"), binding(4, .click, "logiSmartShiftToggle")])
        process(native(3, .down))
        process(native(3, .up))
        XCTAssertTrue(keys.isEmpty, "it waits")
        XCTAssertEqual(LogiIntegrationBridge.shared.dispatchLogiButtonEvent(hidPP(4, .down)), .logiAction(name: "logiSmartShiftToggle"))
        XCTAssertEqual(keys, [copy])
        _ = LogiIntegrationBridge.shared.dispatchLogiButtonEvent(hidPP(4, .up))
        wait(0.6)
        XCTAssertEqual(keys, [copy], "once")
    }

    /// A Double Click or Hold without an action, or with one this version does not run,
    /// is none: the button runs at once.
    func testAKindWithoutAnActionIsNone() {
        bind([binding(3, .click, "copy"), binding(3, .doubleClick, ""), binding(3, .hold, "someActionOfANewerVersion")])
        process(native(3, .down))
        XCTAssertEqual(keys, [copy])
        XCTAssertEqual(InputProcessor.shared.pendingPressCount, 0)
        process(native(3, .up))
    }

    /// The modifier keys: ⌘ and the button with only a Click of ⌘ goes by ⌘'s Click, and
    /// the button's Double Click (bound without modifier keys) still counts with ⌘ held.
    func testKindsAndModifierKeys() {
        let command = UInt(CGEventFlags.maskCommand.rawValue)
        bind([binding(3, .click, "copy", modifiers: command), binding(3, .doubleClick, "paste")])
        let down = InputEvent(type: .mouse, code: 3, modifiers: .maskCommand, phase: .down, source: .hidPP, device: nil)
        let up = InputEvent(type: .mouse, code: 3, modifiers: .maskCommand, phase: .up, source: .hidPP, device: nil)
        process(down)
        process(up)
        wait(0.6)
        XCTAssertEqual(keys, [copy], "⌘'s Click")
    }

    func testTheLogLineNamesNoAction() {
        XCTAssertEqual(
            InputProcessor.pressKindLine(.click(held: true, ownClick: false), code: 1006, appsOwn: false),
            "Buttons: a press of button 1006 was a click held past the hold time, its Click binding ran"
        )
        XCTAssertEqual(
            InputProcessor.pressKindLine(.click(held: true, ownClick: true, moved: true), code: 2, appsOwn: false),
            "Buttons: a press of button 2 was a click with a moving hand, the button's own click sent"
        )
        XCTAssertEqual(InputProcessor.pressKindLine(.hold, code: 4, appsOwn: true), "Buttons: a press of button 4 was a hold, by the app's own buttons")
    }
}

// MARK: - The Buttons lists

final class ButtonPressKindPreferencesTests: XCTestCase {

    private var savedBindings: [ButtonBinding] = []
    private var savedApplications: EnhanceArray<Application>!
    private var openedMenus: [NSPopUpButton] = []

    override func setUp() {
        super.setUp()
        savedBindings = Options.shared.buttons.binding
        savedApplications = Options.shared.application.applications
        Options.shared.buttons.binding = []
        openedMenus = []
    }

    override func tearDown() {
        Options.shared.buttons.binding = savedBindings
        Options.shared.application.applications = savedApplications
        savedApplications = nil
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    private func binding(_ code: UInt16, _ kind: ButtonPressKind = .click, _ action: String = "", modifiers: UInt = 0) -> ButtonBinding {
        return ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: modifiers, deviceFilter: nil, pressKind: kind),
            systemShortcutName: action, isEnabled: !action.isEmpty
        )
    }

    private func makePane(_ bindings: [ButtonBinding]) -> PreferencesButtonsViewController {
        Options.shared.buttons.binding = bindings
        let pane = PreferencesButtonsViewController()
        pane.deviceSource = ButtonsDeviceSource(
            captureStatus: { _ in .normal }, deviceName: { "MX Master 4" }, isBusy: { false }, refresh: {},
            warnBluetoothButton: { _ in }
        )
        pane.scrollHoldKeys = { [] }
        pane.holdKeysThatCatch = { [] }
        pane.startRecording = { _ in }
        pane.stopRecording = {}
        pane.presentOpenTarget = { _, _, _ in }
        pane.openActionMenu = { [unowned self] in self.openedMenus.append($0) }
        pane.presentPlaceMenu = { _, _ in }
        pane.showPane = { _ in }
        pane.paneUndoManager = UndoManager()
        _ = pane.view
        return pane
    }

    private func flush() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    // MARK: Names

    func testTheRowSaysHowTheButtonIsPressed() {
        let option = UInt(CGEventFlags.maskAlternate.rawValue)
        XCTAssertEqual(ButtonTriggerNaming.title(for: binding(3).triggerEvent), "Back button")
        XCTAssertEqual(ButtonTriggerNaming.title(for: binding(3, .doubleClick).triggerEvent), "Back button · Double Click")
        XCTAssertEqual(ButtonTriggerNaming.title(for: binding(2, .hold, modifiers: option).triggerEvent), "⌥ Middle button · Hold")
        XCTAssertEqual(ButtonTriggerNaming.capLabels(for: binding(3, .hold).triggerEvent), ["Back button", "Hold"])
        XCTAssertEqual(ButtonPressKind.allCases.map(\.localizedName), ["Click", "Double Click", "Hold"])
    }

    // MARK: The list

    /// A button of the mouse is its Click binding's row; a Double Click or a Hold is listed
    /// with the other buttons, and reads "Default" without an action.
    func testAKindIsListedWithTheOtherButtons() {
        let bindings = [binding(3, .click, "copy"), binding(3, .doubleClick, "paste"), binding(3, .hold)]
        let layout = ButtonsListLayout.make(bindings: bindings, mouse: .mxMaster4)
        XCTAssertEqual(layout.row(of: .back)?.binding?.id, bindings[0].id)
        XCTAssertEqual(layout.others.map(\.id), [bindings[1].id, bindings[2].id])
        XCTAssertEqual(ButtonDefaultOutcome.of(bindings[2].triggerEvent, bindings: bindings), .passes(nil))
        XCTAssertEqual(ButtonDefaultOutcome.of(bindings[2].triggerEvent, bindings: bindings).title, "Default")
    }

    // MARK: The menu

    func testTheMenuOfAMouseButtonEndsWithHowItIsPressed() throws {
        let pullDown = ButtonActionPullDown(binding: binding(3, .doubleClick, "copy"))
        XCTAssertTrue(pullDown.pressKindItems.isEmpty, "only where the owner hears of them")
        var chosen: [ButtonPressKind] = []
        pullDown.onPressKindChosen = { chosen.append($0) }
        let menu = try XCTUnwrap(pullDown.menu)
        let last = Array(menu.items.suffix(4))
        XCTAssertTrue(last[0].isSeparatorItem)
        XCTAssertEqual(last.dropFirst().map(\.title), ["Click", "Double Click", "Hold"])
        XCTAssertTrue(pullDown.pressKindItems.allSatisfy { !$0.isHidden })
        pullDown.menuWillOpen(menu)
        XCTAssertEqual(pullDown.pressKindItems.map(\.state), [.off, .on, .off])
        XCTAssertEqual(pullDown.shownActionItem?.item.state, .on, "the action keeps its tick")
        pullDown.pressKindSelected(pullDown.pressKindItems[2])
        XCTAssertEqual(chosen, [.hold])

        // A key, and the left button, have Click alone.
        pullDown.configure(with: ButtonBinding(
            triggerEvent: RecordedEvent(type: .keyboard, code: 96, modifiers: 0, deviceFilter: nil),
            systemShortcutName: "copy", isEnabled: true
        ))
        XCTAssertTrue(pullDown.pressKindItems.allSatisfy(\.isHidden))
        XCTAssertFalse(pullDown.pressKindItems.isEmpty)
    }

    /// Double Click in the menu of a button of the mouse: its binding becomes the Double
    /// Click (with the other buttons), the button's row reads "Default"; Undo puts it back.
    func testChoosingAKindMovesTheBindingAndUndoPutsItBack() throws {
        let back = binding(3, .click, "copy")
        let pane = makePane([back])
        XCTAssertEqual(pane.layout.row(of: .back)?.binding?.id, back.id)
        let undo = try XCTUnwrap(pane.paneUndoManager)
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        pane.setPressKind(ofRow: AnyHashable(ButtonsMousePart.back), to: .doubleClick)
        undo.endUndoGrouping()

        XCTAssertNil(pane.layout.row(of: .back)?.binding, "Default")
        XCTAssertEqual(Options.shared.buttons.binding.map(\.triggerEvent.pressKind), [.doubleClick])
        XCTAssertEqual(Options.shared.buttons.binding.first?.id, back.id)
        XCTAssertEqual(pane.list.selectedID, AnyHashable(back.id), "the selection goes with it")
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Change Press")

        undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding.map(\.triggerEvent.pressKind), [.click])
        XCTAssertEqual(pane.layout.row(of: .back)?.binding?.id, back.id)
    }

    /// A kind the button has already: the two merge (this row keeps its action).
    func testChoosingAKindTheButtonHasMergesTheTwo() {
        let click = binding(3, .click, "copy")
        let double = binding(3, .doubleClick, "paste")
        let pane = makePane([click, double])
        pane.setPressKind(ofRow: AnyHashable(ButtonsMousePart.back), to: .doubleClick)
        XCTAssertEqual(Options.shared.buttons.binding.map(\.id), [click.id])
        XCTAssertEqual(Options.shared.buttons.binding.map(\.systemShortcutName), ["copy"])
        XCTAssertEqual(Options.shared.buttons.binding.map(\.triggerEvent.pressKind), [.doubleClick])
    }

    /// A button of the mouse without a binding: a Hold of it is added without an action,
    /// selected, and its menu opens.
    func testChoosingAKindOnAButtonWithoutABindingAddsOne() throws {
        let pane = makePane([])
        pane.setPressKind(ofRow: AnyHashable(ButtonsMousePart.back), to: .hold)
        let added = try XCTUnwrap(Options.shared.buttons.binding.first)
        XCTAssertEqual(added.triggerEvent.pressKind, .hold)
        XCTAssertEqual(added.triggerEvent.code, pane.layout.row(of: .back).map { _ in added.triggerEvent.code })
        XCTAssertEqual(added.systemShortcutName, "")
        XCTAssertEqual(pane.list.selectedID, AnyHashable(added.id))
        flush()
        XCTAssertEqual(openedMenus.count, 1)
        pane.setPressKind(ofRow: AnyHashable(ButtonsMousePart.back), to: .click)
        XCTAssertEqual(Options.shared.buttons.binding.count, 1, "Click of a row without a binding: nothing")
    }

    /// The three join the menu there is: it was built a second time for every row.
    func testTheKindsJoinTheMenuThereIs() throws {
        let pullDown = ButtonActionPullDown(binding: binding(3, .click, "copy"))
        let menu = try XCTUnwrap(pullDown.menu)
        let count = menu.items.count
        pullDown.onPressKindChosen = { _ in }
        XCTAssertTrue(pullDown.menu === menu)
        XCTAssertEqual(menu.items.count, count + 4, "a separator and the three")
        pullDown.onPressKindChosen = nil
        XCTAssertTrue(pullDown.pressKindItems.isEmpty)
        XCTAssertEqual(pullDown.menu?.items.count, count)
    }

    /// A Hold without an action does what the button's Click does, and its line says so (it
    /// said "Does what the mouse does on its own.", also while the Click runs Copy). With ⌥
    /// it runs the Hold bound without modifier keys, as a Click does.
    func testAKindWithoutAnActionSaysWhatItsPressDoes() throws {
        let click = binding(3, .click, "copy")
        let hold = binding(3, .hold)
        var row = try XCTUnwrap(makePane([click, hold]).row(for: AnyHashable(hold.id)))
        XCTAssertEqual(row.explanation, "Does what the button's Click does.")
        XCTAssertEqual(row.defaultTitle, "Default")

        let optionHold = binding(3, .hold, modifiers: UInt(CGEventFlags.maskAlternate.rawValue))
        row = try XCTUnwrap(makePane([click, binding(3, .hold, "paste"), optionHold]).row(for: AnyHashable(optionHold.id)))
        XCTAssertEqual(row.explanation, "A press runs Paste.")
        XCTAssertEqual(row.defaultTitle, "No Action")
    }

    // MARK: An app's own

    private func makeAppPart(_ entry: Application) -> ApplicationButtonsViewController {
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [entry], matchKey: "path")
        let part = ApplicationButtonsViewController(application: entry)
        part.deviceSource = ButtonsDeviceSource(
            captureStatus: { _ in .normal }, deviceName: { "MX Master 3S" }, isBusy: { false }, refresh: {},
            warnBluetoothButton: { _ in }
        )
        part.holdKeysThatCatch = { [] }
        part.presentMenu = { _, _ in }
        part.openActionMenu = { _ in }
        part.startRecording = { _ in }
        part.stopRecording = {}
        part.presentOpenTarget = { _, _, _ in }
        part.paneUndoManager = UndoManager()
        _ = part.view
        return part
    }

    /// "+" of an app's Buttons: a Double Click or a Hold that Buttons gives an action starts
    /// with that action, as a Click does. It started without one, which took the action
    /// away in that app at once.
    func testAnAppsNewKindStartsWithTheActionItHasInOtherApps() throws {
        Options.shared.buttons.binding = [
            binding(3, .click, "copy"), binding(3, .doubleClick, "paste"), binding(3, .hold, "undo"),
        ]
        let general = Options.shared.buttons.binding
        let entry = Application(path: "/Applications/Safari.app")
        let part = makeAppPart(entry)
        let double = binding(3, .doubleClick).triggerEvent
        XCTAssertEqual(part.replacedNote(for: double, by: SystemShortcut.shortcutRing), "Replaces: Paste")

        let item = try XCTUnwrap(part.makeAddMenu().items.first { $0.title == "Back button · Double Click: Paste" })
        part.addChosen(item)
        let own = try XCTUnwrap(entry.ownButtonBindings.first)
        XCTAssertEqual(entry.ownButtonBindings.count, 1)
        XCTAssertEqual(own.triggerEvent.pressKind, .doubleClick)
        XCTAssertEqual(own.systemShortcutName, "paste")
        XCTAssertTrue(own.isEnabled)
        XCTAssertEqual(
            ApplicationButtons.merged(general: general, own: entry.ownButtonBindings).map(\.systemShortcutName),
            general.map(\.systemShortcutName), "nothing changes until another action is chosen"
        )

        // A Hold recorded on the receiver is the Hold stored over Bluetooth.
        let logitechHold = binding(LogiCenter.shared.scrollioCode(for: .back), .hold).triggerEvent
        XCTAssertEqual(ApplicationButtonsViewController.newBinding(for: logitechHold, general: general).systemShortcutName, "undo")
        // A Click never lends its action to the other two.
        XCTAssertEqual(
            ApplicationButtonsViewController.newBinding(for: double, general: [general[0]]).systemShortcutName, ""
        )
    }

    /// The line and "Same as Other Apps (…)" of an app's own Double Click or Hold name the
    /// action it has in other apps (they said "Default").
    func testAnAppsOwnKindSaysWhatItDoesInOtherApps() throws {
        Options.shared.buttons.binding = [binding(3, .click, "copy"), binding(3, .hold, "undo")]
        let entry = Application(path: "/Applications/Safari.app")
        entry.setOwnButtonBindings([binding(3, .hold, "paste"), binding(3, .doubleClick, "paste")])
        let rows = makeAppPart(entry).rows
        XCTAssertEqual(rows.map(\.explanation), ["In other apps: Undo", "In other apps: Default"])
        XCTAssertEqual(rows.map { $0.pullDown.sameAsOtherAppsItem?.title }, [
            "Same as Other Apps (Undo)", "Same as Other Apps (Default)",
        ])
    }

    /// An app's own binding: its kind changes, another of the app with that trigger goes,
    /// and Undo puts both back.
    func testAnAppsOwnBindingGetsAKind() throws {
        let entry = Application(path: "/Applications/Safari.app")
        let click = binding(3, .click, "copy")
        let hold = binding(3, .hold, "paste")
        entry.setOwnButtonBindings([click, hold])
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [entry], matchKey: "path")
        let part = ApplicationButtonsViewController(application: entry)
        part.deviceSource = ButtonsDeviceSource(
            captureStatus: { _ in .normal }, deviceName: { "MX Master 3S" }, isBusy: { false }, refresh: {},
            warnBluetoothButton: { _ in }
        )
        part.holdKeysThatCatch = { [] }
        part.presentMenu = { _, _ in }
        part.openActionMenu = { _ in }
        part.startRecording = { _ in }
        part.stopRecording = {}
        part.presentOpenTarget = { _, _, _ in }
        let undo = UndoManager()
        undo.groupsByEvent = false
        part.paneUndoManager = undo
        _ = part.view
        XCTAssertEqual(part.row(for: AnyHashable(hold.id))?.titleLabel.stringValue, "Back button · Hold")
        XCTAssertNotNil(part.row(for: AnyHashable(click.id))?.pullDown.pressKindItems.first)

        undo.beginUndoGrouping()
        part.setPressKind(of: click.id, to: .hold)
        undo.endUndoGrouping()
        XCTAssertEqual(entry.ownButtonBindings.map(\.id), [click.id])
        XCTAssertEqual(entry.ownButtonBindings.map(\.triggerEvent.pressKind), [.hold])
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Change Press")

        undo.undo()
        XCTAssertEqual(Set(entry.ownButtonBindings.map(\.id)), [click.id, hold.id])
        XCTAssertEqual(entry.ownButtonBindings.first { $0.id == click.id }?.triggerEvent.pressKind, .click)
    }
}
