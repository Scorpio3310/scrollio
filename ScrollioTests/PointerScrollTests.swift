//
//  PointerScrollTests.swift
//  ScrollioTests
//
//  Drag to Scroll and Auto Scroll: the pure rules (the hand's speed, the glide, the speed of
//  Auto Scroll, its states, the frames, the log), the controller with a world of its own
//  (no event is posted, no pointer touched, no tap made), and the way InputProcessor hands
//  it the presses, the movement and Esc.
//

import XCTest
@testable import Scrollio_Debug

// MARK: - The hand during a drag

final class PointerDragTrackerTests: XCTestCase {

    func testMovementAddsUpUntilItIsTaken() {
        var tracker = PointerDragTracker(startedAt: 10)
        tracker.move(dx: 3, dy: 4, at: 10.01)
        tracker.move(dx: -1, dy: 2, at: 10.02)
        let taken = tracker.takePending()
        XCTAssertEqual(taken.x, 2)
        XCTAssertEqual(taken.y, 6)
        XCTAssertEqual(tracker.takePending().x, 0, "taken once")
        XCTAssertEqual(tracker.takePending().y, 0)
        XCTAssertEqual(tracker.travelled, 5 + 5.squareRoot(), accuracy: 1e-9)
        XCTAssertEqual(tracker.lastMoveAt, 10.02)
    }

    func testTheHandFollowsAsItMoves() {
        // Down and to the right in event coordinates: the page goes down and to the right.
        var tracker = PointerDragTracker(startedAt: 0)
        tracker.move(dx: 7, dy: 11, at: 0.01)
        let taken = tracker.takePending()
        XCTAssertGreaterThan(taken.x, 0)
        XCTAssertGreaterThan(taken.y, 0)
    }

    func testASmallMovementIsStillAClick() {
        var tracker = PointerDragTracker(startedAt: 0)
        tracker.move(dx: 1, dy: 1, at: 0.01)
        tracker.move(dx: 1, dy: -1, at: 0.02)
        XCTAssertFalse(tracker.isDrag, "under \(PointerScrollTuning.clickTolerance) pt")
        tracker.move(dx: 0, dy: 2, at: 0.03)
        XCTAssertTrue(tracker.isDrag)
    }

    func testNothingAndNonsenseAreNoMovement() {
        var tracker = PointerDragTracker(startedAt: 0)
        tracker.move(dx: 0, dy: 0, at: 0.01)
        tracker.move(dx: .nan, dy: 3, at: 0.02)
        tracker.move(dx: 2, dy: .infinity, at: 0.03)
        XCTAssertNil(tracker.lastMoveAt)
        XCTAssertEqual(tracker.travelled, 0)
        XCTAssertEqual(tracker.releaseVelocity(at: 0.04).y, 0)
    }

    func testAReleaseDuringAQuickMoveHasTheHandsSpeed() {
        var tracker = PointerDragTracker(startedAt: 0)
        // 20 pt every 8 ms down: 2500 pt/s.
        for step in 1...20 {
            tracker.move(dx: 0, dy: 20, at: Double(step) * 0.008)
        }
        let velocity = tracker.releaseVelocity(at: 0.162)
        // The last 80 ms hold 10 moves (0.088 … 0.16 is 10 samples: 0.088, 0.096, …, 0.16).
        XCTAssertEqual(velocity.y, 200 / 0.08, accuracy: 1)
        XCTAssertEqual(velocity.x, 0)
    }

    func testAReleaseAfterTheHandRestedHasNoSpeed() {
        var tracker = PointerDragTracker(startedAt: 0)
        for step in 1...10 {
            tracker.move(dx: 0, dy: 20, at: Double(step) * 0.008)
        }
        XCTAssertEqual(tracker.releaseVelocity(at: 0.08 + PointerScrollTuning.stillRelease + 0.001).y, 0)
        XCTAssertGreaterThan(tracker.releaseVelocity(at: 0.08 + PointerScrollTuning.stillRelease - 0.001).y, 0)
    }

    func testAShortHoldIsMeasuredFromItsPress() {
        var tracker = PointerDragTracker(startedAt: 1)
        tracker.move(dx: 30, dy: 0, at: 1.02)
        // 20 ms of hold, not the 80 ms window: 30 pt in 20 ms.
        XCTAssertEqual(tracker.releaseVelocity(at: 1.02).x, 1500, accuracy: 1)
        // Never over less than the shortest span.
        var flick = PointerDragTracker(startedAt: 1)
        flick.move(dx: 10, dy: 0, at: 1.001)
        XCTAssertEqual(flick.releaseVelocity(at: 1.001).x, 10 / PointerScrollTuning.shortestSpan, accuracy: 1)
    }

    func testOnlyTheLastSamplesAreKept() {
        var tracker = PointerDragTracker(startedAt: 0)
        // Many more moves than the ring holds, all in the window: the speed comes from the
        // newest ones only (the old ones were written over), and it stays finite.
        for step in 1...(PointerDragTracker.capacity * 3) {
            tracker.move(dx: 1, dy: 0, at: 0.5 + Double(step) * 0.0001)
        }
        let end = 0.5 + Double(PointerDragTracker.capacity * 3) * 0.0001
        XCTAssertEqual(tracker.releaseVelocity(at: end).x, Double(PointerDragTracker.capacity) / 0.08, accuracy: 1)
    }
}

// MARK: - The glide

final class PointerScrollGlideTests: XCTestCase {

    func testASlowReleaseHasNoGlide() {
        XCTAssertNil(PointerScrollGlide(releaseVelocity: (0, PointerScrollTuning.glideFloor - 1)))
        XCTAssertNil(PointerScrollGlide(releaseVelocity: (.nan, .nan)))
        XCTAssertNotNil(PointerScrollGlide(releaseVelocity: (0, PointerScrollTuning.glideFloor + 1)))
    }

    func testAGlideNeverStartsFasterThanTheCeiling() throws {
        let glide = try XCTUnwrap(PointerScrollGlide(releaseVelocity: (0, -1_000_000)))
        XCTAssertEqual(glide.startSpeed, PointerScrollTuning.glideCeiling)
        XCTAssertEqual(glide.velocity.y, -PointerScrollTuning.glideCeiling)
    }

