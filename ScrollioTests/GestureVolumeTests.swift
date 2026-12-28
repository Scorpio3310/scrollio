//
//  GestureVolumeTests.swift
//  ScrollioTests
//
//  A gesture direction with Volume Up or Volume Down goes on with the hand: the pure value
//  (`GestureVolume`) and a whole hold through `InputProcessor`, with a clock and a scheduler
//  of the test's own. Every key goes to the test's `post`; nothing is posted.
//

import XCTest
@testable import Scrollio_Debug

final class GestureVolumeTests: XCTestCase {

    private typealias Tuning = GestureVolume.Tuning
    private typealias Press = GestureVolume.Press

    private func volume(_ shortcut: SystemShortcut.Shortcut, _ direction: MouseGestureDirection) throws -> GestureVolume {
        return try XCTUnwrap(GestureVolume(action: GestureAction(shortcut), direction: direction, at: 10))
    }

    /// Every press that waits, each as soon as it may run.
    private func drain(_ volume: inout GestureVolume) -> [Press] {
        var presses: [Press] = []
        while let due = volume.nextPressAt, let press = volume.next(at: due) {
            presses.append(press)
        }
        return presses
    }

    func testOnlyTheVolumeKeysGoOnWithTheHand() {
        for shortcut in [SystemShortcut.volumeUp, SystemShortcut.volumeDown] {
            XCTAssertNotNil(GestureVolume(action: GestureAction(shortcut), direction: .right, at: 0))
        }
        for shortcut in [
            SystemShortcut.volumeMute, SystemShortcut.brightnessUp, SystemShortcut.mediaNextTrack,
            SystemShortcut.missionControl, SystemShortcut.copy, SystemShortcut.moveSpaceLeft,
        ] {
            XCTAssertNil(GestureVolume(action: GestureAction(shortcut), direction: .right, at: 0), shortcut.identifier)
        }
        XCTAssertNil(GestureVolume(action: .none, direction: .right, at: 0))
        XCTAssertNil(GestureVolume(action: GestureAction(action: "custom::15:1179648"), direction: .right, at: 0))
    }

