//
//  PointerScrollMotion.swift
//  Scrollio
//
//  The rules of Drag to Scroll and Auto Scroll, pure: every number, the hand's movement
//  during a drag and its speed at the release, the glide after it, the speed of Auto
//  Scroll for a distance from its anchor, Auto Scroll's states, and the frames as they are
//  posted (whole pixels and lines, the rest carried). `PointerScrollController` joins them
//  to the input, the screen and the event stream.
//
//  Signs are those of a scroll event: a positive y moves the page down on the screen (the
//  view goes towards the top of the document), a positive x moves it to the right. The
//  hand's movement is in event coordinates (y grows downwards), so the page that follows
//  the hand takes the hand's movement as it is.
//

import CoreGraphics
import Foundation

/// Every number of Drag to Scroll and Auto Scroll. None of them was tried on a screen when
/// it was written: they are a first choice, for the owner to tune.
enum PointerScrollTuning {

    // MARK: Drag to Scroll

    /// Page pixels per point of the hand's movement: the page follows the hand.
    static let dragScale = 1.0
    /// A release whose last movement is older than this is a still release: no glide.
    static let stillRelease: TimeInterval = 0.05
    /// The hand's speed at the release is measured over this much of the end of the drag.
    static let velocityWindow: TimeInterval = 0.08
    /// The shortest span a speed is measured over (a drag of a few milliseconds).
    static let shortestSpan: TimeInterval = 1.0 / 120
    /// A release slower than this (pixels per second) stops at once.
    static let glideFloor = 250.0
    /// A glide never starts faster than this.
    static let glideCeiling = 12_000.0
    /// The glide slows by a factor of e in this time: about as far as a flick on a
    /// trackpad carries the page (macOS's own scroll views take about 0.5 s).
    static let glideTimeConstant: TimeInterval = 0.4
    /// The glide ends below this speed.
    static let glideStop = 20.0
    /// An axis of the glide whose speed is under this share of the other one's is
    /// dropped: a flick down does not drift sideways.
    static let glideAxisShare = 0.4
    /// A hold whose hand moved less than this in all (points) is a click: a mouse button's
    /// own click is sent at its release, as for the scroll keys.
    static let clickTolerance = 4.0

    // MARK: Auto Scroll

    /// No scroll on an axis while the pointer is this close to the anchor on it (points).
    static let deadZone = 10.0
    /// The speed past the dead zone: coefficient × (distance − dead zone)^exponent,
    /// pixels per second (about Firefox's curve: 45 px/s 20 pt away, 1600 px/s 120 pt).
    static let autoCoefficient = 1.4
    static let autoExponent = 1.5
    static let autoCeiling = 12_000.0

    // MARK: Both

    /// The longest step of time a frame advances a glide or Auto Scroll by: after a stall
    /// the page goes on, it does not jump.
    static let longestFrame: TimeInterval = 0.05
    /// A drag whose hand rests this long ends by itself, the button still held: a release
    /// that never came (a Logitech button over HID++ has no watchdog) keeps the pointer
    /// still no longer. Pressed again, the button starts a new drag.
    static let longestRest: TimeInterval = 20
    /// How often a held drag tells the pointer lock that it still holds the pointer: the
    /// lock lets go by itself after `MouseGesturePointerLock.safetyTimeout` (10 s).
    static let lockRenewal: TimeInterval = 1
}

// MARK: - Drag to Scroll

/// The hand's movement during one Drag to Scroll hold: what is still to be posted, how far
/// the hand went, and its last moves for its speed at the release. `move` runs in the
/// pointer-movement tap's callback: it allocates nothing (the samples are a ring of fixed
/// size, made once).
struct PointerDragTracker {

    static let capacity = 32

    private struct Sample {
        var time: TimeInterval = -.infinity
        var x = 0.0
        var y = 0.0
    }

    /// When the hold began.
    let startedAt: TimeInterval
    /// The page's movement not yet posted (pixels).
    private(set) var pending = (x: 0.0, y: 0.0)
    /// How far the hand went in all (points), whatever the direction.
    private(set) var travelled = 0.0
    /// When the hand last moved; nil: not yet.
    private(set) var lastMoveAt: TimeInterval?

    private var samples = [Sample](repeating: Sample(), count: PointerDragTracker.capacity)
    private var next = 0

    init(startedAt: TimeInterval) {
        self.startedAt = startedAt
    }