    func testAFlickDownDoesNotDriftSideways() throws {
        let down = try XCTUnwrap(PointerScrollGlide(releaseVelocity: (300, 2000)))
        XCTAssertEqual(down.velocity.x, 0)
        XCTAssertEqual(down.velocity.y, 2000)
        // A diagonal flick keeps both.
        let diagonal = try XCTUnwrap(PointerScrollGlide(releaseVelocity: (1500, -2000)))
        XCTAssertEqual(diagonal.velocity.x, 1500)
        XCTAssertEqual(diagonal.velocity.y, -2000)
    }

    func testTheGlideSlowsDownAndGoesAsFarAsItsSpeedSays() throws {
        var glide = try XCTUnwrap(PointerScrollGlide(releaseVelocity: (0, 2000)))
        var distance = 0.0
        var steps = 0
        var last = Double.infinity
        while !glide.isOver, steps < 10_000 {
            let step = glide.advance(by: 1.0 / 60)
            XCTAssertLessThan(step.y, last, "each step shorter than the one before")
            last = step.y
            distance += step.y
            steps += 1
        }
        let tau = PointerScrollTuning.glideTimeConstant
        // From 2000 px/s down to the stop speed: tau × (v0 − v_end).
        XCTAssertEqual(distance, tau * (2000 - glide.speed), accuracy: 0.5)
        XCTAssertEqual(glide.distance, distance, accuracy: 1e-6)
        // It lasts tau × ln(v0 / v_stop), to the frame.
        XCTAssertEqual(glide.duration, tau * log(2000 / PointerScrollTuning.glideStop), accuracy: 1.0 / 60)
    }

    func testTheGlideIsTheSameAtAnyFrameRate() throws {
        var at60 = try XCTUnwrap(PointerScrollGlide(releaseVelocity: (800, 1600)))
        var at120 = at60
        var distance60 = (x: 0.0, y: 0.0)
        var distance120 = (x: 0.0, y: 0.0)
        for _ in 0..<60 {
            let step = at60.advance(by: 1.0 / 60)
            distance60.x += step.x
            distance60.y += step.y
        }
        for _ in 0..<120 {
            let step = at120.advance(by: 1.0 / 120)
            distance120.x += step.x
            distance120.y += step.y
        }
        XCTAssertEqual(distance60.x, distance120.x, accuracy: 1e-6)
        XCTAssertEqual(distance60.y, distance120.y, accuracy: 1e-6)
        XCTAssertEqual(at60.speed, at120.speed, accuracy: 1e-6)
    }

    func testNoTimeIsNoDistance() throws {
        var glide = try XCTUnwrap(PointerScrollGlide(releaseVelocity: (0, 1000)))
        XCTAssertEqual(glide.advance(by: 0).y, 0)
        XCTAssertEqual(glide.advance(by: -1).y, 0)
        XCTAssertEqual(glide.advance(by: .nan).y, 0)
        XCTAssertEqual(glide.speed, 1000)
    }
}

// MARK: - Auto Scroll

final class AutoScrollSpeedTests: XCTestCase {

    func testNothingMovesInTheDeadZone() {
        XCTAssertEqual(AutoScrollSpeed.axis(0), 0)
        XCTAssertEqual(AutoScrollSpeed.axis(PointerScrollTuning.deadZone), 0)
        XCTAssertEqual(AutoScrollSpeed.axis(-PointerScrollTuning.deadZone), 0)
        XCTAssertEqual(AutoScrollSpeed.axis(.nan), 0)
    }

    func testThePageMovesAgainstThePointer() {
        // The pointer below the anchor: the view goes down the document, the page up.
        XCTAssertLessThan(AutoScrollSpeed.axis(40), 0)
        XCTAssertGreaterThan(AutoScrollSpeed.axis(-40), 0)
        XCTAssertEqual(AutoScrollSpeed.axis(40), -AutoScrollSpeed.axis(-40))
    }

    func testFartherIsFasterUpToTheCeiling() {
        // 20 pt out: 1.4 × 10^1.5 ≈ 44 px/s; 120 pt out: 1.4 × 110^1.5 ≈ 1615 px/s.
        XCTAssertEqual(AutoScrollSpeed.axis(20), -44.27, accuracy: 0.01)
        XCTAssertEqual(AutoScrollSpeed.axis(120), -1615.1, accuracy: 0.5)
        var last = 0.0
        for offset in stride(from: 11.0, through: 600, by: 7) {
            let speed = -AutoScrollSpeed.axis(offset)
            XCTAssertGreaterThanOrEqual(speed, last)
            last = speed
        }
        XCTAssertEqual(AutoScrollSpeed.axis(100_000), -PointerScrollTuning.autoCeiling)
    }

    func testEachAxisOnItsOwn() {
        let anchor = CGPoint(x: 100, y: 100)
        // A little sideways while going down: down only.
        let down = AutoScrollSpeed.velocity(pointer: CGPoint(x: 106, y: 180), anchor: anchor)
        XCTAssertEqual(down.x, 0)
        XCTAssertLessThan(down.y, 0)
        // To the right: the page moves left.
        let right = AutoScrollSpeed.velocity(pointer: CGPoint(x: 160, y: 100), anchor: anchor)
        XCTAssertLessThan(right.x, 0)
        XCTAssertEqual(right.y, 0)
    }
}

final class AutoScrollSessionTests: XCTestCase {

    private let anchor = CGPoint(x: 500, y: 300)

    func testAClickTurnsItOnUntilItIsEnded() {
        var session = AutoScrollSession()
        XCTAssertTrue(session.press(at: anchor, time: 1))
        XCTAssertEqual(session.phase, .pressed)
        session.pointerMoved(to: CGPoint(x: 505, y: 305))
        XCTAssertEqual(session.phase, .pressed, "still in the dead zone")
        XCTAssertNil(session.release(), "let go in the dead zone: it stays on")
        XCTAssertEqual(session.phase, .latched)
        XCTAssertTrue(session.wasLatched)
        // Moved far now, it stays on: only an ending turns it off.
        session.pointerMoved(to: CGPoint(x: 500, y: 600))
        XCTAssertEqual(session.phase, .latched)
        XCTAssertLessThan(session.velocity.y, 0)
        XCTAssertNil(session.release())
        XCTAssertTrue(session.end())
        XCTAssertFalse(session.isOn)
        XCTAssertFalse(session.end(), "ended once")
    }

