//
//  PrecisePointer.swift
//  Scrollio
//
//  Precise Pointer: while a button or key that has this action is held, the pointer moves
//  at a share of its speed (Mouse › Precise Pointer, 10 to 80 %, 30 % unless set), for
//  fine work: a pixel in a picture, a handle, a narrow divider. A drag goes on meanwhile,
//  at the same share.
//
//  How: at the press the pointer is detached from the mouse
//  (CGAssociateMouseAndMouseCursorPosition(false), through `MouseGesturePointerDriver`,
//  the pointer lock's own seam), and the pointer-movement tap
//  (`MouseInteractionSessionController`, made on demand) hands every motion event here.
//  The event's movement, times the share, moves an exact position; the pointer is put on
//  the whole point under it (CGWarpMouseCursorPosition, which puts the pointer on whole
//  points anyway), and the fraction is carried into the next event. The position stays on
//  the displays. The event says where the pointer is now and how far it moved (whole
//  points: the event's movement fields hold no fractions), so apps see what the screen
//  shows (an app that reads the movement and not the position too). At the release the
//  pointer is attached again. If macOS does not honour
//  the detach for Scrollio, the pointer moves with the hand between two events and the
//  next event puts it back where it belongs: the same warp in both cases.
//
//  The warp's side effect on macOS 27 (`MouseGesturePointerLock`, documented by Mac Mouse
//  Fix): an event right after a warp can report the warp's distance as movement of the
//  hand. Every whole point the pointer moves here is a warp, so that would feed the
//  pointer's own movement back into it. From macOS 27 on, the event after a warp is read
//  both ways, with and without the warp's distance, and the reading closer to the movement
//  before wins, as `MouseGestureWarpDeltaCompensator` does: a hand does not change speed by
//  a warp's distance between two events. Before macOS 27 the movement is taken as it comes.
//
//  The pointer lock (a gesture hold, a Shortcut Ring that keeps the pointer still, any
//  other hold that keeps it still) comes first: while it holds the pointer, Precise
//  Pointer does nothing, and when it lets go, Precise Pointer takes the pointer again
//  where the lock left it. The cores' stop releases every hold
//  (`InputProcessor.clearActiveBindings`, from `releaseMotionTap` and ButtonCore's stop).
//
//  A release that never comes (a Logitech button over HID++ has no watchdog) must not leave
//  the pointer slow for good: when the hand moves again after `longestRest`, the hold is
//  over and the pointer has its full speed, as a Drag to Scroll ends after the same rest.
//
//  Hot path: `steer` runs in the motion tap's callback for every motion event while the
//  action is held. It reads and writes the event's fields, does arithmetic on values,
//  looks at the displays read at the press and may warp the pointer; no allocation, no
//  log, no notification. One line goes to the `app` log per hold, at its release.
//

import Cocoa

// MARK: - The setting

/// "Speed while held" (Mouse › Precise Pointer): the share of the pointer's speed while
/// Precise Pointer is held. Stored as a fraction (`OptionItem.Pointer.PreciseSpeed`).
enum PrecisePointerSpeed {
    static let range: ClosedRange<Double> = 0.1...0.8
    static let defaultValue = 0.3

    /// A stored or imported value as the engine uses it: in the range; something that is
    /// no number is the default.
    static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return defaultValue }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// The slider of the Mouse pane: whole percent, in steps of 5.
    static let percentRange: ClosedRange<Double> = 10...80
    static let percentStep = 5.0
    /// A tick at every 10 %.
    static let tickCount = 8

    static func percent(of fraction: Double) -> Int {
        return Int((clamped(fraction) * 100).rounded())
    }

    /// A slider's value as it is stored: on the grid of 5 %, in the range.
    static func fraction(ofPercent percent: Double) -> Double {
        guard percent.isFinite else { return defaultValue }
        return clamped((percent / percentStep).rounded() * percentStep / 100)
    }
}

// MARK: - The motion (pure)

/// Where the pointer goes during one hold of Precise Pointer: the movement of each event
/// times the share, an exact position, the whole point it shows on. Pure: plain values in
/// and out, so the tests can follow a hold event by event.
struct PrecisePointerMotion {

    /// A pointer this close to where it belongs is not warped.
    static let warpTolerance: CGFloat = 0.5
    /// How far inside a display's right and bottom edges the exact position stays (the
    /// last column and row of points belong to the display; the edge itself does not).
    static let edgeInset: CGFloat = 1.0 / 256

    /// The share of the pointer's speed (0.1 … 0.8).
    let factor: CGFloat
    /// Whether the event after a warp may carry the warp's distance (macOS 27 and later).
    let compensatesWarpDelta: Bool