    /// Moving on presses the direction's key, moving back the other one, along the
    /// direction's own axis only.
    func testEveryDirectionTurnsTheVolumeOnAndBackAlongItsAxis() throws {
        let quarter = Tuning.pointsPerQuarter
        let directions: [(MouseGestureDirection, CGPoint, CGPoint)] = [
            (.right, CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1)), (.left, CGPoint(x: -1, y: 0), CGPoint(x: 0, y: 1)),
            (.down, CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0)), (.up, CGPoint(x: 0, y: -1), CGPoint(x: 1, y: 0)),
        ]
        for (direction, on, across) in directions {
            for (shortcut, key, other) in [
                (SystemShortcut.volumeUp, SystemKey.volumeUp, SystemKey.volumeDown),
                (SystemShortcut.volumeDown, SystemKey.volumeDown, SystemKey.volumeUp),
            ] {
                var volume = try volume(shortcut, direction)
                volume.move(deltaX: across.x * 500, deltaY: across.y * 500, at: 11)
                XCTAssertNil(volume.nextPressAt, "\(direction): movement across turns nothing")
                volume.move(deltaX: on.x * quarter, deltaY: on.y * quarter, at: 11)
                XCTAssertEqual(drain(&volume), [Press(key: key, isQuarter: true)], "\(direction) on")
                volume.move(deltaX: -on.x * quarter, deltaY: -on.y * quarter, at: 11)
                XCTAssertEqual(drain(&volume), [Press(key: other, isQuarter: true)], "\(direction) back")
            }
        }
    }

    /// Small movements add up, and a trembling hand presses nothing.
    func testTravelAddsUpToAQuarterAndTremblingPressesNothing() throws {
        var volume = try volume(SystemShortcut.volumeUp, .right)
        for _ in 0..<3 { volume.move(deltaX: Tuning.pointsPerQuarter / 4, deltaY: 0, at: 11) }
        XCTAssertNil(volume.nextPressAt)
        volume.move(deltaX: Tuning.pointsPerQuarter / 4, deltaY: 0, at: 11)
        XCTAssertEqual(volume.waiting, 1)
        XCTAssertEqual(drain(&volume).count, 1)
        for _ in 0..<50 {
            volume.move(deltaX: 3, deltaY: 0, at: 11)
            volume.move(deltaX: -3, deltaY: 0, at: 11)
        }
        XCTAssertEqual(volume.waiting, 0)
        XCTAssertNil(volume.nextPressAt)
    }

    /// A press comes no sooner than the interval after the one before it: macOS falls behind
    /// when volume keys come faster.
    func testPressesKeepTheInterval() throws {
        var volume = try volume(SystemShortcut.volumeUp, .right)
        volume.move(deltaX: 3 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        XCTAssertNotNil(volume.next(at: 11))
        XCTAssertEqual(try XCTUnwrap(volume.nextPressAt), 11 + Tuning.interval, accuracy: 1e-9)
        XCTAssertNil(volume.next(at: 11 + Tuning.interval / 2))
        XCTAssertNotNil(volume.next(at: 11 + Tuning.interval))
        XCTAssertNil(volume.next(at: 11 + 1.5 * Tuning.interval))
        XCTAssertNotNil(volume.next(at: 11 + 2 * Tuning.interval))
        XCTAssertNil(volume.next(at: 20), "nothing waits any more")
    }

    /// Right after the first step movement counts for nothing: a flick is one step.
    func testNothingFollowsTheFirstStepForAMoment() throws {
        var volume = try volume(SystemShortcut.volumeUp, .right)
        for time in stride(from: 10, to: 10 + Tuning.pauseAfterFirstStep - 0.001, by: 0.01) {
            volume.move(deltaX: 40, deltaY: 0, at: time)
        }
        XCTAssertNil(volume.nextPressAt)
        let after = 10 + Tuning.pauseAfterFirstStep + 0.01
        volume.move(deltaX: Tuning.pointsPerQuarter - 1, deltaY: 0, at: after)
        XCTAssertNil(volume.nextPressAt, "nor is it counted later")
        volume.move(deltaX: 1, deltaY: 0, at: after + 0.01)
        XCTAssertEqual(drain(&volume), [Press(key: .volumeUp, isQuarter: true)])
    }

    /// What the hand went in that moment for nothing, it comes back for nothing. (It took
    /// the volume far below where it was: out counted as one step, back in full.)
    func testTheWayBackAfterAFlickCountsForNothingEither() throws {
        let quarter = Tuning.pointsPerQuarter
        for sign in [CGFloat(1), -1] {
            var volume = try volume(SystemShortcut.volumeUp, .right)
            volume.move(deltaX: sign * 300, deltaY: 0, at: 10.1)
            for _ in 0..<30 { volume.move(deltaX: -sign * 10, deltaY: 0, at: 11) }
            XCTAssertNil(volume.nextPressAt, "back where the first step ran")
            volume.move(deltaX: -sign * quarter, deltaY: 0, at: 11)
            XCTAssertEqual(volume.waiting, sign > 0 ? -1 : 1, "further back than that it turns")
            // The same stretch again, then on: only what lies beyond it counts.
            volume.move(deltaX: sign * (300 + 3 * quarter), deltaY: 0, at: 11)
            XCTAssertEqual(volume.waiting, sign > 0 ? 2 : -2)
        }
    }

    /// Travel after that moment turns back at once.
    func testAMoveThatWentOnTurnsBackAtOnce() throws {
        let quarter = Tuning.pointsPerQuarter
        var volume = try volume(SystemShortcut.volumeUp, .right)
        volume.move(deltaX: 150, deltaY: 0, at: 10.1)
        volume.move(deltaX: 3 * quarter, deltaY: 0, at: 11)
        XCTAssertEqual(drain(&volume).map(\.key), [.volumeUp, .volumeUp, .volumeUp])
        volume.move(deltaX: -quarter, deltaY: 0, at: 11.5)
        XCTAssertEqual(drain(&volume), [Press(key: .volumeDown, isQuarter: true)])
    }

    func testWhatWaitsCanBeDropped() throws {
        var volume = try volume(SystemShortcut.volumeUp, .right)
        volume.move(deltaX: 2.5 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        volume.dropWaiting()
        XCTAssertNil(volume.nextPressAt)
        volume.move(deltaX: 0.6 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        XCTAssertNil(volume.nextPressAt)
    }

    /// A quick hand gets whole steps, then the rest in quarters; what is more than may wait
    /// is dropped, so the volume stops soon after the hand.
    func testAQuickHandGetsWholeStepsAndTheRestIsBounded() throws {
        var volume = try volume(SystemShortcut.volumeUp, .right)
        volume.move(deltaX: 6 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        XCTAssertEqual(drain(&volume), [
            Press(key: .volumeUp, isQuarter: false), Press(key: .volumeUp, isQuarter: true), Press(key: .volumeUp, isQuarter: true),
        ])
        for huge in [CGFloat(5_000), 1e12, .greatestFiniteMagnitude] {
            var volume = try self.volume(SystemShortcut.volumeUp, .right)
            volume.move(deltaX: huge, deltaY: 0, at: 11)
            XCTAssertEqual(volume.waiting, Tuning.maxWaiting)
            XCTAssertEqual(drain(&volume).count, Tuning.maxWaiting / Tuning.quartersPerStep)
        }
    }

    /// However much waits when the hand stops, and wherever the volume stands, it stops soon.
    func testTheVolumeStopsSoonAfterTheHand() throws {
        for past in 0..<Tuning.quartersPerStep {
            for quarters in 1...(2 * Tuning.maxWaiting) {
                for sign in [CGFloat(1), -1] {
                    var volume = try volume(SystemShortcut.volumeUp, .right)
                    volume.move(deltaX: CGFloat(past) * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
                    _ = drain(&volume)
                    volume.move(deltaX: sign * CGFloat(quarters) * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
                    XCTAssertLessThanOrEqual(Double(drain(&volume).count) * Tuning.interval, 0.3 + 1e-9, "\(quarters) quarters from \(past)")
                }
            }
        }
    }

    /// The volume as macOS moves it, in quarters of a sixteenth: a whole step up goes to the
    /// next sixteenth, one down to the one below the sixteenth last passed (from 0.171875
    /// the key went to 0.0625).
    private func moved(_ level: Int, by presses: [Press]) -> Int {
        return presses.reduce(level) { level, press in
            let isUp = press.key == .volumeUp
            let next = press.isQuarter ? level + (isUp ? 1 : -1) : (level / 4 + (isUp ? 1 : -1)) * 4
            return min(max(next, 0), 64)
        }
    }

    /// Whatever the hand does, slowly or quickly, the volume goes as many quarters as it, so
    /// to and fro ends where it began. (It crept down: a whole step down from between two
    /// sixteenths is worth up to seven quarters, and counted as four.)
    func testTheVolumeGoesAsFarAsTheHandWhereverItStands() throws {
        for (up, direction) in [(SystemShortcut.volumeUp, MouseGestureDirection.right), (SystemShortcut.volumeDown, .left)] {
            var volume = try volume(up, direction)
            var level = 32, hand = 32
            // Every stretch from every place between two sixteenths, up and down.
            for quarters in [1, -5, 2, -7, 3, 6, -8, 7, -4, 5, -6, 8, -3, -2, 4, -1] {
                volume.move(deltaX: CGFloat(quarters) * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
                hand += quarters
                level = moved(level, by: drain(&volume))
                XCTAssertEqual(level, hand, "\(direction), after \(quarters)")
            }
            XCTAssertEqual(level, 32)
        }
    }

    /// At silent quarters change nothing: from there on the volume still follows, and is
    /// right again with the first whole step.
    func testAfterSilentTheVolumeFollowsAgain() throws {
        var volume = try volume(SystemShortcut.volumeDown, .left)
        var level = 0
        for quarters in [-1, 4, 4, -4, 1, 3] {
            volume.move(deltaX: CGFloat(quarters) * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
            level = moved(level, by: drain(&volume))
        }
        XCTAssertLessThanOrEqual(abs(level - 8), 3, "less than a step off")
    }

    /// The hand turns back while steps wait: they are taken back, not pressed first.
    func testTurningBackTakesBackWhatWaits() throws {
        var volume = try volume(SystemShortcut.volumeDown, .left)
        volume.move(deltaX: -3 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        volume.move(deltaX: 3 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        XCTAssertNil(volume.nextPressAt)
        volume.move(deltaX: 2 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        XCTAssertEqual(drain(&volume).map(\.key), [.volumeUp, .volumeUp])
    }

    func testTheLogLineCountsTheSteps() throws {
        var volume = try volume(SystemShortcut.volumeUp, .right)
        XCTAssertFalse(volume.wentOn)
        volume.move(deltaX: 6 * Tuning.pointsPerQuarter, deltaY: 0, at: 11)
        _ = drain(&volume)
        XCTAssertTrue(volume.wentOn)
        XCTAssertEqual(
            volume.line(endedAt: 10.84),
            "Gestures: the volume went on with the hand for 840 ms, whole steps 1, quarter steps 2"
        )
    }

    /// A quarter is the volume key with ⌥⇧, its up without: nothing stays reported as held.
    func testAQuarterStepIsTheVolumeKeyWithOptionAndShift() throws {
        let saved = ShortcutExecutor.shared.post
        defer { ShortcutExecutor.shared.post = saved }
        var posted: [CGEvent] = []
        ShortcutExecutor.shared.post = { posted.append($0) }
        let modifiers = NSEvent.ModifierFlags([.option, .shift, .command, .control])
        for (quarter, expected) in [(true, NSEvent.ModifierFlags([.option, .shift])), (false, [])] {
            posted = []
            ShortcutExecutor.shared.press(.volumeUp, quarterStep: quarter)
            let events = try posted.map { try XCTUnwrap(NSEvent(cgEvent: $0)) }
            XCTAssertEqual(events.map(\.type), [.systemDefined, .systemDefined])
            XCTAssertEqual(events.map(\.data1), [
                SystemDefinedKeyEvent.data1(keyType: SystemKey.volumeUp.keyType, down: true),
                SystemDefinedKeyEvent.data1(keyType: SystemKey.volumeUp.keyType, down: false),
            ])
            XCTAssertEqual(events.map { $0.modifierFlags.intersection(modifiers) }, [expected, []])
        }
    }
}

/// A whole hold: the button goes down, the hand moves, the button comes up.
final class GestureVolumeHoldTests: XCTestCase {

    private typealias Tuning = GestureVolume.Tuning

    private var savedGesture = MouseGestureSettings.default
    private var savedBindings: [ButtonBinding] = []
    private var savedPost: ((CGEvent) -> Void)!
    private var posted: [CGEvent] = []
    private var logLines: [String] = []
    private var clock: TimeInterval = 100
    private var scheduled: [(due: TimeInterval, work: () -> Void)] = []
    private var swipes = 0

    override func setUp() {
        super.setUp()
        waitForMainQueue()
        savedGesture = Options.shared.gesture
        savedBindings = Options.shared.buttons.binding
        savedPost = ShortcutExecutor.shared.post
        posted = []
        logLines = []
        clock = 100
        scheduled = []
        swipes = 0
        ShortcutExecutor.shared.post = { [weak self] in self?.posted.append($0) }
        ShortcutExecutor.shared.setTestingMouseEventObserver()
        MouseInteractionSessionController.shared.setTestingMotionTapHooks()
        MouseInteractionSessionController.shared.clearAllSessions()
        InputProcessor.shared.setTestingMouseGestureLog { [weak self] in self?.logLines.append($0) }
        InputProcessor.shared.setTestingInteractiveGestureEnvironment(InteractiveGestureEnvironment(
            screen: { InteractiveGestureEnvironment.fallbackScreen },
            now: { [weak self] in self?.clock ?? 0 },
            schedule: { [weak self] delay, work in
                guard let self else { return }
                self.scheduled.append((self.clock + delay, work))
            }
        ))
        DockSwipeSynthesizer.shared.setTestingDriver(DockSwipeDriver(
            isAvailable: { true }, begin: { [weak self] _ in self?.swipes += 1 }, update: { _ in }, end: { _ in }, cancel: {}
        ))
        InputProcessor.shared.clearActiveBindings()
        var gesture = MouseGestureSettings.default
        // The pointer stays free: nothing here locks the real one.
        gesture.freezePointer = false
        gesture.hapticFeedback = false
        gesture.leftAction = SystemShortcut.volumeDown.identifier
        gesture.rightAction = SystemShortcut.volumeUp.identifier
        gesture.upAction = SystemShortcut.volumeUp.identifier
        gesture.downAction = SystemShortcut.volumeDown.identifier
        gesture.clickAction = ""
        Options.shared.gesture = gesture
        Options.shared.buttons.binding = [3, 4].map { code in
            ButtonBinding(
                triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: 0, displayComponents: ["🖱"], deviceFilter: nil),
                systemShortcutName: SystemShortcut.mouseGestureNavigation.identifier,
                isEnabled: true
            )
        }
        ButtonUtils.shared.invalidateCache()
    }

    override func tearDown() {
        waitForMainQueue()
        InputProcessor.shared.clearActiveBindings()
        waitForMainQueue()
        InputProcessor.shared.setTestingMouseGestureLog(nil)
        InputProcessor.shared.clearTestingInteractiveGestureEnvironment()
        DockSwipeSynthesizer.shared.clearTestingDriver()
        MouseInteractionSessionController.shared.clearAllSessions()
        MouseInteractionSessionController.shared.clearTestingMotionTapHooks()
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        ShortcutExecutor.shared.post = savedPost
        Options.shared.gesture = savedGesture
        Options.shared.buttons.binding = savedBindings
        ButtonUtils.shared.invalidateCache()
        scheduled = []
        super.tearDown()
    }

    private func button(_ phase: InputPhase, code: UInt16 = 3) {
        let event = InputEvent(type: .mouse, code: code, modifiers: [], phase: phase, source: .hidPP, device: nil)
        XCTAssertEqual(InputProcessor.shared.process(event), .consumed)
    }

    private func move(_ x: CGFloat, _ y: CGFloat = 0) {
        InputProcessor.shared.handleMouseGestureMovement(deltaX: x, deltaY: y)
    }

    private func waitForMainQueue() {
        let done = expectation(description: "main queue")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 1)
    }

    /// Time passes: what was scheduled runs when it is due, in order.
    private func pass(_ seconds: TimeInterval) {
        waitForMainQueue()
        runScheduled(for: seconds)
        waitForMainQueue()
    }

    private func runScheduled(for seconds: TimeInterval) {
        let end = clock + seconds
        while let index = scheduled.indices.filter({ scheduled[$0].due <= end + 1e-9 }).min(by: { scheduled[$0].due < scheduled[$1].due }) {
            let next = scheduled.remove(at: index)
            clock = max(clock, next.due)
            next.work()
        }
        clock = end
    }

    /// The presses so far: "+" and "-" a whole step up and down, "u" and "d" a quarter.
    private var presses: String {
        return posted.compactMap { event -> String? in
            guard let event = NSEvent(cgEvent: event), event.type == .systemDefined,
                  (event.data1 >> 8) & 0xFF == SystemDefinedKeyEvent.keyDownState else { return nil }
            let isQuarter = event.modifierFlags.contains([.option, .shift])
            switch event.data1 >> 16 {
            case SystemKey.volumeUp.keyType: return isQuarter ? "u" : "+"
            case SystemKey.volumeDown.keyType: return isQuarter ? "d" : "-"
            default: return "?"
            }
        }.joined()
    }

    /// The old failure: one step per hold, however far the hand went.
    func testTheVolumeGoesOnWhileTheButtonIsHeld() {
        button(.down)
        move(45)
        pass(0.3)
        XCTAssertEqual(presses, "+", "the first step is the direction's action, as before")
        for _ in 0..<4 {
            move(Tuning.pointsPerQuarter)
            pass(0.1)
        }
        XCTAssertEqual(presses, "+uuuu")
        for _ in 0..<2 {
            move(-Tuning.pointsPerQuarter)
            pass(0.1)
        }
        XCTAssertEqual(presses, "+uuuudd", "back with the hand")
        button(.up)
        pass(1)
        XCTAssertEqual(presses, "+uuuudd")
        XCTAssertEqual(logLines, [
            "Gestures: right ran volumeUp",
            "Gestures: the volume went on with the hand for 900 ms, whole steps 0, quarter steps 6",
        ])
        XCTAssertEqual(posted.count, 14, "each a down and an up")
    }

    /// A quick flick: 300 points in a tenth of a second, let go right after.
    func testAFlickIsStillOneStepAndOneLine() {
        button(.down)
        for _ in 0..<10 {
            move(-30)
            pass(0.01)
        }
        pass(0.03)
        button(.up)
        pass(1)
        XCTAssertEqual(presses, "-")
        XCTAssertEqual(logLines, ["Gestures: left ran volumeDown"])
    }

    /// The hand as it moves: slow, quick, slow. `points` in `seconds`, 125 reports a second.
    /// (Without a wait for the main queue at each: dozens of them take longer than a hold may.)
    private func flick(_ points: CGFloat, in seconds: TimeInterval) {
        let reports = Int((seconds * 125).rounded())
        var before: CGFloat = 0
        for report in 1...reports {
            let t = CGFloat(report) / CGFloat(reports)
            let now = points * (10 * pow(t, 3) - 15 * pow(t, 4) + 6 * pow(t, 5))
            move(now - before)
            before = now
            runScheduled(for: 0.008)
        }
        waitForMainQueue()
    }

    /// A hand's flick takes longer than that, and the button comes up a moment after it.
    /// (Those of a quarter of a second and more made up to three steps.)
    func testALongerFlickIsOneStepToo() {
        for seconds in [0.2, 0.25, 0.3, 0.35] {
            for points in [CGFloat(300), 600] {
                posted = []
                button(.down)
                flick(points, in: seconds)
                pass(0.05)
                button(.up)
                pass(1)
                XCTAssertEqual(presses, "+", "\(points) points in \(seconds) s")
            }
        }
    }

    /// Out and back before the button comes up: the volume does not end below where it was.
    func testAFlickAndTheWayBackKeepTheStep() {
        button(.down)
        flick(300, in: 0.15)
        flick(-250, in: 0.4)
        pass(0.3)
        button(.up)
        XCTAssertEqual(presses, "+")
    }

    /// "Invert left and right": moving right runs what is under Left, and going on in that
    /// direction goes on with it.
    func testInvertLeftAndRightSwapsTheActionsNotTheHand() {
        Options.shared.gesture.invertHorizontal = true
        button(.down)
        move(45)
        pass(0.3)
        XCTAssertEqual(presses, "-")
        move(Tuning.pointsPerQuarter)
        pass(0.1)
        move(-Tuning.pointsPerQuarter)
        pass(0.1)
        button(.up)
        XCTAssertEqual(presses, "-du")
    }

    /// Letting go stops the volume at once: what waits is not pressed any more.
    func testLettingGoDropsWhatWaits() {
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        pass(Tuning.interval / 2)
        XCTAssertEqual(presses, "++")
        button(.up)
        pass(1)
        XCTAssertEqual(presses, "++")
        // A new hold starts from nothing.
        button(.down)
        move(5)
        pass(1)
        XCTAssertEqual(presses, "++")
        button(.up)
    }

    /// Everything stops (sleep, Pause, an event tap that started over) in the middle of it.
    func testAStopDropsWhatWaits() {
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        InputProcessor.shared.clearActiveBindings()
        pass(1)
        move(400)
        pass(1)
        XCTAssertEqual(presses, "+")
    }

    func testAHoldThatIsGivenUpStopsTheVolume() {
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        InputProcessor.shared.fireMouseGestureWatchdogsForTests()
        move(400)
        pass(1)
        XCTAssertEqual(presses, "+")
        button(.up)
        pass(1)
        XCTAssertEqual(presses, "+")
    }

    /// "Follow the hand": Up and Down turn the volume too, whatever the switch for the
    /// Dock's views says; Left and Right stay the desktops'.
    func testInFollowTheHandUpAndDownTurnTheVolume() {
        for follows in [false, true] {
            posted = []
            swipes = 0
            Options.shared.gesture.mode = .interactive
            Options.shared.gesture.actionsFollowHand = follows
            button(.down)
            move(0, -45)
            pass(0.3)
            XCTAssertEqual(presses, "+")
            move(0, -2 * Tuning.pointsPerQuarter)
            pass(0.3)
            move(0, Tuning.pointsPerQuarter)
            pass(0.3)
            XCTAssertEqual(presses, "+uud")
            move(300, 0)
            pass(0.3)
            XCTAssertEqual(presses, "+uud", "sideways turns nothing")
            XCTAssertEqual(swipes, 0, "and brings no desktop")
            button(.up)
            pass(0.3)
            XCTAssertEqual(presses, "+uud")

            button(.down)
            move(60)
            pass(0.3)
            XCTAssertEqual(swipes, 1, "sideways is the desktops'")
            button(.up)
            pass(0.5)
            XCTAssertEqual(presses, "+uud")
        }
    }

    /// Any other action still runs once per hold.
    func testAnyOtherActionStillRunsOnce() {
        Options.shared.gesture.rightAction = SystemShortcut.brightnessUp.identifier
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        pass(1)
        button(.up)
        pass(1)
        XCTAssertEqual(presses, "?")
        XCTAssertEqual(logLines, ["Gestures: right ran brightnessUp"])
    }

    /// A second gesture button is held: the movement is that button's from its press on, also
    /// before its direction locks in, and what waited is dropped.
    func testASecondButtonsGestureTakesTheMovement() {
        Options.shared.gesture.rightAction = SystemShortcut.volumeUp.identifier
        Options.shared.gesture.leftAction = SystemShortcut.brightnessUp.identifier
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        button(.down, code: 4)
        move(-20)
        pass(0.5)
        XCTAssertEqual(presses, "+", "it may still become the second button's gesture")
        move(-30)
        pass(0.5)
        XCTAssertEqual(presses, "+?")
        move(300)
        pass(0.5)
        button(.up, code: 4)
        move(300)
        pass(0.5)
        XCTAssertEqual(presses, "+?", "the first hold gave way")
        button(.up)
    }

    /// The second button follows the hand (gestures of its own): its swipe takes the movement.
    func testASecondButtonsSwipeTakesTheMovement() {
        var bindings = Options.shared.buttons.binding
        bindings[1] = bindings[1].withGestures(
            ButtonGestures(actions: Options.shared.gesture.actions, mode: .interactive, actionsFollowHand: false)
        )
        Options.shared.buttons.binding = bindings
        ButtonUtils.shared.invalidateCache()
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        button(.down, code: 4)
        move(60)
        pass(0.5)
        XCTAssertEqual(presses, "+")
        XCTAssertEqual(swipes, 1)
        button(.up, code: 4)
        pass(0.5)
        XCTAssertEqual(presses, "+", "nothing that waited comes later")
        button(.up)
    }

    /// Drag to Scroll is held with another button meanwhile: the page moves, not the volume.
    func testDragToScrollTakesTheMovement() {
        let world = PointerScrollTestWorld()
        let controller = PointerScrollController(environment: world.environment)
        PointerScrollController.setTestingShared(controller)
        defer { PointerScrollController.setTestingShared(nil) }
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        controller.handle(.drag, isDown: true)
        XCTAssertTrue(controller.readsPointer)
        move(400)
        pass(0.5)
        XCTAssertEqual(presses, "+")
        controller.handle(.drag, isDown: false)
        controller.stop()
        move(Tuning.pointsPerQuarter)
        pass(0.5)
        XCTAssertEqual(presses, "+u", "the hold goes on with it afterwards")
        button(.up)
    }

    /// The Shortcut Ring is held open with another button meanwhile: the hand chooses in it.
    func testAHeldShortcutRingTakesTheMovement() {
        let harness = RingHarness()
        ShortcutRingController.setTestingController(harness.controller)
        defer { ShortcutRingController.setTestingController(nil) }
        Options.shared.buttons.binding[1] = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil),
            systemShortcutName: SystemShortcut.shortcutRing.identifier
        )
        ButtonUtils.shared.invalidateCache()
        button(.down)
        move(45)
        pass(0.3)
        move(400)
        button(.down, code: 4)
        XCTAssertTrue(InputProcessor.shared.hasHeldShortcutRing)
        move(400)
        pass(0.5)
        XCTAssertEqual(presses, "+")
        button(.up, code: 4)
        button(.up)
        pass(0.5)
        XCTAssertEqual(presses, "+")
    }

    /// The mouse tracks the hold itself: its counts turn the volume the same way.
    func testMovementTheMouseReportsTurnsTheVolumeToo() {
        let down = InputEvent(type: .mouse, code: 3, modifiers: [], phase: .down, source: .hidPP, device: nil, tracksMovementOnDevice: true)
        XCTAssertEqual(InputProcessor.shared.process(down), .consumed)
        let counts = Int((45 / MouseGestureDeviceTracking.pointsPerCount).rounded(.up))
        InputProcessor.shared.handleDeviceGestureMovement(code: 3, countsX: counts, countsY: 0)
        pass(0.3)
        let quarter = Int((Tuning.pointsPerQuarter / MouseGestureDeviceTracking.pointsPerCount).rounded(.up))
        InputProcessor.shared.handleDeviceGestureMovement(code: 3, countsX: quarter, countsY: 0)
        pass(0.1)
        XCTAssertEqual(presses, "+u")
        button(.up)
    }
}
