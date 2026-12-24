//
//  TrackpadGesture.swift
//  Mos
//
//  "Trackpad-style scrolling": the wheel's distance as the gestures of a trackpad.
//

import Foundation

/// The glide macOS gives a page when the fingers leave a trackpad.
///
/// Read from AppKit 27.3 (its momentum calculator) and measured there, in scroll views of a
/// window on a screen: at 200 to 6,400 px/s a list glided within 5% of these numbers. AppKit
/// runs this glide by itself, from the speed of the touch: of what is sent after "ended" only
/// "momentum ended" (or a new touch) stops it. So a wheel scroll can only end where it should when the touch lets go at
/// the speed whose glide is what is left.
enum TrackpadGlide {

    static let unitSpeed = 4000.0
    static let unitDistance = 1000.0

    /// How far a glide goes from this speed (px/s → px).
    static func distance(speed: Double) -> Double {
        return speed > 0 ? unitDistance * pow(speed / unitSpeed, 4.0 / 3.0) : 0
    }
    /// The speed whose glide goes this far (px → px/s).
    static func speed(distance: Double) -> Double {
        return distance > 0 ? unitSpeed * pow(distance / unitDistance, 0.75) : 0
    }
    /// How long a glide from this speed takes (s).
    static func duration(speed: Double) -> Double {
        return speed > 0 ? cbrt(speed / unitSpeed) : 0
    }
    /// How far it is after `time` seconds.
    static func position(speed: Double, after time: Double) -> Double {
        let duration = self.duration(speed: speed)
        guard duration > 0, time > 0 else { return 0 }
        let left = max(0, 1 - time / duration)
        return distance(speed: speed) * (1 - left * left * left * left)
    }
    /// How fast it still is after `time` seconds.
    static func speed(from speed: Double, after time: Double) -> Double {
        let duration = self.duration(speed: speed)
        guard duration > 0 else { return 0 }
        let left = min(1, max(0, 1 - time / duration))
        return speed * left * left * left
    }
    /// The steady speed that covers `distance` when the touch goes on for `touch` seconds
    /// more and then lets go: speed × touch + its glide = distance.
    static func steadySpeed(distance: Double, touch: Double) -> Double {
        guard distance > 0 else { return 0 }
        var high = speed(distance: distance)
        guard touch > 0 else { return high }
        var low = 0.0
        for _ in 0..<30 {
            let middle = (low + high) / 2
            if middle * touch + self.distance(speed: middle) > distance { high = middle } else { low = middle }
        }
        return low
    }
}

/// One wheel scroll as a trackpad would have made it.
///
/// A trackpad sends a touch ("began", "changed" …, "ended") and then the glide ("momentum
/// began", "changed" …, "ended"). Apps read the two in different ways: AppKit's scroll views
/// follow the touch and then glide by themselves; the browsers' engines follow the glide's
/// events too. A page that arrives at its end in a glide bounces; one that is dragged past
/// its end by a touch stretches and springs back at "ended". All of that is the app's own
/// doing: this type only sends what a trackpad would.
///
/// - The touch moves at a steady speed, the one that leaves exactly the system's glide when
///   it lets go (`TrackpadGlide.steadySpeed`). Then both kinds of app go the same way and
///   stop at the same place, where the wheel asked them to.
/// - It lets go shortly after the last click of the wheel (`liftDelay`).
/// - While the wheel goes on turning it lets go too, after `longestTouch`: a page at its end is
///   not held stretched for as long as a wheel spins.
/// - When the glide has become slower than a wheel that still turns, the page is taken hold of
///   again, at the speed it has: by another touch as long as the push of the wheel is short,
///   and once it has gone as far as a flick of the fingers goes (`wayOfAFlick`) by plain events
///   (`isPlain`), at the wheel's speed and out by the same glide. A page in its middle shows no
///   difference; a page at its end stays there. (Every 200 to 400 ms of a spinning wheel used
///   to be a touch: up to 26 bounces in a row at a page's end, where a trackpad makes one.)
/// - A click after a pause is a new push, and begins with a touch again. (One that follows soon
///   says "may begin" first: `speedMemory`.) A wheel that runs down makes longer and longer
///   intervals, and an uneven hand long and short ones: neither is a pause (`isPause`).
///
/// Pure arithmetic: no clock, no lock, no event. The caller gives the time and passes on what
/// `emit` gets.
struct TrackpadGesture {