    /// One movement of the hand (points, event coordinates), at `time`.
    mutating func move(dx: Double, dy: Double, at time: TimeInterval) {
        guard dx.isFinite, dy.isFinite, dx != 0 || dy != 0 else { return }
        let x = dx * PointerScrollTuning.dragScale
        let y = dy * PointerScrollTuning.dragScale
        pending.x += x
        pending.y += y
        travelled += (dx * dx + dy * dy).squareRoot()
        samples[next] = Sample(time: time, x: x, y: y)
        next = (next + 1) % Self.capacity
        lastMoveAt = time
    }

    /// The hand's movement from before the hold: its button was down already, but the press
    /// waited until its kind was known. The page makes up for it; no sample, since it says
    /// nothing of the hand's speed since.
    mutating func startAfter(dx: Double, dy: Double) {
        guard dx.isFinite, dy.isFinite else { return }
        pending.x += dx * PointerScrollTuning.dragScale
        pending.y += dy * PointerScrollTuning.dragScale
        travelled += (dx * dx + dy * dy).squareRoot()
    }

    /// The movement not yet posted; it is taken.
    mutating func takePending() -> (x: Double, y: Double) {
        defer { pending = (0, 0) }
        return pending
    }

    /// Whether the hand moved far enough for the hold to be a drag, not a click.
    var isDrag: Bool {
        return travelled >= PointerScrollTuning.clickTolerance
    }

    /// The page's speed when the button is let go at `time` (pixels per second): the
    /// movement of the last `velocityWindow` over that time (over the time since the press
    /// for a shorter hold). Nothing for a still release: the hand rested for
    /// `stillRelease` before it let go.
    func releaseVelocity(at time: TimeInterval) -> (x: Double, y: Double) {
        guard let lastMoveAt, time - lastMoveAt <= PointerScrollTuning.stillRelease else { return (0, 0) }
        let windowStart = max(time - PointerScrollTuning.velocityWindow, startedAt)
        var sum = (x: 0.0, y: 0.0)
        for sample in samples where sample.time > windowStart && sample.time <= time {
            sum.x += sample.x
            sum.y += sample.y
        }
        let span = max(time - windowStart, PointerScrollTuning.shortestSpan)
        return (sum.x / span, sum.y / span)
    }
}

/// The page gliding on after a quick Drag to Scroll: its speed falls by a factor of e every
/// `glideTimeConstant`, as a trackpad's glide does, and it ends below `glideStop`. Each
/// step is the exact distance of its time, so the glide is the same at any frame rate.
struct PointerScrollGlide: Equatable {

    /// Pixels per second, signed as posted.
    private(set) var velocity: (x: Double, y: Double)
    /// The distance glided so far (pixels).
    private(set) var distance = 0.0
    /// How long it has glided.
    private(set) var duration: TimeInterval = 0
    /// Its speed when it began.
    let startSpeed: Double

    /// A glide for the hand's speed at the release; nil when that is too slow for one. An
    /// axis much slower than the other is dropped, and the speed is held under
    /// `glideCeiling`.
    init?(releaseVelocity: (x: Double, y: Double)) {
        var x = releaseVelocity.x.isFinite ? releaseVelocity.x : 0
        var y = releaseVelocity.y.isFinite ? releaseVelocity.y : 0
        if abs(x) < abs(y) * PointerScrollTuning.glideAxisShare { x = 0 }
        if abs(y) < abs(x) * PointerScrollTuning.glideAxisShare { y = 0 }
        var speed = (x * x + y * y).squareRoot()
        guard speed >= PointerScrollTuning.glideFloor else { return nil }
        if speed > PointerScrollTuning.glideCeiling {
            let scale = PointerScrollTuning.glideCeiling / speed
            x *= scale
            y *= scale
            speed = PointerScrollTuning.glideCeiling
        }
        velocity = (x, y)
        startSpeed = speed
    }

    var speed: Double {
        return (velocity.x * velocity.x + velocity.y * velocity.y).squareRoot()
    }

    /// The glide has run out.
    var isOver: Bool {
        return speed < PointerScrollTuning.glideStop
    }

    /// The distance of the next `time` seconds (pixels), and the glide slowed by them.
    mutating func advance(by time: TimeInterval) -> (x: Double, y: Double) {
        guard time > 0, time.isFinite else { return (0, 0) }
        let tau = PointerScrollTuning.glideTimeConstant
        let decay = exp(-time / tau)
        let share = tau * (1 - decay)
        let step = (x: velocity.x * share, y: velocity.y * share)
        velocity = (velocity.x * decay, velocity.y * decay)
        distance += (step.x * step.x + step.y * step.y).squareRoot()
        duration += time
        return step
    }

