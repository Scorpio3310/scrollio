//
//  FineWheel.swift
//  Scrollio
//
//  The wheel of a Logitech mouse in its high-resolution mode ("High-resolution wheel" in
//  Mouse › Scroll wheel): it reports small turns, several counts for one click of an ordinary
//  wheel (the mouse says how many). macOS knows nothing of the mode and takes each count for a
//  whole click, so the distance it gives such an event is many times too far. This file makes
//  the distance:
//
//  - `FineWheelReader` takes the counts of an event from its hardware record (`WheelCounts`)
//    and the direction from its fields;
//  - `FineWheel` turns the counts into parts of a click, and into whole clicks for the
//    scrolling that is tuned per click (Trackpad-style scrolling, and what is not smoothed);
//  - `WheelAcceleration` says how far macOS lets one click of an ordinary wheel go at that
//    pace, so that a click scrolls as far as it does without the mode.
//
//  Which events are such a mouse's: `MouseEventGate.fineMultiplier`. Who switches the mode on
//  and off: Scrollio/Logi/Wheel. Main thread only (the scroll tap's callback); nothing is
//  allocated per event.
//

import Cocoa

/// What one event of a wheel in its high-resolution mode turned.
struct FineWheelTurn: Equatable {
    /// Clicks of an ordinary wheel, a part of one as a rule. Signed as the event's fields.
    var clicks = 0.0
    /// The whole clicks this event completed (signed), each at half its way, where an ordinary
    /// wheel's click falls. Mostly 0.
    var whole = 0
    /// The points macOS gives one click of an ordinary wheel at this pace; 0 before the first
    /// whole click after a rest.
    var points = 0.0
    /// Clicks a second over the last clicks (at most three); 0 before the first whole click.
    var pace = 0.0

    /// The least macOS gives a click of an ordinary wheel, in points, however slow it is.
    static let leastPoints = 1.0

    /// How far one click goes at this pace, before Speed: Step or what macOS gives it,
    /// whichever is more, as for an ordinary wheel.
    func distancePerClick(step: Double) -> Double {
        return max(step, points, Self.leastPoints)
    }

    /// What macOS writes into the event of an ordinary wheel for the whole clicks this turn
    /// completed (signed): at least one line and one point for each, and a tenth of a line in
    /// the fixed-point delta. nil: no click is complete.
    var wholeClicks: (lines: Int64, points: Double, fixedPoint: Double)? {
        guard whole != 0 else { return nil }
        let sign: Double = whole > 0 ? 1 : -1
        let clicks = Double(whole.magnitude)
        let fixedPoint = clicks * max(Self.leastPoints, points) / 10
        return (
            lines: Int64(sign * max(clicks, fixedPoint.rounded())),
            points: sign * clicks * max(Self.leastPoints, points.rounded()),
            fixedPoint: sign * fixedPoint
        )
    }
}

/// How far macOS lets one click of an ordinary wheel go: its scroll acceleration, as Apple
/// published it (IOHIDFamily: `IOHIDScrollAccelerator` in IOHIDAcceleration.cpp, and the steep
/// table in IOHIDPointerScrollFilter.cpp). The speed comes from the mean time between the last
/// clicks; "Scrolling speed" in System Settings moves between a straight line and the table.
/// That shipping macOS still computes it so is an assumption (see the tests for the figures).
enum WheelAcceleration {

    /// "Scrolling speed" as macOS sets it up.
    static let defaultScaling = 0.3125
    /// A click after a longer rest than this (ms) counts as slow, however long it was.
    static let longestInterval = 150.0
    /// A wheel reports at most this often (ms): faster clicks come several to a report.
    static let reportInterval = 8.0
    /// More clicks than this in a row make a scroll no faster.
    static let mostClicks = 9.0
    /// Points for each click with the acceleration switched off (a negative "Scrolling speed"):
    /// one line.
    static let pointsPerLine = 10.0

    /// The table for the highest "Scrolling speed": speed, distance.
    private static let steep: [(speed: Double, distance: Double)] = [
        (0, 0), (0.442, 0.375), (4.308, 16.5), (12, 95), (22.923, 139), (29.231, 148.5), (34.461, 150), (40, 150),
    ]
    /// The table's unit is a 67th of a second at 9 counts an inch; a point is a 96th of an inch.
    private static let speedScale = 67.0 / 9.0
    private static let pointScale = 96.0 / 67.0