    // MARK: Tuning

    /// The touch lets go this long after a single click (s).
    static let shortestLiftDelay = 0.050
    static let longestLiftDelay = 0.150
    /// A wheel that turns on: the touch waits this many times the last interval for the next click.
    static let liftDelayPerInterval = 1.4
    /// Clicks further apart than this do not add up to a speed of the wheel (s).
    static let longestIntervalInATouch = 0.110
    /// A push of the wheel is over after a longer interval than that when it is also this many
    /// times the one before, or longer than the second in any case (s).
    static let pause = (timesTheIntervalBefore: 2.0, atMost: 0.2)
    /// How fast the speed follows a click up (time constant, s). Down it follows at once.
    static let riseTime = 0.010
    /// The frames that move the page before a touch may let go: an app needs a few to read a speed.
    static let leastTouchFrames = 3
    /// While the wheel turns on, a touch lets go after the first distance (px) when an app has
    /// read `readShare` of its speed by then (it glides from what it has read: a wheel that
    /// spins up quickly lost a third of its speed in one frame), and after the second in any case.
    static let longestTouch = (read: 1_500.0, any: 2_200.0)
    static let readShare = 0.9
    /// A push of the wheel goes this far in touches and their glides (px), then on in plain events.
    static let wayOfAFlick = 1_500.0
    /// The scroll goes on when the glide is slower than this share of what the wheel asks for.
    static let goOnShare = 0.9
    /// The wheel's turn in a gap between two frames (a display that stalls) is made up for, up to this long (s).
    static let longestGapMadeUp = 0.5
    /// No faster than this (px/s): a hard flick on a trackpad reaches 13,000.
    static let topSpeed = 14_000.0
    /// The page may trail the wheel by this many times the way the wheel's speed needs.
    static let leadShare = 1.25
    /// A gesture with nothing left to glide ends after this rest (s): AppKit then takes the
    /// touch's speed for 0 and adds nothing.
    static let quietRest = 0.2
    /// AppKit's share of the newest frame in the speed of a touch.
    static let newestFrameShare = 0.2
    /// AppKit forgets the speed it has read when no event came for this long (s; 0.2, and a
    /// frame or two to be sure).
    static let speedMemory = 0.25

    /// What may be left out at a scroll's end instead of taking hold once more: this share of
    /// it, and one click of the wheel at most.
    static let shareLetBe = 0.1


    // MARK: State

    enum State: Equatable {
        /// Nothing is open for the app.
        case idle
        /// The next frame that moves the page is a "began" (or the first of a plain part).
        case opening
        case touch
        case glide
    }
    private(set) var state = State.idle
    /// Up (1) or down (-1), as the wheel's deltas.
    private var sign = 0.0
    // Along `sign`, since the gesture began.
    private var target = 0.0
    private var position = 0.0
    private var sent = 0.0
    private var speed = 0.0
    // Sideways, for a device whose events carry both: it goes along in proportion.
    private var sideTarget = 0.0
    private var sidePosition = 0.0
    private var sideSent = 0.0
    // The touch that is open.
    private var openedAt = 0.0
    private var touchFrames = 0
    private var touched = 0.0
    private var lastMoveAt = 0.0
    /// The speed AppKit reads from the touch's frames.
    private var speedRead = 0.0
    // The glide that runs.
    private var glideFrom = (time: 0.0, position: 0.0, speed: 0.0)
    /// The wheel asks for more than the glide covers.
    private var wheelAsksForMore = false
    /// A click came since the touch let go.
    private var clickInGlide = false
    /// The wheel turned back: what is open is closed with the next frame.
    private var closesFirst = false
    /// The push goes on after its glide: what is sent carries no phases, and the app has nothing
    /// open. Stays set when the scroll has ended (until `reset`): what it ended with.
    private(set) var isPlain = false
    /// Where the page was at the last push of the wheel: at the last click after a pause.
    private var pushedFrom = 0.0
    // The wheel.
    private var lastInputAt = -Double.infinity
    private var lastInterval = 0.0
    private var liftDelay = TrackpadGesture.shortestLiftDelay
    private var inputs = InputSpeed()
    /// One click's distance.
    private var notch = 0.0
    // The frames' times.
    private var clock = 0.0
    /// Since when they have come one after the other, without a gap.
    private var steadySince = 0.0
    private(set) var lastStamp: UInt64 = 0
    private var lineCarry = ScrollPixelCarry()

