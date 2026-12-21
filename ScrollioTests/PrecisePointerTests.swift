//
//  PrecisePointerTests.swift
//  ScrollioTests
//
//  Precise Pointer: the motion of one hold (the share of the movement, the fraction carried
//  to the next event, the displays' edges, the warp's distance on macOS 27), the hold itself
//  (detached at the press, attached at the release, the pointer lock first, the tap that
//  does not run), the way through a button and a key (InputProcessor, the motion tap, the
//  cores' stop), the action menu, the Buttons row, the Mouse pane's slider and the settings
//  file. The pointer is never touched: every driver is a recorder.
//

import XCTest
@testable import Scrollio_Debug

// MARK: - The motion

final class PrecisePointerMotionTests: XCTestCase {

    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    private func motion(at point: CGPoint = CGPoint(x: 100, y: 100), factor: Double = 0.3, compensates: Bool = false) -> PrecisePointerMotion {
        return PrecisePointerMotion(at: point, factor: factor, compensatesWarpDelta: compensates)
    }

    /// The pointer goes the share of the hand's way; the event says how far it went.
    func testThePointerGoesItsShareOfTheWay() {
        var m = motion()
        let step = m.move(delta: CGPoint(x: 10, y: -20), location: CGPoint(x: 100, y: 100), displays: [screen])
        XCTAssertEqual(step.delta.x, 3, accuracy: 1e-9)
        XCTAssertEqual(step.delta.y, -6, accuracy: 1e-9)
        XCTAssertEqual(step.shown, CGPoint(x: 103, y: 94))
        XCTAssertTrue(step.warps, "the pointer is put on its new point")
        XCTAssertEqual(m.position.x, 103.5, accuracy: 1e-9, "from the middle of the point it started on")
        XCTAssertEqual(m.position.y, 94.5, accuracy: 1e-9)
    }

    /// Ten small moves of 1 pt at 30 % make 3 pt, not 0: the fraction is carried. Only a
    /// move to another whole point warps.
    func testTheFractionIsCarriedToTheNextEvent() {
        var m = motion()
        var location = CGPoint(x: 100, y: 100)
        var warps = 0
        for _ in 0..<10 {
            let step = m.move(delta: CGPoint(x: 1, y: 0), location: location, displays: [screen])
            if step.warps {
                warps += 1
                location = step.shown
            }
        }
        XCTAssertEqual(m.shown, CGPoint(x: 103, y: 100))
        XCTAssertEqual(m.position.x, 103.5, accuracy: 1e-9)
        XCTAssertEqual(warps, 3, "one warp per whole point")
        XCTAssertEqual(m.handTravel, 10, accuracy: 1e-9)
        XCTAssertEqual(m.pointerTravel, 3, accuracy: 1e-9)
    }

    /// Half a point either way changes the point: the start is in the middle of one.
    func testItTakesHalfAPointEitherWay() {
        var m = motion(factor: 0.1)
        let origin = CGPoint(x: 100, y: 100)
        XCTAssertFalse(m.move(delta: CGPoint(x: -4, y: 0), location: origin, displays: [screen]).warps, "0.4 pt left")
        XCTAssertTrue(m.move(delta: CGPoint(x: -2, y: 0), location: origin, displays: [screen]).warps, "0.6 pt left")
        XCTAssertEqual(m.shown, CGPoint(x: 99, y: 100))

        var right = motion(factor: 0.1)
        XCTAssertFalse(right.move(delta: CGPoint(x: 4, y: 0), location: origin, displays: [screen]).warps, "0.4 pt right")
        XCTAssertTrue(right.move(delta: CGPoint(x: 2, y: 0), location: origin, displays: [screen]).warps, "0.6 pt right")
        XCTAssertEqual(right.shown, CGPoint(x: 101, y: 100))
    }

    /// A pointer that moved with the hand (macOS did not honour the detach) is put back
    /// where it belongs, even when its point does not change.
    func testAPointerThatMovedWithTheHandIsPutBack() {
        var m = motion(factor: 0.1)
        let step = m.move(delta: CGPoint(x: 3, y: 0), location: CGPoint(x: 103, y: 100), displays: [screen])
        XCTAssertEqual(step.shown, CGPoint(x: 100, y: 100))
        XCTAssertTrue(step.warps)
    }

    /// The pointer stays on the screen: at an edge it slides along it, and moving back
    /// moves it at once (nothing piles up beyond the edge).
    func testThePointerStaysOnTheDisplay() {
        var m = motion(at: CGPoint(x: 1438, y: 450))
        _ = m.move(delta: CGPoint(x: 100, y: 0), location: CGPoint(x: 1438, y: 450), displays: [screen])
        XCTAssertEqual(m.shown, CGPoint(x: 1439, y: 450), "the last column of the display")
        XCTAssertLessThan(m.position.x, 1440)
        _ = m.move(delta: CGPoint(x: 100, y: 10), location: m.shown, displays: [screen])
        XCTAssertEqual(m.shown, CGPoint(x: 1439, y: 453), "along the edge")
        _ = m.move(delta: CGPoint(x: -10, y: 0), location: m.shown, displays: [screen])
        XCTAssertEqual(m.shown, CGPoint(x: 1436, y: 453), "back at once")

        var corner = motion(at: CGPoint(x: 0, y: 0))
        _ = corner.move(delta: CGPoint(x: -50, y: -50), location: .zero, displays: [screen])
        XCTAssertEqual(corner.shown, .zero)
    }