    /// Where the pointer is, exactly: the fraction the whole points leave is kept here.
    private(set) var position: CGPoint
    /// The whole point the pointer shows on: the exact position rounded down, as the
    /// pointer itself is.
    private(set) var shown: CGPoint

    /// The warp after the event before (from where the pointer was to where it was put):
    /// the next event may report its distance. Nil when the event before did not warp.
    private var lastWarp: (from: CGPoint, to: CGPoint)?
    /// The hand's movement as taken from the event before.
    private var previousDelta = CGPoint.zero

    /// For the log line: how far the hand moved, how far the pointer, how often the
    /// pointer was put on a new point, and how often a warp's distance was taken out of the
    /// event after it (on macOS 27: nearly every time says macOS reports the warps, seldom
    /// says it does not).
    private(set) var handTravel: CGFloat = 0
    private(set) var pointerTravel: CGFloat = 0
    private(set) var warpCount = 0
    private(set) var warpsTakenOut = 0

    /// What one event does.
    struct Step: Equatable {
        /// Where the pointer is put and the event says it is.
        let shown: CGPoint
        /// How far the pointer moved with this event, in whole points: the movement the
        /// event reports (its fields hold whole numbers; together they make the way the
        /// pointer went).
        let delta: CGPoint
        /// The pointer is not where it belongs (it moved with the hand, or it moves to the
        /// next whole point): it is put there.
        let warps: Bool
    }

    init(at location: CGPoint, factor: Double, compensatesWarpDelta: Bool) {
        self.factor = CGFloat(PrecisePointerSpeed.clamped(factor))
        self.compensatesWarpDelta = compensatesWarpDelta
        shown = Self.whole(location)
        // The middle of the point the pointer is on: half a point either way changes it.
        position = CGPoint(x: shown.x + 0.5, y: shown.y + 0.5)
    }

    /// One motion event: its movement (`delta`, as macOS reports it) and the position it
    /// reports (`location`, before it is rewritten: where the pointer is). `displays`: the
    /// bounds of the displays in global coordinates; empty: no bounds.
    mutating func move(delta: CGPoint, location: CGPoint, displays: [CGRect]) -> Step {
        let hand = handMovement(delta)
        let before = position
        let shownBefore = shown
        let moved = CGPoint(x: position.x + hand.x * factor, y: position.y + hand.y * factor)
        position = Self.clamp(moved, to: displays)
        shown = Self.whole(position)
        handTravel += hypot(hand.x, hand.y)
        pointerTravel += hypot(position.x - before.x, position.y - before.y)
        let warps = abs(location.x - shown.x) > Self.warpTolerance || abs(location.y - shown.y) > Self.warpTolerance
        lastWarp = warps ? (from: location, to: shown) : nil
        if warps {
            warpCount += 1
        }
        return Step(shown: shown, delta: CGPoint(x: shown.x - shownBefore.x, y: shown.y - shownBefore.y), warps: warps)
    }

    /// The pointer lock had the pointer and let it go where it is now (`location`): the
    /// pointer goes on from there, and the next event is read as a first one.
    mutating func resume(at location: CGPoint) {
        shown = Self.whole(location)
        position = CGPoint(x: shown.x + 0.5, y: shown.y + 0.5)
        lastWarp = nil
        previousDelta = .zero
    }

    /// The hand's movement behind an event: as reported, or, from macOS 27 on, without the
    /// distance of the warp after the event before, when that reading is the closer one to
    /// the movement before.
    private mutating func handMovement(_ delta: CGPoint) -> CGPoint {
        guard compensatesWarpDelta, let warp = lastWarp else {
            previousDelta = delta
            return delta
        }
        let jump = CGPoint(x: warp.to.x - warp.from.x, y: warp.to.y - warp.from.y)
        let withoutJump = CGPoint(x: delta.x - jump.x, y: delta.y - jump.y)
        let takesItOut = Self.distance(withoutJump, previousDelta) < Self.distance(delta, previousDelta)
        if takesItOut {
            warpsTakenOut += 1
        }
        let result = takesItOut ? withoutJump : delta
        previousDelta = result
        return result
    }

    /// `point` when it is on a display (a display's bounds hold their left and top edge,
    /// not their right and bottom one), else the nearest point on one. No displays: `point`.
    static func clamp(_ point: CGPoint, to displays: [CGRect]) -> CGPoint {
        var nearest = point
        var nearestDistance = CGFloat.infinity
        for display in displays where display.width > 0 && display.height > 0 {
            if point.x >= display.minX, point.x < display.maxX, point.y >= display.minY, point.y < display.maxY {
                return point
            }
            let maxX = display.maxX - edgeInset
            let maxY = display.maxY - edgeInset
            let clamped = CGPoint(x: min(max(point.x, display.minX), maxX), y: min(max(point.y, display.minY), maxY))
            let dx = clamped.x - point.x
            let dy = clamped.y - point.y
            let distance = dx * dx + dy * dy
            if distance < nearestDistance {
                nearestDistance = distance
                nearest = clamped
            }
        }
        return nearest
    }