    /// Whether the app has a gesture open that it waits for the end of.
    var isOpen: Bool { return !isPlain && (state == .touch || state == .glide) }
    /// Where the glide that runs comes to rest by itself.
    private var glideEnd: Double { return glideFrom.position + TrackpadGlide.distance(speed: glideFrom.speed) }
    /// What is still to go (px).
    var left: Double { return state == .idle ? 0 : max(0, target - position) }

    // MARK: The wheel

    /// A click of the wheel: `y`, `x` as they are to be scrolled (px), `notch` one click's distance.
    mutating func input(y: Double, x: Double, notch: Double, at now: Double) {
        guard y != 0, y.isFinite, x.isFinite else { return }
        let direction = y > 0 ? 1.0 : -1.0
        if state == .idle || direction != sign {
            // (The first click that way is a new push, which ends a plain part: below.)
            closesFirst = isOpen
            if !closesFirst { open(at: 0) }
            sign = direction
            target = 0; position = 0; sent = 0; speed = 0
            sideTarget = 0; sidePosition = 0; sideSent = 0
            inputs = InputSpeed()
            lastInputAt = -.infinity
        }
        let interval = now - lastInputAt
        liftDelay = interval > 0 && interval <= Self.longestIntervalInATouch
            ? min(Self.longestLiftDelay, max(Self.shortestLiftDelay, interval * Self.liftDelayPerInterval))
            : Self.shortestLiftDelay
        let isPause = interval > Self.longestIntervalInATouch
            && (interval > Self.pause.timesTheIntervalBefore * lastInterval || interval > Self.pause.atMost)
        lastInterval = interval
        if isPause {
            pushedFrom = position
            // A plain part ends with its push. (One that glides out does when it is taken hold of.)
            if isPlain && state != .glide {
                isPlain = false
                open(at: speed)
            }
        }
        lastInputAt = max(now, lastInputAt)
        let distance = min(abs(y), TrackpadGlide.distance(speed: Self.topSpeed))
        inputs.add(distance: abs(y), at: now)
        self.notch = notch.isFinite ? abs(notch) : 0
        let glides = state == .glide && !closesFirst
        if glides { target = max(target, glideEnd) }
        let before = target
        target += distance
        sideTarget += x
        // The lead: a wheel that spins on does not pile up a way that the page would still go
        // after it stopped. A click never makes the way shorter than it was without it, and one
        // after a pause, or the first in a glide, counts in full: the wheel's speed is not known
        // again before the click after it. (What the wheel turned while no frame came is no lead.)
        let wheel = min(inputs.speed, Self.topSpeed)
        let unseen = clock > 0 ? min(Self.longestGapMadeUp, max(0, now - clock)) : 0
        let lead = max(2 * self.notch, distance, Self.leadShare * (TrackpadGlide.distance(speed: wheel) + wheel * liftDelay)) + wheel * unseen
        target = min(target, max(position + lead, glides ? glideEnd + distance : 0,
                                 interval > Self.longestIntervalInATouch ? before + distance : before))
        if state == .glide { wheelAsksForMore = true; clickInGlide = true }
    }

    // MARK: Frames