    /// Two displays side by side: small steps cross from one to the other (a clamp to the
    /// last whole column kept the pointer on the first display for good).
    func testSmallStepsCrossToTheNextDisplay() {
        let right = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
        var m = motion(at: CGPoint(x: 1438, y: 400), factor: 0.1)
        var location = CGPoint(x: 1438, y: 400)
        for _ in 0..<40 {
            let step = m.move(delta: CGPoint(x: 1, y: 0), location: location, displays: [screen, right])
            location = step.shown
        }
        XCTAssertEqual(m.shown, CGPoint(x: 1442, y: 400), "4 pt further, on the right display")
    }

    /// Off every display: the nearest point of one. With displays of different heights
    /// the pointer stops where no display goes on, as macOS stops it.
    func testOffEveryDisplayTheNearestPointOfOne() {
        let lower = CGRect(x: 1440, y: 300, width: 800, height: 600)
        XCTAssertEqual(PrecisePointerMotion.clamp(CGPoint(x: 1500, y: 100), to: [screen, lower]).x, 1440 - PrecisePointerMotion.edgeInset)
        XCTAssertEqual(PrecisePointerMotion.clamp(CGPoint(x: 1500, y: 400), to: [screen, lower]), CGPoint(x: 1500, y: 400))
        XCTAssertEqual(PrecisePointerMotion.clamp(CGPoint(x: 2300, y: 400), to: [screen, lower]).y, 400)
        XCTAssertEqual(PrecisePointerMotion.clamp(CGPoint(x: -5, y: 20), to: []), CGPoint(x: -5, y: 20), "no displays: as it is")
        // A display left of the main one has negative coordinates.
        let left = CGRect(x: -1280, y: 0, width: 1280, height: 800)
        XCTAssertEqual(PrecisePointerMotion.clamp(CGPoint(x: -10, y: 790), to: [screen, left]), CGPoint(x: -10, y: 790))
        XCTAssertEqual(PrecisePointerMotion.whole(CGPoint(x: -0.25, y: 3.75)), CGPoint(x: -1, y: 3), "rounded down, as the pointer is")
    }

    /// macOS 27: the event after a warp reports the warp's distance with the hand's
    /// movement. It is taken out, or the pointer's own steps would push it on.
    func testOnMacOS27TheWarpsDistanceIsTakenOut() {
        var m = motion(factor: 0.5, compensates: true)
        var location = CGPoint(x: 100, y: 100)
        var lastWarp = CGPoint.zero
        // The hand moves 4 pt per event; the event after a warp says 4 + the warp's distance.
        for _ in 0..<20 {
            let reported = CGPoint(x: 4 + lastWarp.x, y: 0)
            let step = m.move(delta: reported, location: location, displays: [screen])
            lastWarp = step.warps ? CGPoint(x: step.shown.x - location.x, y: 0) : .zero
            if step.warps { location = step.shown }
        }
        XCTAssertEqual(m.handTravel, 80, accuracy: 1e-9, "the hand's 20 × 4 pt")
        XCTAssertEqual(m.shown, CGPoint(x: 140, y: 100), "half of it")
        XCTAssertEqual(m.warpsTakenOut, 19, "every event after a warp")
        XCTAssertEqual(m.warpCount, 20)
    }

    /// Where macOS does not add the distance, the movement is taken as it comes, also on
    /// macOS 27; before it, the movement is never read twice.
    func testWithoutTheDistanceTheMovementIsTakenAsItComes() {
        for compensates in [true, false] {
            var m = motion(factor: 0.5, compensates: compensates)
            var location = CGPoint(x: 100, y: 100)
            for _ in 0..<20 {
                let step = m.move(delta: CGPoint(x: 4, y: 0), location: location, displays: [screen])
                if step.warps { location = step.shown }
            }
            XCTAssertEqual(m.shown, CGPoint(x: 140, y: 100), "compensates: \(compensates)")
            XCTAssertEqual(m.warpsTakenOut, 0)
        }
        // Before macOS 27 a movement with a warp's distance in it is taken as it is.
        var old = motion(factor: 0.5, compensates: false)
        _ = old.move(delta: CGPoint(x: 4, y: 0), location: CGPoint(x: 100, y: 100), displays: [screen])
        _ = old.move(delta: CGPoint(x: 6, y: 0), location: CGPoint(x: 102, y: 100), displays: [screen])
        XCTAssertEqual(old.handTravel, 10, accuracy: 1e-9)
    }

    /// After the pointer lock let go, the pointer goes on from where the lock left it.
    func testAfterTheLockThePointerGoesOnFromWhereItIs() {
        var m = motion()
        _ = m.move(delta: CGPoint(x: 10, y: 0), location: CGPoint(x: 100, y: 100), displays: [screen])
        m.resume(at: CGPoint(x: 400.7, y: 300.2))
        XCTAssertEqual(m.shown, CGPoint(x: 400, y: 300))
        let step = m.move(delta: CGPoint(x: 0, y: 10), location: CGPoint(x: 400, y: 300), displays: [screen])
        XCTAssertEqual(step.shown, CGPoint(x: 400, y: 303))
    }

    // MARK: The setting