    func testHeldAndMovedOutItEndsAtTheRelease() {
        var session = AutoScrollSession()
        session.press(at: anchor, time: 1)
        session.pointerMoved(to: CGPoint(x: 500, y: 300 + PointerScrollTuning.deadZone + 1))
        XCTAssertEqual(session.phase, .held)
        // Back in the dead zone: still held, the release ends it.
        session.pointerMoved(to: anchor)
        XCTAssertEqual(session.phase, .held)
        XCTAssertEqual(session.velocity.y, 0)
        XCTAssertEqual(session.release(), .letGo)
        XCTAssertFalse(session.isOn)
        XCTAssertFalse(session.wasLatched)
    }

    func testAPressWhileOnIsRefused() {
        var session = AutoScrollSession()
        session.press(at: anchor, time: 1)
        XCTAssertFalse(session.press(at: .zero, time: 2))
        XCTAssertEqual(session.anchor, anchor)
        XCTAssertEqual(session.startedAt, 1)
    }

    func testOffItMovesNothing() {
        var session = AutoScrollSession()
        session.pointerMoved(to: CGPoint(x: 900, y: 900))
        XCTAssertEqual(session.velocity.x, 0)
        XCTAssertEqual(session.velocity.y, 0)
        XCTAssertNil(session.release())
        XCTAssertEqual(session.phase, .off)
    }

    func testSidewaysOutOfTheDeadZoneCountsToo() {
        XCTAssertTrue(AutoScrollSession.isPastDeadZone(pointer: CGPoint(x: 489, y: 300), anchor: anchor))
        XCTAssertFalse(AutoScrollSession.isPastDeadZone(pointer: CGPoint(x: 490, y: 310), anchor: anchor))
    }
}

// MARK: - The frames and the log

final class PointerScrollFrameTests: XCTestCase {

    func testWholePixelsGoOutAndTheRestWaits() throws {
        var carry = PointerScrollFrameCarry()
        XCTAssertNil(carry.frame(for: (0.4, -0.6)))
        let frame = try XCTUnwrap(carry.frame(for: (0.7, -0.6)))
        XCTAssertEqual(frame.x, 1)
        XCTAssertEqual(frame.y, -1)
        let big = try XCTUnwrap(carry.frame(for: (0, -24.75)))
        XCTAssertEqual(big.y, -24)
        XCTAssertEqual(big.lineY, -2, "a tenth of the pixels, whole")
        // The 0.2 left of the first -1.2 and the 0.75 of the last add up with the next.
        let next = try XCTUnwrap(carry.frame(for: (0, -0.1)))
        XCTAssertEqual(next.y, -1)
        carry.reset()
        XCTAssertNil(carry.frame(for: (0, -0.9)))
    }

    func testLinesAreCarriedAsWell() throws {
        var carry = PointerScrollFrameCarry()
        var lines: Int64 = 0
        for _ in 0..<10 {
            lines += try XCTUnwrap(carry.frame(for: (0, 4))).lineY
        }
        XCTAssertEqual(lines, 4, "40 pixels are 4 lines, whatever the frames")
    }

    func testAFrameIsWrittenAsAContinuousScrollWithoutPhases() throws {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0))
        PointerScrollFrame(x: -30, y: 52, lineX: -3, lineY: 5).write(to: event)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1), 52)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2), -30)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), 5)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis2), -3)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), 5.2, accuracy: 0.01)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventIsContinuous), 1)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventScrollPhase), 0)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventMomentumPhase), 0)
    }

    func testTheLinesSayWhatHappenedInNumbers() throws {
        let glide = try XCTUnwrap(PointerScrollGlide(releaseVelocity: (0, 1234)))
        let drag = PointerScrollLog.dragLine(
            heldFor: 0.4567, travelled: 210.4, posted: 220.6, frames: 27, glide: glide, ended: .glidedOut
        )
        XCTAssertEqual(drag, "drag to scroll: held 457 ms, the hand 210 pt, 27 frames 221 px out, "
            + "glide from 1234 px/s: 0 px in 0 ms, ended: glided out")
        let still = PointerScrollLog.dragLine(heldFor: 1, travelled: 2, posted: 0, frames: 0, glide: nil, ended: .letGo)
        XCTAssertEqual(still, "drag to scroll: held 1000 ms, the hand 2 pt, 0 frames 0 px out, ended: let go without a glide")
        let auto = PointerScrollLog.autoLine(
            lastedFor: 3.2, latched: true, posted: 900, frames: 190, fastest: 1500.4, ended: .escape
        )
        XCTAssertEqual(auto, "auto scroll: clicked (stayed on), 3200 ms, 190 frames 900 px out, fastest 1500 px/s, ended: Esc")
    }
}

// MARK: - The controller

/// What the controller did to the world, and the world it sees.
final class PointerScrollTestWorld {
    var now: TimeInterval = 100
    var pointer: CGPoint? = CGPoint(x: 300, y: 200)
    /// Where the pointer lock keeps the pointer; nil: the lock could not.
    var heldAt: CGPoint? = CGPoint(x: 300, y: 200)
    var posts: [(frame: PointerScrollFrame, place: CGPoint?)] = []
    var targets: [PointerScrollTarget] = []
    var framesStarted = 0
    var framesStopped = 0
    var holds = 0
    var releases = 0
    var marks: [CGPoint?] = []
    var clickTaps: [Bool] = []
    var logs: [String] = []
    var motionRefreshes = 0
    /// Whether the pointer-movement tap runs once it was asked for.
    var motionTapRuns = true
    var keyRefreshes = 0
    var wheelGlideStops = 0
    let center = NotificationCenter()

    var postedY: Double { posts.reduce(0) { $0 + $1.frame.y } }
    var postedX: Double { posts.reduce(0) { $0 + $1.frame.x } }

    final class Frames: PointerScrollFrames {
        let onStop: () -> Void
        init(onStop: @escaping () -> Void) { self.onStop = onStop }
        func stop() { onStop() }
    }

    var environment: PointerScrollEnvironment {
        return PointerScrollEnvironment(
            now: { [unowned self] in now },
            pointerLocation: { [unowned self] in pointer },
            post: { [unowned self] frame, target in
                posts.append((frame, target.place))
                targets.append(target)
            },
            startFrames: { [unowned self] _, _ in
                framesStarted += 1
                return Frames { [unowned self] in framesStopped += 1 }
            },
            holdPointer: { [unowned self] in
                holds += 1
                return heldAt
            },
            releasePointer: { [unowned self] in releases += 1 },
            refreshMotionTap: { [unowned self] in motionRefreshes += 1 },
            motionTapRuns: { [unowned self] in motionTapRuns },
            refreshKeyTap: { [unowned self] in keyRefreshes += 1 },
            stopWheelGlide: { [unowned self] in wheelGlideStops += 1 },
            showMark: { [unowned self] in marks.append($0) },
            clickTap: { [unowned self] in clickTaps.append($0) },
            workspaceCenter: center,
            log: { [unowned self] in logs.append($0()) }
        )
    }
}

