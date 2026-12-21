import XCTest
@testable import Scrollio_Debug

/// "Follow the hand" end to end inside Scrollio: settings, the InputProcessor wiring with a
/// recording dock swipe driver, and the mode rules of the gesture controls. No event is ever posted.
final class MouseGestureInteractiveModeTests: XCTestCase {

    private enum SwipeCall: Equatable {
        case begin(DockSwipeAxis)
        case update(Double)
        case end(Double)
        case cancel
    }

    private var swipeCalls: [SwipeCall] = []
    private var isSynthesizerAvailable = true
    private var clock: TimeInterval = 100
    private var screen = InteractiveGestureScreen(width: 937, spaceCount: nil, frameDuration: 1.0 / 60.0)
    /// Flushes the processor asked for; a test runs them when "the next frame" should happen.
    private var scheduledWork: [(delay: TimeInterval, work: () -> Void)] = []

    private var pointerAssociations: [Bool] = []
    private var pointerWarps: [CGPoint] = []
    /// The gesture controls under test; their controls' targets are weak.
    private var retainedControls: [MouseGestureSettingsControls] = []
    private let pointerAnchor = CGPoint(x: 100, y: 100)

    override func setUp() {
        super.setUp()
        Options.shared.buttons.binding = []
        Options.shared.gesture = .default
        swipeCalls = []
        isSynthesizerAvailable = true
        clock = 100
        screen = InteractiveGestureScreen(width: 937, spaceCount: nil, frameDuration: 1.0 / 60.0)
        scheduledWork = []
        pointerAssociations = []
        pointerWarps = []

        let anchor = pointerAnchor
        MouseGesturePointerLock.shared.setTestingDriver(MouseGesturePointerDriver(
            currentLocation: { anchor },
            setAssociated: { [weak self] in self?.pointerAssociations.append($0) },
            warp: { [weak self] in self?.pointerWarps.append($0) }
        ))
        DockSwipeSynthesizer.shared.setTestingDriver(DockSwipeDriver(
            isAvailable: { [weak self] in self?.isSynthesizerAvailable ?? false },
            begin: { [weak self] in self?.swipeCalls.append(.begin($0)) },
            update: { [weak self] in self?.swipeCalls.append(.update($0)) },
            end: { [weak self] in self?.swipeCalls.append(.end($0)) },
            cancel: { [weak self] in self?.swipeCalls.append(.cancel) }
        ))
        InputProcessor.shared.setTestingInteractiveGestureEnvironment(InteractiveGestureEnvironment(
            screen: { [weak self] in self?.screen ?? InteractiveGestureEnvironment.fallbackScreen },
            now: { [weak self] in self?.clock ?? 0 },
            schedule: { [weak self] delay, work in self?.scheduledWork.append((delay, work)) }
        ))
        ButtonUtils.shared.invalidateCache()
        MouseInteractionSessionController.shared.setTestingMotionTapHooks()
        MouseInteractionSessionController.shared.clearAllSessions()
        ShortcutExecutor.shared.setTestingMouseEventObserver()
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver()
        InputProcessor.shared.clearActiveBindings()
        // Nothing shows, also nothing the Dock named in another test.
        InputProcessor.shared.surroundingsChanged(.dockStarted)
    }

    override func tearDown() {
        // Gesture actions and terminal swipe events are queued; drain them while the test
        // doubles are still installed.
        waitForMainQueue()
        InputProcessor.shared.clearActiveBindings()
        InputProcessor.shared.surroundingsChanged(.dockStarted)
        InputProcessor.shared.setTestingDockViewWatch(nil)
        InputProcessor.shared.clearTestingInteractiveGestureEnvironment()
        DockSwipeSynthesizer.shared.clearTestingDriver()
        MouseInteractionSessionController.shared.clearAllSessions()
        MouseInteractionSessionController.shared.clearTestingMotionTapHooks()
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        ShortcutExecutor.shared.clearTestingKeyboardShortcutObserver()
        MouseGesturePointerLock.shared.clearTestingDriver()
        Options.shared.gesture = .default
        Options.shared.buttons.binding = []
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    // MARK: - Settings

    func testModeDefaultsToDiscrete() {
        XCTAssertEqual(MouseGestureSettings.default.mode, .discrete)
        XCTAssertEqual(MouseGestureSettings.default.trackingSpeed, 1)
    }

    func testOldSettingsWithoutModeDecodeAsDiscrete() throws {
        // Written by a build that did not know the mode or the tracking speed.
        let json = """
        {"upAction":"missionControl","downAction":"appExpose","leftAction":"","rightAction":"moveSpaceRight",
         "clickAction":"copy","invertHorizontal":true,"freezePointer":false}
        """
        let settings = try JSONDecoder().decode(MouseGestureSettings.self, from: Data(json.utf8))
        XCTAssertEqual(settings.mode, .discrete)
        XCTAssertEqual(settings.trackingSpeed, 1)
        XCTAssertEqual(settings.leftAction, "")
        XCTAssertEqual(settings.clickAction, "copy")
        XCTAssertTrue(settings.invertHorizontal)
        XCTAssertFalse(settings.freezePointer)
    }

    func testUnknownOrMalformedModeFallsBackToDiscreteWithoutLosingOtherSettings() throws {
        for mode in ["\"holographic\"", "\"\"", "7", "null", "{\"a\":1}", "true"] {
            let json = "{\"leftAction\":\"copy\",\"invertHorizontal\":true,\"mode\":\(mode),\"trackingSpeed\":2}"
            let settings = try JSONDecoder().decode(MouseGestureSettings.self, from: Data(json.utf8))
            XCTAssertEqual(settings.mode, .discrete, "mode \(mode)")
            XCTAssertEqual(settings.leftAction, "copy", "mode \(mode)")
            XCTAssertTrue(settings.invertHorizontal, "mode \(mode)")
            XCTAssertEqual(settings.trackingSpeed, 2, "mode \(mode)")
        }
    }

    func testInteractiveModeRoundTripsAsAString() throws {
        var settings = MouseGestureSettings.default
        settings.mode = .interactive
        settings.trackingSpeed = 1.5
        let data = try JSONEncoder().encode(settings)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["mode"] as? String, "interactive")
        XCTAssertEqual(object["trackingSpeed"] as? Double, 1.5)
        XCTAssertEqual(try JSONDecoder().decode(MouseGestureSettings.self, from: data), settings)
    }

    func testTrackingSpeedIsClampedEverywhere() throws {
        func decodedSpeed(_ raw: String) throws -> Double {
            let json = "{\"mode\":\"interactive\",\"trackingSpeed\":\(raw)}"
            let settings = try JSONDecoder().decode(MouseGestureSettings.self, from: Data(json.utf8))
            XCTAssertEqual(settings.mode, .interactive, "speed \(raw)")
            return settings.trackingSpeed
        }
        XCTAssertEqual(try decodedSpeed("10"), 3)
        XCTAssertEqual(try decodedSpeed("0.1"), 0.5)
        XCTAssertEqual(try decodedSpeed("-4"), 0.5)
        XCTAssertEqual(try decodedSpeed("2.25"), 2.25)
        XCTAssertEqual(try decodedSpeed("\"fast\""), 1, "a malformed speed falls back to the default")
        XCTAssertEqual(try decodedSpeed("null"), 1)

        var settings = MouseGestureSettings.default
        settings.trackingSpeed = 99
        XCTAssertEqual(settings.trackingSpeed, 3)
        settings.trackingSpeed = .nan
        XCTAssertEqual(settings.trackingSpeed, 1)
        XCTAssertEqual(
            MouseGestureSettings(
                upAction: "", downAction: "", leftAction: "", rightAction: "", clickAction: "",
                invertHorizontal: false, freezePointer: false, mode: .interactive, trackingSpeed: 0
            ).trackingSpeed,
            0.5
        )
    }

    // MARK: - Settings: "Up and Down follow the hand too"

    /// The names of the gesture entry as 1.1.1 writes it.
    private static let entryNamesFromBefore: Set<String> = [
        "upAction", "downAction", "leftAction", "rightAction", "clickAction",
        "invertHorizontal", "freezePointer", "mode", "trackingSpeed", "deviceTracking", "hapticFeedback",
    ]

    private func storedObject(of settings: MouseGestureSettings) throws -> [String: Any] {
        let data = try JSONEncoder().encode(settings)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// What 1.1.1 reads of a gesture entry: its decoder's names and fallbacks, kept here as
    /// they were (`MouseGestureSettings.init(from:)` of v1.1.1), so that a newer entry can be
    /// shown to read there as its own.
    private struct EntryAsVersion111Reads: Decodable, Equatable {
        var upAction: String
        var downAction: String
        var invertHorizontal: Bool
        var freezePointer: Bool
        var mode: String
        var trackingSpeed: Double
        var deviceTracking: Bool
        var hapticFeedback: Bool

        private enum CodingKeys: String, CodingKey {
            case upAction, downAction, invertHorizontal, freezePointer, mode, trackingSpeed, deviceTracking, hapticFeedback
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            upAction = try c.decodeIfPresent(String.self, forKey: .upAction) ?? "missionControl"
            downAction = try c.decodeIfPresent(String.self, forKey: .downAction) ?? "appExpose"
            invertHorizontal = try c.decodeIfPresent(Bool.self, forKey: .invertHorizontal) ?? false
            freezePointer = try c.decodeIfPresent(Bool.self, forKey: .freezePointer) ?? true
            let storedMode = (try? c.decodeIfPresent(String.self, forKey: .mode)) ?? nil
            mode = storedMode.flatMap { ["discrete", "interactive"].contains($0) ? $0 : nil } ?? "discrete"
            trackingSpeed = ((try? c.decodeIfPresent(Double.self, forKey: .trackingSpeed)) ?? nil) ?? 1
            deviceTracking = ((try? c.decodeIfPresent(Bool.self, forKey: .deviceTracking)) ?? nil) ?? false
            hapticFeedback = ((try? c.decodeIfPresent(Bool.self, forKey: .hapticFeedback)) ?? nil) ?? true
        }
    }

    func testTheDefaultsHaveTheFollowSwitchOff() {
        XCTAssertFalse(MouseGestureSettings.default.actionsFollowHand)
        XCTAssertFalse(MouseGestureSettings.default.actionsFollowNow)
        XCTAssertEqual(MouseGestureSettings.default.mode, .discrete)
        XCTAssertFalse(
            MouseGestureSettings(
                upAction: "", downAction: "", leftAction: "", rightAction: "", clickAction: "",
                invertHorizontal: false, freezePointer: false, mode: .interactive
            ).actionsFollowHand,
            "an initialiser that does not name it leaves it off"
        )
    }

    /// The update changes nothing for anybody: an entry from 1.1.1 with "Follow the hand" on
    /// reads with the switch off and every other value as stored, and is written with the
    /// same eleven names.
    func testAnEntryFromBeforeHasTheFollowSwitchOffAndIsWrittenAsBefore() throws {
        let json = """
        {"upAction":"missionControl","downAction":"appExpose","leftAction":"navigateBack","rightAction":"navigateForward",
         "clickAction":"showDesktop","invertHorizontal":true,"freezePointer":false,"mode":"interactive",
         "trackingSpeed":1.75,"deviceTracking":true,"hapticFeedback":false}
        """
        let settings = try JSONDecoder().decode(MouseGestureSettings.self, from: Data(json.utf8))
        XCTAssertFalse(settings.actionsFollowHand)
        XCTAssertFalse(settings.actionsFollowNow)
        XCTAssertEqual(settings.mode, .interactive)
        XCTAssertEqual(settings.trackingSpeed, 1.75)
        XCTAssertEqual(settings.leftAction, "navigateBack")
        XCTAssertEqual(settings.clickAction, "showDesktop")
        XCTAssertTrue(settings.invertHorizontal)
        XCTAssertFalse(settings.freezePointer)
        XCTAssertTrue(settings.deviceTracking)
        XCTAssertFalse(settings.hapticFeedback)

        let written = try storedObject(of: settings)
        XCTAssertEqual(Set(written.keys), Self.entryNamesFromBefore, "written as before")
        let before = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary)
        XCTAssertEqual(written as NSDictionary, before, "and with the same values")
    }