    func testTheSpeedStaysInItsRange() {
        XCTAssertEqual(PrecisePointerSpeed.defaultValue, 0.3)
        XCTAssertEqual(PrecisePointerSpeed.range, 0.1...0.8)
        XCTAssertEqual(PrecisePointerSpeed.clamped(0.02), 0.1)
        XCTAssertEqual(PrecisePointerSpeed.clamped(3), 0.8)
        XCTAssertEqual(PrecisePointerSpeed.clamped(.nan), 0.3)
        XCTAssertEqual(PrecisePointerSpeed.clamped(-.infinity), 0.3)
        XCTAssertEqual(PrecisePointerSpeed.percent(of: 0.3), 30)
        XCTAssertEqual(PrecisePointerSpeed.percent(of: 0.25), 25)
        XCTAssertEqual(PrecisePointerSpeed.fraction(ofPercent: 33), 0.35, accuracy: 1e-12, "on the grid of 5 %")
        XCTAssertEqual(PrecisePointerSpeed.fraction(ofPercent: 5), 0.1, accuracy: 1e-12)
        XCTAssertEqual(PrecisePointerSpeed.fraction(ofPercent: 95), 0.8, accuracy: 1e-12)
        XCTAssertEqual(PrecisePointerMotion(at: .zero, factor: 7, compensatesWarpDelta: false).factor, 0.8)
    }

    /// One line per hold, without where the pointer was.
    func testTheLogLineSaysHowFarAndNotWhere() {
        var m = motion(at: CGPoint(x: 512, y: 384))
        _ = m.move(delta: CGPoint(x: 30, y: 40), location: CGPoint(x: 512, y: 384), displays: [screen])
        let line = PrecisePointer.useLine(seconds: 2.04, factor: 0.3, motion: m)
        XCTAssertEqual(line, "Precise Pointer: held 2.0 s at 30%, the pointer moved 15 pt for 50 pt of the hand")
        XCTAssertFalse(line.contains("512"))
        XCTAssertEqual(PrecisePointer.useLine(seconds: 0.5, factor: 0.5, motion: nil),
                       "Precise Pointer: held 0.5 s at 50%, the pointer was kept still meanwhile")
        // On macOS 27 the line says how often the warp's distance came back with the hand's movement.
        var newer = motion(compensates: true)
        _ = newer.move(delta: CGPoint(x: 10, y: 0), location: CGPoint(x: 100, y: 100), displays: [screen])
        _ = newer.move(delta: CGPoint(x: 13, y: 0), location: CGPoint(x: 103, y: 100), displays: [screen])
        XCTAssertEqual(PrecisePointer.useLine(seconds: 1, factor: 0.3, motion: newer),
                       "Precise Pointer: held 1.0 s at 30%, the pointer moved 6 pt for 20 pt of the hand, "
                       + "the warp's distance taken out after 1 of 2 warp(s)")
    }
}

// MARK: - The hold

/// What a hold did to the pointer and to the tap, recorded.
final class PrecisePointerRecorder {
    var location: CGPoint? = CGPoint(x: 200, y: 200)
    var associations: [Bool] = []
    var warps: [CGPoint] = []
    var locked = false
    var tapRuns = true
    var tapRefreshes = 0
    var lines: [String] = []
    var speed = 0.3
    var displays = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
    var compensates = false
    var clock: TimeInterval = 100

    var driver: MouseGesturePointerDriver {
        return MouseGesturePointerDriver(
            currentLocation: { [unowned self] in self.location },
            setAssociated: { [unowned self] in self.associations.append($0) },
            warp: { [unowned self] in self.warps.append($0) }
        )
    }

    func environment(
        refreshMotionTap: (() -> Void)? = nil, motionTapRuns: (() -> Bool)? = nil, pointerIsLocked: (() -> Bool)? = nil
    ) -> PrecisePointer.Environment {
        let driver = self.driver
        return PrecisePointer.Environment(
            pointer: { driver },
            displays: { [unowned self] in self.displays },
            speed: { [unowned self] in self.speed },
            compensatesWarpDelta: compensates,
            pointerIsLocked: pointerIsLocked ?? { [unowned self] in self.locked },
            refreshMotionTap: refreshMotionTap ?? { [unowned self] in self.tapRefreshes += 1 },
            motionTapRuns: motionTapRuns ?? { [unowned self] in self.tapRuns },
            now: { [unowned self] in self.clock },
            log: { [unowned self] in self.lines.append($0) }
        )
    }

    static func moveEvent(
        _ type: CGEventType = .mouseMoved, delta: CGPoint, at location: CGPoint
    ) -> CGEvent {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location, mouseButton: .left)!
        event.setDoubleValueField(.mouseEventDeltaX, value: Double(delta.x))
        event.setDoubleValueField(.mouseEventDeltaY, value: Double(delta.y))
        return event
    }
}

final class PrecisePointerHoldTests: XCTestCase {

    private var recorder: PrecisePointerRecorder!
    private var pointer: PrecisePointer!

    override func setUp() {
        super.setUp()
        recorder = PrecisePointerRecorder()
        pointer = PrecisePointer(environment: recorder.environment())
    }

    /// The press detaches the pointer where it is and asks for the tap; the release
    /// attaches it again, asks the tap to pause and writes one line.
    func testThePressDetachesAndTheReleaseAttaches() {
        pointer.press()
        XCTAssertTrue(pointer.isActive)
        XCTAssertTrue(pointer.isDetached)
        XCTAssertEqual(recorder.associations, [false])
        XCTAssertEqual(recorder.tapRefreshes, 1)
        XCTAssertEqual(pointer.motion?.shown, CGPoint(x: 200, y: 200))

        recorder.clock += 1.5
        pointer.release()
        XCTAssertFalse(pointer.isActive)
        XCTAssertFalse(pointer.isDetached)
        XCTAssertEqual(recorder.associations, [false, true])
        XCTAssertEqual(recorder.tapRefreshes, 2)
        XCTAssertEqual(recorder.lines, ["Precise Pointer: held 1.5 s at 30%, the pointer moved 0 pt for 0 pt of the hand"])
        pointer.release()
        XCTAssertEqual(recorder.associations, [false, true], "a release too many does nothing")
    }