    /// The points of one click.
    /// - Parameters:
    ///   - interval: the mean time between the last clicks (ms)
    ///   - clicks: how many clicks that is the mean of
    ///   - scaling: "Scrolling speed" (`com.apple.scrollwheel.scaling`, 0 to 1)
    static func points(interval: Double, clicks: Int, scaling: Double) -> Double {
        guard scaling >= 0 else { return pointsPerLine }
        // Clicks that come in one report, and the reports they come in.
        let together = max(1, reportInterval / max(interval, 0.01))
        let reports = Double(clicks) / together
        let time = min(longestInterval, max(interval, reportInterval))
        let run = reports > 2 ? min(mostClicks, reports).squareRoot() : 1
        let speed = max(0, (2 * time * time - 955 * time + 98369) / 65536) * together * run * speedScale
        return (speed + scaling * (steepDistance(speed) - speed)) * pointScale / together
    }

    /// Straight lines between the points of the table; the last one goes on.
    private static func steepDistance(_ speed: Double) -> Double {
        var index = 1
        while index < steep.count - 1, speed > steep[index].speed { index += 1 }
        let from = steep[index - 1], to = steep[index]
        return from.distance + (to.distance - from.distance) / (to.speed - from.speed) * (speed - from.speed)
    }
}

/// The counts of one wheel, put together to clicks. Pure.
struct FineWheel {

    /// A wheel that sent nothing for this long (s) stood still: the next turn starts anew.
    static let restAfter: TimeInterval = 0.5
    /// How many whole clicks are remembered for the pace, the start among them. (Nine, as
    /// macOS looks back over nine events.)
    static let remembered = 9

    /// Counts that did not move the page yet.
    private var held = 0.0
    /// The way the wheel turns: -1 or 1, 0 at rest.
    private var direction = 0.0
    private var lastAt: TimeInterval = -.infinity
    /// Counts since the wheel started this way. (Counts, not clicks: fifteen fifteenths
    /// of a click are not exactly one.)
    private var travel = 0.0
    /// When the wheel started this way, and when it completed each click since.
    private var marks: [TimeInterval] = []
    /// Counts on the way to the next whole click (`FineWheelTurn.whole`).
    private var remainder = 0.0
    private var points = 0.0
    private var pace = 0.0

    init() {
        marks.reserveCapacity(2 * Self.remembered)
    }

    /// Another wheel, or a time in which its counts were not seen.
    mutating func reset() {
        direction = 0
        held = 0
        lastAt = -.infinity
    }

    /// `counts` more (signed). `clicks` 0: they are held back, because a wheel at rest, or in
    /// the notch between two clicks, wobbles by a count, and one count against the turn
    /// would turn the page back. Held counts are netted with those that follow, also after a
    /// rest, so a notch that springs back by a count does not make every click longer.
    /// - Parameters:
    ///   - multiplier: the counts in one click
    ///   - scaling: "Scrolling speed" of System Settings (`WheelAcceleration.points`)
    ///   - now: the event's own time (s)
    mutating func turn(_ counts: Double, multiplier: Double, scaling: Double, at now: TimeInterval) -> FineWheelTurn {
        if now - lastAt > Self.restAfter { direction = 0 }
        lastAt = now
        held += counts
        let needed: Double
        if direction == 0 {
            // What is held from before the rest may point the other way: the page starts the
            // way the wheel turns now.
            needed = held * counts > 0 ? (multiplier < 8 ? 1 : 2) : .infinity
        } else if held * direction > 0 {
            needed = 0
        } else {
            needed = max(2, (multiplier / 4).rounded())
        }
        guard held != 0, held.magnitude >= needed else { return FineWheelTurn() }

        let way: Double = held > 0 ? 1 : -1
        if way != direction { start(way, at: now) }
        let moved = held
        held = 0
        let clicksBefore = (travel / multiplier).rounded(.down)
        travel += moved.magnitude
        let completed = Int((travel / multiplier).rounded(.down) - clicksBefore)
        if completed > 0 { complete(completed, scaling: scaling, multiplier: multiplier, at: now) }

        remainder += moved
        var whole = 0
        if remainder.magnitude >= multiplier / 2 {
            whole = Int((remainder / multiplier).rounded(.toNearestOrAwayFromZero))
            remainder -= Double(whole) * multiplier
        }
        return FineWheelTurn(clicks: moved / multiplier, whole: whole, points: points, pace: pace)
    }