    /// One display frame. `interval`: since the one before (s); `now`: the clock (s).
    /// - Returns: whether the scroll is over (the app has nothing open and nothing is left).
    mutating func frame(interval: Double, now: Double, emit: (ScrollOutgoingFrame) -> Void) -> Bool {
        let before = clock
        let stalled = advanceClock(interval: interval, now: now)
        guard state != .idle else { return true }
        if closesFirst {
            closesFirst = false
            sendEnd(stops: false, emit)
            open(at: 0)
        }
        // A touch the display stalled in: an app would read its speed over the gap, next to
        // nothing. A new one goes on from here, at the speed the page had.
        if stalled && state == .touch {
            send(.ended, emit)
            open(at: speed)
        }
        if state == .glide {
            let time = clock - glideFrom.time
            let reached = glideFrom.position + TrackpadGlide.position(speed: glideFrom.speed, after: time)
            let current = TrackpadGlide.speed(from: glideFrom.speed, after: time)
            // The wheel has stopped. The little that a glide leaves out because the touch had let
            // go under the turning wheel is let be; for more than that, and for a click that
            // came in the glide, the page is taken hold of at once. Later it would be a nudge
            // at the end of a scroll that has already slowed down.
            var takesHoldNow = false
            if wheelAsksForMore, clock >= lastInputAt + liftDelay {
                if !clickInGlide && target - glideEnd < min(notch, Self.shareLetBe * target) {
                    target = glideEnd
                    wheelAsksForMore = false
                } else {
                    takesHoldNow = true
                }
            }
            if wheelAsksForMore {
                // As fast as the hold that begins now would have to be: until the touch lets go, not
                // for all of `liftDelay`, or the page speeds up when that has passed.
                let hold = max(Double(Self.leastTouchFrames) * interval, lastInputAt + liftDelay - clock)
                let goal = min(Self.topSpeed, TrackpadGlide.steadySpeed(distance: target - reached, touch: hold))
                if takesHoldNow || current < goal * Self.goOnShare {
                    // After a stall: an app that glides by itself went on in it, a browser did not.
                    if stalled { move(to: reached); sendMove(.momentumChanged, emit) }
                    send(.momentumEnded, emit)
                    takeHold(at: current)
                }
            }
            if state == .glide {
                move(to: reached)
                sendMove(.momentumChanged, emit)
                guard TrackpadGlide.distance(speed: glideFrom.speed) - (reached - glideFrom.position) < 1 else { return false }
                send(.momentumEnded, emit)
                guard wheelAsksForMore, target - position >= 1 else {
                    state = .idle
                    return true
                }
                takeHold(at: 0)
                return false
            }
        }
        return touchFrame(interval: ScrollMotion.clampedFrameInterval(interval), before: before, emit)
    }

    /// The touch, or the plain part that goes on like one: at a steady speed until it lets go.
    private mutating func touchFrame(interval: Double, before: Double, _ emit: (ScrollOutgoingFrame) -> Void) -> Bool {
        let rest = target - position
        let liftsAt = lastInputAt + liftDelay
        // The touch lasts whole frames: this one, and those that still come before it lets go.
        let frames = max(0, ((liftsAt - clock) / interval - 0.01).rounded(.up))
        let wheelTurns = frames > 0
        let touch = max(frames, Double(Self.leastTouchFrames - touchFrames)) * interval
        let goal = min(Self.topSpeed, TrackpadGlide.steadySpeed(distance: rest, touch: touch))
        if goal > speed {
            speed += (goal - speed) * (1 - exp(-interval / Self.riseTime))
        } else {
            speed = goal
        }
        if state == .touch && touchFrames >= Self.leastTouchFrames && rest >= 1 {
            let glide = TrackpadGlide.distance(speed: speedRead)
            // Now, when one more frame of the touch would leave it farther off; and not much later
            // in any case. (Frames that came late do not count as time the touch has had.)
            let latest = max(liftsAt, openedAt, steadySince) + Self.shortestLiftDelay
            let isDue = !wheelTurns && (glide >= rest - speed * interval / 2 || clock >= latest)
            let isLong = touched >= (speedRead >= Self.readShare * speed ? Self.longestTouch.read : Self.longestTouch.any)
            if isDue || (wheelTurns && !isPlain && isLong) {
                // It lets go: the app glides from the speed it has read, from where the last frame was.
                glideFrom = (time: before, position: position, speed: speedRead)
                wheelAsksForMore = wheelTurns
                if !wheelTurns { target = position + glide }
                state = .glide
                send(.ended, emit)
                move(to: glideFrom.position + TrackpadGlide.position(speed: speedRead, after: clock - before))
                sendMove(.momentumBegan, emit)
                return false
            }
        }
        move(to: position + min(rest, speed * interval))
        let kind: Kind = state == .opening ? .began : .changed
        if let moved = sendMove(kind, emit) {
            let since = clock - lastMoveAt
            touchFrames += 1
            touched += moved
            if touchFrames == 2 {
                speedRead = moved / since
            } else if touchFrames > 2 {
                speedRead += Self.newestFrameShare * (moved / since - speedRead)
            }
            lastMoveAt = clock
            state = .touch
        }
        // Too little left for a glide (a scroll of a few pixels): the touch rests, then ends.
        guard !wheelTurns, target - position < 1 else { return false }
        guard state == .touch, !isPlain else {
            state = .idle
            return true
        }
        guard clock - lastMoveAt >= Self.quietRest else { return false }
        send(.ended, emit)
        state = .idle
        return true
    }