    /// A button and a key at once: the pointer is attached only when both are up.
    func testTwoHoldsLetGoAtTheLast() {
        pointer.press()
        pointer.press()
        pointer.release()
        XCTAssertTrue(pointer.isActive)
        XCTAssertEqual(recorder.associations, [false])
        pointer.release()
        XCTAssertEqual(recorder.associations, [false, true])
        XCTAssertEqual(recorder.lines.count, 1, "one line per hold")
    }

    /// The cores stop: every hold ends at once.
    func testReleaseAllEndsEveryHold() {
        pointer.press()
        pointer.press()
        pointer.releaseAll()
        XCTAssertFalse(pointer.isActive)
        XCTAssertEqual(recorder.associations, [false, true])
        pointer.releaseAll()
        XCTAssertEqual(recorder.associations, [false, true])
    }

    /// The speed is read at the press: a change while held counts from the next press.
    func testTheSpeedIsReadAtThePress() {
        recorder.speed = 0.5
        pointer.press()
        recorder.speed = 0.1
        let event = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 200, y: 200))
        pointer.steer(event)
        XCTAssertEqual(event.location, CGPoint(x: 205, y: 200))
    }

    /// Each event moves the pointer its share and says so: where it is, how far it moved.
    /// A drag is steered as a move is.
    func testEachEventMovesThePointerAndSaysWhereItIs() {
        pointer.press()
        // From the middle of (200, 200): 3 and 1.5 pt further.
        let move = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 5), at: CGPoint(x: 200, y: 200))
        pointer.steer(move)
        XCTAssertEqual(move.location, CGPoint(x: 203, y: 202))
        XCTAssertEqual(move.getDoubleValueField(.mouseEventDeltaX), 3, accuracy: 1e-6)
        XCTAssertEqual(move.getDoubleValueField(.mouseEventDeltaY), 2, accuracy: 1e-6, "whole points, as far as the pointer went")
        XCTAssertEqual(recorder.warps, [CGPoint(x: 203, y: 202)])
        XCTAssertEqual(recorder.associations, [false, false], "still detached after the warp")

        let drag = PrecisePointerRecorder.moveEvent(.leftMouseDragged, delta: CGPoint(x: 1, y: 0), at: CGPoint(x: 203, y: 202))
        pointer.steer(drag)
        XCTAssertEqual(drag.type, .leftMouseDragged, "a drag stays a drag")
        XCTAssertEqual(drag.location, CGPoint(x: 203, y: 202), "0.3 pt: the same point")
        XCTAssertEqual(drag.getDoubleValueField(.mouseEventDeltaX), 0, accuracy: 1e-6)
        XCTAssertEqual(recorder.warps.count, 1, "no warp within the point")
        let further = PrecisePointerRecorder.moveEvent(.leftMouseDragged, delta: CGPoint(x: 1, y: 0), at: CGPoint(x: 203, y: 202))
        pointer.steer(further)
        XCTAssertEqual(further.location, CGPoint(x: 204, y: 202), "the fraction carried: 0.6 pt more makes a point")
        XCTAssertEqual(further.getDoubleValueField(.mouseEventDeltaX), 1, accuracy: 1e-6)

        pointer.release()
        let after = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 204, y: 202))
        pointer.steer(after)
        XCTAssertEqual(after.location, CGPoint(x: 204, y: 202), "after the release the event is left alone")
        XCTAssertEqual(after.getDoubleValueField(.mouseEventDeltaX), 10, accuracy: 1e-6)
    }

    /// A release that never came does not leave the pointer slow for good: the first
    /// movement after a long rest is the pointer's own again. A shorter rest changes nothing.
    func testAHoldEndsAtTheFirstMovementAfterALongRest() {
        func move() -> CGEvent {
            let event = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 200, y: 200))
            pointer.steer(event)
            return event
        }
        pointer.press()
        for _ in 0..<2 {
            recorder.clock += PrecisePointer.longestRest - 1
            XCTAssertEqual(move().getDoubleValueField(.mouseEventDeltaX), 3, accuracy: 1e-6, "measured from the last movement")
        }
        XCTAssertTrue(pointer.isActive)

        recorder.clock += PrecisePointer.longestRest
        let warps = recorder.warps.count
        let free = move()
        XCTAssertEqual(free.getDoubleValueField(.mouseEventDeltaX), 10, accuracy: 1e-6)
        XCTAssertEqual(free.location, CGPoint(x: 200, y: 200), "not touched")
        XCTAssertEqual(recorder.warps.count, warps)
        XCTAssertFalse(pointer.isActive)
        XCTAssertFalse(pointer.isDetached)
        XCTAssertEqual(recorder.associations.last, true)
        let associations = recorder.associations
        XCTAssertEqual(recorder.tapRefreshes, 2, "the tap may go")
        XCTAssertEqual(recorder.lines.count, 1)
        XCTAssertTrue(recorder.lines.last?.hasSuffix(", ended: the hand rested too long") == true, recorder.lines.last ?? "")

        pointer.release()
        XCTAssertEqual(recorder.associations, associations, "a release after all finds nothing")
        XCTAssertEqual(recorder.lines.count, 1)
        pointer.press()
        XCTAssertEqual(move().getDoubleValueField(.mouseEventDeltaX), 3, accuracy: 1e-6, "pressed again, it goes on")
        pointer.release()
    }

    /// The tap does not run (it could not be made): the pointer keeps its speed rather
    /// than standing still, and the line says why.
    func testWithoutTheTapThePointerKeepsItsSpeed() {
        recorder.tapRuns = false
        pointer.press()
        XCTAssertTrue(pointer.isActive)
        XCTAssertEqual(recorder.associations, [], "not detached")
        let event = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 200, y: 200))
        pointer.steer(event)
        XCTAssertEqual(event.getDoubleValueField(.mouseEventDeltaX), 10, accuracy: 1e-6)
        pointer.release()
        XCTAssertEqual(recorder.associations, [])
        XCTAssertEqual(recorder.lines, ["Precise Pointer: the pointer movement event tap does not run, the pointer keeps its speed"])
    }

    /// The pointer lock holds the pointer (a gesture hold, a ring that keeps it still):
    /// Precise Pointer leaves it alone, and takes it where the lock left it after.
    func testThePointerLockComesFirst() {
        recorder.locked = true
        pointer.press()
        XCTAssertEqual(recorder.associations, [], "the lock has it")
        let held = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 200, y: 200))
        pointer.steer(held)
        XCTAssertEqual(held.getDoubleValueField(.mouseEventDeltaX), 10, accuracy: 1e-6, "left to the lock")
        XCTAssertEqual(recorder.warps, [])

        recorder.locked = false
        let next = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 300, y: 250))
        pointer.steer(next)
        XCTAssertEqual(recorder.associations.first, false, "taken after the lock let go")
        XCTAssertFalse(recorder.associations.contains(true))
        XCTAssertEqual(next.location, CGPoint(x: 303, y: 250), "from where the lock left it")
        pointer.release()
        XCTAssertEqual(recorder.associations.last, true)
    }

    /// The lock takes the pointer in the middle of a hold and lets it go: Precise Pointer
    /// takes it again from there. Released while the lock has it: the lock attaches it.
    func testTheLockInTheMiddleOfAHold() {
        pointer.press()
        pointer.steer(PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 200, y: 200)))
        recorder.locked = true
        pointer.steer(PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 203, y: 200)))
        XCTAssertFalse(pointer.isDetached, "the lock has it")
        recorder.locked = false
        let after = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 0, y: 10), at: CGPoint(x: 203, y: 200))
        pointer.steer(after)
        XCTAssertTrue(pointer.isDetached)
        XCTAssertEqual(after.location, CGPoint(x: 203, y: 203))

        recorder.locked = true
        pointer.steer(PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 203, y: 203)))
        let before = recorder.associations
        pointer.release()
        XCTAssertEqual(recorder.associations, before, "the lock attaches it when it lets go")
    }

    /// Where the pointer was could not be read at the press: it is taken at the first event.
    func testWithoutALocationAtThePressTheFirstEventTakesIt() {
        recorder.location = nil
        pointer.press()
        XCTAssertEqual(recorder.associations, [])
        let event = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 50, y: 60))
        pointer.steer(event)
        XCTAssertEqual(recorder.associations.first, false)
        XCTAssertEqual(event.location, CGPoint(x: 53, y: 60))
    }

    /// The displays are read at the press: the pointer stays on them.
    func testThePointerStaysOnTheDisplaysReadAtThePress() {
        recorder.location = CGPoint(x: 1435, y: 10)
        pointer.press()
        recorder.displays = []
        let event = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 100, y: -100), at: CGPoint(x: 1435, y: 10))
        pointer.steer(event)
        XCTAssertEqual(event.location, CGPoint(x: 1439, y: 0))
    }
}