final class PointerScrollControllerTests: XCTestCase {

    private var world: PointerScrollTestWorld!
    private var controller: PointerScrollController!

    override func setUp() {
        super.setUp()
        world = PointerScrollTestWorld()
        controller = PointerScrollController(environment: world.environment)
    }

    override func tearDown() {
        controller.stop()
        controller = nil
        world = nil
        super.tearDown()
    }

    /// Moves the hand by `dy` every `interval` seconds, `count` times, a frame after each.
    private func drag(dy: Double, dx: Double = 0, every interval: TimeInterval, count: Int) {
        for _ in 0..<count {
            world.now += interval
            controller.pointerMoved(by: CGPoint(x: dx, y: dy), to: world.pointer ?? .zero)
            controller.step()
        }
    }

    // MARK: Drag to Scroll

    func testADragKeepsThePointerStillAndThePageFollowsTheHand() {
        controller.handle(.drag, isDown: true)
        XCTAssertTrue(controller.isDragging)
        XCTAssertTrue(controller.readsPointer)
        XCTAssertEqual(world.holds, 1)
        XCTAssertEqual(world.wheelGlideStops, 1, "the wheel's own glide stops")
        XCTAssertEqual(world.framesStarted, 1)
        XCTAssertGreaterThan(world.motionRefreshes, 0)

        world.now += 0.01
        controller.pointerMoved(by: CGPoint(x: 0, y: 10), to: .zero)
        controller.pointerMoved(by: CGPoint(x: -3, y: 2.5), to: .zero)
        XCTAssertTrue(world.posts.isEmpty, "nothing is posted from the motion tap")
        controller.step()
        XCTAssertEqual(world.posts.count, 1)
        XCTAssertEqual(world.posts[0].frame.y, 12)
        XCTAssertEqual(world.posts[0].frame.x, -3)
        XCTAssertEqual(world.posts[0].place, CGPoint(x: 300, y: 200), "at the place the pointer is kept")
        controller.step()
        XCTAssertEqual(world.posts.count, 1, "no movement, no frame")
        world.now += 0.01
        controller.pointerMoved(by: CGPoint(x: 0, y: 0.5), to: .zero)
        controller.step()
        XCTAssertEqual(world.posts.last?.frame.y, 1, "the half pixel left from before comes along")
    }