    /// One JSON boolean, "actionsFollowHand", written only while the switch is on.
    func testTheFollowSwitchRoundTripsAndIsWrittenOnlyWhileOn() throws {
        var settings = MouseGestureSettings.default
        settings.mode = .interactive
        settings.actionsFollowHand = true
        XCTAssertTrue(settings.actionsFollowNow)
        let on = try storedObject(of: settings)
        XCTAssertEqual(Set(on.keys), Self.entryNamesFromBefore.union(["actionsFollowHand"]))
        let stored = try XCTUnwrap(on["actionsFollowHand"] as? NSNumber)
        XCTAssertEqual(CFGetTypeID(stored), CFBooleanGetTypeID(), "a JSON boolean")
        XCTAssertTrue(stored.boolValue)
        XCTAssertEqual(try JSONDecoder().decode(MouseGestureSettings.self, from: try JSONEncoder().encode(settings)), settings)

        settings.actionsFollowHand = false
        XCTAssertEqual(Set(try storedObject(of: settings).keys), Self.entryNamesFromBefore, "off: the name is not written")
        XCTAssertEqual(try JSONDecoder().decode(MouseGestureSettings.self, from: try JSONEncoder().encode(settings)), settings)

        // A stored "false" (another program's file) is off like a missing name.
        let explicit = try JSONDecoder().decode(
            MouseGestureSettings.self, from: Data(#"{"mode":"interactive","actionsFollowHand":false}"#.utf8)
        )
        XCTAssertFalse(explicit.actionsFollowHand)
        XCTAssertEqual(explicit.mode, .interactive)
        XCTAssertEqual(Set(try storedObject(of: explicit).keys), Self.entryNamesFromBefore)

        // The switch is kept while the mode is "One action per hold", where it is not used.
        var discrete = MouseGestureSettings.default
        discrete.actionsFollowHand = true
        XCTAssertFalse(discrete.actionsFollowNow, "only used in \"Follow the hand\"")
        let back = try JSONDecoder().decode(MouseGestureSettings.self, from: try JSONEncoder().encode(discrete))
        XCTAssertTrue(back.actionsFollowHand)
        XCTAssertEqual(back.mode, .discrete)
    }

    func testAFollowSwitchThatIsNoBooleanIsOffAndTakesNothingWithIt() throws {
        for value in ["\"yes\"", "\"true\"", "1", "0.5", "null", "{}", "[]", "[true]"] {
            let json = "{\"upAction\":\"copy\",\"invertHorizontal\":true,\"mode\":\"interactive\",\"trackingSpeed\":2,"
                + "\"actionsFollowHand\":\(value)}"
            let settings = try JSONDecoder().decode(MouseGestureSettings.self, from: Data(json.utf8))
            XCTAssertFalse(settings.actionsFollowHand, "switch \(value)")
            XCTAssertEqual(settings.mode, .interactive, "switch \(value)")
            XCTAssertEqual(settings.upAction, "copy", "switch \(value)")
            XCTAssertTrue(settings.invertHorizontal, "switch \(value)")
            XCTAssertEqual(settings.trackingSpeed, 2, "switch \(value)")
        }
    }

    /// An older version reads a newer entry as its own, whatever the switch says: the mode
    /// is still "interactive", the actions keep their names, nothing else differs. (It
    /// ignores the name it does not know; the switch is gone once it writes the entry.)
    func testTheFollowSwitchNeverChangesWhatAnOlderVersionReads() throws {
        var settings = MouseGestureSettings.default
        settings.mode = .interactive
        settings.trackingSpeed = 2.5
        settings.upAction = SystemShortcut.showDesktop.identifier
        let off = try JSONEncoder().encode(settings)
        settings.actionsFollowHand = true
        let on = try JSONEncoder().encode(settings)

        let readOff = try JSONDecoder().decode(EntryAsVersion111Reads.self, from: off)
        let readOn = try JSONDecoder().decode(EntryAsVersion111Reads.self, from: on)
        XCTAssertEqual(readOn, readOff)
        XCTAssertEqual(readOn.mode, "interactive")
        XCTAssertEqual(readOn.trackingSpeed, 2.5)
        XCTAssertEqual(readOn.upAction, "showDesktop")
        XCTAssertEqual(readOn.downAction, "appExpose")

        var withoutTheSwitch = try storedObject(of: settings)
        withoutTheSwitch.removeValue(forKey: "actionsFollowHand")
        settings.actionsFollowHand = false
        XCTAssertEqual(withoutTheSwitch as NSDictionary, try storedObject(of: settings) as NSDictionary)
    }

    // MARK: - Follow mode drives the swipe

    func testFollowModeDrivesBeginUpdateEnd() {
        configureGestureBinding(mode: .interactive)
        let executed = recordKeyboardShortcuts()

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        XCTAssertTrue(MouseGesturePointerLock.shared.isLocked)

        // Movement only accumulates until the next frame.
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(scheduledWork.count, 1)
        runScheduledWork()
        assertSwipeCalls([.begin(.horizontal), .update(0.1)])

        // Several mouse events inside one frame become one update.
        advanceFrame()
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -30, deltaY: 1)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -30, deltaY: -1)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -40, deltaY: 0)
        XCTAssertEqual(scheduledWork.count, 1)
        runScheduledWork()
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .update(0.2)])

        // The release is handled inside the button tap callback: the terminal event waits.
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        XCTAssertEqual(swipeCalls.count, 3)
        XCTAssertFalse(MouseGesturePointerLock.shared.isLocked)
        waitForMainQueue()

        XCTAssertEqual(swipeCalls.count, 4)
        guard case .end(let velocity)? = swipeCalls.last else {
            return XCTFail("expected end, got \(swipeCalls)")
        }
        XCTAssertGreaterThan(velocity, 0, "still moving towards the next Space")
        XCTAssertTrue(executed().isEmpty, "sideways movement must not run the Left / Right actions")
        XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
        XCTAssertFalse(DockSwipeSynthesizer.shared.isActive)
    }

    func testFollowModeMovingBackCancels() {
        configureGestureBinding(mode: .interactive)

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -300, deltaY: 0)
        runScheduledWork()
        clock += 0.2
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 60, deltaY: 0)
        runScheduledWork()
        clock += 0.01
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        waitForMainQueue()

        assertSwipeCalls([.begin(.horizontal), .update(0.3), .update(0.24), .cancel])
    }

    func testFollowModeInvertHorizontalFlipsTheSwipe() {
        configureGestureBinding(mode: .interactive)
        Options.shared.gesture.invertHorizontal = true

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        runScheduledWork()

        assertSwipeCalls([.begin(.horizontal), .update(-0.1)])
    }

    func testFollowModeScalesWithTrackingSpeedAndSpaceCount() {
        configureGestureBinding(mode: .interactive)
        Options.shared.gesture.trackingSpeed = 2
        screen.spaceCount = 3 // one Space = 1.5 progress

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        runScheduledWork()
        advanceFrame()
        // Far past one Space: stops at one Space.
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -2000, deltaY: 0)
        runScheduledWork()

        assertSwipeCalls([.begin(.horizontal), .update(0.3), .update(1.5)])
    }

    func testClearActiveBindingsMidSwipeCancelsAtOnceAndReleasesThePointer() {
        configureGestureBinding(mode: .interactive)

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        runScheduledWork()
        XCTAssertTrue(DockSwipeSynthesizer.shared.isActive)
        XCTAssertTrue(MouseGesturePointerLock.shared.isLocked)

        InputProcessor.shared.clearActiveBindings()

        // Synchronous: sleep and quit cannot wait for the main queue.
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .cancel])
        XCTAssertFalse(DockSwipeSynthesizer.shared.isActive)
        XCTAssertFalse(MouseGesturePointerLock.shared.isLocked)
        XCTAssertEqual(pointerAssociations, [false, true])
        XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)

        // Late movement, a stale frame and the orphaned button-up change nothing.
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        runScheduledWork()
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .passthrough)
        waitForMainQueue()
        XCTAssertEqual(swipeCalls.count, 3)
    }

    func testClearActiveBindingsAfterReleaseDoesNotSendASecondTerminal() {
        configureGestureBinding(mode: .interactive)

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        runScheduledWork()
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        // The end is still queued when the cancel path runs.
        InputProcessor.shared.clearActiveBindings()
        waitForMainQueue()

        assertSwipeCalls([.begin(.horizontal), .update(0.1), .cancel])
    }

    func testFollowModeVerticalMovementRunsTheDiscreteAction() {
        configureGestureBinding(mode: .interactive)
        Options.shared.gesture.upAction = SystemShortcut.copy.identifier
        let executed = recordKeyboardShortcuts()

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -45)
        runScheduledWork()
        waitForMainQueue()

        let expected = resolvedShortcut(SystemShortcut.copy)
        XCTAssertEqual(executed().count, 1)
        XCTAssertEqual(executed().first?.0, expected.code)
        XCTAssertEqual(executed().first?.1, expected.flags)

        // Sideways afterwards neither swipes nor runs Left / Right; the release is no click.
        advanceFrame()
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -300, deltaY: 0)
        runScheduledWork()
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        waitForMainQueue()

        XCTAssertEqual(executed().count, 1)
        XCTAssertEqual(swipeCalls, [])
    }

    func testFollowModeClickStillRunsTheClickAction() {
        configureGestureBinding(mode: .interactive)
        Options.shared.gesture.clickAction = SystemShortcut.copy.identifier
        let executed = recordKeyboardShortcuts()

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 2, deltaY: -1)
        runScheduledWork()
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        waitForMainQueue()

        let expected = resolvedShortcut(SystemShortcut.copy)
        XCTAssertEqual(executed().count, 1)
        XCTAssertEqual(executed().first?.0, expected.code)
        XCTAssertEqual(executed().first?.1, expected.flags)
        XCTAssertEqual(swipeCalls, [])
    }

    func testReleaseBeforeTheFirstFrameStillFormsOneWholeSwipe() {
        configureGestureBinding(mode: .interactive)

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        XCTAssertEqual(swipeCalls, [], "nothing is posted inside the callbacks")
        waitForMainQueue()

        XCTAssertEqual(swipeCalls.count, 3)
        XCTAssertEqual(Array(swipeCalls.prefix(1)), [.begin(.horizontal)])
        guard case .end? = swipeCalls.last else { return XCTFail("expected end, got \(swipeCalls)") }

        // The frame that was scheduled for that movement finds nothing left to do.
        runScheduledWork()
        XCTAssertEqual(swipeCalls.count, 3)
    }

    /// Gesture Navigation on Click beside another kind: the press waits, and the hand's
    /// movement meanwhile is the swipe's.
    func testTheMovementOfAPressThatWaitedIsTheSwipes() {
        InputProcessor.shared.setTestingPressKindTiming(clock: { 100 }, doubleClickInterval: 0.5)
        InputProcessor.shared.setTestingPressKindLog { _ in }
        defer {
            InputProcessor.shared.clearActiveBindings()
            InputProcessor.shared.setTestingPressKindTiming(clock: nil)
            InputProcessor.shared.setTestingPressKindLog(nil)
        }
        func flick(_ distance: CGFloat, beside kind: ButtonPressKind, _ action: String) -> [SwipeCall] {
            configureGestureBinding(mode: .interactive)
            Options.shared.buttons.binding.append(ButtonBinding(
                triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil, pressKind: kind),
                systemShortcutName: action, isEnabled: true
            ))
            ButtonUtils.shared.invalidateCache()
            swipeCalls = []
            XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
            for _ in 0..<10 {
                InputProcessor.shared.handlePointerMovement(deltaX: -distance / 10, deltaY: 0, location: pointerAnchor)
            }
            XCTAssertEqual(swipeCalls, [], "nothing is posted inside the callbacks")
            XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
            waitForMainQueue()
            waitForMainQueue()
            return swipeCalls
        }
        let besideADoubleClick = flick(100, beside: .doubleClick, "copy")
        XCTAssertEqual(besideADoubleClick.count, 3, "\(besideADoubleClick)")
        XCTAssertEqual(besideADoubleClick.first, .begin(.horizontal))
        guard case .end? = besideADoubleClick.last else { return XCTFail("expected end, got \(besideADoubleClick)") }

        // Beside a Hold that reads the hand itself only the release tells: begun and let go
        // in one moment, a swipe gets no more than a quick flick's way.
        let quick = flick(120, beside: .hold, "scrollDrag")
        XCTAssertEqual(quick.first, .begin(.horizontal))
        let long = flick(600, beside: .hold, "scrollDrag")
        XCTAssertEqual(long.count, quick.count)
        for (one, other) in zip(long, quick) {
            switch (one, other) {
            case (.update(let a), .update(let b)), (.end(let a), .end(let b)): XCTAssertEqual(a, b, accuracy: 1e-6)
            default: XCTAssertEqual(one, other)
            }
        }
    }

    // MARK: - Frame pacing

    func testMovementIsFlushedAtMostOncePerDisplayFrame() {
        configureGestureBinding(mode: .interactive)
        screen.frameDuration = 0.010

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)

        // First movement after a pause: next main-queue turn.
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -20, deltaY: 0)
        XCTAssertEqual(scheduledWork.count, 1)
        XCTAssertEqual(scheduledWork[0].delay, 0)
        runScheduledWork()
        XCTAssertEqual(swipeCalls.count, 2)

        // 4 ms later the hand is still moving: the next flush waits for the rest of the frame.
        clock += 0.004
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -20, deltaY: 0)
        clock += 0.002
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -20, deltaY: 0)
        XCTAssertEqual(scheduledWork.count, 1, "one pending flush, however many events arrive")
        XCTAssertEqual(scheduledWork[0].delay, 0.006, accuracy: 1e-9)
        XCTAssertEqual(swipeCalls.count, 2)

        clock += 0.004
        runScheduledWork()
        assertSwipeCalls([.begin(.horizontal), .update(0.02), .update(0.06)])
    }

    func testMotionTapCallbackNeverDrivesTheSwipeDirectly() {
        configureGestureBinding(mode: .interactive)
        XCTAssertEqual(
            InputProcessor.shared.process(InputEvent(fromCGEvent: makeOtherMouseEvent(.otherMouseDown))),
            .consumed
        )

        let motion = makeMouseMoveEvent(deltaX: -100, deltaY: 0, location: pointerAnchor)
        MouseInteractionSessionController.shared.handleMotionTapEventForTests(motion)
        XCTAssertEqual(swipeCalls, [], "posting from the tap callback can time the tap out")

        runScheduledWork()
        assertSwipeCalls([.begin(.horizontal), .update(0.1)])
    }

    func testPointerFreezeWarpDeltaIsCompensated() {
        configureGestureBinding(mode: .interactive)
        XCTAssertEqual(
            InputProcessor.shared.process(InputEvent(fromCGEvent: makeOtherMouseEvent(.otherMouseDown))),
            .consumed
        )

        // The detach is not honoured: the pointer drifts 10 pt left and is warped back.
        let drifted = makeMouseMoveEvent(deltaX: -10, deltaY: 0, location: CGPoint(x: 90, y: 100))
        MouseInteractionSessionController.shared.handleMotionTapEventForTests(drifted)
        XCTAssertEqual(pointerWarps, [pointerAnchor])
        // macOS 27: the next event is back on the anchor and reports "hand (-10) + jump (+10)".
        let snappedBack = makeMouseMoveEvent(deltaX: 0, deltaY: 0, location: pointerAnchor)
        MouseInteractionSessionController.shared.handleMotionTapEventForTests(snappedBack)
        runScheduledWork()

        // The hand moved 20 pt in all; without the compensation the swipe would show 10.
        assertSwipeCalls([.begin(.horizontal), .update(0.02)])
    }

    // MARK: - Fallbacks

    func testDiscreteModeNeverTouchesTheSynthesizer() {
        configureGestureBinding(mode: .discrete)
        let executed = recordKeyboardShortcuts()

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -45, deltaY: 0)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        waitForMainQueue()

        let expected = resolvedShortcut(SystemShortcut.moveSpaceLeft)
        XCTAssertEqual(executed().count, 1)
        XCTAssertEqual(executed().first?.0, expected.code)
        XCTAssertEqual(swipeCalls, [])
        XCTAssertTrue(scheduledWork.isEmpty)
    }

    func testFollowModeFallsBackToDiscreteWhenTheSynthesizerIsUnavailable() {
        configureGestureBinding(mode: .interactive)
        isSynthesizerAvailable = false
        let executed = recordKeyboardShortcuts()

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -45, deltaY: 0)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        waitForMainQueue()

        let expected = resolvedShortcut(SystemShortcut.moveSpaceLeft)
        XCTAssertEqual(executed().count, 1)
        XCTAssertEqual(executed().first?.0, expected.code)
        XCTAssertEqual(swipeCalls, [])
    }

    // MARK: - Watchdog

    func testWatchdogCancelsTheSwipeAndTheNextPressStartsOver() {
        configureGestureBinding(mode: .interactive)

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        runScheduledWork()

        InputProcessor.shared.fireInteractiveGestureWatchdogForTests()
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .cancel])

        // The button-up was lost: movement no longer drags the desktop.
        advanceFrame()
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
        runScheduledWork()
        XCTAssertEqual(swipeCalls.count, 3)

        // A new press of the same button is a fresh hold, not a duplicate down.
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        advanceFrame()
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -50, deltaY: 0)
        runScheduledWork()
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        waitForMainQueue()

        XCTAssertEqual(swipeCalls.count, 6)
        XCTAssertEqual(Array(swipeCalls[3...4]), [.begin(.horizontal), .update(0.05)])
        guard case .end? = swipeCalls.last else { return XCTFail("expected end, got \(swipeCalls)") }
    }

    // MARK: - Synthetic release (the mouse went away mid-hold)

    func testSyntheticReleaseRevertsTheSwipeInsteadOfCommittingIt() {
        configureGestureBinding(mode: .interactive)

        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
        InputProcessor.shared.handleMouseGestureMovement(deltaX: -300, deltaY: 0)
        runScheduledWork()
        XCTAssertEqual(swipeCalls.first, .begin(.horizontal))

        // A real release here would end the swipe with a velocity and may switch Spaces.
        let synthetic = InputEvent(
            type: .mouse, code: 3, modifiers: [], phase: .up, source: .hidPP, device: nil,
            isSyntheticRelease: true
        )
        XCTAssertEqual(InputProcessor.shared.process(synthetic), .consumed)
        waitForMainQueue()

        XCTAssertEqual(swipeCalls.last, .cancel)
        XCTAssertFalse(swipeCalls.contains { if case .end = $0 { return true } else { return false } })
        XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
        XCTAssertFalse(MouseGesturePointerLock.shared.isLocked)
        XCTAssertFalse(MouseInteractionSessionController.shared.isMotionTapRunning)
    }

    // MARK: - Up and Down follow the hand too
    //
    // The hold with the switch "Up and Down follow the hand too" on: a direction whose
    // action shows a view of the Dock drives that view's motion with the hand instead of
    // running once. The swipe driver records, the Dock is never asked for real, and what
    // follows on "this Mac" is a value the test makes (never the Mac the tests run on).

    /// What reached the Dock, or was about to, in order: the swipe's calls, the settling of
    /// the swipe before an instant toggle, the toggle by name, a key.
    private enum DockVoice: Equatable {
        case swipe(SwipeCall)
        case settle
        case toggle(DockMode)
        case key(CGKeyCode)

        var isSwipe: Bool {
            if case .swipe = self { return true }
            return false
        }
    }

    private var dockVoices: [DockVoice] = []
    /// The voices that are no swipe call: what a hold asked of the Dock in one go.
    private var instantVoices: [DockVoice] { dockVoices.filter { !$0.isSwipe } }
    private var gestureLog: [String] = []
    private var hapticCues: [MouseGestureHapticCue] = []
    /// The frames of the screens of the Mac made up here.
    private var screenFrames: [CGRect] = []
    /// How often a hold asked what follows on this Mac.
    private var availabilityQuestions = 0

    /// The Dock's switches of a Mac whose trackpad gesture for App Exposé is on as well.
    private let appExposeOn = DockGestureSwitches(missionControl: true, showDesktop: true, launchpad: true, appExpose: true)

    /// A Mac on which Mission Control and Show Desktop follow: macOS 27, Apps held back
    /// unless `apps` says it follows (as every build has it).
    private func mac(
        swipe: Bool = true, post: Bool = true, major: Int = 27, switches: DockGestureSwitches = .allOn, apps: Bool = false
    ) -> DockFollowAvailability {
        return DockFollowAvailability(
            swipeIsAvailable: swipe, canPostEvents: post, majorVersion: major, switches: switches, appsMayFollow: apps
        )
    }

    /// "Follow the hand" on the screen of a Mac made up here, with recorders for everything
    /// a hold can do to the Dock. The screen is 1000 pt high, so 400 pt of travel are the
    /// whole of Mission Control or Show Desktop at Swipe speed 1, and 300 pt the whole of Apps.
    private func configureFollowing(
        up: String = "missionControl", down: String = "appExpose", on availability: DockFollowAvailability? = nil,
        follow: Bool = true, mode: MouseGestureMode = .interactive
    ) {
        configureGestureBinding(mode: mode)
        Options.shared.gesture.actionsFollowHand = follow
        Options.shared.gesture.upAction = up
        Options.shared.gesture.downAction = down
        screen.height = 1000
        dockVoices = []
        gestureLog = []
        hapticCues = []
        availabilityQuestions = 0
        screenFrames = [CGRect(x: 0, y: 0, width: 1512, height: 1000)]
        InputProcessor.shared.setTestingScreenFrames { [weak self] in self?.screenFrames ?? [] }

        DockSwipeSynthesizer.shared.setTestingDriver(DockSwipeDriver(
            isAvailable: { [weak self] in self?.isSynthesizerAvailable ?? false },
            begin: { [weak self] in self?.record(.begin($0)) },
            update: { [weak self] in self?.record(.update($0)) },
            end: { [weak self] in self?.record(.end($0)) },
            cancel: { [weak self] in self?.record(.cancel) },
            settle: { [weak self] in self?.dockVoices.append(.settle) }
        ))
        let answer = availability ?? mac()
        InputProcessor.shared.setTestingFollowAvailability { [weak self] in
            self?.availabilityQuestions += 1
            return answer
        }
        InputProcessor.shared.setTestingMouseGestureLog { [weak self] in self?.gestureLog.append($0) }
        InputProcessor.shared.setTestingGestureHapticPlayer { [weak self] cue, _ in self?.hapticCues.append(cue) }
        let toggleBefore = ShortcutExecutor.shared.toggleDockMode
        ShortcutExecutor.shared.toggleDockMode = { [weak self] mode in
            self?.dockVoices.append(.toggle(mode))
            return true
        }
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver { [weak self] code, _, _ in
            self?.dockVoices.append(.key(code))
        }
        addTeardownBlock { [weak self] in
            // What is still queued runs while the recorders are in place.
            self?.drainMainQueue()
            InputProcessor.shared.clearActiveBindings()
            InputProcessor.shared.setTestingFollowAvailability(nil)
            InputProcessor.shared.setTestingScreenFrames(nil)
            InputProcessor.shared.setTestingMouseGestureLog(nil)
            InputProcessor.shared.clearTestingGestureHapticPlayer()
            ShortcutExecutor.shared.toggleDockMode = toggleBefore
        }
    }

    private func record(_ call: SwipeCall) {
        swipeCalls.append(call)
        dockVoices.append(.swipe(call))
    }

    /// Asks for another answer to "what follows on this Mac" from the next hold on.
    private func setFollowAvailability(_ availability: DockFollowAvailability) {
        InputProcessor.shared.setTestingFollowAvailability { [weak self] in
            self?.availabilityQuestions += 1
            return availability
        }
    }

    /// macOS says the screens' parameters changed, and they did: another resolution.
    private func changeTheScreens() {
        screenFrames[0].size.width += 208
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
    }

    /// A hold's last swipe event waits one turn of the main queue, and its line in the log
    /// is written one turn after that.
    private func drainMainQueue() {
        waitForMainQueue()
        waitForMainQueue()
    }

    private func pressGestureButton() {
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .down)), .consumed)
    }

    /// The hand moves, and the frame that hands the movement on runs.
    private func moveHand(_ deltaX: CGFloat, _ deltaY: CGFloat) {
        advanceFrame()
        InputProcessor.shared.handleMouseGestureMovement(deltaX: deltaX, deltaY: deltaY)
        runScheduledWork()
    }

    /// The button comes up after the hand rested (`pause` seconds since its last movement).
    private func releaseGestureButton(after pause: TimeInterval = 0.2) {
        clock += pause
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()
    }

    /// One whole hold: press, the movements (one frame each), a rest, release.
    private func hold(_ movements: [(CGFloat, CGFloat)], rest: TimeInterval = 0.2) {
        pressGestureButton()
        for movement in movements {
            moveHand(movement.0, movement.1)
        }
        releaseGestureButton(after: rest)
    }

    /// Another app comes to the front, later than what macOS may say right after a hold's
    /// own motion (which changes nothing: `testAnAppSaidToComeToTheFrontRightAfterAHoldChangesNothing`).
    private func anotherAppComesToTheFront() {
        clock += DockFollowTuning.lateDesktopChange
        InputProcessor.shared.surroundingsChanged(.anotherApplicationCameToFront)
    }

    /// Nothing is taken to show any more (as when the Dock starts over), and the line about
    /// it is not among what a test reads next.
    private func forgetWhatShows() {
        InputProcessor.shared.surroundingsChanged(.dockStarted)
        drainMainQueue()
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hapticCues = []
    }

    /// Opens Mission Control with the hand (Up, past half), so that Scrollio believes it
    /// shows; then forgets what was recorded.
    private func openMissionControlWithTheHand(file: StaticString = #filePath, line: UInt = #line) {
        hold([(0, -240)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl, file: file, line: line)
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hapticCues = []
    }

    // MARK: A direction follows

    func testAHoldWhoseUpIsMissionControlFollowsTheHandAndRunsNoAction() {
        configureFollowing()

        pressGestureButton()
        clock += 0.048 - screen.frameDuration
        advanceFrame()
        // Movement only accumulates until the next frame; below 40 pt nothing is shown.
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -100)
        XCTAssertEqual(swipeCalls, [])
        runScheduledWork()
        // The motion begins where the action would have run, with the movement that got there.
        assertSwipeCalls([.begin(.vertical), .update(0.25)])
        XCTAssertTrue(MouseGesturePointerLock.shared.isLocked)

        moveHand(0, -100)
        // Sideways no longer counts, and going back undoes.
        moveHand(-300, 0)
        moveHand(0, 20)
        assertSwipeCalls([.begin(.vertical), .update(0.25), .update(0.5), .update(0.45)])
        moveHand(0, -20)

        // The release is handled inside the button tap callback: the terminal event waits.
        clock += 0.2
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        XCTAssertEqual(swipeCalls.count, 5)
        XCTAssertFalse(MouseGesturePointerLock.shared.isLocked)
        drainMainQueue()

        assertSwipeCalls([.begin(.vertical), .update(0.25), .update(0.5), .update(0.45), .update(0.5), .end(0)])
        XCTAssertEqual(instantVoices, [], "a hold that follows asks the Dock for nothing in one go: no toggle, no key")
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: missionControl, vertical +, began after 48 ms, 4 updates, "
                + "furthest 0.50, released at 0.50, 0.0/s: ended, expected to open",
        ])
        XCTAssertEqual(hapticCues, [.lockIn, .commit], "a light pulse as the motion begins, the stronger one as it is let go to open")
        XCTAssertEqual(availabilityQuestions, 1, "asked once, when the button went down")
        XCTAssertFalse(InputProcessor.shared.hasActiveMouseGestureSessions)
        XCTAssertFalse(DockSwipeSynthesizer.shared.isActive)
    }

    func testAFollowedMotionIsOneSidedAndStopsAtTheWholeView() {
        configureFollowing()

        pressGestureButton()
        moveHand(0, -100)
        moveHand(0, -2000)
        moveHand(0, 40)
        // Back through the start and far beyond: the desktop as it was, no other motion,
        // and Down's own action (Apps) does not run.
        moveHand(0, 3000)
        moveHand(0, -40)
        assertSwipeCalls([.begin(.vertical), .update(0.25), .update(1), .update(0.9), .update(0), .update(0.1)])
        moveHand(0, 400)
        releaseGestureButton()

        assertSwipeCalls([
            .begin(.vertical), .update(0.25), .update(1), .update(0.9), .update(0), .update(0.1), .update(0), .cancel,
        ])
        XCTAssertEqual(instantVoices, [])
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: missionControl, vertical +, began after 17 ms, 6 updates, "
                + "furthest 1.00, released at 0.00: cancelled",
        ])
        XCTAssertEqual(hapticCues, [.lockIn], "no stronger pulse for a motion that went back")
        XCTAssertNil(InputProcessor.shared.believedDockView)
    }

    func testAReleaseWhileMovingEndsWithTheHandsSpeedWithinItsBound() {
        configureFollowing()

        // 0.45 of the view in the 60 ms since the motion began: 7.5 views a second.
        pressGestureButton()
        clock = 101
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -100)
        runScheduledWork()
        clock = 101.03
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -40)
        runScheduledWork()
        clock = 101.06
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -40)
        runScheduledWork()
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()
        assertSwipeCalls([.begin(.vertical), .update(0.25), .update(0.35), .update(0.45), .end(7.5)])
        XCTAssertEqual(hapticCues, [.lockIn, .commit], "short of half, but still on its way at more than a view a second")
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: missionControl, vertical +, began after 1000 ms, 3 updates, "
                + "furthest 0.45, released at 0.45, 7.5/s: ended, expected to open",
        ])

        // A flick that arrives with the release is one whole swipe, and no faster than a
        // trackpad sends: 12 views a second. (Long after the first hold: nothing is
        // believed to show any more.)
        swipeCalls = []
        clock = 200
        pressGestureButton()
        clock = 200.001
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -200)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        XCTAssertEqual(swipeCalls, [], "nothing is posted inside the callbacks")
        drainMainQueue()
        assertSwipeCalls([.begin(.vertical), .update(0.5), .end(12)])
        XCTAssertEqual(instantVoices, [])
    }

    // MARK: A quick flick opens the view at once

    /// A quick flick used to open the view (the action ran at 40 pt). Followed with the
    /// hand it is a motion of a few hundredths of the way, let go fast, and whether the
    /// Dock finishes that is its own secret. So a hold that opens a view and is let go
    /// as expected to open while the view has moved less than a fifth of the way takes
    /// its motion back and runs the direction's action once, in one go.
    func testAQuickFlickOpensTheViewAtOnce() {
        configureFollowing()

        // 60 pt, all of it in the turn of the release: 0.15 of the way at nine views a second.
        pressGestureButton()
        clock += 0.05
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -60)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        XCTAssertEqual(dockVoices, [], "nothing is posted inside the callbacks")
        drainMainQueue()
        XCTAssertEqual(dockVoices, [
            .swipe(.begin(.vertical)), .swipe(.update(0.15)), .swipe(.cancel), .settle, .toggle(.missionControl),
        ])
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: missionControl, vertical +, began after 50 ms, 1 update, "
                + "furthest 0.15, released at 0.15, 9.0/s: cancelled, a flick: ran once",
            "Gestures: up ran missionControl",
        ])
        XCTAssertEqual(hapticCues, [.lockIn], "one light pulse, as when the action ran at 40 pt")
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl, "the toggle put it up")
        XCTAssertFalse(DockSwipeSynthesizer.shared.isActive)

        // The same flick again closes it: Mission Control is taken to show, so Up runs its
        // toggle at the usual 40 pt, and no motion begins.
        dockVoices = []
        gestureLog = []
        pressGestureButton()
        moveHand(0, -45)
        moveHand(0, -30)
        releaseGestureButton(after: 0.01)
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, [
            "Gestures: up did not follow the hand: missionControl, Mission Control was taken to show",
            "Gestures: up ran missionControl",
        ])
        XCTAssertNil(InputProcessor.shared.believedDockView, "the toggle closed it")

        // And the flick after that opens it as the first one did.
        dockVoices = []
        gestureLog = []
        pressGestureButton()
        moveHand(0, -45)
        moveHand(0, -30)
        releaseGestureButton(after: 0.01)
        XCTAssertEqual(dockVoices.suffix(3), [.swipe(.cancel), .settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog.count, 2)
        XCTAssertTrue(gestureLog.first?.hasSuffix("released at 0.19, 7.0/s: cancelled, a flick: ran once") == true, "\(gestureLog)")
    }

    /// A hold let go in the very turn its hand passed the starting distance: the motion
    /// begins and ends at once, and the speed it is given is the last few points over a
    /// whole frame (0.45 views a second here, for a hand that may have been flicking). The
    /// Dock would be told to begin and end a motion that shows nothing, and nothing would
    /// run, where the action ran at 40 pt before the direction could follow the hand. So it
    /// counts as a flick: the motion goes back and the action runs once.
    func testAHoldLetGoAsItsMotionBeginsRunsTheActionOnce() {
        configureFollowing(on: mac(apps: true))

        // Up: 39 pt, then 3 pt more with the release.
        pressGestureButton()
        moveHand(0, -39)
        XCTAssertEqual(dockVoices, [], "not yet past the starting distance")
        clock += 0.004
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -3)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        XCTAssertEqual(dockVoices, [], "nothing is posted inside the callbacks")
        drainMainQueue()
        XCTAssertEqual(dockVoices.first, .swipe(.begin(.vertical)))
        XCTAssertEqual(dockVoices.suffix(3), [.swipe(.cancel), .settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog.count, 2, "\(gestureLog)")
        XCTAssertTrue(gestureLog.first?.hasSuffix("cancelled, a flick: ran once") == true, "\(gestureLog)")
        XCTAssertEqual(gestureLog.last, "Gestures: up ran missionControl")
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl, "the toggle put it up")
        XCTAssertFalse(DockSwipeSynthesizer.shared.isActive)

        // Down, Apps: the same, by its key (with nothing showing).
        forgetWhatShows()
        pressGestureButton()
        moveHand(0, 39)
        clock += 0.004
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: 4)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()
        XCTAssertEqual(dockVoices.first, .swipe(.begin(.pinch)))
        XCTAssertEqual(dockVoices.suffix(3), [.swipe(.cancel), .settle, .key(resolvedShortcut(SystemShortcut.appExpose).code)])
        XCTAssertEqual(gestureLog.last, "Gestures: down ran appExpose")

        // A hold that leaves a view, let go as its motion begins: the motion goes back and
        // the view's own action closes it in one go.
        forgetWhatShows()
        openMissionControlWithTheHand()
        pressGestureButton()
        moveHand(0, 39)
        clock += 0.004
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: 3)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()
        XCTAssertEqual(dockVoices.first, .swipe(.begin(.vertical)))
        XCTAssertEqual(dockVoices.suffix(3), [.swipe(.cancel), .settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog.last, "Gestures: down ran missionControl")
        XCTAssertNil(InputProcessor.shared.believedDockView, "the toggle closed it")
    }

    /// Only a flick: a slow small move that is let go goes back and runs nothing, and from
    /// a fifth of the way on macOS decides, however fast the hand was.
    func testASlowSmallMoveGoesBackAndAFlickFromAFifthOnIsTheDocks() {
        configureFollowing()

        // 0.15 of the way, at rest.
        hold([(0, -60)])
        assertSwipeCalls([.begin(.vertical), .update(0.15), .end(0)])
        XCTAssertEqual(instantVoices, [], "nothing runs")
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // 0.15 of the way, heading back: cancelled, and still nothing runs.
        swipeCalls = []
        pressGestureButton()
        moveHand(0, -100)
        clock += 0.2
        moveHand(0, 40)
        releaseGestureButton(after: 0.01)
        assertSwipeCalls([.begin(.vertical), .update(0.25), .update(0.15), .cancel])
        XCTAssertEqual(instantVoices, [])

        // Exactly a fifth, fast: the Dock's.
        swipeCalls = []
        gestureLog = []
        pressGestureButton()
        clock += 0.05
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -80)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()
        assertSwipeCalls([.begin(.vertical), .update(0.2), .end(12)])
        XCTAssertEqual(instantVoices, [])
        XCTAssertEqual(gestureLog.count, 1)
        XCTAssertTrue(gestureLog.first?.hasSuffix("released at 0.20, 12.0/s: ended, expected to open") == true, "\(gestureLog)")
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
    }

    /// The pinch's two views flick the same way, each by its own action; an app's own set
    /// says so in both lines.
    func testAFlickRunsTheActionOfItsOwnDirection() {
        configureFollowing(up: "showDesktop", down: "appExpose", on: mac(apps: true))

        hold([(0, -60)], rest: 0.01)
        XCTAssertEqual(dockVoices, [
            .swipe(.begin(.pinch)), .swipe(.update(0.15)), .swipe(.cancel), .settle, .toggle(.showDesktop),
        ])
        XCTAssertEqual(gestureLog.last, "Gestures: up ran showDesktop")
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop, "the toggle put it up")

        // While Show Desktop shows, a flick down leaves it: the motion goes back, and Show
        // Desktop's own action closes it in one go. It is not Apps.
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hold([(0, 45)], rest: 0.01)
        assertSwipeCalls([.begin(.pinch), .update(-0.1125), .cancel])
        XCTAssertEqual(instantVoices, [.settle, .toggle(.showDesktop)])
        XCTAssertEqual(gestureLog, [
            "Gestures: down followed the hand: leaving showDesktop, pinch -, began after 17 ms, 1 update, "
                + "furthest 0.11, released at 0.11, 6.8/s: cancelled, a flick: ran once",
            "Gestures: down ran showDesktop",
        ])
        XCTAssertNil(InputProcessor.shared.believedDockView, "the toggle closed it")

        // Apps: the other end of the pinch, then its key.
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hold([(0, 45)], rest: 0.01)
        assertSwipeCalls([.begin(.pinch), .update(-0.15), .cancel])
        XCTAssertEqual(instantVoices, [.settle, .key(resolvedShortcut(SystemShortcut.appExpose).code)])
        XCTAssertEqual(dockVoices.last, .key(resolvedShortcut(SystemShortcut.appExpose).code), "the key after the motion went back")
        XCTAssertEqual(gestureLog, [
            "Gestures: down followed the hand: appExpose, pinch -, began after 17 ms, 1 update, "
                + "furthest 0.15, released at 0.15, 9.0/s: cancelled, a flick: ran once",
            "Gestures: down ran appExpose",
        ])
    }

    /// A flick that leaves a view closes it in one go: the motion goes back and the view's
    /// own action runs once (the other direction's), never the flicking direction's own,
    /// which is another view's (Apps).
    func testAFlickThatLeavesAViewClosesItInOneGo() {
        configureFollowing()
        openMissionControlWithTheHand()

        pressGestureButton()
        clock += 0.05
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: 60)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()

        assertSwipeCalls([.begin(.vertical), .update(-0.15), .cancel])
        XCTAssertEqual(instantVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, [
            "Gestures: down followed the hand: leaving missionControl, vertical -, began after 50 ms, 1 update, "
                + "furthest 0.15, released at 0.15, 9.0/s: cancelled, a flick: ran once",
            "Gestures: down ran missionControl",
        ])
        XCTAssertEqual(hapticCues, [.lockIn])
        XCTAssertNil(InputProcessor.shared.believedDockView, "the toggle closed it")
    }

    func testEachViewDrivesItsOwnMotionAndSign() {
        // Show Desktop: the spread, the positive end of the pinch.
        configureFollowing(up: "showDesktop", down: "missionControl")
        hold([(0, -100)])
        assertSwipeCalls([.begin(.pinch), .update(0.25), .end(0)])
        swipeCalls = []
        anotherAppComesToTheFront()
        hold([(0, 100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])

        // Apps: the other end of the pinch, over three quarters of the travel.
        swipeCalls = []
        gestureLog = []
        setFollowAvailability(mac(apps: true))
        Options.shared.gesture.downAction = "appExpose"
        Options.shared.gesture.trackingSpeed = 2
        hold([(0, 60)])
        assertSwipeCalls([.begin(.pinch), .update(-0.4), .end(0)])
        XCTAssertEqual(gestureLog, [
            "Gestures: down followed the hand: appExpose, pinch -, began after 17 ms, 1 update, "
                + "furthest 0.40, released at 0.40, 0.0/s: ended",
        ])
        XCTAssertEqual(instantVoices, [])
    }

    /// A hold the mouse tracks itself (a Logitech control that reports its own movement)
    /// drives the same motion: its counts are the hand's movement, half a point each, and
    /// Scrollio does not freeze the pointer for it.
    func testAHoldTheMouseTracksItselfFollowsTheHandTheSameWay() {
        configureFollowing()
        let down = InputEvent(
            type: .mouse, code: 3, modifiers: [], phase: .down, source: .hidPP, device: nil, tracksMovementOnDevice: true
        )
        XCTAssertEqual(InputProcessor.shared.process(down), .consumed)
        XCTAssertFalse(MouseGesturePointerLock.shared.isLocked)

        advanceFrame()
        InputProcessor.shared.handleDeviceGestureMovement(code: 3, countsX: 0, countsY: -200)
        XCTAssertEqual(swipeCalls, [], "nothing is posted from the report's callback")
        runScheduledWork()
        advanceFrame()
        InputProcessor.shared.handleDeviceGestureMovement(code: 3, countsX: 6, countsY: -280)
        runScheduledWork()
        // The pointer's own movement is not this hold's.
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -500)
        runScheduledWork()
        releaseGestureButton()

        assertSwipeCalls([.begin(.vertical), .update(0.25), .update(0.6), .end(0)])
        XCTAssertEqual(instantVoices, [])
        XCTAssertEqual(hapticCues, [.lockIn, .commit])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
    }

    /// The pointer freeze can add a false movement when it has to put the pointer back; it
    /// is taken out of a motion up as it is out of the desktops' swipe.
    func testThePointerFreezesFalseMovementIsTakenOutOfAMotionUpToo() {
        configureFollowing()
        XCTAssertEqual(
            InputProcessor.shared.process(InputEvent(fromCGEvent: makeOtherMouseEvent(.otherMouseDown))),
            .consumed
        )

        // The detach is not honoured: the pointer drifts 60 pt up and is put back.
        let drifted = makeMouseMoveEvent(deltaX: 0, deltaY: -60, location: CGPoint(x: 100, y: 40))
        MouseInteractionSessionController.shared.handleMotionTapEventForTests(drifted)
        XCTAssertEqual(pointerWarps, [pointerAnchor])
        // The next event is back where the pointer was and reports "hand (-60) + jump (+60)".
        let snappedBack = makeMouseMoveEvent(deltaX: 0, deltaY: 0, location: pointerAnchor)
        MouseInteractionSessionController.shared.handleMotionTapEventForTests(snappedBack)
        XCTAssertEqual(swipeCalls, [], "nothing is posted from the tap's callback")
        runScheduledWork()

        // The hand moved 120 pt in all; without the compensation the view would show half.
        assertSwipeCalls([.begin(.vertical), .update(0.3)])
    }

    func testSidewaysIsTheDesktopsWhateverUpAndDownFollow() {
        configureFollowing(up: "missionControl", down: "showDesktop")
        Options.shared.gesture.leftAction = "missionControl"

        // The press jolts the mouse down 9 pt; the hand then goes left.
        pressGestureButton()
        moveHand(0, 9)
        moveHand(-100, 0)
        moveHand(-100, 0)
        releaseGestureButton()

        assertSwipeCalls([.begin(.horizontal), .update(0.1), .update(0.2), .end(0)])
        XCTAssertEqual(instantVoices, [])
        XCTAssertEqual(gestureLog, [], "the desktops write no line, as before")
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // A press that barely moves is still the click, and shows the Dock no motion.
        swipeCalls = []
        dockVoices = []
        hold([(0, -9)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, ["Gestures: click ran missionControl"])
    }

    /// The roles come from the hold's own copy of the settings: the own set of the app in
    /// front decides, both ways.
    func testAnAppsOwnSetDecidesWhetherItsHoldFollows() {
        configureFollowing(follow: false)
        let applicationsBefore = Options.shared.application.applications
        addTeardownBlock {
            InputProcessor.shared.setTestingMouseGestureFrontApplication(nil)
            Options.shared.application.applications = applicationsBefore
        }
        let notesPath = "/Applications/Notes.app"
        let notes = Application(path: notesPath)
        var own = Options.shared.gesture
        own.actionsFollowHand = true
        notes.setUsesGeneralGestures(false, general: own)
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [notes], matchKey: "path")
        var front: ShortcutRingChoice.FrontApp? = ShortcutRingChoice.FrontApp(
            bundlePath: notesPath, executablePath: notesPath + "/Contents/MacOS/Notes"
        )
        InputProcessor.shared.setTestingMouseGestureFrontApplication { front }

        // The app's own switch is on, the pane's is off: in the app the hold follows.
        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
        XCTAssertEqual(instantVoices, [])
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: missionControl, vertical +, began after 17 ms, 1 update, "
                + "furthest 0.25, released at 0.25, 0.0/s: ended, the app in front has its own gestures",
        ])

        // In other apps the pane's set runs: once.
        front = nil
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hold([(0, -100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, ["Gestures: up ran missionControl"])
        forgetWhatShows()

        // The other way round: the pane's switch on, the app's own off.
        Options.shared.gesture.actionsFollowHand = true
        var off = Options.shared.gesture
        off.actionsFollowHand = false
        let quiet = Application(path: notesPath)
        quiet.setUsesGeneralGestures(false, general: off)
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [quiet], matchKey: "path")
        front = ShortcutRingChoice.FrontApp(bundlePath: notesPath, executablePath: notesPath + "/Contents/MacOS/Notes")
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hold([(0, -100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, ["Gestures: up ran missionControl, the app in front has its own gestures"])
        forgetWhatShows()

        front = nil
        swipeCalls = []
        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
    }

    // MARK: A direction that cannot follow runs once

    func testEachObstacleMakesTheDirectionRunOnceAndTheLogSaysWhy() {
        let missionControlOff = DockGestureSwitches(missionControl: false, showDesktop: true, launchpad: true)
        let showDesktopOff = DockGestureSwitches(missionControl: true, showDesktop: false, launchpad: true)
        let cases: [(up: String, mac: DockFollowAvailability, mode: DockMode, reason: String)] = [
            ("missionControl", mac(switches: missionControlOff), .missionControl, "the Dock's gesture is off"),
            ("showDesktop", mac(switches: showDesktopOff), .showDesktop, "the Dock's gesture is off"),
            ("showDesktop", mac(major: 26), .showDesktop, "not on this macOS"),
            ("missionControl", mac(post: false), .missionControl, "cannot post events"),
            ("missionControl", mac(swipe: false), .missionControl, "the swipe cannot be made on this Mac"),
        ]
        configureFollowing()
        for (up, availability, mode, reason) in cases {
            Options.shared.gesture.upAction = up
            setFollowAvailability(availability)
            swipeCalls = []
            dockVoices = []
            gestureLog = []
            hapticCues = []

            pressGestureButton()
            moveHand(0, -45)
            // The action ran at the usual 40 pt; nothing more happens in this hold.
            moveHand(0, -300)
            moveHand(0, 600)
            releaseGestureButton()

            XCTAssertEqual(swipeCalls, [], reason)
            XCTAssertEqual(dockVoices, [.settle, .toggle(mode)], "once, by name: \(reason)")
            XCTAssertEqual(gestureLog, [
                "Gestures: up did not follow the hand: \(up), \(reason)",
                "Gestures: up ran \(up)",
            ])
            XCTAssertEqual(hapticCues, [.lockIn], reason)
            // What the toggle put up is forgotten before the next case.
            forgetWhatShows()
        }
    }

    /// Where Apps is held back it runs once, by its key as before, and the log gives no
    /// reason for it: nothing asked it to follow.
    func testAppsRunsOnceByItsKeyWhereItDoesNotFollow() {
        configureFollowing()

        hold([(0, 45), (0, 300)])

        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .key(resolvedShortcut(SystemShortcut.appExpose).code)])
        XCTAssertEqual(gestureLog, ["Gestures: down ran appExpose"], "no line about following")
    }

    /// An action without a view of the Dock is what it was: once, and no line about following.
    func testAnActionWithoutAViewRunsOnceAndSaysNothingAboutFollowing() {
        configureFollowing(up: SystemShortcut.copy.identifier, down: "")

        hold([(0, -45), (0, -300)])
        hold([(0, 45)])

        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.key(resolvedShortcut(SystemShortcut.copy).code)], "no view of the Dock: nothing to settle")
        XCTAssertEqual(gestureLog, ["Gestures: up ran copy"])
    }

    // MARK: The switch off: as 1.1.1

    func testWithTheSwitchOffAHoldIsWhatItWas() {
        configureFollowing(follow: false)

        hold([(0, -100), (0, -300)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, ["Gestures: up ran missionControl"], "no line about following")

        // Scrollio asked for Mission Control itself; with the switch off that changes
        // nothing about the next hold: Down is its own action.
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        dockVoices = []
        gestureLog = []
        hold([(0, 100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .key(resolvedShortcut(SystemShortcut.appExpose).code)])
        XCTAssertEqual(gestureLog, ["Gestures: down ran appExpose"])

        hold([(-100, 0)])
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .end(0)])
        XCTAssertEqual(availabilityQuestions, 0, "nobody asks what follows on this Mac")
    }

    func testOneActionPerHoldNeverFollowsWhateverTheSwitchSays() {
        configureFollowing(mode: .discrete)
        XCTAssertTrue(Options.shared.gesture.actionsFollowHand)

        pressGestureButton()
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -100)
        XCTAssertTrue(scheduledWork.isEmpty)
        releaseGestureButton()

        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, ["Gestures: up ran missionControl"])
        XCTAssertEqual(availabilityQuestions, 0)
    }

    // MARK: What shows already (the belief)

    func testTheSameMoveAgainClosesWhatScrollioOpened() {
        configureFollowing()
        openMissionControlWithTheHand()

        // Up again: its instant toggle at the usual 40 pt, no motion.
        hold([(0, -45), (0, -300)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(gestureLog, [
            "Gestures: up did not follow the hand: missionControl, Mission Control was taken to show",
            "Gestures: up ran missionControl",
        ])
        XCTAssertNil(InputProcessor.shared.believedDockView, "the toggle closed it")

        // And once more: it opens with the hand again.
        dockVoices = []
        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
        XCTAssertEqual(instantVoices, [])
    }

    /// The default actions as every build is made (Up Mission Control, Down Apps): Down
    /// opens Apps with the hand, by the pinch's other end, and Apps is then believed to
    /// show; the same move again closes it by its key, once and with no swipe; another app
    /// in front (one was picked) ends the belief; and while Mission Control is believed to
    /// show, Down leaves it with the hand and sends no pinch and no key.
    func testAppsOpenWithTheHandAsEveryBuildIsMade() {
        configureFollowing(on: mac(apps: true))
        let appsKey = resolvedShortcut(SystemShortcut.appExpose).code

        // 180 pt of Apps' 300, let go while the hand still moves.
        pressGestureButton()
        moveHand(0, 100)
        moveHand(0, 80)
        releaseGestureButton(after: 0.01)
        XCTAssertEqual(swipeCalls.first, .begin(.pinch))
        XCTAssertEqual(swipeCalls.count, 4, "\(swipeCalls)")
        for call in swipeCalls.dropFirst().dropLast() {
            guard case .update(let progress) = call else { return XCTFail("\(swipeCalls)") }
            XCTAssertLessThan(progress, 0, "Apps' end of the pinch")
        }
        guard case .end(let velocity)? = swipeCalls.last else { return XCTFail("\(swipeCalls)") }
        XCTAssertLessThan(velocity, 0, "the speed has the sign of the way")
        XCTAssertEqual(instantVoices, [], "no key: it opened with the hand")
        XCTAssertEqual(gestureLog.count, 1, "\(gestureLog)")
        XCTAssertTrue(gestureLog.first?.hasPrefix("Gestures: down followed the hand: appExpose, pinch -, ") == true, "\(gestureLog)")
        XCTAssertTrue(gestureLog.first?.hasSuffix("ended, expected to open") == true, "\(gestureLog)")
        XCTAssertEqual(InputProcessor.shared.believedDockView, .apps)

        // Down again: its key, once.
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hold([(0, 100)])
        XCTAssertEqual(swipeCalls, [], "no swipe into a view that shows")
        XCTAssertEqual(dockVoices, [.settle, .key(appsKey)])
        XCTAssertEqual(gestureLog, [
            "Gestures: down did not follow the hand: appExpose, Apps was taken to show",
            "Gestures: down ran appExpose",
        ])
        XCTAssertNil(InputProcessor.shared.believedDockView, "the key closed it")

        // Opened with the hand again; then another app comes to the front (⌘Tab).
        hold([(0, 100), (0, 80)], rest: 0.01)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .apps)
        anotherAppComesToTheFront()
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // Mission Control opened with the hand: Down leaves it, and is not Apps.
        openMissionControlWithTheHand()
        hold([(0, 240)])
        XCTAssertEqual(swipeCalls.first, .begin(.vertical))
        XCTAssertFalse(swipeCalls.contains(.begin(.pinch)), "\(swipeCalls)")
        XCTAssertEqual(instantVoices, [], "no key either")
        XCTAssertNil(InputProcessor.shared.believedDockView, "it was left")

        // And after that Down is Apps with the hand again.
        swipeCalls = []
        hold([(0, 100)])
        XCTAssertEqual(swipeCalls.first, .begin(.pinch))
    }

    /// As every build is made, Apps runs once where it cannot follow, by its key, and the
    /// log says why: before macOS 27, and where the Dock's gesture that governs its pinch
    /// (Show Desktop's, since macOS 26) is off.
    func testAppsRunOnceWithTheReasonWhereTheyCannotFollow() {
        let appsKey = resolvedShortcut(SystemShortcut.appExpose).code
        var showDesktopOff = DockGestureSwitches.allOn
        showDesktopOff.showDesktop = false
        let cases: [(mac: DockFollowAvailability, reason: String)] = [
            (mac(major: 26, apps: true), "not on this macOS"),
            (mac(major: 15, apps: true), "not on this macOS"),
            (mac(switches: showDesktopOff, apps: true), "the Dock's gesture is off"),
        ]
        for item in cases {
            configureFollowing(on: item.mac)
            swipeCalls = []
            hold([(0, 100)])
            XCTAssertEqual(swipeCalls, [], item.reason)
            XCTAssertEqual(dockVoices, [.settle, .key(appsKey)], item.reason)
            XCTAssertEqual(gestureLog, [
                "Gestures: down did not follow the hand: appExpose, \(item.reason)",
                "Gestures: down ran appExpose",
            ])
            InputProcessor.shared.clearActiveBindings()
        }
    }

    func testTheOppositeMoveLeavesMissionControlWithTheHand() {
        configureFollowing()
        openMissionControlWithTheHand()

        // Down is Apps; while Mission Control shows it is the trackpad's swipe down instead.
        pressGestureButton()
        moveHand(0, 100)
        moveHand(0, 140)
        moveHand(0, -2000)
        moveHand(0, 240)
        releaseGestureButton()
        assertSwipeCalls([.begin(.vertical), .update(-0.25), .update(-0.6), .update(0), .update(-0.6), .end(0)])
        XCTAssertEqual(instantVoices, [], "not Apps, and no toggle")
        XCTAssertEqual(gestureLog, [
            "Gestures: down followed the hand: leaving missionControl, vertical -, began after 17 ms, 4 updates, "
                + "furthest 0.60, released at 0.60, 0.0/s: ended, expected to close",
        ])
        XCTAssertEqual(hapticCues, [.lockIn, .commit])
        XCTAssertNil(InputProcessor.shared.believedDockView, "it was left")

        // Now Down is Apps again (here held back: by its key).
        dockVoices = []
        swipeCalls = []
        hold([(0, 100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .key(resolvedShortcut(SystemShortcut.appExpose).code)])
    }

    /// A hold that left Mission Control with the hand and was not turned back to its start
    /// ends the belief, whatever macOS made of it: had Mission Control not been showing
    /// (left with Esc), every further Down would do nothing for up to a minute. So one odd
    /// move at most, and then Down is its own action again.
    func testALeavingHoldThatWasNotTurnedBackEndsTheBelief() {
        configureFollowing()
        let appsKey = resolvedShortcut(SystemShortcut.appExpose).code
        openMissionControlWithTheHand()

        // A quarter of the way and let go at rest.
        hold([(0, 100)])
        assertSwipeCalls([.begin(.vertical), .update(-0.25), .end(0)])
        XCTAssertNil(InputProcessor.shared.believedDockView)
        XCTAssertEqual(instantVoices, [], "a leaving hold never runs a toggle")

        // The same move again is Down's own action: Apps, by its key.
        swipeCalls = []
        hold([(0, 100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(instantVoices, [.settle, .key(appsKey)])

        // Let go while heading back, short of the start: the belief ends as well.
        anotherAppComesToTheFront()
        openMissionControlWithTheHand()
        pressGestureButton()
        moveHand(0, 240)
        clock += 0.2
        moveHand(0, -40)
        releaseGestureButton(after: 0.01)
        assertSwipeCalls([.begin(.vertical), .update(-0.6), .update(-0.5), .cancel])
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // Something else took it back part of the way (the hold was older than its limit).
        openMissionControlWithTheHand()
        pressGestureButton()
        moveHand(0, 100)
        InputProcessor.shared.fireInteractiveGestureWatchdogForTests()
        assertSwipeCalls([.begin(.vertical), .update(-0.25), .cancel])
        XCTAssertNil(InputProcessor.shared.believedDockView)
        releaseGestureButton()
    }

    /// Turned back to where it started, the hold changed nothing: Mission Control is still
    /// believed to show, and Down leaves it with the hand again.
    func testALeavingHoldTurnedBackToItsStartKeepsTheBelief() {
        configureFollowing()
        openMissionControlWithTheHand()

        hold([(0, 100), (0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(-0.25), .update(0), .cancel])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        XCTAssertEqual(instantVoices, [])

        swipeCalls = []
        hold([(0, 240)])
        assertSwipeCalls([.begin(.vertical), .update(-0.6), .end(0)])
        XCTAssertNil(InputProcessor.shared.believedDockView, "it was left")
    }

    /// Where the trackpad gesture for App Exposé is on, the swipe that leaves Mission
    /// Control opens App Exposé when Mission Control is not showing after all (it was left
    /// with Esc): a wrong view. There the opposite direction keeps its own plan.
    func testMissionControlIsNotLeftWithTheHandWhereAppExposeHasItsGesture() {
        configureFollowing(up: "missionControl", down: "showDesktop", on: mac(switches: appExposeOn))
        openMissionControlWithTheHand()

        // Down is Show Desktop, with the hand, as without a belief.
        hold([(0, 100)])
        assertSwipeCalls([.begin(.pinch), .update(0.25), .end(0)])
        XCTAssertEqual(instantVoices, [])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl, "nothing left it")

        // The same move again still closes what Scrollio opened.
        swipeCalls = []
        dockVoices = []
        hold([(0, -100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
    }

    func testAHoldThatIsNotExpectedToOpenLeavesNothingBelieved() {
        configureFollowing()

        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
        XCTAssertNil(InputProcessor.shared.believedDockView, "a quarter of the way, at rest")
        XCTAssertEqual(hapticCues, [.lockIn])

        swipeCalls = []
        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
    }

    /// An instant toggle of Scrollio's (the click, a flick, a button, the Shortcut Ring)
    /// closes the view that is taken to show and puts its own up otherwise, so the move
    /// after it knows what shows: the opposite direction leaves the view with the hand, and
    /// never puts its own on top.
    func testAnInstantToggleOfScrolliosPutsItsViewUpOrClosesIt() {
        configureFollowing(on: mac(apps: true))

        // The click (Mission Control by default) opens it: Down leaves it with the hand,
        // and is not Apps.
        hold([])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        dockVoices = []
        hold([(0, 240)])
        assertSwipeCalls([.begin(.vertical), .update(-0.6), .end(0)])
        XCTAssertEqual(instantVoices, [], "no key for Apps")
        XCTAssertNil(InputProcessor.shared.believedDockView, "it was left")

        // The click again opens it, and once more closes it.
        hold([])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        hold([])
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // A toggle from anywhere in Scrollio (a button, the Shortcut Ring) counts the same…
        let views: [(action: String, view: DockFollowTarget)] = [
            ("missionControl", .missionControl), ("showDesktop", .showDesktop), ("appExpose", .apps),
        ]
        for (action, view) in views {
            ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: action))
            XCTAssertEqual(InputProcessor.shared.believedDockView, view, action)
            ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: action))
            XCTAssertNil(InputProcessor.shared.believedDockView, "the same toggle again closed it: \(action)")
        }
        // …and the toggle of another view puts that one up.
        openMissionControlWithTheHand()
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "showDesktop"))
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)
        XCTAssertFalse(InputProcessor.shared.dockViewIsTold, "believed only: the Dock did not say so")
    }

    // MARK: The opposite move closes what shows

    /// The owner's own case (Up Mission Control, Down Apps): with Apps open, Up closes Apps
    /// with the hand, by the way back of its pinch, and Mission Control does not come up
    /// on top of it. The Up after that is Mission Control again.
    func testTheOppositeMoveLeavesAppsWithTheHandAndOpensNothingElse() {
        configureFollowing(on: mac(apps: true))

        hold([(0, 100), (0, 80)], rest: 0.01)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .apps)
        swipeCalls = []
        dockVoices = []
        gestureLog = []
        hapticCues = []

        // 240 pt up: 0.8 of Apps' travel (300 pt), the other way.
        hold([(0, -240)])
        assertSwipeCalls([.begin(.pinch), .update(0.8), .end(0)])
        XCTAssertFalse(swipeCalls.contains(.begin(.vertical)), "Mission Control is not opened: \(swipeCalls)")
        XCTAssertEqual(instantVoices, [], "and nothing runs once")
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: leaving appExpose, pinch +, began after 17 ms, 1 update, "
                + "furthest 0.80, released at 0.80, 0.0/s: ended, expected to close",
        ])
        XCTAssertEqual(hapticCues, [.lockIn, .commit])
        XCTAssertNil(InputProcessor.shared.believedDockView, "it was left")

        // Up again is Mission Control, with the hand.
        swipeCalls = []
        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
    }

    /// The other way round: with Mission Control open, Down closes it with the hand and
    /// Apps does not come up on top of it; and the views of the one pinch (Show Desktop
    /// above, Apps below) leave each other the same way.
    func testTheOppositeMoveLeavesMissionControlAndShowDesktopToo() {
        configureFollowing(on: mac(apps: true))
        openMissionControlWithTheHand()
        hold([(0, 240)])
        assertSwipeCalls([.begin(.vertical), .update(-0.6), .end(0)])
        XCTAssertFalse(swipeCalls.contains(.begin(.pinch)), "Apps is not opened: \(swipeCalls)")
        XCTAssertEqual(instantVoices, [])
        XCTAssertNil(InputProcessor.shared.believedDockView)

        configureFollowing(up: "showDesktop", down: "appExpose", on: mac(apps: true))
        forgetWhatShows()
        hold([(0, -240)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)
        swipeCalls = []
        gestureLog = []
        hold([(0, 240)])
        // Show Desktop's own travel (400 pt), not Apps' shorter one.
        assertSwipeCalls([.begin(.pinch), .update(-0.6), .end(0)])
        XCTAssertEqual(gestureLog.count, 1)
        XCTAssertTrue(gestureLog.first?.hasPrefix("Gestures: down followed the hand: leaving showDesktop, pinch -, ") == true, "\(gestureLog)")
        XCTAssertNil(InputProcessor.shared.believedDockView)
    }

    /// Within one hold: a view that is opening follows the hand back to its start and
    /// stops there. The hand going on past the start opens nothing (not the other
    /// direction's view either), and letting go there runs nothing.
    func testOneHoldGoesBackToItsStartAndOpensNothingBehindIt() {
        configureFollowing(on: mac(apps: true))

        pressGestureButton()
        moveHand(0, 190)
        moveHand(0, -100)
        moveHand(0, -300)
        moveHand(0, -200)
        releaseGestureButton()

        XCTAssertEqual(swipeCalls.first, .begin(.pinch))
        XCTAssertFalse(swipeCalls.contains(.begin(.vertical)), "Mission Control is not opened in the same hold: \(swipeCalls)")
        XCTAssertEqual(swipeCalls.filter { $0 == .begin(.pinch) }.count, 1, "one motion per hold")
        XCTAssertEqual(swipeCalls.last, .cancel, "let go behind its start: taken back")
        for call in swipeCalls {
            if case .update(let progress) = call {
                XCTAssertLessThanOrEqual(progress, 0, "never past the start: \(swipeCalls)")
            }
        }
        XCTAssertEqual(instantVoices, [], "nothing runs once")
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // The same for a view that is being left: back at its start it stays.
        forgetWhatShows()
        openMissionControlWithTheHand()
        pressGestureButton()
        moveHand(0, 200)
        moveHand(0, -500)
        releaseGestureButton()
        XCTAssertEqual(swipeCalls.first, .begin(.vertical))
        XCTAssertEqual(swipeCalls.last, .cancel)
        XCTAssertEqual(instantVoices, [])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl, "it was not left")
    }

    // MARK: A view that was left with a click

    /// The owner's second case: Up opens Mission Control, a click on the desktop (or on a
    /// window) closes it, and the next move down must open Apps at once. No app came to
    /// the front (the same one stayed there), so the click itself is what ends the view;
    /// without it Down would "leave" a Mission Control that is gone, and do nothing.
    func testAClickEndsABelievedMissionControlSoTheNextMoveIsItsOwn() {
        configureFollowing(on: mac(apps: true))
        openMissionControlWithTheHand()

        InputProcessor.shared.pointerClicked()
        XCTAssertNil(InputProcessor.shared.believedDockView)
        drainMainQueue()
        XCTAssertEqual(gestureLog, ["Gestures: missionControl is no longer taken to show (a click)"])

        // Down is Apps, with the hand, at the first move.
        hold([(0, 100), (0, 80)], rest: 0.01)
        XCTAssertEqual(swipeCalls.first, .begin(.pinch))
        XCTAssertFalse(swipeCalls.contains(.begin(.vertical)), "nothing is left that is not there: \(swipeCalls)")
        XCTAssertEqual(InputProcessor.shared.believedDockView, .apps)

        // A click beside Apps closes it: Up is Mission Control again, not the way back of
        // Apps' pinch (which would show the desktop).
        InputProcessor.shared.pointerClicked()
        XCTAssertNil(InputProcessor.shared.believedDockView)
        swipeCalls = []
        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])

        // A view an instant toggle put up (the click of the gesture button, a flick) ends
        // with a click the same way.
        forgetWhatShows()
        hold([])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        InputProcessor.shared.pointerClicked()
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // With nothing showing a click is nothing, and writes no line.
        drainMainQueue()
        gestureLog = []
        InputProcessor.shared.pointerClicked()
        drainMainQueue()
        XCTAssertEqual(gestureLog, [])
    }

    /// A click leaves Show Desktop standing (a click on a file on the desktop is what the
    /// view is for), and a view the Dock named (the Dock says when that one is left).
    func testAClickLeavesShowDesktopAndAToldViewStanding() {
        configureFollowing(up: "showDesktop", down: "missionControl")
        hold([(0, -240)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)
        InputProcessor.shared.pointerClicked()
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)

        forgetWhatShows()
        InputProcessor.shared.dockSaid(.missionControl)
        InputProcessor.shared.pointerClicked()
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        XCTAssertTrue(InputProcessor.shared.dockViewIsTold)
    }

    /// macOS sometimes says an app came to the front right after a view opened with the
    /// hand, with no click and no key. Within a second of the end of the hold's own motion
    /// that word changes nothing: the view stays, and the opposite move leaves it. A click
    /// in that time ends the view by itself, and later the word counts as always.
    func testAnAppSaidToComeToTheFrontRightAfterAHoldChangesNothing() {
        configureFollowing(on: mac(apps: true))
        openMissionControlWithTheHand()

        clock += 0.1
        InputProcessor.shared.surroundingsChanged(.anotherApplicationCameToFront)
        clock += 0.35
        InputProcessor.shared.surroundingsChanged(.finderCameToFront)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        drainMainQueue()
        XCTAssertEqual(gestureLog, [
            "Gestures: missionControl is still taken to show (an app came to the front right after the hold's own motion)",
            "Gestures: missionControl is still taken to show (an app came to the front right after the hold's own motion)",
        ])
        // Down leaves it; Apps is not opened on top.
        hold([(0, 240)])
        XCTAssertEqual(swipeCalls.first, .begin(.vertical))
        XCTAssertFalse(swipeCalls.contains(.begin(.pinch)), "\(swipeCalls)")

        // A click right after the opening ends the view at once.
        forgetWhatShows()
        openMissionControlWithTheHand()
        clock += 0.1
        InputProcessor.shared.pointerClicked()
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // And a second after the motion ended, an app in front is a change like any other.
        forgetWhatShows()
        openMissionControlWithTheHand()
        clock += DockFollowTuning.lateDesktopChange
        InputProcessor.shared.surroundingsChanged(.anotherApplicationCameToFront)
        XCTAssertNil(InputProcessor.shared.believedDockView)
        drainMainQueue()
        XCTAssertEqual(gestureLog, ["Gestures: missionControl is no longer taken to show (another app came to the front)"])

        // The app's number in the log, where the notification gave one; never a name.
        XCTAssertEqual(
            InputProcessor.noLongerShowingLine(.apps, because: .anotherApplicationCameToFront, appNumber: 3),
            "Gestures: appExpose is no longer taken to show (another app came to the front, app 3)"
        )
        XCTAssertEqual(
            InputProcessor.stillShowingLine(.missionControl, appNumber: 2),
            "Gestures: missionControl is still taken to show (an app came to the front right after the hold's own motion, app 2)"
        )
        XCTAssertEqual(
            InputProcessor.noLongerShowingLine(.missionControl, because: .finderCameToFront, appNumber: 2),
            "Gestures: missionControl is no longer taken to show (Finder came to the front)"
        )
    }

    // MARK: The Dock's own word

    /// The Dock says when Mission Control or the desktop is shown and when the view is
    /// left, however it was opened (a key, a hot corner, the trackpad). A hold goes by it:
    /// the view's own direction closes it, the opposite one leaves it with the hand.
    func testAHoldGoesByWhatTheDockSays() {
        configureFollowing(on: mac(apps: true))

        InputProcessor.shared.dockSaid(.missionControl)
        drainMainQueue()
        XCTAssertEqual(gestureLog, ["Gestures: the Dock says Mission Control is showing"])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        XCTAssertTrue(InputProcessor.shared.dockViewIsTold)

        // It stays for as long as the Dock does not say otherwise.
        clock += 10 * DockBelief.lifetime
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        InputProcessor.shared.clearActiveBindings()
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)

        // Down leaves it with the hand; Apps is not opened.
        gestureLog = []
        hold([(0, 240)])
        assertSwipeCalls([.begin(.vertical), .update(-0.6), .end(0)])
        XCTAssertEqual(instantVoices, [])
        XCTAssertNil(InputProcessor.shared.believedDockView, "let go as expected to close")
        InputProcessor.shared.dockSaid(.left)
        drainMainQueue()
        XCTAssertEqual(gestureLog.last, "Gestures: the Dock says its view was left")

        // Opened elsewhere again: Up, its own direction, closes it in one go.
        InputProcessor.shared.dockSaid(.missionControl)
        swipeCalls = []
        dockVoices = []
        hold([(0, -100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // A leaving hold that falls back leaves the Dock's word standing.
        InputProcessor.shared.dockSaid(.missionControl)
        hold([(0, 100)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl, "a quarter of the way at rest: it fell back")
        // "Left" (Esc, a click on a window) ends it: Down is Apps again.
        InputProcessor.shared.dockSaid(.left)
        XCTAssertNil(InputProcessor.shared.believedDockView)
        swipeCalls = []
        hold([(0, 100)])
        XCTAssertEqual(swipeCalls.first, .begin(.pinch))

        // The desktop, and an app's windows.
        forgetWhatShows()
        InputProcessor.shared.dockSaid(.desktop)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)
        InputProcessor.shared.dockSaid(.appWindows)
        XCTAssertNil(InputProcessor.shared.believedDockView)
        drainMainQueue()
        XCTAssertEqual(gestureLog, [
            "Gestures: the Dock says the desktop is showing", "Gestures: the Dock says an app's windows are showing",
        ])
        // Another app in front, or a click: a told view waits for the Dock's own "left".
        InputProcessor.shared.dockSaid(.missionControl, by: .windowManager)
        anotherAppComesToTheFront()
        InputProcessor.shared.pointerClicked()
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        drainMainQueue()
        XCTAssertEqual(gestureLog.last, "Gestures: the window manager says Mission Control is showing")
        InputProcessor.shared.dockSaid(.left, by: .windowManager)
        XCTAssertNil(InputProcessor.shared.believedDockView)
        // A Dock that starts over shows nothing, whatever it said before.
        InputProcessor.shared.dockSaid(.desktop)
        InputProcessor.shared.surroundingsChanged(.dockStarted)
        XCTAssertNil(InputProcessor.shared.believedDockView)
    }

    /// A Mission Control the Dock named is left with the hand also where the trackpad
    /// gesture for App Exposé is on: it is known to show, so the leaving swipe cannot open
    /// App Exposé from the desktop. One that is only believed keeps Down's own action there.
    func testAToldMissionControlIsLeftWhereAppExposeHasItsGesture() {
        let appExposeOn = DockGestureSwitches(missionControl: true, showDesktop: true, launchpad: true, appExpose: true)
        configureFollowing(on: mac(switches: appExposeOn, apps: true))

        openMissionControlWithTheHand()
        hold([(0, 240)])
        XCTAssertEqual(swipeCalls.first, .begin(.pinch), "believed only: Down is Apps")

        forgetWhatShows()
        InputProcessor.shared.dockSaid(.missionControl)
        hold([(0, 240)])
        assertSwipeCalls([.begin(.vertical), .update(-0.6), .end(0)])
    }

    /// macOS may tell that the desktop in use changed right after a hold's own motion
    /// ended. Within a second of that end the word is the motion's own: the view the hold
    /// opened stays, and the next hold's motion is not taken back.
    func testAChangeOfTheDesktopRightAfterAHoldsOwnMotionChangesNothing() {
        configureFollowing(on: mac(apps: true))
        openMissionControlWithTheHand()

        clock += 0.4
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        // Down leaves it, as it should.
        hold([(0, 240)])
        XCTAssertEqual(swipeCalls.first, .begin(.vertical))
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // Later than that it is a change like any other.
        forgetWhatShows()
        openMissionControlWithTheHand()
        clock += DockFollowTuning.lateDesktopChange
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        XCTAssertNil(InputProcessor.shared.believedDockView)
        drainMainQueue()
        XCTAssertEqual(gestureLog, ["Gestures: missionControl is no longer taken to show (the desktop in use changed)"])
    }

    /// The Dock is asked for its word by the first hold that can use it: one with "Up and
    /// Down follow the hand too". Without the switch nobody asks.
    func testOnlyAHoldThatFollowsAsksForTheDocksWord() {
        var asked = 0
        InputProcessor.shared.setTestingDockViewWatch { asked += 1 }

        configureFollowing(follow: false)
        hold([(0, -100)])
        hold([(-100, 0)])
        XCTAssertEqual(asked, 0, "the switch is off")

        configureFollowing(mode: .discrete)
        hold([(0, -100)])
        XCTAssertEqual(asked, 0, "One action per hold")

        configureFollowing()
        forgetWhatShows()
        hold([(0, -100)])
        XCTAssertEqual(asked, 1)
        hold([(-100, 0)])
        XCTAssertEqual(asked, 2, "every such hold asks; the watch itself starts once")
        XCTAssertFalse(DockViewWatch.shared.isListening, "never in a test run")
    }

    /// A click on a file on the desktop brings Finder to the front, and that is what Show
    /// Desktop is for: the view stays, and so does the belief. Any other app in front
    /// ends it, and Finder ends the belief of any other view.
    func testFinderComingToTheFrontKeepsABelievedShowDesktop() {
        configureFollowing(up: "showDesktop", down: "missionControl")

        hold([(0, -240)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)
        InputProcessor.shared.surroundingsChanged(.finderCameToFront)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)

        // Up again brings the windows back, at once.
        swipeCalls = []
        dockVoices = []
        hold([(0, -100)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.showDesktop)])

        hold([(0, -240)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop)
        anotherAppComesToTheFront()
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // Mission Control: Finder in front means it was left.
        hold([(0, 240)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        clock += DockFollowTuning.lateDesktopChange
        InputProcessor.shared.surroundingsChanged(.finderCameToFront)
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // Which app it is comes with the notification: only Finder is told apart.
        typealias Change = InputProcessor.SurroundingsChange
        XCTAssertEqual(Change.applicationCameToFront(bundleIdentifier: "com.apple.finder"), .finderCameToFront)
        for other in ["com.apple.Safari", "com.apple.dock", "com.apple.finder.Open-With-Pool", "", nil] {
            XCTAssertEqual(Change.applicationCameToFront(bundleIdentifier: other), .anotherApplicationCameToFront)
        }
    }

    func testTheBeliefIsDroppedByEachOfItsTriggers() {
        configureFollowing()
        let triggers: [(name: String, happen: () -> Void)] = [
            ("a minute passed", { [unowned self] in self.clock += 60 }),
            ("another app came to the front", { [unowned self] in self.anotherAppComesToTheFront() }),
            ("the desktop in use changed", { [unowned self] in
                // Later than what macOS tells late about the hold's own motion.
                self.clock += DockFollowTuning.lateDesktopChange
                InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
            }),
            ("Scrollio stopped (sleep, Pause)", { InputProcessor.shared.clearActiveBindings() }),
            ("the Dock started over", { InputProcessor.shared.surroundingsChanged(.dockStarted) }),
        ]
        for trigger in triggers {
            openMissionControlWithTheHand()
            trigger.happen()
            XCTAssertNil(InputProcessor.shared.believedDockView, trigger.name)

            // Up opens with the hand again instead of toggling.
            hold([(0, -100)])
            assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
            XCTAssertEqual(instantVoices, [], trigger.name)
            swipeCalls = []
        }

        // What does not drop it: time short of a minute, a change of the screens.
        openMissionControlWithTheHand()
        clock += 59
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
        InputProcessor.shared.surroundingsChanged(.displaysWentToSleep)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
    }

    // MARK: One voice to the Dock

    func testEveryInstantDockToggleOfScrolliosSettlesTheSwipeFirst() {
        configureFollowing()
        let appsKey = resolvedShortcut(SystemShortcut.appExpose).code

        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "missionControl"))
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])
        dockVoices = []
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "showDesktop"))
        XCTAssertEqual(dockVoices, [.settle, .toggle(.showDesktop)])
        dockVoices = []
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "appExpose"))
        XCTAssertEqual(dockVoices, [.settle, .key(appsKey)])

        // Where the Dock cannot be asked by name, the key is sent: settled first as well.
        dockVoices = []
        ShortcutExecutor.shared.toggleDockMode = { _ in false }
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "missionControl"))
        XCTAssertEqual(dockVoices.count, 2)
        XCTAssertEqual(dockVoices.first, .settle)

        // Nothing else settles: the desktops' keys, a shortcut of an app.
        dockVoices = []
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: SystemShortcut.copy.identifier))
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: SystemShortcut.moveSpaceLeft.identifier))
        XCTAssertFalse(dockVoices.contains(.settle))
    }

    /// A swipe of the desktops is never taken back by an instant toggle, as before there
    /// was a settle: the thumb wheel's slide (or its rest after a turn) ends by itself and
    /// the desktop switches, and a hold's own sideways swipe goes on under the hand.
    func testAnInstantToggleNeverTakesBackASwipeOfTheDesktops() {
        configureFollowing(follow: false)

        // "Follow the wheel" slides the desktops; a button asks for Mission Control.
        DockSwipeSynthesizer.shared.begin(axis: .horizontal)
        DockSwipeSynthesizer.shared.update(progress: 0.7)
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "missionControl"))
        XCTAssertEqual(dockVoices, [
            .swipe(.begin(.horizontal)), .swipe(.update(0.7)), .settle, .toggle(.missionControl),
        ])
        XCTAssertTrue(DockSwipeSynthesizer.shared.isActive, "the slide finishes by itself")
        DockSwipeSynthesizer.shared.end(velocity: 0)

        // A hold slides the desktops; the Apps key from elsewhere does not stop it.
        swipeCalls = []
        dockVoices = []
        pressGestureButton()
        moveHand(-100, 0)
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "appExpose"))
        moveHand(-100, 0)
        releaseGestureButton()
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .update(0.2), .end(0)])
        XCTAssertEqual(instantVoices, [.settle, .key(resolvedShortcut(SystemShortcut.appExpose).code)])
    }

    /// A toggle from elsewhere while a hold drives a motion: the motion goes back first, the
    /// hold sends nothing more, and its release cannot end a swipe that began after it.
    func testAToggleFromElsewhereTakesTheHoldsMotionBackFirst() {
        configureFollowing()

        pressGestureButton()
        moveHand(0, -240)
        ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "showDesktop"))
        XCTAssertEqual(dockVoices, [
            .swipe(.begin(.vertical)), .swipe(.update(0.6)), .swipe(.cancel), .settle, .toggle(.showDesktop),
        ])

        moveHand(0, -100)
        // The thumb wheel begins a swipe of its own meanwhile.
        DockSwipeSynthesizer.shared.begin(axis: .horizontal)
        releaseGestureButton()

        assertSwipeCalls([.begin(.vertical), .update(0.6), .cancel, .begin(.horizontal)])
        XCTAssertTrue(DockSwipeSynthesizer.shared.isActive, "the wheel's swipe goes on")
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: missionControl, vertical +, began after 17 ms, 1 update, "
                + "furthest 0.60, at 0.60: cancelled (its swipe had been taken back)",
        ])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .showDesktop, "not the hold's view: what the toggle put up")
        XCTAssertEqual(hapticCues, [.lockIn])
        DockSwipeSynthesizer.shared.cancel()
    }

    /// A hold never sends both a swipe and the instant form: after the motion began no
    /// action runs, and after an action ran no motion begins.
    func testAHoldNeverSendsBothASwipeAndTheInstantForm() {
        let missionControlOff = DockGestureSwitches(missionControl: false, showDesktop: true, launchpad: true)
        configureFollowing(up: "missionControl", down: "showDesktop", on: mac(switches: missionControlOff))

        // Up runs once; Down's motion does not begin afterwards.
        hold([(0, -45), (0, 600)])
        XCTAssertEqual(swipeCalls, [])
        XCTAssertEqual(dockVoices, [.settle, .toggle(.missionControl)])

        // Down follows; Up's action does not run afterwards, and the release is no click.
        anotherAppComesToTheFront()
        dockVoices = []
        hold([(0, 100), (0, -600)])
        assertSwipeCalls([.begin(.pinch), .update(0.25), .update(0), .cancel])
        XCTAssertEqual(instantVoices, [])
    }

    /// The thumb wheel's swipe of the desktops, or its tail while the wheel rests, is never
    /// taken over for another motion: the direction runs its action once.
    func testAHoldNeverTakesTheWheelsSwipeOverForAnotherMotion() {
        configureFollowing()
        // "Follow the wheel" drives the desktops.
        DockSwipeSynthesizer.shared.begin(axis: .horizontal)
        DockSwipeSynthesizer.shared.update(progress: 0.5)

        pressGestureButton()
        moveHand(0, -100)
        XCTAssertEqual(dockVoices, [.swipe(.begin(.horizontal)), .swipe(.update(0.5))], "no vertical begin, nothing taken over")
        waitForMainQueue()
        // The action runs once instead, beside the wheel's slide, which finishes by itself
        // (the desktop switches) as it did before Up could follow the hand.
        XCTAssertEqual(dockVoices, [
            .swipe(.begin(.horizontal)), .swipe(.update(0.5)), .settle, .toggle(.missionControl),
        ])
        XCTAssertTrue(DockSwipeSynthesizer.shared.isActive, "the wheel's swipe goes on")
        moveHand(0, -300)
        releaseGestureButton()

        XCTAssertEqual(dockVoices.count, 4, "the rest of the hold does nothing")
        XCTAssertEqual(gestureLog, [
            "Gestures: up did not follow the hand: missionControl, the wheel's swipe was running",
            "Gestures: up ran missionControl",
        ])
        XCTAssertEqual(hapticCues, [.lockIn])

        // Sideways still takes the wheel's swipe over, as before.
        swipeCalls = []
        hold([(-100, 0)])
        assertSwipeCalls([.cancel, .begin(.horizontal), .update(0.1), .end(0)])
    }

    /// The same when the motion would begin with the release itself.
    func testAFlickDuringTheWheelsSwipeRunsOnceToo() {
        configureFollowing()
        DockSwipeSynthesizer.shared.begin(axis: .horizontal)

        pressGestureButton()
        advanceFrame()
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -200)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()

        XCTAssertEqual(dockVoices, [.swipe(.begin(.horizontal)), .settle, .toggle(.missionControl)])
        XCTAssertTrue(DockSwipeSynthesizer.shared.isActive, "the wheel's swipe goes on")
        XCTAssertEqual(gestureLog, [
            "Gestures: up did not follow the hand: missionControl, the wheel's swipe was running",
            "Gestures: up ran missionControl",
        ])
        DockSwipeSynthesizer.shared.cancel()
    }

    // MARK: Nothing stuck

    func testEveryAbnormalEndOfAFollowedMotionIsACancelAtOnce() {
        configureFollowing()
        let harness = RingHarness()
        addTeardownBlock { ShortcutRingController.setTestingController(nil) }
        let syntheticRelease = InputEvent(
            type: .mouse, code: 3, modifiers: [], phase: .up, source: .hidPP, device: nil, isSyntheticRelease: true
        )
        let ends: [(reason: String, happen: () -> Void)] = [
            ("no button-up", { InputProcessor.shared.fireInteractiveGestureWatchdogForTests() }),
            ("the mouse went away", { XCTAssertEqual(InputProcessor.shared.process(syntheticRelease), .consumed) }),
            ("Scrollio's event taps stopped", { InputProcessor.shared.clearActiveBindings() }),
            ("the screens changed", { [unowned self] in self.changeTheScreens() }),
            ("the displays went to sleep", { InputProcessor.shared.surroundingsChanged(.displaysWentToSleep) }),
            ("the desktop in use changed", { InputProcessor.shared.surroundingsChanged(.activeSpaceChanged) }),
            ("the Shortcut Ring opened", { [unowned self] in
                XCTAssertEqual(InputProcessor.shared.process(self.gestureInputEvent(phase: .down, code: 4)), .consumed)
            }),
        ]
        for end in ends {
            // The gesture button, and a second button that opens the Shortcut Ring.
            configureGestureBinding(mode: .interactive)
            Options.shared.buttons.binding.append(ButtonBinding(
                triggerEvent: RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil),
                systemShortcutName: SystemShortcut.shortcutRing.identifier,
                isEnabled: true
            ))
            ButtonUtils.shared.invalidateCache()
            ShortcutRingController.setTestingController(harness.controller)
            swipeCalls = []
            dockVoices = []
            gestureLog = []
            hapticCues = []

            pressGestureButton()
            moveHand(0, -240)
            end.happen()

            // Synchronous: sleep and quit cannot wait for the main queue.
            assertSwipeCalls([.begin(.vertical), .update(0.6), .cancel])
            XCTAssertFalse(DockSwipeSynthesizer.shared.isActive, end.reason)

            // Late movement and the button-up change nothing: no end, no click, no action.
            moveHand(0, -100)
            _ = InputProcessor.shared.process(gestureInputEvent(phase: .up))
            _ = InputProcessor.shared.process(gestureInputEvent(phase: .up, code: 4))
            drainMainQueue()
            XCTAssertEqual(swipeCalls.count, 3, end.reason)
            XCTAssertEqual(instantVoices, [], end.reason)
            XCTAssertEqual(gestureLog, [
                "Gestures: up followed the hand: missionControl, vertical +, began after 17 ms, 1 update, "
                    + "furthest 0.60, at 0.60: cancelled (\(end.reason))",
            ])
            XCTAssertEqual(hapticCues, [.lockIn], end.reason)
            XCTAssertNil(InputProcessor.shared.believedDockView, "a motion that was taken back opened nothing: \(end.reason)")

            ShortcutRingController.setTestingController(nil)
            InputProcessor.shared.clearActiveBindings()
        }
    }

    /// A change of the desktop in use takes back a motion towards a view; the desktops'
    /// own swipe goes on (its own switch of desktops is such a change). A change of the
    /// screens, and the displays going to sleep, take back whatever runs, and a swipe of
    /// the desktops that is taken back so leaves one line in the log.
    func testTheDesktopsSwipeGoesOnThroughAChangeOfTheDesktopButNotOfTheScreens() {
        configureFollowing()

        pressGestureButton()
        moveHand(-100, 0)
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        anotherAppComesToTheFront()
        assertSwipeCalls([.begin(.horizontal), .update(0.1)])
        moveHand(-100, 0)
        changeTheScreens()
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .update(0.2), .cancel])
        moveHand(-100, 0)
        releaseGestureButton()
        XCTAssertEqual(swipeCalls.count, 4)
        XCTAssertEqual(gestureLog, ["Gestures: a swipe of the desktops was taken back (the screens changed)"])

        swipeCalls = []
        gestureLog = []
        pressGestureButton()
        moveHand(-100, 0)
        InputProcessor.shared.surroundingsChanged(.displaysWentToSleep)
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .cancel])
        releaseGestureButton()
        XCTAssertEqual(swipeCalls.count, 3)
        XCTAssertEqual(gestureLog, ["Gestures: a swipe of the desktops was taken back (the displays went to sleep)"])

        // The thumb wheel's slide is such a swipe too. With nothing running there is no line.
        swipeCalls = []
        gestureLog = []
        DockSwipeSynthesizer.shared.begin(axis: .horizontal)
        changeTheScreens()
        changeTheScreens()
        InputProcessor.shared.surroundingsChanged(.displaysWentToSleep)
        drainMainQueue()
        assertSwipeCalls([.begin(.horizontal), .cancel])
        XCTAssertEqual(gestureLog, ["Gestures: a swipe of the desktops was taken back (the screens changed)"])
    }

    /// macOS also says "the screens' parameters changed" when the Dock changes its size
    /// or its place (an app that starts adds an icon). A swipe is taken back only when a
    /// screen's frame, or the number of screens, is not what it was at the last look.
    func testAChangeOfTheDockAloneTakesNoSwipeBack() {
        configureFollowing()

        // The desktops' swipe, with the switch off as well.
        pressGestureButton()
        moveHand(-100, 0)
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
        moveHand(-100, 0)
        releaseGestureButton()
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .update(0.2), .end(0)])
        XCTAssertEqual(gestureLog, [])

        // A view that is opening.
        swipeCalls = []
        pressGestureButton()
        moveHand(0, -100)
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
        assertSwipeCalls([.begin(.vertical), .update(0.25)])

        // A second screen is plugged in: now they changed.
        screenFrames.append(CGRect(x: 1512, y: 0, width: 1920, height: 1080))
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
        assertSwipeCalls([.begin(.vertical), .update(0.25), .cancel])
        releaseGestureButton()
        XCTAssertEqual(gestureLog.count, 1)
        XCTAssertTrue(gestureLog.first?.hasSuffix("at 0.25: cancelled (the screens changed)") == true, "\(gestureLog)")

        // That look is the last one: the same screens again change nothing, and a screen
        // that only moved (the arrangement) does.
        swipeCalls = []
        pressGestureButton()
        moveHand(-100, 0)
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
        assertSwipeCalls([.begin(.horizontal), .update(0.1)])
        screenFrames[1].origin.y = -200
        InputProcessor.shared.surroundingsChanged(.screenParametersChanged)
        assertSwipeCalls([.begin(.horizontal), .update(0.1), .cancel])
        releaseGestureButton()
    }

    /// macOS tells of a change of the desktop up to about half a second after a swipe of
    /// the desktops ended. Such late word of Scrollio's own swipe (a hold's or the thumb
    /// wheel's) takes back nothing and leaves the belief alone; a second after the swipe
    /// ended, a change is somebody else's again.
    func testLateWordOfScrolliosOwnSwipeOfTheDesktopsTakesNothingBack() {
        configureFollowing()

        // A flick left switches desktops, and Up is held right after it.
        hold([(-100, 0)])
        swipeCalls = []
        pressGestureButton()
        moveHand(0, -240)
        clock += 0.4
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        assertSwipeCalls([.begin(.vertical), .update(0.6)])
        moveHand(0, -40)
        releaseGestureButton()
        assertSwipeCalls([.begin(.vertical), .update(0.6), .update(0.7), .end(0)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
        XCTAssertEqual(gestureLog.count, 1)
        XCTAssertTrue(gestureLog.first?.hasSuffix("released at 0.70, 0.0/s: ended, expected to open") == true, "\(gestureLog)")

        // The thumb wheel slides the desktops inside Mission Control: the word of that
        // switch comes late too, and Mission Control is still believed to show.
        DockSwipeSynthesizer.shared.begin(axis: .horizontal)
        DockSwipeSynthesizer.shared.update(progress: 0.8)
        DockSwipeSynthesizer.shared.end(velocity: 0)
        clock += 0.9
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)

        // More than a second after that swipe ended, a change is not its own any more.
        clock += 0.2
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        XCTAssertNil(InputProcessor.shared.believedDockView)

        // A swipe of the desktops that was taken back switched nothing: a change right
        // after it still takes back the view that is opening.
        swipeCalls = []
        DockSwipeSynthesizer.shared.begin(axis: .horizontal)
        DockSwipeSynthesizer.shared.cancel()
        pressGestureButton()
        moveHand(0, -240)
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        assertSwipeCalls([.begin(.horizontal), .cancel, .begin(.vertical), .update(0.6), .cancel])
        releaseGestureButton()
        XCTAssertEqual(swipeCalls.count, 5)
    }

    /// A motion whose button is up and whose last event still waits for the main queue is
    /// taken back as well, and the event that waited is not sent after it.
    func testAMotionThatWasLetGoIsStillTakenBackBeforeItsLastEventGoesOut() {
        configureFollowing()

        pressGestureButton()
        moveHand(0, -240)
        clock += 0.2
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        assertSwipeCalls([.begin(.vertical), .update(0.6), .cancel])
        drainMainQueue()

        XCTAssertEqual(swipeCalls.count, 3, "no end after the cancel")
        XCTAssertEqual(gestureLog, [
            "Gestures: up followed the hand: missionControl, vertical +, began after 17 ms, 1 update, "
                + "furthest 0.60, at 0.60: cancelled (its swipe had been taken back)",
        ])
        XCTAssertNil(InputProcessor.shared.believedDockView)
        XCTAssertEqual(hapticCues, [.lockIn])
    }

    /// The gesture button, and a second button (4) that opens the Shortcut Ring, with a
    /// ring that opens nothing on the screen.
    private func configureRingBesideTheGestures(_ harness: RingHarness) {
        configureGestureBinding(mode: .interactive)
        Options.shared.buttons.binding.append(ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil),
            systemShortcutName: SystemShortcut.shortcutRing.identifier,
            isEnabled: true
        ))
        ButtonUtils.shared.invalidateCache()
        ShortcutRingController.setTestingController(harness.controller)
    }

    /// A release hands its swipe events to the next turn of the main queue: a whole flick
    /// (begin, update, end) when the hand's movement arrived with the button-up. After a
    /// stop none of it goes out, and no view is believed after the belief was dropped.
    func testAStopRevokesTheWholeFlickAReleaseQueued() {
        configureFollowing()
        let harness = RingHarness()
        addTeardownBlock { ShortcutRingController.setTestingController(nil) }
        let stops: [(name: String, happen: () -> Void, voices: [DockVoice])] = [
            ("Scrollio stopped (a tap that started over, Pause)", { InputProcessor.shared.clearActiveBindings() }, []),
            ("the desktop in use changed", { InputProcessor.shared.surroundingsChanged(.activeSpaceChanged) }, []),
            ("the screens changed", { [unowned self] in self.changeTheScreens() }, []),
            ("the displays went to sleep", { InputProcessor.shared.surroundingsChanged(.displaysWentToSleep) }, []),
            ("the Shortcut Ring opened", { [unowned self] in
                XCTAssertEqual(InputProcessor.shared.process(self.gestureInputEvent(phase: .down, code: 4)), .consumed)
            }, []),
            ("the Dock was asked for a view in one go", {
                ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "showDesktop"))
            }, [.settle, .toggle(.showDesktop)]),
        ]
        for stop in stops {
            configureRingBesideTheGestures(harness)
            swipeCalls = []
            dockVoices = []
            gestureLog = []

            // 200 pt up and the button-up in one turn: half of the view at twelve a second.
            pressGestureButton()
            clock += 0.05
            InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -200)
            XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
            stop.happen()
            drainMainQueue()

            XCTAssertEqual(swipeCalls, [], "nothing of the flick goes out: \(stop.name)")
            XCTAssertEqual(dockVoices, stop.voices, stop.name)
            XCTAssertEqual(
                InputProcessor.shared.believedDockView, stop.voices.isEmpty ? nil : .showDesktop,
                "nothing of the flick is believed after the stop (a toggle puts its own view up): \(stop.name)"
            )
            XCTAssertEqual(gestureLog, [], "nothing reached the Dock, so no line: \(stop.name)")
            XCTAssertFalse(DockSwipeSynthesizer.shared.isActive, stop.name)

            _ = InputProcessor.shared.process(gestureInputEvent(phase: .up, code: 4))
            ShortcutRingController.setTestingController(nil)
            InputProcessor.shared.clearActiveBindings()
        }

        // Without a stop the same flick goes out whole.
        configureGestureBinding(mode: .interactive)
        swipeCalls = []
        pressGestureButton()
        clock += 0.05
        InputProcessor.shared.handleMouseGestureMovement(deltaX: 0, deltaY: -200)
        XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
        drainMainQueue()
        assertSwipeCalls([.begin(.vertical), .update(0.5), .end(12)])
        XCTAssertEqual(InputProcessor.shared.believedDockView, .missionControl)
    }

    /// What leaves the desktops' swipe alone (the ring, a change of the desktop, an
    /// instant toggle) leaves its queued events alone too: a flick sideways still goes
    /// out, and a swipe that runs still gets its end. A change of the screens, the
    /// displays going to sleep and a stop of Scrollio revoke them like any other.
    func testWhatLeavesTheDesktopsSwipeAloneLeavesItsQueuedEventsAlone() {
        configureFollowing()
        let harness = RingHarness()
        addTeardownBlock { ShortcutRingController.setTestingController(nil) }
        let passes: [(name: String, happen: () -> Void)] = [
            ("the desktop in use changed", { InputProcessor.shared.surroundingsChanged(.activeSpaceChanged) }),
            ("the Shortcut Ring opened", { [unowned self] in
                XCTAssertEqual(InputProcessor.shared.process(self.gestureInputEvent(phase: .down, code: 4)), .consumed)
            }),
            ("the Dock was asked for a view in one go", {
                ShortcutExecutor.shared.executeOnePress(.systemShortcut(identifier: "showDesktop"))
            }),
        ]
        for pass in passes {
            configureRingBesideTheGestures(harness)

            // A whole flick sideways, queued.
            swipeCalls = []
            pressGestureButton()
            clock += 0.05
            InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
            XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
            pass.happen()
            drainMainQueue()
            XCTAssertEqual(Array(swipeCalls.prefix(2)), [.begin(.horizontal), .update(0.1)], pass.name)
            XCTAssertEqual(swipeCalls.count, 3, pass.name)
            XCTAssertFalse(DockSwipeSynthesizer.shared.isActive, "it got its end: \(pass.name)")
            _ = InputProcessor.shared.process(gestureInputEvent(phase: .up, code: 4))

            // A swipe of the desktops that runs, its end queued: it must not be left open.
            swipeCalls = []
            pressGestureButton()
            moveHand(-100, 0)
            clock += 0.2
            XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
            pass.happen()
            XCTAssertTrue(DockSwipeSynthesizer.shared.isActive, pass.name)
            drainMainQueue()
            assertSwipeCalls([.begin(.horizontal), .update(0.1), .end(0)])
            XCTAssertFalse(DockSwipeSynthesizer.shared.isActive, pass.name)

            _ = InputProcessor.shared.process(gestureInputEvent(phase: .up, code: 4))
            ShortcutRingController.setTestingController(nil)
            InputProcessor.shared.clearActiveBindings()
        }

        // The screens changed, the displays sleep, Scrollio stops: a queued flick sideways
        // is revoked, and a swipe that runs goes back at once and gets no second terminal.
        let stops: [(name: String, happen: () -> Void)] = [
            ("the screens changed", { [unowned self] in self.changeTheScreens() }),
            ("the displays went to sleep", { InputProcessor.shared.surroundingsChanged(.displaysWentToSleep) }),
            ("Scrollio stopped", { InputProcessor.shared.clearActiveBindings() }),
        ]
        for stop in stops {
            configureGestureBinding(mode: .interactive)
            swipeCalls = []
            pressGestureButton()
            clock += 0.05
            InputProcessor.shared.handleMouseGestureMovement(deltaX: -100, deltaY: 0)
            XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
            stop.happen()
            drainMainQueue()
            XCTAssertEqual(swipeCalls, [], stop.name)

            pressGestureButton()
            moveHand(-100, 0)
            clock += 0.2
            XCTAssertEqual(InputProcessor.shared.process(gestureInputEvent(phase: .up)), .consumed)
            stop.happen()
            assertSwipeCalls([.begin(.horizontal), .update(0.1), .cancel])
            drainMainQueue()
            XCTAssertEqual(swipeCalls.count, 3, stop.name)
            InputProcessor.shared.clearActiveBindings()
        }
    }

    func testTheWatchdogOfAFollowedHoldLetsTheNextPressStartOver() {
        configureFollowing()

        pressGestureButton()
        moveHand(0, -100)
        InputProcessor.shared.fireInteractiveGestureWatchdogForTests()
        assertSwipeCalls([.begin(.vertical), .update(0.25), .cancel])
        XCTAssertFalse(MouseGesturePointerLock.shared.isLocked)

        swipeCalls = []
        hold([(0, -100)])
        assertSwipeCalls([.begin(.vertical), .update(0.25), .end(0)])
    }

    // MARK: - Mode rules of the gesture controls

    func testModePresentationRules() {
        typealias Presentation = MouseGestureModePresentation
        XCTAssertEqual(
            Presentation.make(storedMode: .discrete, isInteractiveAvailable: true),
            Presentation(selectedMode: .discrete, isInteractiveSelectable: true, areHorizontalActionsEditable: true)
        )
        XCTAssertEqual(
            Presentation.make(storedMode: .interactive, isInteractiveAvailable: true),
            Presentation(selectedMode: .interactive, isInteractiveSelectable: true, areHorizontalActionsEditable: false)
        )
        // Unavailable: Scrollio runs discrete whatever is stored, and the controls say so.
        XCTAssertEqual(
            Presentation.make(storedMode: .interactive, isInteractiveAvailable: false),
            Presentation(selectedMode: .discrete, isInteractiveSelectable: false, areHorizontalActionsEditable: true)
        )
        XCTAssertEqual(
            Presentation.make(storedMode: .discrete, isInteractiveAvailable: false),
            Presentation(selectedMode: .discrete, isInteractiveSelectable: false, areHorizontalActionsEditable: true)
        )
    }

    func testControlsFollowModeDisablesOnlyLeftAndRight() {
        let view = makeControlsView(isInteractiveAvailable: { true })
        let mode = modeControl(in: view)

        XCTAssertEqual(mode.selectedSegment, 0)
        XCTAssertTrue(mode.isEnabled(forSegment: 1))
        XCTAssertEqual(mode.label(forSegment: 0), NSLocalizedString("gesture-mode-discrete", comment: ""))
        XCTAssertEqual(mode.label(forSegment: 1), NSLocalizedString("gesture-mode-interactive", comment: ""))
        for direction in ["up", "down", "left", "right", "click"] {
            XCTAssertTrue(actionPopUp(direction, in: view).isEnabled, direction)
        }
        XCTAssertEqual(popUpTitle("left", in: view), SystemShortcut.moveSpaceLeft.localizedName)

        mode.selectedSegment = 1
        mode.sendAction(mode.action, to: mode.target)

        XCTAssertEqual(Options.shared.gesture.mode, .interactive)
        let followValue = NSLocalizedString("gesture-follow-horizontal-value", comment: "")
        XCTAssertNotEqual(followValue, "gesture-follow-horizontal-value")
        for direction in ["left", "right"] {
            XCTAssertFalse(actionPopUp(direction, in: view).isEnabled, direction)
            XCTAssertEqual(popUpTitle(direction, in: view), followValue, direction)
        }
        for direction in ["up", "down", "click"] {
            XCTAssertTrue(actionPopUp(direction, in: view).isEnabled, direction)
        }
        // The stored Left / Right actions survive for the discrete mode.
        XCTAssertEqual(Options.shared.gesture.leftAction, SystemShortcut.moveSpaceLeft.identifier)
        XCTAssertEqual(Options.shared.gesture.rightAction, SystemShortcut.moveSpaceRight.identifier)

        // "Invert left and right" keeps working in follow mode.
        let invert = find(MouseGestureSettingsControls.Identifier.invertHorizontal, in: view) as! NSSwitch
        XCTAssertTrue(invert.isEnabled)
        invert.state = .on
        invert.sendAction(invert.action, to: invert.target)
        XCTAssertTrue(Options.shared.gesture.invertHorizontal)

        mode.selectedSegment = 0
        mode.sendAction(mode.action, to: mode.target)

        XCTAssertEqual(Options.shared.gesture.mode, .discrete)
        XCTAssertTrue(actionPopUp("left", in: view).isEnabled)
        XCTAssertTrue(actionPopUp("right", in: view).isEnabled)
        XCTAssertEqual(popUpTitle("left", in: view), SystemShortcut.moveSpaceLeft.localizedName)
        XCTAssertEqual(popUpTitle("right", in: view), SystemShortcut.moveSpaceRight.localizedName)
    }

    func testControlsOpenInFollowModeWhenStored() {
        Options.shared.gesture.mode = .interactive
        let view = makeControlsView(isInteractiveAvailable: { true })

        XCTAssertEqual(modeControl(in: view).selectedSegment, 1)
        XCTAssertFalse(actionPopUp("left", in: view).isEnabled)
        XCTAssertFalse(actionPopUp("right", in: view).isEnabled)
        XCTAssertTrue(actionPopUp("click", in: view).isEnabled)
    }

    func testControlsDisableFollowWhenUnavailable() {
        Options.shared.gesture.mode = .interactive
        let view = makeControlsView(isInteractiveAvailable: { false })
        let mode = modeControl(in: view)

        XCTAssertEqual(mode.selectedSegment, 0, "Scrollio runs discrete, so discrete is shown")
        XCTAssertFalse(mode.isEnabled(forSegment: 1))
        XCTAssertTrue(mode.isEnabled(forSegment: 0))
        XCTAssertTrue(actionPopUp("left", in: view).isEnabled)
        XCTAssertTrue(actionPopUp("right", in: view).isEnabled)
        XCTAssertEqual(Options.shared.gesture.mode, .interactive, "the stored choice is kept for when it works again")

        // Even a forced selection cannot switch the mode on.
        Options.shared.gesture.mode = .discrete
        mode.selectedSegment = 1
        mode.sendAction(mode.action, to: mode.target)
        XCTAssertEqual(Options.shared.gesture.mode, .discrete)
        XCTAssertEqual(mode.selectedSegment, 0)
    }

    func testControlsUseTheSynthesizerAvailabilityByDefault() {
        isSynthesizerAvailable = false
        var view = makeControlsView()
        XCTAssertFalse(modeControl(in: view).isEnabled(forSegment: 1))

        isSynthesizerAvailable = true
        view = makeControlsView()
        XCTAssertTrue(modeControl(in: view).isEnabled(forSegment: 1))
    }

    // MARK: - Helpers

    private func assertSwipeCalls(_ expected: [SwipeCall], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(swipeCalls.count, expected.count, "\(swipeCalls)", file: file, line: line)
        for (actual, wanted) in zip(swipeCalls, expected) {
            switch (actual, wanted) {
            case (.update(let a), .update(let b)):
                XCTAssertEqual(a, b, accuracy: 1e-9, "\(swipeCalls)", file: file, line: line)
            case (.end(let a), .end(let b)):
                XCTAssertEqual(a, b, accuracy: 1e-6, "\(swipeCalls)", file: file, line: line)
            default:
                XCTAssertEqual(actual, wanted, "\(swipeCalls)", file: file, line: line)
            }
        }
    }

    /// Runs the flushes the processor scheduled, as the main queue would.
    private func runScheduledWork() {
        let work = scheduledWork
        scheduledWork = []
        work.forEach { $0.work() }
    }

    private func advanceFrame() {
        clock += screen.frameDuration
    }

    private func configureGestureBinding(mode: MouseGestureMode, code: UInt16 = 3) {
        let trigger = RecordedEvent(
            type: .mouse,
            code: code,
            modifiers: 0,
            displayComponents: ["🖱4"],
            deviceFilter: nil
        )
        Options.shared.buttons.binding = [
            ButtonBinding(
                triggerEvent: trigger,
                systemShortcutName: SystemShortcut.mouseGestureNavigation.identifier,
                isEnabled: true
            )
        ]
        Options.shared.gesture.mode = mode
        ButtonUtils.shared.invalidateCache()
    }

    private func gestureInputEvent(phase: InputPhase, code: UInt16 = 3) -> InputEvent {
        return InputEvent(type: .mouse, code: code, modifiers: [], phase: phase, source: .hidPP, device: nil)
    }

    private func resolvedShortcut(_ shortcut: SystemShortcut.Shortcut) -> (code: CGKeyCode, flags: UInt64) {
        return SystemShortcut.resolveSystemShortcut(shortcut.identifier)
            ?? (shortcut.code, UInt64(shortcut.modifiers.rawValue))
    }

    private func recordKeyboardShortcuts() -> () -> [(CGKeyCode, UInt64)] {
        var executed: [(CGKeyCode, UInt64)] = []
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver { code, flags, _ in
            executed.append((code, flags))
        }
        return { executed }
    }

    private func makeOtherMouseEvent(_ type: CGEventType, buttonNumber: Int64 = 3) -> CGEvent {
        let event = CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: CGPoint(x: 40, y: 40),
            mouseButton: .center
        )!
        event.setIntegerValueField(.mouseEventButtonNumber, value: buttonNumber)
        return event
    }

    private func makeMouseMoveEvent(deltaX: Double, deltaY: Double, location: CGPoint) -> CGEvent {
        let event = CGEvent(
            mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: location,
            mouseButton: .center
        )!
        event.setDoubleValueField(.mouseEventDeltaX, value: deltaX)
        event.setDoubleValueField(.mouseEventDeltaY, value: deltaY)
        return event
    }

    private func waitForMainQueue() {
        let queuedWorkFinished = expectation(description: "main queue work finished")
        DispatchQueue.main.async {
            queuedWorkFinished.fulfill()
        }
        wait(for: [queuedWorkFinished], timeout: 1)
    }

    /// The gesture controls, in a view of their own.
    private func makeControlsView(isInteractiveAvailable: (() -> Bool)? = nil) -> NSView {
        let controls = isInteractiveAvailable.map {
            MouseGestureSettingsControls(showLogiActions: false, isInteractiveAvailable: $0)
        } ?? MouseGestureSettingsControls(showLogiActions: false)
        retainedControls.append(controls)
        let view = NSView()
        for control in [controls.modeControl, controls.invertToggle, controls.freezeToggle] + controls.actionPopUps {
            view.addSubview(control)
        }
        return view
    }

    private func find(_ id: NSUserInterfaceItemIdentifier, in view: NSView) -> NSView? {
        if view.identifier == id { return view }
        for subview in view.subviews {
            if let match = find(id, in: subview) { return match }
        }
        return nil
    }

    private func modeControl(in view: NSView) -> NSSegmentedControl {
        find(MouseGestureSettingsControls.Identifier.mode, in: view) as! NSSegmentedControl
    }

    private func actionPopUp(_ direction: String, in view: NSView) -> NSPopUpButton {
        find(MouseGestureSettingsControls.Identifier.action(direction), in: view) as! NSPopUpButton
    }

    /// A pull-down shows its first menu item as the title.
    private func popUpTitle(_ direction: String, in view: NSView) -> String? {
        actionPopUp(direction, in: view).menu?.items.first?.title
    }
}