// MARK: - Through a button, a key and the motion tap

final class PrecisePointerInputTests: XCTestCase {

    private var recorder: PrecisePointerRecorder!
    private var savedHold: ((Bool) -> Void)!

    override func setUp() {
        super.setUp()
        recorder = PrecisePointerRecorder()
        // The shared hold with a recorder for the pointer, and the shared tap's hooks.
        PrecisePointer.shared.setTestingEnvironment(recorder.environment(
            refreshMotionTap: { MouseInteractionSessionController.shared.refreshMotionTapState() },
            motionTapRuns: { MouseInteractionSessionController.shared.isMotionTapRunning },
            pointerIsLocked: { MouseGesturePointerLock.shared.isLocked }
        ))
        MouseGesturePointerLock.shared.setTestingDriver(MouseGesturePointerDriver(
            currentLocation: { CGPoint(x: 100, y: 100) }, setAssociated: { _ in }, warp: { _ in }
        ))
        MouseInteractionSessionController.shared.setTestingMotionTapHooks()
        MouseInteractionSessionController.shared.clearAllSessions()
        ShortcutExecutor.shared.setTestingMouseEventObserver()
        ShortcutExecutor.shared.setTestingKeyboardShortcutObserver()
        InputProcessor.shared.clearActiveBindings()
        Options.shared.buttons.binding = []
        Options.shared.gesture = .default
        ButtonUtils.shared.invalidateCache()
    }