    func testAStillReleaseStopsAtOnce() {
        controller.handle(.drag, isDown: true)
        drag(dy: 20, every: 0.008, count: 10)
        world.now += PointerScrollTuning.stillRelease + 0.05
        controller.handle(.drag, isDown: false)
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.releases, 1)
        XCTAssertEqual(world.framesStopped, 1)
        XCTAssertEqual(world.postedY, 200)
        XCTAssertEqual(world.logs.count, 1)
        XCTAssertTrue(world.logs[0].hasSuffix("ended: let go without a glide"), world.logs[0])
        XCTAssertTrue(world.logs[0].hasPrefix("drag to scroll: held "), world.logs[0])
    }

    func testAQuickReleaseGlidesOnAndSlowsDown() {
        controller.handle(.drag, isDown: true)
        drag(dy: -20, every: 0.008, count: 20)
        let byHand = world.postedY
        XCTAssertEqual(byHand, -400)
        world.now += 0.004
        controller.handle(.drag, isDown: false)
        XCTAssertTrue(controller.isGliding)
        XCTAssertFalse(controller.readsPointer, "the movement tap is not needed for a glide")
        XCTAssertEqual(world.releases, 1, "the pointer is free during the glide")
        var frames = 0
        while controller.isGliding, frames < 1000 {
            world.now += 1.0 / 60
            controller.step()
            frames += 1
        }
        XCTAssertFalse(controller.isActive)
        let glided = world.postedY - byHand
        XCTAssertLessThan(glided, -500, "the glide goes on the hand's way")
        XCTAssertGreaterThan(frames, 60, "for more than a second")
        XCTAssertEqual(world.framesStopped, 1)
        XCTAssertEqual(world.releases, 1, "let go once")
        XCTAssertTrue(world.logs.last?.contains("glide from 2") == true, world.logs.last ?? "")
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: glided out") == true, world.logs.last ?? "")
    }

    func testTheWheelAClickOrAPressEndsAGlide() {
        let endings: [(end: (PointerScrollController) -> Void, expected: String)] = [
            ({ $0.scrolled() }, "the wheel"),
            ({ $0.leftClicked() }, "a click"),
            ({ $0.otherButtonPressed() }, "a press"),
        ]
        for (end, expected) in endings {
            controller.handle(.drag, isDown: true)
            drag(dy: 30, every: 0.008, count: 10)
            controller.handle(.drag, isDown: false)
            XCTAssertTrue(controller.isGliding)
            end(controller)
            XCTAssertFalse(controller.isActive)
            XCTAssertTrue(world.logs.last?.hasSuffix("ended: \(expected)") == true, world.logs.last ?? "")
        }
    }

    func testTheWheelLeavesAHeldDragAlone() {
        controller.handle(.drag, isDown: true)
        controller.scrolled()
        XCTAssertTrue(controller.isDragging)
    }

    /// The old risk: a held drag whose button's release was lost (a Logitech button has no
    /// watchdog) kept the pointer still, asking for the lock again every second, until the
    /// hand rested for 20 seconds; moving the mouse to get out made it last. A click or
    /// another press ends it, and lets the pointer go.
    func testAClickOrAnotherPressEndsAHeldDrag() {
        let endings: [((PointerScrollController) -> Void, String)] = [
            ({ $0.leftClicked() }, "a click"),
            ({ $0.otherButtonPressed() }, "a press"),
        ]
        for (end, expected) in endings {
            let releases = world.releases
            controller.handle(.drag, isDown: true)
            drag(dy: 30, every: 0.008, count: 3)
            end(controller)
            XCTAssertFalse(controller.isActive)
            XCTAssertEqual(world.releases, releases + 1, "the pointer is let go")
            XCTAssertTrue(world.logs.last?.hasSuffix("ended: \(expected)") == true, world.logs.last ?? "")
            // Its button's release, when it comes, does nothing more.
            controller.handle(.drag, isDown: false)
            XCTAssertFalse(controller.isActive)
        }
    }

    /// The old failure: the glide's frames were posted with the anchor as their place, after
    /// the pointer was let go, and each put the pointer back on the anchor until the glide
    /// was over. A held drag posts at the held pointer; its glide, with no place.
    func testTheGlideLeavesThePointerFree() {
        controller.handle(.drag, isDown: true)
        drag(dy: 30, every: 0.008, count: 10)
        XCTAssertEqual(world.targets.last, .heldPointer(CGPoint(x: 300, y: 200)))
        controller.handle(.drag, isDown: false)
        XCTAssertTrue(controller.isGliding)
        let held = world.targets.count
        for _ in 0..<5 {
            world.now += 1.0 / 60
            controller.step()
        }
        XCTAssertGreaterThan(world.targets.count, held)
        XCTAssertTrue(world.targets[held...].allSatisfy { $0 == .underPointer })
    }

    func testANewDragEndsAGlide() {
        controller.handle(.drag, isDown: true)
        drag(dy: 30, every: 0.008, count: 10)
        controller.handle(.drag, isDown: false)
        XCTAssertTrue(controller.isGliding)
        controller.handle(.drag, isDown: true)
        XCTAssertTrue(controller.isDragging)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: a new Drag to Scroll or Auto Scroll") == true)
        XCTAssertEqual(world.holds, 2)
    }

    func testTheHandMovingFarEnoughIsToldOnce() {
        controller.handle(.drag, isDown: true)
        XCTAssertFalse(controller.pointerMoved(by: CGPoint(x: 0, y: 2), to: .zero))
        XCTAssertTrue(controller.pointerMoved(by: CGPoint(x: 0, y: 3), to: .zero))
        XCTAssertFalse(controller.pointerMoved(by: CGPoint(x: 0, y: 3), to: .zero))
    }

    func testAStopDuringADragLetsThePointerGoWithoutAGlide() {
        controller.handle(.drag, isDown: true)
        drag(dy: 30, every: 0.008, count: 10)
        controller.stop()
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.releases, 1)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: stopped") == true)
        // The binding's release that follows finds nothing.
        controller.handle(.drag, isDown: false)
        XCTAssertEqual(world.logs.count, 1)
        XCTAssertEqual(world.releases, 1)
    }

    func testAHeldDragAsksForThePointerAgainAndEndsAfterALongRest() {
        controller.handle(.drag, isDown: true)
        for _ in 0..<5 {
            world.now += 0.5
            controller.step()
        }
        XCTAssertEqual(world.holds, 1 + 2, "every second")
        world.now += PointerScrollTuning.longestRest
        controller.step()
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.releases, 1)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: the hand rested too long") == true)
    }

    /// The tap cannot be made (no Accessibility access): nothing would scroll, so the
    /// pointer is not kept still for it.
    func testWithoutTheMotionTapThereIsNoDragAndThePointerIsFree() {
        world.motionTapRuns = false
        controller.handle(.drag, isDown: true)
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.releases, world.holds, "let go again")
        XCTAssertEqual(world.framesStarted, world.framesStopped)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: the hand's movement cannot be read") == true, world.logs.last ?? "")
        controller.handle(.drag, isDown: false)
        XCTAssertEqual(world.logs.count, 1, "its release finds nothing to end")
        XCTAssertFalse(controller.isActive)
    }

    /// The hand's movement from before the drag (its press waited to be a click): the page
    /// makes up for it, and it says nothing of the hand's speed.
    func testTheMovementFromBeforeTheDragComesAlongWithoutASpeed() {
        controller.dragStarted(after: CGPoint(x: 0, y: 40))
        XCTAssertFalse(controller.isActive, "no drag, nothing")
        controller.handle(.drag, isDown: true)
        controller.dragStarted(after: CGPoint(x: 0, y: 40))
        XCTAssertTrue(world.posts.isEmpty)
        world.now += 0.01
        controller.step()
        XCTAssertEqual(world.postedY, 40)
        world.now += 0.01
        controller.handle(.drag, isDown: false)
        XCTAssertFalse(controller.isActive, "no glide")
        XCTAssertEqual(world.postedY, 40)
    }

    func testWithoutAPlaceThereIsNoDrag() {
        world.heldAt = nil
        world.pointer = nil
        controller.handle(.drag, isDown: true)
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.framesStarted, 0)
        // Without the lock, the pointer's place will do.
        world.pointer = CGPoint(x: 7, y: 8)
        controller.handle(.drag, isDown: true)
        world.now += 0.01
        controller.pointerMoved(by: CGPoint(x: 0, y: 5), to: .zero)
        controller.step()
        XCTAssertEqual(world.posts.last?.place, CGPoint(x: 7, y: 8))
    }

    // MARK: Auto Scroll

    func testAClickOfAutoScrollShowsTheMarkAndScrollsTowardsThePointer() {
        controller.handle(.auto, isDown: true)
        XCTAssertTrue(controller.isAutoScrollOn)
        XCTAssertTrue(controller.readsPointer)
        XCTAssertTrue(controller.needsKeys)
        XCTAssertEqual(world.marks.count, 1)
        XCTAssertEqual(world.marks[0], CGPoint(x: 300, y: 200))
        XCTAssertEqual(world.clickTaps, [true])
        XCTAssertGreaterThan(world.keyRefreshes, 0)
        controller.handle(.auto, isDown: false)
        XCTAssertEqual(controller.autoScrollSession.phase, .latched)

        world.now += 0.05
        controller.step()
        XCTAssertTrue(world.posts.isEmpty, "in the dead zone nothing moves")

        controller.pointerMoved(by: .zero, to: CGPoint(x: 300, y: 260))
        world.now += 0.05
        controller.step()
        // 50 pt past the dead zone: 1.4 × 50^1.5 ≈ 495 px/s, for 50 ms: 24.7 px up.
        XCTAssertEqual(world.posts.count, 1)
        XCTAssertEqual(world.posts[0].frame.y, -24)
        XCTAssertEqual(world.posts[0].frame.x, 0)
        XCTAssertEqual(world.targets[0], .underPointer, "under the pointer, with no place that would pull it back to the anchor")
        // After a stall it goes on, it does not jump.
        world.now += 2
        controller.step()
        XCTAssertEqual(world.posts.last?.frame.y ?? 0, -25, accuracy: 1)
    }

    /// The old failure: Auto Scroll's frames were posted with the anchor as their place,
    /// which put the pointer back on the anchor at every frame; it could hardly leave the dead
    /// zone, and the page crawled (44 px/s at most in the VM). Its frames have no place; only
    /// Drag to Scroll, whose pointer is held there anyway, posts at a place.
    func testAutoScrollNeverPostsAtAPlace() {
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        controller.pointerMoved(by: .zero, to: CGPoint(x: 300, y: 400))
        for _ in 0..<5 {
            world.now += 1.0 / 60
            controller.step()
        }
        XCTAssertEqual(world.targets.count, 5)
        XCTAssertTrue(world.targets.allSatisfy { $0 == .underPointer })
        XCTAssertTrue(world.posts.allSatisfy { $0.place == nil })
        controller.endAutoScroll(.escape)

        controller.handle(.drag, isDown: true)
        world.now += 0.01
        controller.pointerMoved(by: CGPoint(x: 0, y: 5), to: .zero)
        controller.step()
        XCTAssertEqual(world.targets.last, .heldPointer(CGPoint(x: 300, y: 200)), "a drag posts where the pointer is held")
    }

    func testAnyClickEndsItAndGoesNowhere() {
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        XCTAssertTrue(controller.takesClick(.leftMouseDown))
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertEqual(world.marks.last, .some(nil), "the mark goes")
        XCTAssertTrue(controller.isActive, "until the click's release came")
        XCTAssertTrue(controller.takesClick(.leftMouseDragged))
        XCTAssertEqual(world.clickTaps, [true], "the tap stays for the release")
        XCTAssertTrue(controller.takesClick(.leftMouseUp))
        XCTAssertEqual(world.clickTaps, [true, false])
        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: a click") == true, world.logs.last ?? "")
        XCTAssertTrue(world.logs.last?.hasPrefix("auto scroll: clicked (stayed on)") == true)
        // The next clicks are the app's.
        XCTAssertFalse(controller.takesClick(.leftMouseDown))
        XCTAssertFalse(controller.takesClick(.leftMouseUp))
        XCTAssertFalse(controller.takesClick(.rightMouseDown))
    }

    func testARightClickEndsItToo() {
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        XCTAssertTrue(controller.takesClick(.rightMouseDown))
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertFalse(controller.takesClick(.leftMouseUp), "not the button that ended it")
        XCTAssertTrue(controller.takesClick(.rightMouseUp))
        XCTAssertEqual(world.clickTaps, [true, false])
    }

    func testAReleaseThatNeverCameIsForgottenAtTheNextPress() {
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        XCTAssertTrue(controller.takesClick(.leftMouseDown))
        XCTAssertFalse(controller.takesClick(.leftMouseDown), "a new press goes on")
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.clickTaps, [true, false])
    }

    func testHeldAndMovedItEndsAtTheRelease() {
        controller.handle(.auto, isDown: true)
        controller.pointerMoved(by: .zero, to: CGPoint(x: 300, y: 100))
        world.now += 0.02
        controller.step()
        XCTAssertGreaterThan(world.postedY, 0, "the pointer above: the page moves down")
        controller.handle(.auto, isDown: false)
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.clickTaps, [true, false])
        XCTAssertEqual(world.framesStopped, 1)
        XCTAssertTrue(world.logs.last?.hasPrefix("auto scroll: held,") == true, world.logs.last ?? "")
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: let go") == true)
    }

    func testItsKeyAgainTheWheelAndAStopEndIt() {
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        controller.handle(.auto, isDown: true)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: its button or key again") == true)
        controller.handle(.auto, isDown: false)
        XCTAssertFalse(controller.isActive, "the release of that press starts nothing")

        controller.handle(.auto, isDown: true)
        controller.scrolled()
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: the wheel") == true)

        controller.handle(.auto, isDown: true)
        controller.stop()
        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: stopped") == true)
        XCTAssertEqual(world.clickTaps, [true, false, true, false, true, false])
    }

    func testAnotherAppInFrontEndsIt() {
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        world.center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
        let ended = expectation(description: "ended")
        func look() {
            if !controller.isAutoScrollOn { ended.fulfill() } else { DispatchQueue.main.async(execute: look) }
        }
        look()
        wait(for: [ended], timeout: 2)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: another app came to the front") == true)
        // No longer listened to.
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        controller.endAutoScroll(.escape)
        world.center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
        let drained = expectation(description: "drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: Esc") == true)
    }

    func testADragEndsAutoScrollAndAutoScrollEndsAGlide() {
        controller.handle(.auto, isDown: true)
        controller.handle(.auto, isDown: false)
        controller.handle(.drag, isDown: true)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(controller.isDragging)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: Drag to Scroll began") == true)

        drag(dy: 30, every: 0.008, count: 10)
        controller.handle(.drag, isDown: false)
        XCTAssertTrue(controller.isGliding)
        controller.handle(.auto, isDown: true)
        XCTAssertFalse(controller.isGliding)
        XCTAssertTrue(controller.isAutoScrollOn)
        XCTAssertEqual(world.framesStarted, 3, "a clock for each use")
        XCTAssertEqual(world.framesStopped, 2)
    }

    func testWithoutThePointersPlaceThereIsNoAutoScroll() {
        world.pointer = nil
        controller.handle(.auto, isDown: true)
        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(world.marks.isEmpty)
        XCTAssertTrue(world.clickTaps.isEmpty)
    }

    func testTheAppsEnvironmentDoesNothingUnderTests() {
        // `.system`: no pointer, so no use starts; no tap, no mark, no post.
        let system = PointerScrollController(environment: .system)
        system.handle(.auto, isDown: true)
        system.handle(.drag, isDown: true)
        XCTAssertFalse(system.isActive)
        XCTAssertFalse(MouseGesturePointerLock.shared.isLocked)
        system.stop()
    }
}