    static func == (lhs: PointerScrollGlide, rhs: PointerScrollGlide) -> Bool {
        return lhs.velocity == rhs.velocity && lhs.distance == rhs.distance
            && lhs.duration == rhs.duration && lhs.startSpeed == rhs.startSpeed
    }
}

// MARK: - Auto Scroll

/// How fast Auto Scroll moves the page for where the pointer is.
enum AutoScrollSpeed {

    /// The page's speed on one axis (pixels per second) for the pointer `offset` points
    /// from the anchor on it: nothing within the dead zone, then faster and faster. The
    /// view scrolls towards the pointer, so the page moves the other way (a pointer below
    /// the anchor moves the page up).
    static func axis(_ offset: Double) -> Double {
        guard offset.isFinite else { return 0 }
        let distance = abs(offset) - PointerScrollTuning.deadZone
        guard distance > 0 else { return 0 }
        let speed = min(
            PointerScrollTuning.autoCeiling,
            PointerScrollTuning.autoCoefficient * pow(distance, PointerScrollTuning.autoExponent)
        )
        return offset > 0 ? -speed : speed
    }

    /// Both axes, each on its own: a pointer that wanders a little sideways while it goes
    /// down scrolls down only.
    static func velocity(pointer: CGPoint, anchor: CGPoint) -> (x: Double, y: Double) {
        return (axis(Double(pointer.x - anchor.x)), axis(Double(pointer.y - anchor.y)))
    }
}

/// One use of Auto Scroll, from the press of its button or key to its end. Pure.
///
/// - A press sets the anchor where the pointer is, and Auto Scroll is on (`pressed`).
/// - Let go before the pointer left the dead zone, it stays on (`latched`): any click,
///   Esc, the same button or key again, another app in front or a turn of the wheel ends
///   it (the controller and `InputProcessor` see those and call `end`).
/// - Moved past the dead zone while held (`held`), it ends when the button or key is let
///   go, as in Firefox.
struct AutoScrollSession: Equatable {

    enum Phase: Equatable {
        case off
        /// The trigger is down; the pointer has not left the dead zone.
        case pressed
        /// The trigger is down and the pointer left the dead zone: the release ends it.
        case held
        /// The trigger was let go before the pointer left the dead zone: on until a click.
        case latched
    }

    /// Why a use ended, for its line in the log.
    enum Ending: String, Equatable {
        case letGo = "let go"
        case click = "a click"
        case sameTrigger = "its button or key again"
        case escape = "Esc"
        case anotherApp = "another app came to the front"
        case wheel = "the wheel"
        case dragToScroll = "Drag to Scroll began"
        case stopped = "stopped"
    }

    private(set) var phase = Phase.off
    private(set) var anchor = CGPoint.zero
    private(set) var pointer = CGPoint.zero
    /// When it began.
    private(set) var startedAt: TimeInterval = 0
    /// Whether it was let go to stay on, for the log.
    private(set) var wasLatched = false

    var isOn: Bool {
        return phase != .off
    }

    /// The trigger went down with the pointer at `point`. False when Auto Scroll is on
    /// already (the caller ends it then).
    @discardableResult
    mutating func press(at point: CGPoint, time: TimeInterval) -> Bool {
        guard phase == .off else { return false }
        phase = .pressed
        anchor = point
        pointer = point
        startedAt = time
        wasLatched = false
        return true
    }

    /// The pointer is at `point` now.
    mutating func pointerMoved(to point: CGPoint) {
        guard phase != .off else { return }
        pointer = point
        if phase == .pressed, Self.isPastDeadZone(pointer: point, anchor: anchor) {
            phase = .held
        }
    }

    /// The trigger was let go. `.letGo` when that ends the use (it was held past the dead
    /// zone); nil when it stays on, or was off.
    mutating func release() -> Ending? {
        switch phase {
        case .pressed:
            phase = .latched
            wasLatched = true
            return nil
        case .held:
            phase = .off
            return .letGo
        case .off, .latched:
            return nil
        }
    }

    /// Ends it. False when it was off.
    @discardableResult
    mutating func end() -> Bool {
        guard phase != .off else { return false }
        phase = .off
        return true
    }

    /// The page's speed now (pixels per second).
    var velocity: (x: Double, y: Double) {
        guard phase != .off else { return (0, 0) }
        return AutoScrollSpeed.velocity(pointer: pointer, anchor: anchor)
    }