    override func tearDown() {
        InputProcessor.shared.clearActiveBindings()
        MouseInteractionSessionController.shared.clearAllSessions()
        MouseInteractionSessionController.shared.clearTestingMotionTapHooks()
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        ShortcutExecutor.shared.clearTestingKeyboardShortcutObserver()
        MouseGesturePointerLock.shared.clearTestingDriver()
        PrecisePointer.shared.clearTestingEnvironment()
        Options.shared.buttons.binding = []
        Options.shared.gesture = .default
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    private func bind(_ trigger: RecordedEvent, to action: String = SystemShortcut.precisePointer.identifier) {
        Options.shared.buttons.binding = [ButtonBinding(triggerEvent: trigger, systemShortcutName: action, isEnabled: true)]
        ButtonUtils.shared.invalidateCache()
    }

    private func button(_ phase: InputPhase, code: UInt16 = 3) -> InputEvent {
        return InputEvent(type: .mouse, code: code, modifiers: [], phase: phase, source: .hidPP, device: nil)
    }

    private func key(_ code: CGKeyCode, down: Bool, repeating: Bool = false) -> InputEvent {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
        event.flags = [.maskControl, .maskAlternate]
        if repeating {
            event.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        }
        return InputEvent(fromCGEvent: event)
    }

    func testTheActionIsAHeldOne() throws {
        let action = try XCTUnwrap(ShortcutExecutor.shared.resolveAction(named: "pointerPrecise"))
        guard case .precisePointer = action else { return XCTFail("\(action)") }
        XCTAssertEqual(action.executionMode, .stateful)
        XCTAssertTrue(StoredAction.isKnown(ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil),
            systemShortcutName: "pointerPrecise", isEnabled: true
        )))
    }

    /// A button held: the tap runs and each motion event moves the pointer its share; let
    /// go, the pointer is attached and the tap pauses.
    func testAButtonHoldsIt() throws {
        bind(RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil))
        let controller = MouseInteractionSessionController.shared

        XCTAssertEqual(InputProcessor.shared.process(button(.down)), .consumed)
        XCTAssertTrue(PrecisePointer.shared.isActive)
        XCTAssertTrue(controller.isMotionTapRunning, "the tap reads the hand's movement")
        XCTAssertEqual(recorder.associations, [false])

        let event = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 20, y: 0), at: CGPoint(x: 200, y: 200))
        controller.handleMotionTapEventForTests(event)
        XCTAssertEqual(event.location, CGPoint(x: 206, y: 200))
        XCTAssertEqual(recorder.warps, [CGPoint(x: 206, y: 200)])

        XCTAssertEqual(InputProcessor.shared.process(button(.up)), .consumed)
        XCTAssertFalse(PrecisePointer.shared.isActive)
        XCTAssertFalse(controller.isMotionTapRunning, "paused again")
        XCTAssertEqual(recorder.associations, [false, false, true])
    }

    /// A key held: its repeats add no hold, its release ends it.
    func testAKeyHoldsIt() {
        bind(RecordedEvent(type: .keyboard, code: 35, modifiers: UInt(CGEventFlags([.maskControl, .maskAlternate]).rawValue),
                           displayComponents: ["⌃ ⌥", "P"], deviceFilter: nil))
        XCTAssertEqual(InputProcessor.shared.process(key(35, down: true)), .consumed)
        XCTAssertTrue(PrecisePointer.shared.isActive)
        _ = InputProcessor.shared.process(key(35, down: true, repeating: true))
        _ = InputProcessor.shared.process(key(35, down: true, repeating: true))
        XCTAssertEqual(PrecisePointer.shared.holds, 1)
        _ = InputProcessor.shared.process(key(35, down: false))
        XCTAssertFalse(PrecisePointer.shared.isActive)
        XCTAssertEqual(recorder.associations, [false, true])
    }

    /// Pause, sleep, another user, lost access: the cores' stop releases the hold and the
    /// pointer is attached again.
    func testTheCoresStopReleasesIt() {
        bind(RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil))
        _ = InputProcessor.shared.process(button(.down))
        XCTAssertTrue(PrecisePointer.shared.isActive)

        MouseInteractionSessionController.shared.releaseMotionTap()

        XCTAssertFalse(PrecisePointer.shared.isActive)
        XCTAssertEqual(recorder.associations, [false, true])
        XCTAssertFalse(MouseInteractionSessionController.shared.isMotionTapRunning)
    }

    /// ButtonCore's stop (and a held action whose state was cleared) does the same.
    func testClearingTheHeldActionsReleasesIt() {
        PrecisePointer.shared.press()
        XCTAssertTrue(PrecisePointer.shared.isActive)
        InputProcessor.shared.clearActiveBindings()
        XCTAssertFalse(PrecisePointer.shared.isActive, "a hold without a binding ends too")
        XCTAssertEqual(recorder.associations, [false, true])
    }

    /// macOS turned the motion tap off for a timeout: every hold ends.
    func testATapTimeoutReleasesIt() {
        bind(RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil))
        _ = InputProcessor.shared.process(button(.down))
        let event = PrecisePointerRecorder.moveEvent(delta: .zero, at: CGPoint(x: 200, y: 200))
        MouseInteractionSessionController.shared.handleMotionTapEventForTests(type: .tapDisabledByTimeout, event: event)
        XCTAssertFalse(PrecisePointer.shared.isActive)
        XCTAssertEqual(recorder.associations, [false, true])
    }

    /// A gesture hold while Precise Pointer is held reads the hand's movement as it came,
    /// and keeps the pointer still; Precise Pointer goes on after it.
    func testAGestureHoldReadsTheHandsMovementAsItCame() {
        Options.shared.buttons.binding = [
            ButtonBinding(triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil),
                          systemShortcutName: "pointerPrecise", isEnabled: true),
            ButtonBinding(triggerEvent: RecordedEvent(type: .mouse, code: 4, modifiers: 0, deviceFilter: nil),
                          systemShortcutName: SystemShortcut.mouseGestureNavigation.identifier, isEnabled: true),
        ]
        ButtonUtils.shared.invalidateCache()
        _ = InputProcessor.shared.process(button(.down, code: 3))
        _ = InputProcessor.shared.process(button(.down, code: 4))
        XCTAssertTrue(MouseGesturePointerLock.shared.isLocked)
        let event = PrecisePointerRecorder.moveEvent(delta: CGPoint(x: 10, y: 0), at: CGPoint(x: 100, y: 100))
        MouseInteractionSessionController.shared.handleMotionTapEventForTests(event)
        XCTAssertEqual(event.getDoubleValueField(.mouseEventDeltaX), 10, accuracy: 1e-6, "the gesture's reading, unscaled")
        XCTAssertEqual(recorder.warps, [], "the lock keeps the pointer")
        _ = InputProcessor.shared.process(button(.up, code: 4))
        _ = InputProcessor.shared.process(button(.up, code: 3))
        XCTAssertFalse(PrecisePointer.shared.isActive)
    }
}