// MARK: - Through InputProcessor

final class PointerScrollInputTests: XCTestCase {

    private var world: PointerScrollTestWorld!
    private var controller: PointerScrollController!
    private var replayed: [CGEventType] = []

    override func setUp() {
        super.setUp()
        Options.shared.buttons.binding = []
        ButtonUtils.shared.invalidateCache()
        MouseInteractionSessionController.shared.setTestingMotionTapHooks()
        MouseInteractionSessionController.shared.clearAllSessions()
        replayed = []
        ShortcutExecutor.shared.setTestingMouseEventObserver { [weak self] in self?.replayed.append($0.type) }
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver()
        ScrollCore.posterInputObserverForTests = { _ in }
        InputProcessor.shared.clearActiveBindings()
        world = PointerScrollTestWorld()
        controller = PointerScrollController(environment: world.environment)
        PointerScrollController.setTestingShared(controller)
    }

    override func tearDown() {
        InputProcessor.shared.clearActiveBindings()
        PointerScrollController.setTestingShared(nil)
        controller = nil
        world = nil
        MouseInteractionSessionController.shared.clearAllSessions()
        MouseInteractionSessionController.shared.clearTestingMotionTapHooks()
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        ShortcutExecutor.shared.clearTestingKeyboardShortcutObserver()
        ScrollCore.posterInputObserverForTests = nil
        Options.shared.buttons.binding = []
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    private func bind(_ code: UInt16, to action: String) {
        let trigger = RecordedEvent(type: .mouse, code: code, modifiers: 0, displayComponents: ["🖱M"], deviceFilter: nil)
        Options.shared.buttons.binding = [ButtonBinding(triggerEvent: trigger, systemShortcutName: action, isEnabled: true)]
        ButtonUtils.shared.invalidateCache()
    }

    private func bindKey(_ code: UInt16, to action: String) {
        let trigger = RecordedEvent(type: .keyboard, code: code, modifiers: 0, displayComponents: ["F6"], deviceFilter: nil)
        Options.shared.buttons.binding = [ButtonBinding(triggerEvent: trigger, systemShortcutName: action, isEnabled: true)]
        ButtonUtils.shared.invalidateCache()
    }

    private func button(_ code: UInt16, _ phase: InputPhase) -> InputResult {
        return InputProcessor.shared.process(
            InputEvent(type: .mouse, code: code, modifiers: [], phase: phase, source: .hidPP, device: nil)
        )
    }

    private func key(_ code: CGKeyCode, down: Bool, repeating: Bool = false) -> InputResult {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
        event.flags = []
        if repeating {
            event.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        }
        return InputProcessor.shared.process(InputEvent(fromCGEvent: event))
    }

    func testTheTwoActionsAreHeldActionsOfTheirOwn() throws {
        let drag = try XCTUnwrap(ShortcutExecutor.shared.resolveAction(named: "scrollDrag"))
        guard case .pointerScroll(kind: .drag) = drag else { return XCTFail("\(drag)") }
        XCTAssertEqual(drag.executionMode, .stateful)
        let auto = try XCTUnwrap(ShortcutExecutor.shared.resolveAction(named: "scrollAuto"))
        guard case .pointerScroll(kind: .auto) = auto else { return XCTFail("\(auto)") }
        XCTAssertEqual(auto.executionMode, .stateful)
        let trigger = RecordedEvent(type: .mouse, code: 2, modifiers: 0, displayComponents: ["🖱M"], deviceFilter: nil)
        XCTAssertTrue(StoredAction.isKnown(ButtonBinding(triggerEvent: trigger, systemShortcutName: "scrollDrag", isEnabled: true)))
        XCTAssertTrue(StoredAction.isKnown(ButtonBinding(triggerEvent: trigger, systemShortcutName: "scrollAuto", isEnabled: true)))
        // Not for a place of the Shortcut Ring, where nothing is held.
        XCTAssertNil(ShortcutRingPlace.shortcut(named: "scrollDrag"))
        XCTAssertNil(ShortcutRingPlace.shortcut(named: "scrollAuto"))
    }

    func testADragOfTheMiddleButtonScrollsAndSendsNoClick() {
        bind(2, to: "scrollDrag")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertTrue(controller.isDragging)
        world.now += 0.01
        InputProcessor.shared.handlePointerMovement(deltaX: 0, deltaY: 9, location: CGPoint(x: 1, y: 1))
        controller.step()
        XCTAssertEqual(world.postedY, 9)
        world.now += 0.2
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(replayed.isEmpty, "a drag is no click")
    }

    func testAHoldWithoutMovementIsTheButtonsClick() {
        bind(2, to: "scrollDrag")
        XCTAssertEqual(button(2, .down), .consumed)
        InputProcessor.shared.handlePointerMovement(deltaX: 1, deltaY: 1, location: .zero)
        world.now += 0.2
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertEqual(replayed, [.otherMouseDown, .otherMouseUp])
        XCTAssertFalse(controller.isActive)
    }

    /// Two are bound to Drag to Scroll and held one after the other: the drag is the second
    /// one's, and the release of the first does not end it.
    func testTheReleaseOfTheFirstOfTwoDoesNotEndTheOthersDrag() {
        Options.shared.buttons.binding = [UInt16(2), 4].map { code in
            ButtonBinding(
                triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: 0, displayComponents: ["🖱M"], deviceFilter: nil),
                systemShortcutName: "scrollDrag", isEnabled: true
            )
        }
        ButtonUtils.shared.invalidateCache()
        func move() {
            world.now += 0.01
            InputProcessor.shared.handlePointerMovement(deltaX: 0, deltaY: 9, location: .zero)
            controller.step()
        }
        XCTAssertEqual(button(2, .down), .consumed)
        move()
        XCTAssertEqual(button(4, .down), .consumed)
        XCTAssertTrue(controller.isDragging)
        move()
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertTrue(controller.isDragging, "still held by the other one")
        move()
        XCTAssertEqual(world.postedY, 27)
        world.now += 0.2
        XCTAssertEqual(button(4, .up), .consumed)
        XCTAssertFalse(controller.isActive)

        // The other way round: the second one lets go first, and the first one's release
        // finds nothing to end.
        XCTAssertEqual(button(2, .down), .consumed)
        move()
        XCTAssertEqual(button(4, .down), .consumed)
        move()
        world.now += 0.2
        XCTAssertEqual(button(4, .up), .consumed)
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(button(2, .up), .consumed)
        // And the first one alone drags and ends again.
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertTrue(controller.isDragging)
        move()
        world.now += 0.2
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertFalse(controller.isActive)
    }