    private mutating func start(_ way: Double, at now: TimeInterval) {
        direction = way
        travel = 0
        remainder = 0
        points = 0
        pace = 0
        marks.removeAll(keepingCapacity: true)
        marks.append(now)
    }

    /// The wheel completed `clicks` whole clicks (several in one report of a fast spin share
    /// its time): the distance and the pace of what follows, until the next one.
    private mutating func complete(_ clicks: Int, scaling: Double, multiplier: Double, at now: TimeInterval) {
        for _ in 0..<min(clicks, Self.remembered) { marks.append(now) }
        if marks.count > Self.remembered { marks.removeFirst(marks.count - Self.remembered) }

        // The mean time between clicks as macOS takes it: back to the last rest, however long
        // that was. The first click of a turn follows a rest as well, and counts while the
        // marks still reach back to the start.
        var time = 0.0
        var count = 0
        var reachesARest = false
        var index = marks.count - 1
        while index > 0, !reachesARest {
            let gap = (marks[index] - marks[index - 1]) * 1000
            reachesARest = gap > WheelAcceleration.longestInterval
            time += min(gap, WheelAcceleration.longestInterval)
            count += 1
            index -= 1
        }
        let clicksSinceTheStart = (travel / multiplier).rounded(.down)
        if !reachesARest, clicksSinceTheStart < Double(Self.remembered) {
            time += WheelAcceleration.longestInterval
            count += 1
        }
        points = WheelAcceleration.points(interval: time / Double(max(1, count)), clicks: count, scaling: scaling)

        let recent = min(3, marks.count - 1)
        let span = marks[marks.count - 1] - marks[marks.count - 1 - recent]
        pace = span > 0 ? Double(recent) / span : 0
    }
}

// MARK: - The counts of an event

/// Reads the counts a wheel sent from an event. macOS keeps the device's own report with the
/// event (its hardware record, `ScrollHardwareRecord`) next to the deltas it worked out: the
/// record's vertical value is the plain count, with the opposite sign under Natural scrolling.
/// Two private functions that only read, resolved once, when the first Logitech mouse asks for
/// the mode; about 7 ns an event.
/// (`ScrollHardwareRecord.system` is left alone: asking for it runs that file's self-test.)
enum WheelCounts {

    /// The counts of an event (signed as the wheel turned, not as the page moves); nil when
    /// the event carries no record. nil: macOS has no such functions here, and the
    /// high-resolution mode is never switched on (`MiceCenter`).
    static let read: ((CGEvent) -> Double?)? = makeReader(resolver: ScrollHardwareRecord.systemResolver)

    static var isReadable: Bool { return read != nil }

    /// `IOHIDEventGetFloatValue(record, field)`.
    private typealias FloatValue = @convention(c) (UnsafeMutableRawPointer, UInt32) -> Double
    /// The vertical value of a scroll record: kIOHIDEventTypeScroll (6) << 16 | 1 (Y).
    private static let verticalField: UInt32 = 6 << 16 | 1

    static func makeReader(resolver: ScrollHardwareRecord.Resolver) -> ((CGEvent) -> Double?)? {
        guard let copyAddress = resolver("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", "CGEventCopyIOHIDEvent"),
              let valueAddress = resolver("/System/Library/Frameworks/IOKit.framework/IOKit", "IOHIDEventGetFloatValue") else {
            return nil
        }
        let copyRecord = unsafeBitCast(copyAddress, to: ScrollHardwareRecord.CopyRecord.self)
        let floatValue = unsafeBitCast(valueAddress, to: FloatValue.self)
        return { event in
            guard let record = copyRecord(event) else { return nil }
            defer { Unmanaged<AnyObject>.fromOpaque(record).release() }
            return floatValue(record, verticalField)
        }
    }
}

/// A tap's reader for the wheel events of a mouse in its high-resolution mode: the scroll
/// tap's, and one of the screen zoom's tap (`ScreenZoomTap`).
struct FineWheelReader {

    /// What an event was.
    enum Reading: Equatable {
        /// Not a turn of the main wheel (the thumb wheel, a tilt): it is handled as ever.
        case notTheWheel
        /// Its counts are held back (`FineWheel.turn`): nothing moves for it.
        case held
        /// `acrossAxis2`: macOS put the turn on the sideways axis, because Shift is held.
        case turned(FineWheelTurn, acrossAxis2: Bool)
    }