// MARK: - The menus, the Buttons row, the Mouse pane, the settings file

final class PrecisePointerSettingsTests: XCTestCase {

    private final class MenuTarget: NSObject {
        @objc func noop(_ sender: Any?) {}
    }

    private var savedSpeed = PrecisePointerSpeed.defaultValue

    override func setUp() {
        super.setUp()
        savedSpeed = Options.shared.precisePointerSpeed
    }

    override func tearDown() {
        Options.shared.precisePointerSpeed = savedSpeed
        super.tearDown()
    }

    /// The names a stored binding, a settings file and the catalog hold: frozen.
    func testTheStoredNamesAreFrozen() {
        XCTAssertEqual(SystemShortcut.precisePointer.identifier, "pointerPrecise")
        XCTAssertEqual(OptionItem.Pointer.PreciseSpeed, "precisePointerSpeed")
        XCTAssertEqual(SystemShortcut.pointerCategory.category, "categoryPointer")
        XCTAssertEqual(SystemShortcut.pointerCategory.shortcuts.map(\.identifier), ["pointerPrecise"])
        XCTAssertEqual(SystemShortcut.getShortcut(named: "pointerPrecise"), SystemShortcut.precisePointer)
        // No key: the placeholder code of the actions that are none, which no recorded key matches.
        XCTAssertGreaterThanOrEqual(SystemShortcut.precisePointer.code, 0xFFFB)
        let others = SystemShortcut.allShortcuts.values.filter { $0.identifier != "pointerPrecise" }
        XCTAssertFalse(others.contains { $0.code == SystemShortcut.precisePointer.code && $0.modifiers == SystemShortcut.precisePointer.modifiers },
                       "no other action has its code and modifiers")
        XCTAssertEqual(SystemShortcut.precisePointer.localizedName, "Precise Pointer")
        XCTAssertEqual(SystemShortcut.localizedCategoryName("categoryPointer"), "Pointer")
        XCTAssertNotNil(NSImage(systemSymbolName: SystemShortcut.precisePointer.symbolName, accessibilityDescription: nil))
        XCTAssertNotNil(NSImage(systemSymbolName: SystemShortcut.categorySymbolName("categoryPointer"), accessibilityDescription: nil))
    }