    /// The whole point under `point`: rounded down, as the pointer is.
    static func whole(_ point: CGPoint) -> CGPoint {
        return CGPoint(x: point.x.rounded(.down), y: point.y.rounded(.down))
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        return hypot(a.x - b.x, a.y - b.y)
    }
}

// MARK: - The hold

/// The holds of Precise Pointer. `ShortcutExecutor` presses and releases it with the
/// button or key (`ResolvedAction.precisePointer`); the motion tap hands it every motion
/// event while it is held (`steer`). Main thread.
final class PrecisePointer {
    static let shared = PrecisePointer()

    /// A hold whose hand rests this long is over at the next movement (press again to go on).
    static let longestRest: TimeInterval = PointerScrollTuning.longestRest

    /// The seams. Under XCTest the pointer driver does nothing unless a test passes one,
    /// and nothing is logged.
    struct Environment {
        /// Reads where the pointer is, detaches and attaches it, warps it.
        var pointer: () -> MouseGesturePointerDriver
        /// The displays' bounds in global coordinates, read at each press.
        var displays: () -> [CGRect]
        /// The share of the pointer's speed, read at each press.
        var speed: () -> Double
        /// Whether the event after a warp can report the warp's distance (macOS 27 and later).
        var compensatesWarpDelta: Bool
        /// The pointer lock holds the pointer still.
        var pointerIsLocked: () -> Bool
        /// Starts the pointer-movement tap, or pauses it, as the holds need it.
        var refreshMotionTap: () -> Void
        /// Whether the pointer-movement tap runs.
        var motionTapRuns: () -> Bool
        var now: () -> TimeInterval
        var log: (String) -> Void

        static let system = Environment(
            pointer: { AppRuntime.isRunningXCTest ? .inert : .system },
            displays: PrecisePointer.activeDisplayBounds,
            speed: { Options.shared.precisePointerSpeed },
            compensatesWarpDelta: ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27,
            pointerIsLocked: { MouseGesturePointerLock.shared.isLocked },
            refreshMotionTap: { MouseInteractionSessionController.shared.refreshMotionTapState() },
            motionTapRuns: { MouseInteractionSessionController.shared.isMotionTapRunning },
            now: { ProcessInfo.processInfo.systemUptime },
            log: { line in
                guard !AppRuntime.isRunningXCTest else { return }
                // Written on the main queue's next turn, not inside the tap callback of the release.
                DispatchQueue.main.async { AppSystemLog.note(line) }
            }
        )
    }

    private var environment: Environment
    /// The driver of this hold, read once at the press.
    private var driver: MouseGesturePointerDriver = .inert

    init(environment: Environment = .system) {
        self.environment = environment
    }

    /// How many buttons and keys hold it now (a button and a key can at once).
    private(set) var holds = 0
    var isActive: Bool { holds > 0 }

    /// This hold's motion; nil until the pointer is taken (the lock may have it at the press).
    private(set) var motion: PrecisePointerMotion?
    /// Scrollio detached the pointer for this hold and has not attached it again.
    private(set) var isDetached = false
    /// The pointer lock held the pointer at the press or at an event since: the pointer is
    /// taken at the next event after it lets go.
    private(set) var waitsForTheLock = false
    /// The tap did not run at the press: this hold leaves the pointer alone.
    private var tapDidNotRun = false
    private var displays: [CGRect] = []
    private var pressedAt: TimeInterval = 0
    /// The time of the press or of the last motion event since.
    private var lastMovedAt: TimeInterval = 0
    private var factor = PrecisePointerSpeed.defaultValue

    // MARK: Press and release

    /// A button or key with Precise Pointer went down.
    func press() {
        holds += 1
        lastMovedAt = environment.now()
        guard holds == 1 else { return }
        driver = environment.pointer()
        displays = environment.displays()
        factor = PrecisePointerSpeed.clamped(environment.speed())
        pressedAt = lastMovedAt
        motion = nil
        waitsForTheLock = false
        tapDidNotRun = false
        environment.refreshMotionTap()
        // Without the tap no event would move the pointer: a detached pointer would stand
        // still. It keeps its speed instead.
        guard environment.motionTapRuns() else {
            tapDidNotRun = true
            environment.log("Precise Pointer: the pointer movement event tap does not run, the pointer keeps its speed")
            return
        }
        if environment.pointerIsLocked() {
            waitsForTheLock = true
        } else if let location = driver.currentLocation() {
            takeThePointer(at: location)
        }
    }