    func testAPressDuringAGlideEndsItAndGoesOn() {
        bind(2, to: "scrollDrag")
        XCTAssertEqual(button(2, .down), .consumed)
        for _ in 0..<10 {
            world.now += 0.008
            InputProcessor.shared.handlePointerMovement(deltaX: 0, deltaY: 30, location: .zero)
        }
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertTrue(controller.isGliding)
        XCTAssertEqual(button(4, .down), .passthrough, "a button without a binding")
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(button(4, .up), .passthrough)
    }

    func testAClickOfAutoScrollStaysOnUntilAnotherPressWhichGoesNowhere() {
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertTrue(controller.isAutoScrollOn)
        XCTAssertTrue(InputProcessor.shared.needsKeyEvents, "Esc must arrive")
        XCTAssertTrue(replayed.isEmpty, "Auto Scroll's click is its own")

        XCTAssertEqual(button(4, .down), .consumed)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: a click") == true, world.logs.last ?? "")
        XCTAssertEqual(button(4, .up), .consumed, "its release goes nowhere either")
        XCTAssertEqual(button(4, .down), .passthrough, "the next press is the app's")
        XCTAssertEqual(button(4, .up), .passthrough)
    }

    /// The press of a Logitech button with a Logitech action is answered by the bridge,
    /// before `process`: it ends Auto Scroll (and does nothing else) and a glide (and goes
    /// on) like any other press.
    func testAPressWithALogitechActionEndsAutoScrollAndAGlide() {
        func bindScroll(_ action: String) {
            Options.shared.buttons.binding = [(2, action), (4, "logiSmartShiftToggle")].map { code, name in
                ButtonBinding(
                    triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: 0, displayComponents: ["🖱M"], deviceFilter: nil),
                    systemShortcutName: name, isEnabled: true
                )
            }
            ButtonUtils.shared.invalidateCache()
        }
        func logitech(_ phase: InputPhase) -> LogiDispatchResult {
            return LogiIntegrationBridge.shared.dispatchLogiButtonEvent(
                InputEvent(type: .mouse, code: 4, modifiers: [], phase: phase, source: .hidPP, device: nil)
            )
        }
        bindScroll("scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertTrue(controller.isAutoScrollOn)
        XCTAssertEqual(logitech(.down), .consumed)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertEqual(logitech(.up), .consumed, "its release goes nowhere either")
        XCTAssertEqual(logitech(.down), .logiAction(name: "logiSmartShiftToggle"), "the next press is the button's")
        _ = logitech(.up)

        bindScroll("scrollDrag")
        XCTAssertEqual(button(2, .down), .consumed)
        for _ in 0..<10 {
            world.now += 0.008
            InputProcessor.shared.handlePointerMovement(deltaX: 0, deltaY: 30, location: .zero)
        }
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertTrue(controller.isGliding)
        XCTAssertEqual(logitech(.down), .logiAction(name: "logiSmartShiftToggle"))
        XCTAssertFalse(controller.isActive)
        _ = logitech(.up)
    }