    /// Buttons and keys get a Pointer group under Scrolling; a place of the ring and a
    /// gesture direction do not (one press would end it at once), nor does the ring take it.
    func testTheMenusOfferItToButtonsAndKeysOnly() {
        let target = MenuTarget()
        let menu = NSMenu()
        ShortcutManager.buildShortcutMenu(into: menu, target: target, action: #selector(MenuTarget.noop(_:)), showLogiActions: true)
        let titles = menu.items.map(\.title)
        let scroll = SystemShortcut.localizedCategoryName(SystemShortcut.mouseScrollCategory.category)
        let pointer = SystemShortcut.localizedCategoryName("categoryPointer")
        let logi = SystemShortcut.localizedCategoryName(SystemShortcut.logiActionsCategory.category)
        guard let scrollIndex = titles.firstIndex(of: scroll), let pointerIndex = titles.firstIndex(of: pointer),
              let logiIndex = titles.firstIndex(of: logi) else {
            return XCTFail("\(titles)")
        }
        XCTAssertEqual(pointerIndex, scrollIndex + 1)
        XCTAssertLessThan(pointerIndex, logiIndex)
        XCTAssertNotNil(menu.items[pointerIndex].image)
        XCTAssertEqual(menu.items[pointerIndex].submenu?.items.compactMap { ($0.representedObject as? SystemShortcut.Shortcut)?.identifier },
                       ["pointerPrecise"])

        let ring = NSMenu()
        ShortcutManager.buildShortcutMenu(
            into: ring, target: target, action: #selector(MenuTarget.noop(_:)), showsGestureSettings: true, forRingPlace: true
        )
        XCTAssertFalse(ring.items.map(\.title).contains(pointer))
        XCTAssertNil(ShortcutRingPlace.shortcut(named: "pointerPrecise"), "a place of the ring never holds it")
        let gestures = MouseGestureSettingsControls.actionCategories(showLogiActions: true).flatMap(\.shortcuts).map(\.identifier)
        XCTAssertFalse(gestures.contains("pointerPrecise"))
        XCTAssertFalse(SystemShortcut.shortcutsByCategory.flatMap(\.shortcuts).contains { $0.identifier == "pointerPrecise" })
    }

    /// The row says what it does and where its speed is set.
    func testTheButtonsRowSaysWhatItDoes() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil),
            systemShortcutName: "pointerPrecise", isEnabled: true
        )
        let note = ButtonRowNote.make(for: binding, captureStatus: .normal, scrollHoldKeys: [])
        XCTAssertEqual(note?.kind, .holdAction)
        XCTAssertEqual(note?.text, "Slows the pointer while you hold it. Set its speed under Mouse.")
        XCTAssertEqual(ActionDisplayResolver().actionName(of: binding), "Precise Pointer")
    }

    /// Mouse › Precise Pointer: the last box, 30 % unless set; the slider writes the
    /// fraction on the grid of 5 %.
    func testTheMousePaneSetsTheSpeed() throws {
        Options.shared.precisePointerSpeed = 0.3
        let mac = FakeMacPointer()
        let controller = MousePreferencesViewController()
        controller.deviceSource = MouseDeviceSource(deviceStates: { [] }, refresh: {})
        controller.pointerSettings = mac.settings
        _ = controller.view
        let section = try XCTUnwrap(controller.precisePointer)
        XCTAssertEqual(section.section.titleLabel?.stringValue, "Precise Pointer")
        XCTAssertFalse(section.section.isHidden, "for every mouse, also without a Logitech one")
        let stack = try XCTUnwrap(section.section.superview as? NSStackView)
        XCTAssertTrue(stack.arrangedSubviews.last === section.section, "the last box")
        XCTAssertEqual(section.speedRow.title, "Speed while held")
        XCTAssertEqual(section.speedRow.valueText, "30%")
        XCTAssertEqual(section.speedSlider.doubleValue, 30)
        XCTAssertEqual(section.speedSlider.minValue, 10)
        XCTAssertEqual(section.speedSlider.maxValue, 80)
        XCTAssertEqual(section.speedSlider.identifier, PrecisePointerSettingsSection.speedIdentifier)

        section.speedSlider.doubleValue = 47
        XCTAssertTrue(section.speedSlider.sendAction(section.speedSlider.action, to: section.speedSlider.target))
        XCTAssertEqual(Options.shared.precisePointerSpeed, 0.45, accuracy: 1e-12)
        XCTAssertEqual(section.speedRow.valueText, "45%")

        Options.shared.precisePointerSpeed = 0.6
        controller.reloadDevices()
        XCTAssertEqual(section.speedRow.valueText, "60%", "a change elsewhere (an import) shows")
        withExtendedLifetime(mac) {}
    }

    /// The setting is stored as a fraction; a stored value out of range is brought in, one
    /// that is no number reads as the default.
    func testTheSettingIsStoredAndReadBack() {
        let store = TestDefaults.makeStore(for: self)
        let options = Options()
        options.defaults = store.defaults
        options.readOptions()
        XCTAssertEqual(options.precisePointerSpeed, 0.3)
        options.precisePointerSpeed = 0.55
        options.saveOptions()
        XCTAssertEqual(store.defaults.double(forKey: "precisePointerSpeed"), 0.55)

        store.defaults.set(5.0, forKey: "precisePointerSpeed")
        options.readOptions()
        XCTAssertEqual(options.precisePointerSpeed, 0.8)
        store.defaults.set("fast", forKey: "precisePointerSpeed")
        options.readOptions()
        XCTAssertEqual(options.precisePointerSpeed, 0.3)
    }

    /// A settings file holds it; an import brings it in its range and the sheet says it.
    func testASettingsFileHoldsIt() throws {
        let key = try XCTUnwrap(SettingsFile.exportedKeys.first { $0.name == "precisePointerSpeed" })
        XCTAssertEqual(key.group, .pointer)
        XCTAssertEqual(SettingsFile.range(ofScrollNumber: "precisePointerSpeed"), 0.1...0.8)

        let file = Data(#"{"format":"scrollio-settings","formatVersion":1,"settings":{"precisePointerSpeed":0.95}}"#.utf8)
        let contents = try SettingsFile.read(file).get()
        XCTAssertEqual(contents.groups, [.pointer])
        XCTAssertEqual(contents.scrollNumbers["precisePointerSpeed"], 0.8)
        XCTAssertEqual(contents.correctedValues, 1)
        XCTAssertEqual(SettingsFileText.items(of: contents).map(\.text), ["Precise Pointer speed: 80%"])

        let store = TestDefaults.makeStore(for: self)
        let target = Options()
        target.defaults = store.defaults
        target.readOptions()
        XCTAssertTrue(SettingsFile.apply(contents, to: target))
        XCTAssertEqual(target.precisePointerSpeed, 0.8)

        // A file without it leaves it as it is.
        target.precisePointerSpeed = 0.2
        target.saveOptions()
        let other = try SettingsFile.read(Data(#"{"format":"scrollio-settings","formatVersion":1,"settings":{"speed":3}}"#.utf8)).get()
        XCTAssertTrue(SettingsFile.apply(other, to: target))
        XCTAssertEqual(target.precisePointerSpeed, 0.2)
    }
}