    /// The wheel goes on over another place of the same app: what is open is closed at its own
    /// place, and the push goes on at the new one without phases, at the speed it had, with the
    /// way that is left. (Not by a touch: a hand that moves the pointer while the wheel spins
    /// would make one every `gesturePointerSlack` points, and each is a bounce at a page's end.)
    mutating func leavePlace(emit: (ScrollOutgoingFrame) -> Void) {
        guard isOpen else { return }
        let speed = state == .glide ? TrackpadGlide.speed(from: glideFrom.speed, after: clock - glideFrom.time) : self.speed
        if closesFirst {
            // The wheel had just turned back: its new way begins at the new place, with a touch.
            closesFirst = false
            sendEnd(stops: true, emit)
            open(at: 0)
            return
        }
        if state == .touch {
            // An app glides by itself after "ended"; the end of the glide stops it. (Not the
            // tap: with plain events after it a web view stays stretched.)
            send(.ended, emit)
            sendMove(.momentumBegan, emit)
        }
        send(.momentumEnded, emit)
        isPlain = true
        open(at: speed)
    }

    /// Closes what the app has open: the scroll was ended from outside (a click, a finger on
    /// the trackpad, another app, Pause). `stops`: an app that glides by itself is stopped as
    /// by two fingers that touch the trackpad and leave it again. `endsPlainPart`: an "ended"
    /// after a plain part, also one that has run out (Chrome waits for it).
    mutating func close(stops: Bool, endsPlainPart: Bool = false, now: Double, emit: (ScrollOutgoingFrame) -> Void) {
        clock = max(clock, now)
        if isOpen {
            sendEnd(stops: stops, emit)
        } else if isPlain && endsPlainPart {
            isPlain = false
            send(.ended, emit)
        }
        reset()
    }

    /// The end of what is open, and the two events of a tap by two fingers when it `stops` the page.
    private mutating func sendEnd(stops: Bool, _ emit: (ScrollOutgoingFrame) -> Void) {
        send(state == .touch ? .ended : .momentumEnded, emit)
        guard stops else { return }
        send(.mayBegin, emit)
        send(.cancelled, emit)
    }

    /// Nothing open, nothing left. The last time stays: times never go back from one scroll to the next.
    mutating func reset() {
        let stamp = lastStamp
        self = TrackpadGesture()
        lastStamp = stamp
    }

    /// The page is taken hold of again: by a touch, or without phases when this push of the
    /// wheel has gone its way in touches.
    private mutating func takeHold(at speed: Double) {
        isPlain = position - pushedFrom >= Self.wayOfAFlick
        open(at: speed)
    }

    private mutating func open(at speed: Double) {
        state = .opening
        openedAt = clock
        self.speed = speed
        touchFrames = 0
        touched = 0
        speedRead = 0
        wheelAsksForMore = false
        clickInGlide = false
    }

    private mutating func move(to new: Double) {
        let step = new - position
        guard step > 0 else { return }
        let share = min(1, step / max(step, target - position))
        sidePosition += (sideTarget - sidePosition) * share
        position = new
    }

    // MARK: Events

    private enum Kind {
        case mayBegin, began, changed, ended, cancelled, momentumBegan, momentumChanged, momentumEnded
        var phases: (scroll: Double, momentum: Double) {
            switch self {
            case .mayBegin: return (128, 0)
            case .began: return (1, 0)
            case .changed: return (2, 0)
            case .ended: return (4, 0)
            case .cancelled: return (8, 0)
            case .momentumBegan: return (0, 1)
            case .momentumChanged: return (0, 2)
            case .momentumEnded: return (0, 3)
            }
        }
    }