    /// Field 137: macOS turned the event's deltas round for Natural scrolling (what
    /// `NSEvent.isDirectionInvertedFromDevice` reads). The headers do not name it.
    static let invertedField = CGEventField(rawValue: 137)!
    /// After this many events in a row without a record, `unreadable` is called.
    static let unreadableAfter = 3

    /// The events of a wheel that should be in its high-resolution mode carry no counts: the
    /// mode is of no use. Called once, on the next turn of the main queue.
    var unreadable: () -> Void = {}
    /// "Scrolling speed" in System Settings, as last read (`readScaling`).
    var scaling = WheelAcceleration.defaultScaling

    private var wheel = FineWheel()
    private var sender: UInt64 = 0
    private var multiplier = 0.0
    private var eventsWithoutARecord = 0

    /// Reads "Scrolling speed": when a wheel went into its high-resolution mode, and while one
    /// is in it when another app comes to the front (someone may have been in System
    /// Settings). Never per event.
    mutating func readScaling() {
        scaling = Self.systemScaling() ?? WheelAcceleration.defaultScaling
    }

    /// What macOS has for "Scrolling speed"; nil when it was never set. Under XCTest nothing
    /// is asked; a test sets its own.
    static var systemScaling: () -> Double? = {
        guard !AppRuntime.isRunningXCTest else { return nil }
        return (CFPreferencesCopyAppValue("com.apple.scrollwheel.scaling" as CFString, kCFPreferencesCurrentApplication) as? NSNumber)?.doubleValue
    }

    /// The scroll tap was off: the next turn starts anew.
    mutating func reset() {
        wheel.reset()
        eventsWithoutARecord = 0
    }

    /// One event of a mouse whose wheel is in its high-resolution mode (`multiplier`: the
    /// counts in one click). `time`: when it came (s); nil: its own timestamp says it, in the
    /// nanoseconds an event has at the session's taps.
    mutating func read(_ event: CGEvent, multiplier: Double, at time: TimeInterval? = nil) -> Reading {
        var turned = 1.0
        if let count = WheelCounts.read?(event) ?? nil {
            eventsWithoutARecord = 0
            guard count != 0, count.isFinite else { return .notTheWheel }
            turned = count
        } else {
            // Without a record: one count, so that the page creeps and never races.
            guard ScrollEvent.initEvent(event: event, axis: .Y).valid else { return .notTheWheel }
            noteEventWithoutARecord()
        }
        let way = Self.direction(of: event, counts: turned)
        let from = UInt64(bitPattern: event.getIntegerValueField(MouseEventGate.senderField))
        if from != sender || multiplier != self.multiplier {
            sender = from
            self.multiplier = multiplier
            wheel.reset()
        }
        let turn = wheel.turn(
            turned.magnitude * way.sign, multiplier: multiplier, scaling: scaling,
            at: time ?? Double(event.timestamp) / 1_000_000_000
        )
        return turn.clicks == 0 ? .held : .turned(turn, acrossAxis2: way.acrossAxis2)
    }

    /// The way the page goes for this event, as macOS worked it out: the sign of the deltas,
    /// on the sideways axis when the vertical one has none (macOS puts the main wheel there
    /// while Shift is held). An event too small for any delta says it by the record's sign and
    /// Natural scrolling.
    static func direction(of event: CGEvent, counts: Double) -> (sign: Double, acrossAxis2: Bool) {
        let vertical = ScrollEvent.initEvent(event: event, axis: .Y).usableValue
        if vertical != 0 { return (vertical > 0 ? 1 : -1, false) }
        let sideways = ScrollEvent.initEvent(event: event, axis: .X).usableValue
        if sideways != 0 { return (sideways > 0 ? 1 : -1, true) }
        let inverted = event.getIntegerValueField(invertedField) != 0
        return ((counts > 0) != inverted ? 1 : -1, event.flags.contains(.maskShift))
    }

    private mutating func noteEventWithoutARecord() {
        eventsWithoutARecord += 1
        guard eventsWithoutARecord == Self.unreadableAfter else { return }
        let unreadable = unreadable
        DispatchQueue.main.async { unreadable() }
    }
}