    /// The pointer left the dead zone on one axis at least: the page moves.
    static func isPastDeadZone(pointer: CGPoint, anchor: CGPoint) -> Bool {
        return abs(Double(pointer.x - anchor.x)) > PointerScrollTuning.deadZone
            || abs(Double(pointer.y - anchor.y)) > PointerScrollTuning.deadZone
    }
}

// MARK: - The frames

/// One scroll event of Drag to Scroll or Auto Scroll as it is posted: whole pixels and
/// whole lines (a tenth of the pixels, as macOS counts them), and the event's place.
struct PointerScrollFrame: Equatable {
    var x: Double
    var y: Double
    var lineX: Int64
    var lineY: Int64

    /// Writes the deltas into a scroll event: the line deltas first (writing them rewrites
    /// the other two), then the fixed-point deltas and the pixel deltas, and the event is
    /// continuous, as a trackpad's or a smoothed wheel's (`ScrollOutgoingFrame.write`). No
    /// phase: every app scrolls such an event as it comes, and none takes it for a swipe.
    func write(to event: CGEvent) {
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: lineY)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: lineX)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: y / ScrollOutgoingFrame.pixelsPerLine)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: x / ScrollOutgoingFrame.pixelsPerLine)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: y)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: x)
        event.setDoubleValueField(.scrollWheelEventIsContinuous, value: 1.0)
    }
}

/// Turns the movement of each frame into whole pixels and whole lines, the fraction of
/// each carried into the next frame (CoreGraphics drops a pixel delta's fraction).
struct PointerScrollFrameCarry {

    private var pixels = ScrollPixelCarry()
    private var lines = ScrollPixelCarry()

    mutating func reset() {
        pixels.reset()
        lines.reset()
    }

    /// The frame to post for this movement (pixels); nil while it adds up to no whole pixel.
    mutating func frame(for movement: (x: Double, y: Double)) -> PointerScrollFrame? {
        let whole = pixels.take((y: movement.y, x: movement.x))
        guard whole.x != 0 || whole.y != 0 else { return nil }
        let wholeLines = lines.take((
            y: whole.y / ScrollOutgoingFrame.pixelsPerLine,
            x: whole.x / ScrollOutgoingFrame.pixelsPerLine
        ))
        return PointerScrollFrame(
            x: whole.x, y: whole.y,
            lineX: ScrollOutgoingFrame.wholeLines(wholeLines.x),
            lineY: ScrollOutgoingFrame.wholeLines(wholeLines.y)
        )
    }
}

// MARK: - The log

/// The one line each use leaves in the `scroll` log. Numbers only: no app, no place.
enum PointerScrollLog {

    /// Why a Drag to Scroll ended.
    enum DragEnding: String, Equatable {
        /// Let go still, or too slowly for a glide.
        case letGo = "let go without a glide"
        /// Its glide ran out.
        case glidedOut = "glided out"
        /// A turn of the wheel (or a finger on the trackpad) during the glide.
        case wheel = "the wheel"
        /// A left click during the glide.
        case click = "a click"
        /// Another mouse button was pressed during the glide.
        case press = "a press"
        /// A new Drag to Scroll or Auto Scroll began during the glide.
        case newUse = "a new Drag to Scroll or Auto Scroll"
        /// The hand rested `PointerScrollTuning.longestRest` with the button held.
        case restedTooLong = "the hand rested too long"
        /// The pointer-movement tap does not run: the page could not follow, and the pointer
        /// would stand still for nothing.
        case noMovement = "the hand's movement cannot be read"
        /// Scrollio stopped (Pause, sleep, another user, an event tap that started over).
        case stopped = "stopped"
    }

    static func dragLine(
        heldFor held: TimeInterval, travelled: Double, posted: Double, frames: Int,
        glide: PointerScrollGlide?, ended: DragEnding
    ) -> String {
        var line = String(
            format: "drag to scroll: held %.0f ms, the hand %.0f pt, %d frames %.0f px out",
            held * 1000, travelled, frames, posted
        )
        if let glide {
            line += String(
                format: ", glide from %.0f px/s: %.0f px in %.0f ms",
                glide.startSpeed, glide.distance, glide.duration * 1000
            )
        }
        return line + ", ended: " + ended.rawValue
    }

    static func autoLine(
        lastedFor lasted: TimeInterval, latched: Bool, posted: Double, frames: Int,
        fastest: Double, ended: AutoScrollSession.Ending
    ) -> String {
        return String(
            format: "auto scroll: %@, %.0f ms, %d frames %.0f px out, fastest %.0f px/s, ended: %@",
            latched ? "clicked (stayed on)" : "held",
            lasted * 1000, frames, posted, fastest, ended.rawValue
        )
    }
}