    /// The pixels that are due, whole ones; the fraction stays due. nil: none, nothing is sent.
    /// ("Momentum began" goes out in any case, with a pixel of the next frame's: it belongs right after "ended".)
    @discardableResult
    private mutating func sendMove(_ kind: Kind, _ emit: (ScrollOutgoingFrame) -> Void) -> Double? {
        let whole = (position + 1e-6).rounded(.down)
        let side = sidePosition.rounded(.towardZero)
        let y = max(whole - sent, kind == .momentumBegan && !isPlain ? 1 : 0), x = side - sideSent
        guard y != 0 || x != 0 else { return nil }
        // AppKit reads the speed of a touch on from the events before it, those of the last touch
        // or of a plain part: the page then glided up to 1,400 px short, or as much too far. Two
        // fingers that come down first make it begin anew.
        if kind == .began, !isPlain, clock - Double(lastStamp) / 1_000_000_000 < Self.speedMemory { send(.mayBegin, emit) }
        sent += y
        sideSent = side
        send(kind, y: sign * y, x: x, emit)
        return y
    }

    private mutating func send(_ kind: Kind, y: Double = 0, x: Double = 0, _ emit: (ScrollOutgoingFrame) -> Void) {
        // A plain part has nothing to open or to close.
        if isPlain && y == 0 && x == 0 { return }
        let phases = isPlain ? (scroll: 0, momentum: 0) : kind.phases
        var frame = ScrollOutgoingFrame(y: y, x: x, scrollPhase: phases.scroll, momentumPhase: phases.momentum)
        frame.isTrackpadStyle = true
        let lines = lineCarry.take((y: y / ScrollOutgoingFrame.pixelsPerLine, x: x / ScrollOutgoingFrame.pixelsPerLine))
        frame.lineY = ScrollOutgoingFrame.wholeLines(lines.y)
        frame.lineX = ScrollOutgoingFrame.wholeLines(lines.x)
        let time = clock.isFinite && clock > 0 && clock < 1e9 ? UInt64((clock * 1_000_000_000).rounded()) : 0
        lastStamp = max(time, lastStamp &+ Self.leastStampStep)
        frame.timestamp = lastStamp
        emit(frame)
    }

    /// Two events are never closer than this (ns), and never the wrong way round.
    static let leastStampStep: UInt64 = 100_000

    /// The frames' times lie a display interval apart, whenever the display's callback ran:
    /// an app divides a frame's distance by them. When the clock is more than a frame ahead
    /// (a stall) they go on from the clock; when it is more than a frame behind they go on by half steps.
    /// - Returns: whether the display stalled before this frame.
    private mutating func advanceClock(interval: Double, now: Double) -> Bool {
        let step = interval.isFinite && interval > 0 && interval < 10 ? interval : 0
        guard clock > 0 else {
            clock = max(now, Double(lastStamp) / 1_000_000_000)
            steadySince = clock
            return false
        }
        let next = clock + step
        let stalled = now - clock > ScrollMotion.maximumFrameInterval + step / 2 || ScrollMotion.clampedFrameInterval(step) < step
        if stalled { steadySince = now }
        if now > next + step {
            clock = now
            steadySince = clock
        } else if next > now + step {
            clock += max(step / 2, 0.000_1)
        } else {
            clock = next
        }
        return stalled
    }

    /// The wheel's speed over the last few clicks.
    private struct InputSpeed {
        private var last: Double?
        private var steps = (0.0, 0.0, 0.0)
        private var times = (0.0, 0.0, 0.0)
        /// px/s; 0 until a second click came.
        var speed: Double {
            let time = times.0 + times.1 + times.2
            return time > 0 ? (steps.0 + steps.1 + steps.2) / time : 0
        }
        mutating func add(distance: Double, at now: Double) {
            if let last = last, now - last <= TrackpadGesture.longestIntervalInATouch {
                steps = (steps.1, steps.2, distance)
                times = (times.1, times.2, max(now - last, 0.0025))
            } else {
                steps = (0, 0, 0)
                times = (0, 0, 0)
            }
            last = now
        }
    }
}