    func testItsOwnButtonAgainEndsIt() {
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: its button or key again") == true, world.logs.last ?? "")
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertFalse(controller.isActive, "that release turned nothing on")
        // And it starts again.
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertTrue(controller.isAutoScrollOn)
    }

    func testEscEndsItAndIsAutoScrollsUntilItIsUp() {
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertEqual(key(53, down: true), .consumed)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: Esc") == true, world.logs.last ?? "")
        XCTAssertTrue(InputProcessor.shared.needsKeyEvents, "until Esc is up")
        XCTAssertEqual(key(53, down: true, repeating: true), .consumed)
        XCTAssertEqual(key(53, down: false), .consumed)
        XCTAssertEqual(key(53, down: true), .passthrough, "the next Esc is the app's")
        XCTAssertEqual(key(53, down: false), .passthrough)
    }

    func testOtherKeysGoOnWhileItIsOn() {
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertEqual(key(0, down: true), .passthrough)
        XCTAssertEqual(key(0, down: false), .passthrough)
        XCTAssertTrue(controller.isAutoScrollOn)
    }

    func testAKeyTurnsItOnAndItsRepeatsDoNotEndIt() {
        bindKey(97, to: "scrollAuto")
        XCTAssertEqual(key(97, down: true), .consumed)
        XCTAssertEqual(key(97, down: true, repeating: true), .consumed)
        XCTAssertTrue(controller.isAutoScrollOn)
        XCTAssertEqual(key(97, down: false), .consumed)
        XCTAssertEqual(controller.autoScrollSession.phase, .latched)
        XCTAssertEqual(key(97, down: true), .consumed)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: its button or key again") == true, world.logs.last ?? "")
        XCTAssertEqual(key(97, down: false), .consumed)
        XCTAssertFalse(controller.isActive)
    }

    func testHeldAndMovedItEndsAtTheRelease() {
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        InputProcessor.shared.handlePointerMovement(deltaX: 0, deltaY: 60, location: CGPoint(x: 300, y: 260))
        XCTAssertEqual(controller.autoScrollSession.phase, .held)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertFalse(controller.isActive)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: let go") == true, world.logs.last ?? "")
    }

    func testTheWheelEndsIt() throws {
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        _ = ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .scrollWheel, wheel, nil)
        XCTAssertFalse(controller.isAutoScrollOn)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: the wheel") == true, world.logs.last ?? "")
    }

    func testItsOwnFramesAreNotTakenForTheWheel() throws {
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        let frame = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0))
        PointerScrollFrame(x: 0, y: -12, lineX: 0, lineY: -1).write(to: frame)
        ScrollUtils.shared.markSyntheticSmoothEvent(frame)
        _ = ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .scrollWheel, frame, nil)
        XCTAssertTrue(controller.isAutoScrollOn)
    }

    func testStoppingTheCoresEndsEverything() {
        bind(2, to: "scrollDrag")
        XCTAssertEqual(button(2, .down), .consumed)
        InputProcessor.shared.clearActiveBindings()
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.releases, 1)
        XCTAssertTrue(world.logs.last?.hasSuffix("ended: stopped") == true)
        XCTAssertTrue(replayed.isEmpty)

        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertEqual(button(4, .down), .consumed)
        InputProcessor.shared.clearActiveBindings()
        XCTAssertFalse(controller.isActive)
        XCTAssertEqual(world.clickTaps.last, false)
        XCTAssertEqual(button(4, .up), .passthrough, "forgotten with the rest")
    }

    func testTheMotionTapRunsForThemAndOnlyThen() {
        let motion = MouseInteractionSessionController.shared
        bind(2, to: "scrollAuto")
        XCTAssertEqual(button(2, .down), .consumed)
        motion.refreshMotionTapState()
        XCTAssertTrue(motion.isMotionTapRunning)
        XCTAssertEqual(button(2, .up), .consumed)
        XCTAssertEqual(key(53, down: true), .consumed)
        motion.refreshMotionTapState()
        XCTAssertFalse(motion.isMotionTapRunning)
        XCTAssertEqual(key(53, down: false), .consumed)
    }
}