    /// Its button or key went up. The last release attaches the pointer again.
    func release() {
        guard holds > 0 else { return }
        holds -= 1
        guard holds == 0 else { return }
        finish()
    }

    /// Every hold ends (the cores stop, an event tap was turned off): the pointer is attached again.
    func releaseAll() {
        guard holds > 0 else { return }
        holds = 0
        finish()
    }

    private func finish(restedTooLong: Bool = false) {
        // While the lock holds the pointer, the lock attaches it when it lets go.
        if isDetached, !environment.pointerIsLocked() {
            driver.setAssociated(true)
        }
        isDetached = false
        waitsForTheLock = false
        if !tapDidNotRun {
            environment.log(Self.useLine(
                seconds: environment.now() - pressedAt, factor: factor, motion: motion, restedTooLong: restedTooLong
            ))
        }
        tapDidNotRun = false
        motion = nil
        driver = .inert
        environment.refreshMotionTap()
    }

    /// Detaches the pointer where it is.
    private func takeThePointer(at location: CGPoint) {
        motion = PrecisePointerMotion(at: location, factor: factor, compensatesWarpDelta: environment.compensatesWarpDelta)
        driver.setAssociated(false)
        isDetached = true
    }

    // MARK: Every motion event

    /// One motion event of the pointer-movement tap, after its readers (gestures, the
    /// ring) have read the hand's movement: the pointer goes its share of the way, and the
    /// event says where it is now. Nothing while not held.
    func steer(_ event: CGEvent) {
        guard holds > 0, !tapDidNotRun else { return }
        let now = environment.now()
        guard now - lastMovedAt < Self.longestRest else {
            // Its release was lost, or the hand rested: this movement is the pointer's own.
            holds = 0
            finish(restedTooLong: true)
            return
        }
        lastMovedAt = now
        if environment.pointerIsLocked() {
            // The lock attaches the pointer when it lets go: taken again after that.
            waitsForTheLock = true
            isDetached = false
            return
        }
        // Taken here when the lock had it, or when where it was could not be read at the press.
        if waitsForTheLock || motion == nil {
            waitsForTheLock = false
            if motion == nil {
                takeThePointer(at: event.location)
            } else {
                motion?.resume(at: event.location)
                driver.setAssociated(false)
                isDetached = true
            }
        }
        guard var current = motion else { return }
        let delta = CGPoint(
            x: event.getDoubleValueField(.mouseEventDeltaX),
            y: event.getDoubleValueField(.mouseEventDeltaY)
        )
        let step = current.move(delta: delta, location: event.location, displays: displays)
        motion = current
        event.location = step.shown
        event.setDoubleValueField(.mouseEventDeltaX, value: Double(step.delta.x))
        event.setDoubleValueField(.mouseEventDeltaY, value: Double(step.delta.y))
        if step.warps {
            driver.warp(step.shown)
            // As the pointer lock does after a warp: the pointer stays detached.
            driver.setAssociated(false)
        }
    }

    // MARK: The log

    /// The one line of a hold, at its release: how long, at which share, how far the
    /// pointer moved for how far the hand did. Never where the pointer was.
    static func useLine(
        seconds: TimeInterval, factor: Double, motion: PrecisePointerMotion?, restedTooLong: Bool = false
    ) -> String {
        let held = String(format: "%.1f", max(0, seconds))
        let share = PrecisePointerSpeed.percent(of: factor)
        let ended = restedTooLong ? ", ended: the hand rested too long" : ""
        guard let motion else {
            return "Precise Pointer: held \(held) s at \(share)%, the pointer was kept still meanwhile" + ended
        }
        var line = "Precise Pointer: held \(held) s at \(share)%, the pointer moved \(Int(motion.pointerTravel.rounded())) pt "
            + "for \(Int(motion.handTravel.rounded())) pt of the hand"
        if motion.compensatesWarpDelta {
            line += ", the warp's distance taken out after \(motion.warpsTakenOut) of \(motion.warpCount) warp(s)"
        }
        return line + ended
    }

    // MARK: The displays

    /// The bounds of the active displays, in global coordinates (the origin at the top
    /// left of the main display). Read at a press, never per event.
    static let activeDisplayBounds: () -> [CGRect] = {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { CGDisplayBounds($0) }
    }

    #if DEBUG
    /// Tests: their own seams, and back to a fresh state without touching the pointer.
    func setTestingEnvironment(_ environment: Environment) {
        holds = 0
        motion = nil
        isDetached = false
        waitsForTheLock = false
        tapDidNotRun = false
        lastMovedAt = 0
        driver = .inert
        self.environment = environment
    }

    func clearTestingEnvironment() {
        setTestingEnvironment(.system)
    }
    #endif
}
