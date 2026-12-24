//
//  TrackpadGestureTests.swift
//  ScrollioTests
//
//  "Trackpad-style scrolling": what goes out for a wheel is what a trackpad would send
//  (`TrackpadGesture`), and what the two kinds of app make of it. All on a simulated clock.
//

import XCTest
@testable import Scrollio_Debug

/// Whether the phases an app gets make whole gestures: "began, changed …, ended", then
/// "momentum began, momentum changed …, momentum ended" or nothing, then plain events while
/// the same push of the wheel goes on, and after a gesture that was closed from outside the
/// two events of a two-finger tap. A "may begin" can come right before a "began".
enum TrackpadGestureGrammar {

    /// The name of a frame's phase; "plain" for one that says it has none.
    static func name(_ frame: ScrollOutgoingFrame) -> String {
        if frame.scrollPhase == 0 && frame.momentumPhase == 0 { return "plain" }
        return ScrollClassicRig.phaseName(scroll: frame.scrollPhase ?? -1, momentum: frame.momentumPhase ?? -1)
    }

    /// What is wrong with the row of phase names (`ScrollClassicRig.phaseName`); nil: nothing.
    static func broken(_ names: [String]) -> String? {
        let follows: [String: Set<String>] = [
            "": ["began", "mayBegin"],
            "began": ["changed", "ended"],
            "changed": ["changed", "ended"],
            "ended": ["momentumBegan", "began", "mayBegin"],
            "momentumBegan": ["momentumChanged", "momentumEnded"],
            "momentumChanged": ["momentumChanged", "momentumEnded"],
            "momentumEnded": ["began", "mayBegin", "plain"],
            "plain": ["plain", "began", "mayBegin"],
            "mayBegin": ["cancelled", "began"],
            "cancelled": ["began", "mayBegin"],
        ]
        var last = ""
        for (index, name) in names.enumerated() {
            guard follows[last]?.contains(name) == true else {
                return "event \(index): \"\(name)\" after \"\(last)\""
            }
            last = name
        }
        return ["", "ended", "momentumEnded", "cancelled", "plain"].contains(last) ? nil : "the last event is \"\(last)\""
    }
}

// MARK: - The two kinds of app

/// An app that scrolls by AppKit: it follows the touch, reads its speed from its events, and
/// glides by itself after "ended". The glide's events move nothing.
private struct NativePage {
    private(set) var position = 0.0
    private var glide: (from: Double, speed: Double, at: Double)?
    private var speed = 0.0
    private var moves = 0
    private var lastTime = 0.0

    mutating func take(_ frame: ScrollOutgoingFrame) {
        let time = Double(frame.timestamp ?? 0) / 1e9
        settle(at: time)
        switch TrackpadGestureGrammar.name(frame) {
        case "began":
            glide = nil
            // It reads its speed on from the last events that moved it, unless two fingers came
            // down in between ("may begin") or 0.2 s have passed (measured on macOS 27.3).
            if moves == 0 || time - lastTime > 0.2 {
                speed = 0
                moves = 1
            } else {
                speed += 0.2 * (frame.y / (time - lastTime) - speed)
                moves += 1
            }
            position += frame.y
            lastTime = time
        case "changed":
            position += frame.y
            let now = frame.y / (time - lastTime)
            speed = moves == 1 ? now : speed + 0.2 * (now - speed)
            moves += 1
            lastTime = time
        case "ended":
            glide = time - lastTime < 0.15 ? (position, speed, time) : nil
        case "mayBegin":
            glide = nil
            moves = 0
        case "plain":
            // An event without phases moves the page by its distance and stops its own glide.
            glide = nil
            position += frame.y
            speed += 0.2 * (frame.y / max(time - lastTime, 0.001) - speed)
            moves += 1
            lastTime = time
        case "momentumEnded":
            // Of the glide's events the one it does look at: it stops where it is.
            glide = nil
        default:
            break
        }
    }

    var isGliding: Bool { return glide != nil }

    /// Where the page is at `time`.
    mutating func settle(at time: Double) {
        guard let glide = glide else { return }
        let way = TrackpadGlide.position(speed: abs(glide.speed), after: time - glide.at)
        position = glide.from + (glide.speed < 0 ? -way : way)
    }
}

/// The engine alone on a simulated clock, with both kinds of app behind it.
private final class GestureRig {
    var gesture = TrackpadGesture()
    private(set) var interval: Double
    let start = 1_000.0
    private(set) var frames: [(at: Double, frame: ScrollOutgoingFrame)] = []
    private(set) var native = NativePage()
    /// A browser: every event moves the page by its distance.
    private(set) var web = 0.0
    private(set) var isRunning = false
    /// Extra time before a frame's callback runs (s), frame by frame.
    var lateness: (Int) -> Double = { _ in 0 }
    /// No frame comes in this time (from, to): the display stalls, the wheel turns on.
    var stall = (from: 0.0, to: 0.0)
    private var gap = 0.0
    private var frameNumber = 0
    private var nextFrame: Double

    init(hz: Double) {
        interval = 1 / hz
        nextFrame = 1_000.0 + 1 / hz
    }

    func take(_ frame: ScrollOutgoingFrame, at time: Double) {
        frames.append((time - start, frame))
        native.take(frame)
        web += frame.y
    }

    func run(until time: Double) {
        while nextFrame <= start + time + 1e-9 {
            let now = nextFrame + lateness(frameNumber)
            frameNumber += 1
            nextFrame += interval
            guard now < start + stall.from || now >= start + stall.to else { gap += interval; continue }
            let since = interval + gap
            gap = 0
            guard isRunning else { continue }
            if gesture.frame(interval: since, now: now, emit: { take($0, at: now) }) { isRunning = false }
        }
    }

    /// The window moves to a display with another rate.
    func change(hz: Double) { interval = 1 / hz }

    func wheel(_ y: Double, x: Double = 0, notch: Double = 100, at time: Double) {
        run(until: time)
        gesture.input(y: y, x: x, notch: notch, at: start + time)
        isRunning = true
    }

    /// Runs until the scroll and the native app's own glide are over.
    func finish(from time: Double) {
        run(until: time + 6)
        native.settle(at: start + time + 12)
    }

    var names: [String] {
        return frames.map { TrackpadGestureGrammar.name($0.frame) }
    }
    func count(_ name: String) -> Int { return names.filter { $0 == name }.count }
}

/// Rows of wheel clicks: (px, seconds).
private enum Wheel {
    static func row(_ count: Int, every interval: Double, _ distance: Double = 100) -> [(Double, Double)] {
        return (0..<count).map { (distance, Double($0) * interval) }
    }
    static let named: [(String, [(Double, Double)])] = [
        ("one click", row(1, every: 1)),
        ("clicks 300 ms apart", row(4, every: 0.3)),
        ("clicks 150 ms apart", row(6, every: 0.15)),
        ("clicks 100 ms apart", row(10, every: 0.1)),
        ("clicks 60 ms apart", row(16, every: 0.06)),
        ("clicks 40 ms apart", row(24, every: 0.04)),
        ("a roll", [(100, 0), (120, 0.05), (180, 0.09), (260, 0.12), (300, 0.15), (260, 0.18), (180, 0.22), (120, 0.28)]),
        ("a small step", row(1, every: 1, 3)),
        ("clicks of 40 px", row(5, every: 0.1, 40)),
    ]
    /// A wheel that spins freely: 150 events of up to 600 px, a second and a half.
    static let spin: [(Double, Double)] = (0..<150).map { (min(600, 80 + Double($0) * 20), Double($0) * 0.01) }
    /// Down, down, up in mid-scroll, down again.
    static let turns: [(Double, Double)] = [(100, 0), (100, 0.08), (-100, 0.16), (-100, 0.24), (100, 0.6)]
    /// One real push of a wheel that spins freely (an MX Master over Bluetooth, macOS 27.3):
    /// ms and macOS's points of every event, made px as Scrollio does at Speed 6.
    private static let realTurns: [(Int, Int)] = [
        (0, 1), (8, 14), (15, 62), (23, 84), (38, 106), (46, 122), (54, 132), (61, 138), (75, 299), (83, 155), (90,
        160), (99, 163), (107, 163), (115, 163), (122, 160), (130, 163), (138, 163), (148, 163), (156, 163), (167,
        326), (175, 163), (182, 163), (189, 163), (197, 163), (204, 163), (212, 163), (221, 161), (229, 163), (241,
        326), (250, 163), (257, 161), (263, 163), (271, 161), (280, 163), (289, 160), (300, 324), (308, 161), (315,
        163), (323, 161), (331, 163), (338, 163), (346, 163), (354, 163), (362, 161), (371, 163), (383, 323), (390,
        161), (398, 161), (405, 163), (413, 161), (421, 163), (429, 161), (438, 163), (446, 160), (459, 323), (466,
        161), (473, 163), (480, 161), (488, 163), (496, 161), (504, 163), (512, 161), (520, 163), (533, 322), (540,
        161), (548, 161), (556, 163), (563, 161), (571, 161), (579, 161), (587, 163), (595, 160), (608, 323), (616,
        161), (623, 160), (631, 163), (638, 161), (646, 160), (654, 161), (662, 161), (671, 161), (683, 322), (690,
        161), (698, 161), (707, 160), (715, 160), (722, 160), (730, 160), (738, 160), (745, 160), (754, 160), (762,
        160), (775, 322), (782, 161), (790, 161), (797, 161), (804, 161), (812, 161), (820, 161), (829, 161), (837,
        161), (849, 322), (855, 161), (863, 161), (870, 161), (878, 161), (885, 161), (893, 161), (908, 319), (923,
        322), (931, 158), (938, 161), (945, 158), (958, 161), (961, 161), (975, 318), (983, 161), (990, 161), (998,
        160), (1005, 161), (1013, 161), (1020, 161), (1028, 158), (1036, 160), (1044, 158), (1058, 318), (1066, 161),
        (1073, 158), (1082, 160), (1088, 161), (1096, 158), (1103, 161), (1111, 158), (1119, 158), (1133, 306), (1141,
        147), (1149, 145)
    ]
    static let realSpin: [(Double, Double)] = realTurns.map { turn in
        let distance: Double = max(33.6, Double(turn.1)) * 6
        return (distance, Double(turn.0) / 1_000)
    }
    static let all = named + [("a free spin", spin), ("a real free spin", realSpin), ("turns back", turns)]
}

// MARK: - The glide's law

final class TrackpadGlideTests: XCTestCase {

    func testTheLaw() {
        XCTAssertEqual(TrackpadGlide.distance(speed: 4_000), 1_000, accuracy: 1e-9)
        XCTAssertEqual(TrackpadGlide.duration(speed: 4_000), 1, accuracy: 1e-9)
        XCTAssertEqual(TrackpadGlide.distance(speed: 500), 62.5, accuracy: 1e-9)
        XCTAssertEqual(TrackpadGlide.duration(speed: 500), 0.5, accuracy: 1e-9)
        for speed in [120.0, 900, 2_600, 9_000] {
            XCTAssertEqual(TrackpadGlide.speed(distance: TrackpadGlide.distance(speed: speed)), speed, accuracy: 1e-6)
            let end = TrackpadGlide.duration(speed: speed)
            XCTAssertEqual(TrackpadGlide.position(speed: speed, after: end), TrackpadGlide.distance(speed: speed), accuracy: 1e-6)
            XCTAssertEqual(TrackpadGlide.speed(from: speed, after: 0), speed, accuracy: 1e-6)
            XCTAssertEqual(TrackpadGlide.speed(from: speed, after: end), 0, accuracy: 1e-6)
            // The position's slope is the speed.
            let slope = (TrackpadGlide.position(speed: speed, after: 0.1001) - TrackpadGlide.position(speed: speed, after: 0.0999)) / 0.0002
            XCTAssertEqual(slope, TrackpadGlide.speed(from: speed, after: 0.1), accuracy: speed * 0.001)
        }
        for value in [TrackpadGlide.distance(speed: 0), TrackpadGlide.speed(distance: 0), TrackpadGlide.duration(speed: 0),
                      TrackpadGlide.position(speed: 0, after: 1), TrackpadGlide.speed(from: 0, after: 1), TrackpadGlide.steadySpeed(distance: 0, touch: 1)] {
            XCTAssertEqual(value, 0)
        }
    }

    func testTheSteadySpeedCoversTheDistanceWithItsGlide() {
        for distance in [3.0, 100, 850, 12_000] {
            for touch in [0, 0.05, 0.15] {
                let speed = TrackpadGlide.steadySpeed(distance: distance, touch: touch)
                XCTAssertEqual(speed * touch + TrackpadGlide.distance(speed: speed), distance, accuracy: 0.01, "\(distance) px, \(touch) s")
            }
        }
    }
}

// MARK: - The gestures

final class TrackpadGestureTests: XCTestCase {

    /// `offset`: when the first click comes (s), so between which two frames.
    private func run(_ wheel: [(Double, Double)], hz: Double, offset: Double = 0) -> GestureRig {
        let rig = GestureRig(hz: hz)
        for (distance, time) in wheel { rig.wheel(distance, at: time + offset) }
        rig.finish(from: offset + (wheel.last?.1 ?? 0))
        return rig
    }

    /// Both kinds of app stop where the wheel asked the page to: the browser that adds up the
    /// events, and the AppKit app that glides by itself from the touch's speed.
    func testBothKindsOfAppStopWhereTheWheelAskedThemTo() {
        for hz in [60.0, 75, 120, 144] {
            for (name, wheel) in Wheel.named {
                // (A click used to go up to 8% too far at 60 Hz, by where it fell between two
                // frames: the touch was planned to the moment, and let go a frame later.)
                for part in [0, 0.3, 0.6, 0.9] {
                    let rig = run(wheel, hz: hz, offset: part / hz)
                    let asked = wheel.reduce(0) { $0 + $1.0 }
                    let accuracy = 3 + asked * (hz < 100 ? 0.05 : 0.03)
                    XCTAssertEqual(rig.web, asked, accuracy: accuracy, "\(name) at \(Int(hz)) Hz, a browser")
                    XCTAssertEqual(rig.native.position, asked, accuracy: accuracy, "\(name) at \(Int(hz)) Hz, an AppKit app")
                    XCTAssertFalse(rig.isRunning, name)
                    XCTAssertFalse(rig.gesture.isOpen, name)
                }
            }
        }
    }

    /// The events are whole gestures, each with a time of its own that is later than the one
    /// before it, however irregular the display's callback is; the events that open or close
    /// nothing move the page, those that close something do not.
    func testTheEventsAreWholeGestures() {
        let late: [(String, (Int) -> Double)] = [
            ("on time", { _ in 0 }),
            ("jitter", { Double(($0 * 7919) % 11) * 0.0007 }),
            ("a stall", { $0 % 23 == 9 ? 0.12 : 0 }),
        ]
        for hz in [60.0, 120] {
            for (name, wheel) in Wheel.all {
                for (kind, lateness) in late {
                    let rig = GestureRig(hz: hz)
                    rig.lateness = lateness
                    for (distance, time) in wheel { rig.wheel(distance, at: time) }
                    rig.finish(from: wheel.last?.1 ?? 0)
                    let label = "\(name) at \(Int(hz)) Hz, \(kind)"
                    XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), label)
                    let times = rig.frames.compactMap(\.frame.timestamp)
                    XCTAssertTrue(zip(times.dropFirst(), times).allSatisfy { $0 >= $1 + TrackpadGesture.leastStampStep }, "\(label): the times go forward")
                    for (item, phase) in zip(rig.frames, rig.names) {
                        XCTAssertTrue(item.frame.isTrackpadStyle, label)
                        XCTAssertTrue(item.frame.scrollPhase == 0 || item.frame.momentumPhase == 0, "\(label): never both phases")
                        let closes = ["ended", "momentumEnded", "mayBegin", "cancelled"].contains(phase)
                        XCTAssertEqual(item.frame.y == 0, closes, "\(label): \(phase) \(item.frame.y)")
                    }
                }
            }
        }
    }

    /// One click: one touch of a few frames, let go 50 to 80 ms after the click, and one glide.
    func testOneClickIsOneTouchAndItsGlide() throws {
        for hz in [60.0, 120] {
            let rig = run(Wheel.row(1, every: 1), hz: hz)
            XCTAssertEqual(rig.count("began"), 1)
            XCTAssertEqual(rig.count("momentumBegan"), 1)
            XCTAssertGreaterThanOrEqual(rig.count("changed"), 2, "an app needs a few events to read a speed")
            let ended = try XCTUnwrap(zip(rig.names, rig.frames).first { $0.0 == "ended" }).1.at
            XCTAssertGreaterThanOrEqual(ended, 0.05 - 1e-9)
            XCTAssertLessThanOrEqual(ended, 0.085)
            XCTAssertLessThan(try XCTUnwrap(rig.frames.last).at, 1, "and over within a second")
        }
    }

    /// A wheel that is turned evenly moves the page evenly: no stop and no jump between two
    /// clicks. (Each frame against the wheel's own speed, from the third click on.)
    func testAWheelTurnedEvenlyMovesThePageEvenly() {
        for interval in [0.04, 0.06, 0.1] {
            let count = Int(1.2 / interval)
            let rig = run(Wheel.row(count, every: interval), hz: 120)
            let moving = rig.frames.filter { $0.at > interval * 3 && $0.at < interval * Double(count - 1) && $0.frame.y != 0 }
            let steps = moving.map(\.frame.y)
            let even = 100 / interval / 120
            XCTAssertGreaterThan(steps.min() ?? 0, even * 0.45, "clicks \(Int(interval * 1000)) ms apart: \(steps)")
            XCTAssertLessThan(steps.max() ?? .infinity, even * 1.8, "clicks \(Int(interval * 1000)) ms apart: \(steps)")
        }
    }

    /// A touch does not last as long as the wheel turns: a page at its end would be held
    /// stretched, and pulled further, for all that time. It lets go after `longestTouch`.
    func testATouchLetsGoWhileTheWheelStillTurns() {
        for wheel in [Wheel.row(60, every: 0.04, 160), Wheel.spin, Wheel.realSpin] {
            for hz in [60.0, 120] {
                let rig = run(wheel, hz: hz)
                XCTAssertEqual(rig.count("ended"), 1, "it lets go once")
                var touch = 0.0, furthest = 0.0
                for (name, item) in zip(rig.names, rig.frames) {
                    if name == "began" { touch = 0 }
                    if name == "began" || name == "changed" { touch += item.frame.y }
                    furthest = max(furthest, touch)
                }
                XCTAssertLessThan(furthest, TrackpadGesture.longestTouch.any + TrackpadGesture.topSpeed / hz + 1, "at \(Int(hz)) Hz")
            }
        }
    }

    /// One push of the wheel is one touch and one glide for the app, however long the wheel
    /// turns on: every "began" at a page's end is another bounce. (A wheel that spun for seven
    /// seconds at the top of a list bounced it 26 times.) A click after a pause, and the wheel
    /// turned back, are a push each.
    /// (A push that is still short takes hold again by a touch: the next test.)
    func testOnePushOfTheWheelIsOneTouch() {
        let flick = Wheel.row(6, every: 0.03, 211.7)
        func later(_ wheel: [(Double, Double)], _ time: Double, _ sign: Double = 1) -> [(Double, Double)] { return wheel.map { ($0.0 * sign, $0.1 + time) } }
        let cases: [(String, [(Double, Double)], Int)] = [
            ("a real free spin", Wheel.realSpin, 1), ("a free spin", Wheel.spin, 1),
            ("clicks 20 ms apart", Wheel.row(120, every: 0.02, 211.7), 1),
            ("two spins, 0.3 s between", Wheel.realSpin + later(Wheel.realSpin, 1.45), 2),
            ("three flicks, 0.25 s between", flick + later(flick, 0.4) + later(flick, 0.8), 3),
            ("a spin up, one down, one up", Wheel.realSpin + later(Wheel.realSpin, 1.2, -1) + later(Wheel.realSpin, 2.4), 3),
        ]
        for hz in [60.0, 120, 144] {
            for (name, wheel, pushes) in cases {
                for offset in [0, 0.0021, 0.0057] {
                    let rig = run(wheel, hz: hz, offset: offset)
                    XCTAssertEqual(rig.count("began"), pushes, "\(name) at \(Int(hz)) Hz, \(offset)")
                    XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), "\(name) at \(Int(hz)) Hz")
                }
            }
        }
    }

    /// The first click of a push lets go before a second one that is more than 50 ms away, and
    /// the page then has hardly moved: that push is not over for the app. A few clicks by hand
    /// stay touches, or a page's end would not give way to them.
    func testAShortPushStaysInTouches() {
        for hz in [60.0, 120, 144] {
            for interval in stride(from: 0.04, to: 0.11, by: 0.005) {
                for offset in [0, 0.0021, 0.0057] {
                    let label = "\(Int(interval * 1_000)) ms apart at \(Int(hz)) Hz, \(offset)"
                    let few = run(Wheel.row(5, every: interval, 211.7), hz: hz, offset: offset)
                    XCTAssertEqual(few.count("plain"), 0, label)
                    XCTAssertLessThanOrEqual(few.count("began"), 2, label)
                    let many = run(Wheel.row(40, every: interval, 211.7), hz: hz, offset: offset)
                    XCTAssertLessThanOrEqual(many.count("began"), 2, label)
                    let way = zip(many.names, many.frames).prefix { $0.0 != "plain" }.reduce(0) { $0 + $1.1.frame.y }
                    XCTAssertGreaterThanOrEqual(way, TrackpadGesture.wayOfAFlick - 1, label)
                }
            }
        }
    }

    /// The wheel is pushed again while the plain part of the push before still runs, also when
    /// the display stalls meanwhile: that push begins with a touch.
    func testANewPushEndsThePlainPart() {
        let first = Wheel.row(20, every: 0.05, 211.7), spin = Wheel.row(60, every: 0.012, 211.7)
        let last = first.last?.1 ?? 0
        for hz in [60.0, 120] {
            for pause in [0.115, 0.13, 0.16] {
                for stalls in [false, true] {
                    let wheel = first + spin.map { ($0.0, $0.1 + last + pause) }
                    let rig = GestureRig(hz: hz)
                    if stalls { rig.stall = (last - 0.05, last + pause + 0.05) }
                    for (distance, time) in wheel { rig.wheel(distance, at: time) }
                    rig.finish(from: wheel.last?.1 ?? 0)
                    let label = "\(pause) s between at \(Int(hz)) Hz, stalls: \(stalls)"
                    let before = zip(rig.names, rig.frames).filter { $0.1.at < last - 0.05 }
                    let after = zip(rig.names, rig.frames).filter { $0.1.at >= last + pause }
                    XCTAssertEqual(before.last?.0, "plain", label)
                    let touch = after.drop { $0.0 != "began" }
                    XCTAssertLessThan(touch.first?.1.at ?? .infinity, last + pause + 0.1, label)
                    XCTAssertGreaterThan(touch.prefix { $0.0 != "plain" }.reduce(0) { $0 + $1.1.frame.y }, 1_000, label)
                    XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), label)
                }
            }
        }
    }

    /// A free wheel that runs down makes longer and longer intervals, and an uneven hand long
    /// and short ones: no pause, so no touch for each of them. (A page at its end bounced on
    /// for as long as the wheel turned.) An interval of more than 0.2 s is one in any case.
    func testAWheelThatRunsDownIsOnePush() {
        var runningDown: [(Double, Double)] = [], time = 0.0, interval = 0.008
        while interval < TrackpadGesture.pause.atMost {
            runningDown.append((211.7, time))
            interval *= 1.06
            time += interval
        }
        let uneven = (0..<40).map { (211.7, Double($0) * 0.1 + ($0 % 2 == 0 ? 0 : 0.03)) }
        // (Until it has gone a flick's way each of those clicks is still a touch.)
        let clicksOfAFlick = Int(TrackpadGesture.wayOfAFlick / 211.7) + 2
        for hz in [60.0, 120] {
            XCTAssertEqual(run(runningDown, hz: hz).count("began"), 1, "at \(Int(hz)) Hz")
            XCTAssertLessThanOrEqual(run(uneven, hz: hz).count("began"), clicksOfAFlick, "at \(Int(hz)) Hz")
            let later = run(runningDown + [(211.7, time - interval + 0.21)], hz: hz)
            XCTAssertEqual(later.count("began"), 2, "at \(Int(hz)) Hz")
        }
    }

    /// A click that comes just after the touch let go: the page takes it up at once. It used to
    /// slow down for as long as the next touch may last, and then speeded up, up to 190 ms
    /// after the wheel had stopped.
    func testALateClickDoesNotSpeedThePageUpAfterTheWheelStopped() {
        for hz in [60.0, 120, 144] {
            for count in [3, 5] {
                for every in [0.02, 0.05, 0.065] {
                    for late in stride(from: 0.06, to: 0.111, by: 0.01) {
                        let last = Double(count - 1) * every + late
                        let rig = run(Wheel.row(count, every: every, 211.7) + [(211.7, last)], hz: hz)
                        let steps = rig.frames.filter { $0.at > last + 0.1 }.map(\.frame.y).filter { $0 > 0 }
                        var least = Double.infinity, gain = 0.0
                        for step in steps { least = min(least, step); gain = max(gain, step - least) }
                        XCTAssertLessThan(gain * hz, 300, "\(count) clicks \(every) s apart, one \(late) s later, at \(Int(hz)) Hz")
                    }
                }
            }
        }
    }

    /// The wheel turns back and the pointer is elsewhere before the next frame: the old place
    /// is stopped, and the new way begins with a touch where the pointer is.
    func testLeavingThePlaceJustAfterTheWheelTurnedBack() {
        for moveAt in [0.05, 0.3] {
            let rig = GestureRig(hz: 120)
            for (distance, time) in Wheel.row(5, every: 0.01, 200) { rig.wheel(distance, at: time) }
            rig.run(until: moveAt)
            let state = rig.gesture.state, count = rig.frames.count
            rig.wheel(-100, at: moveAt)
            rig.gesture.leavePlace { rig.take($0, at: rig.start + moveAt) }
            XCTAssertEqual(Array(rig.names.dropFirst(count)), [state == .touch ? "ended" : "momentumEnded", "mayBegin", "cancelled"])
            XCTAssertFalse(rig.native.isGliding)
            rig.finish(from: moveAt)
            XCTAssertNil(TrackpadGestureGrammar.broken(rig.names))
            XCTAssertEqual(rig.count("began"), 2)
            XCTAssertEqual(rig.count("plain"), 0)
            XCTAssertEqual(rig.frames.dropFirst(count).reduce(0) { $0 + $1.frame.y }, -100, accuracy: 6)
        }
    }

    /// A wheel that turns evenly for long moves the page evenly in the plain part: it does not
    /// let go and take hold in turns, as it had to when each hold was a touch.
    func testThePlainPartIsEven() throws {
        for hz in [60.0, 120] {
            for interval in [0.0077, 0.02, 0.04] {
                let count = Int(3 / interval)
                let rig = run(Wheel.row(count, every: interval, 211.7), hz: hz)
                let steps = zip(rig.names, rig.frames).filter { $0 == "plain" && $1.at > 1 && $1.at < Double(count - 1) * interval }.map(\.1.frame.y)
                XCTAssertGreaterThan(steps.count, Int(1.8 * hz), "\(interval) s apart at \(Int(hz)) Hz")
                let least = steps.min() ?? 0, most = steps.max() ?? .infinity
                XCTAssertGreaterThan(least, 0.88 * most - 2, "\(interval) s apart at \(Int(hz)) Hz: \(least) to \(most) px a frame")
            }
        }
    }

    /// A touch within 0.25 s of the events before it says "may begin" first, or AppKit reads its
    /// speed on from them and glides too short or too far; one after a rest does not.
    func testATouchSoonAfterAnotherBeginsAnew() {
        let flick = Wheel.row(5, every: 0.02, 211.7)
        for (gap, soon) in [(0.13, true), (0.2, true), (3.0, false)] {
            let rig = run(flick + flick.map { ($0.0, $0.1 + 0.08 + gap) }, hz: 120)
            XCTAssertEqual(rig.count("began"), 2)
            XCTAssertEqual(rig.count("mayBegin"), soon ? 1 : 0, "\(gap) s between")
        }
        let turned = run(Wheel.realSpin + flick.map { (-$0.0, $0.1 + 1.2) }, hz: 120)
        XCTAssertEqual(turned.count("mayBegin"), 1)
    }

    /// Where the plain events take over from the glide the page neither jumps nor stops, in
    /// both kinds of app, and they glide out by themselves.
    func testThePlainPartGoesOnAtTheSameSpeed() throws {
        for hz in [60.0, 120] {
            for (name, wheel) in [("a real free spin", Wheel.realSpin), ("clicks 40 ms apart", Wheel.row(50, every: 0.04, 160))] {
                let rig = run(wheel, hz: hz), names = rig.names
                let from = try XCTUnwrap(names.firstIndex(of: "plain"), name)
                let glide = try XCTUnwrap(names[..<from].lastIndex { $0 == "momentumChanged" || $0 == "momentumBegan" }, name)
                let before = rig.frames[glide].frame.y, first = rig.frames[from].frame.y
                XCTAssertGreaterThanOrEqual(first, before * 0.9, "\(name) at \(Int(hz)) Hz")
                XCTAssertLessThan(first, before * 1.35, "\(name) at \(Int(hz)) Hz")
                // The glide begins at the speed of the touch: the app had time to read it.
                let lift = try XCTUnwrap(names.firstIndex(of: "momentumBegan"), name)
                XCTAssertGreaterThan(rig.frames[lift].frame.y, 0.8 * rig.frames[lift - 2].frame.y, "\(name) at \(Int(hz)) Hz")
                let steps = rig.frames[from...].map(\.frame.y), peak = steps.max() ?? 0
                for (a, b) in zip(steps, steps.dropFirst()) { XCTAssertGreaterThan(b, a - 0.2 * peak - 1, "\(name): it slows down frame by frame") }
                XCTAssertLessThan(steps.last ?? 99, 3, "\(name): it glides out")
                XCTAssertEqual(rig.native.position, rig.web, accuracy: 0.02 * rig.web + 6, name)
            }
        }
    }

    /// The wheel stops just after the touch let go under it: the scroll glides out in one go.
    /// (A second small touch used to go out 0.2 to 0.4 s after the last click, a nudge at the
    /// end of one scroll in eight.) What is let be for it is one click at most, and a tenth of
    /// the way.
    func testNoNudgeAfterTheWheelStopped() {
        for hz in [60.0, 120] {
            for distance in [100.0, 201.6] {
                for interval in [0.019, 0.033, 0.047, 0.1] {
                    for count in stride(from: 3, through: 40, by: 1) {
                        let label = "\(count) clicks of \(distance), \(interval) s apart, at \(Int(hz)) Hz"
                        let rig = run(Wheel.row(count, every: interval, distance), hz: hz)
                        let last = Double(count - 1) * interval
                        for (name, frame) in zip(rig.names, rig.frames) where name.hasPrefix("began") {
                            XCTAssertLessThan(frame.at, last + 0.17, label)
                        }
                        // Without phases it would be the same nudge.
                        let late = rig.frames.filter { $0.at > last + 0.17 && $0.frame.y != 0 }.map(\.frame.y)
                        for (a, b) in zip(late, late.dropFirst()) { XCTAssertLessThan(b, 1.15 * a + 3, label) }
                        // (Beyond this speed the page is slower than the wheel: `topSpeed`.)
                        guard distance / interval < 9_000 else { continue }
                        let asked = Double(count) * distance
                        XCTAssertEqual(rig.web, asked, accuracy: min(distance, 0.1 * asked) + max(6, 0.02 * asked), label)
                    }
                }
            }
        }
    }

    /// A free spin asks for more than any trackpad gives: the page never moves faster than
    /// `topSpeed`, and once the wheel stands still what is left is the glide of a hard flick
    /// at the most.
    func testAFreeSpinIsBounded() {
        for hz in [60.0, 120] {
            let rig = run(Wheel.spin, hz: hz)
            XCTAssertLessThanOrEqual(rig.frames.map(\.frame.y).max() ?? .infinity, TrackpadGesture.topSpeed / hz * 1.25 + 1)
            let atTheEnd = rig.frames.filter { $0.at <= 1.5 }.reduce(0) { $0 + $1.frame.y }
            let most = TrackpadGesture.leadShare * (TrackpadGlide.distance(speed: TrackpadGesture.topSpeed) + TrackpadGesture.topSpeed * TrackpadGesture.longestLiftDelay)
            XCTAssertLessThanOrEqual(rig.web - atTheEnd, most)
            XCTAssertGreaterThan(rig.web, 8_000)
        }
    }

    /// A click during the glide takes hold of the page at the speed it has: the page does not
    /// stop in between.
    func testAClickDuringTheGlideDoesNotStopThePage() throws {
        let rig = GestureRig(hz: 120)
        for (distance, time) in Wheel.row(6, every: 0.05) { rig.wheel(distance, at: time) }
        rig.run(until: 0.45)
        XCTAssertEqual(rig.gesture.state, .glide)
        let before = rig.frames.count
        let last = try XCTUnwrap(rig.frames.last).frame.y
        for (distance, time) in Wheel.row(6, every: 0.05) { rig.wheel(distance, at: 0.45 + time) }
        rig.run(until: 0.7)
        let after = rig.frames.dropFirst(before).filter { $0.frame.y != 0 }.map(\.frame.y)
        XCTAssertGreaterThan(after.count, 20)
        XCTAssertGreaterThanOrEqual(after.min() ?? 0, last * 0.8, "\(after)")
        rig.finish(from: 0.75)
        XCTAssertEqual(rig.web, 1_200, accuracy: 60)
        XCTAssertEqual(rig.native.position, 1_200, accuracy: 60)
    }

    /// One more click, however long after a fast scroll, never makes the way shorter than it
    /// was without it, and the page does not stand still for it. (The limit on what is still
    /// to go is a slow wheel's then: it used to cut the running glide off, by 1000 px of 4200.)
    func testOneMoreClickNeverShortensTheScroll() {
        for hz in [60.0, 120] {
            for (count, interval, distance) in [(40, 0.008, 211.7), (20, 0.012, 211.7), (20, 0.025, 211.7), (20, 0.016, 100.0), (40, 0.008, 33.6)] {
                let clicks = Wheel.row(count, every: interval, distance)
                let without = run(clicks, hz: hz).web
                for pause in stride(from: 0.06, through: 1.0, by: 0.04) {
                    let label = "\(count) clicks of \(distance), \(interval) s apart, one more after \(pause) s, at \(Int(hz)) Hz"
                    let rig = run(clicks + [(distance, clicks[count - 1].1 + pause)], hz: hz)
                    XCTAssertGreaterThan(rig.web, 0.99 * without - 6, label)
                    XCTAssertEqual(rig.native.position, rig.web, accuracy: 0.02 * rig.web + 6, label)
                    // Two frames that follow each other: the second never drops from fast to nothing.
                    let moves = rig.frames.filter { $0.frame.y != 0 }
                    for (a, b) in zip(moves, moves.dropFirst()) where a.frame.y * hz > 600 {
                        XCTAssertLessThan(b.at - a.at, 2.5 / hz, label)
                        XCTAssertGreaterThan(b.frame.y, 0.35 * a.frame.y, label)
                    }
                }
            }
        }
    }

    /// Frames that come late (a display link's first one, a display that stalls) take nothing
    /// of the way. (The touch used to let go before it had its speed: 27% short for one click
    /// whose first frame came 80 ms after it, half the way gone after a stall.)
    func testLateFramesTakeNothingOfTheWay() {
        for hz in [60.0, 120] {
            for length in [0.03, 0.05, 0.08, 0.1, 0.15, 0.25] {
                for distance in [100.0, 211.7] {
                    for (name, clicks, from) in [
                        ("one click, the first frame late", Wheel.row(1, every: 1, distance), 0.0),
                        ("one click, a stall", Wheel.row(1, every: 1, distance), 0.025),
                        ("ten clicks, a stall", Wheel.row(10, every: 0.04, distance), 0.2),
                        ("ten clicks, a stall after the last", Wheel.row(10, every: 0.04, distance), 0.37),
                        ("thirty small clicks, a stall", Wheel.row(30, every: 0.02, distance / 6), 0.2),
                    ] {
                        let rig = GestureRig(hz: hz)
                        rig.stall = (from, from + length)
                        for (y, time) in clicks { rig.wheel(y, at: time) }
                        rig.finish(from: clicks.last?.1 ?? 0)
                        let asked = clicks.reduce(0) { $0 + $1.0 }
                        let label = "\(name) of \(Int(length * 1_000)) ms, \(distance) px, at \(Int(hz)) Hz"
                        // One click is three frames of a 60 Hz display: there a late one costs more. So
                        // does a quarter of a second without any.
                        let share = clicks.count == 1 || length >= 0.25 ? 0.1 : 0.05
                        XCTAssertEqual(rig.web, asked, accuracy: share * asked + 4, label)
                        XCTAssertEqual(rig.native.position, rig.web, accuracy: 0.02 * asked + 3, label)
                        XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), label)
                    }
                }
            }
        }
    }

    /// The way people scroll a long page: one flick of the wheel after the other, the next one
    /// into the glide of the last. Every click counts. (The pause between two flicks was taken
    /// into the wheel's speed, and the first clicks of the next one were cut off: up to a sixth
    /// of the way was lost.)
    func testFlicksInARowCountInFull() {
        for hz in [60.0, 120] {
            for (count, interval, distance) in [(5, 0.04, 211.7), (10, 0.025, 211.7), (8, 0.016, 211.7), (10, 0.016, 100.0), (14, 0.012, 33.6)] {
                for pause in [0.12, 0.16, 0.2, 0.24, 0.3, 0.4, 0.6] {
                    var clicks: [(Double, Double)] = []
                    for _ in 0..<5 {
                        let from = clicks.isEmpty ? 0 : clicks[clicks.count - 1].1 + pause
                        clicks += Wheel.row(count, every: interval, distance).map { ($0.0, from + $0.1) }
                    }
                    let rig = run(clicks, hz: hz)
                    let asked = Double(clicks.count) * distance
                    let label = "5 flicks of \(count) clicks of \(distance), \(interval) s apart, \(pause) s between, at \(Int(hz)) Hz"
                    XCTAssertEqual(rig.web, asked, accuracy: 0.03 * asked + 6, label)
                    XCTAssertEqual(rig.native.position, rig.web, accuracy: 0.02 * asked + 6, label)
                }
            }
        }
    }

    /// The display stalls in a glide while the wheel turns: an app that glides by itself went
    /// on in that time, and the touch that takes hold begins where it is, not where the last
    /// frame was (that way was sent twice: 24% too far).
    func testAStallInAGlideIsNotSentTwice() {
        for hz in [60.0, 120] {
            for length in [0.06, 0.1, 0.25] {
                for from in stride(from: 0.2, through: 1.0, by: 0.02) {
                    let rig = GestureRig(hz: hz)
                    rig.stall = (from, from + length)
                    let clicks = Wheel.row(24, every: 0.025, 211.7)
                    for (y, time) in clicks { rig.wheel(y, at: time) }
                    rig.finish(from: 0.6)
                    let label = "a stall of \(length) s at \(from) s, at \(Int(hz)) Hz"
                    XCTAssertEqual(rig.web, 24 * 211.7, accuracy: 0.09 * 24 * 211.7, label)
                    XCTAssertEqual(rig.native.position, rig.web, accuracy: 0.07 * 24 * 211.7, label)
                }
            }
        }
    }

    /// A wheel that spun fast and goes on slowly does not play out a way it piled up: from the
    /// fast turning's end the page goes the glide of a hard flick and the slow clicks, no more.
    func testAFastSpinPilesUpNoMoreThanItsLead() {
        for hz in [60.0, 120] {
            let fast = Wheel.row(250, every: 0.008, 211.7)
            let slow = Wheel.row(40, every: 0.05, 33.6).map { ($0.0, 2.04 + $0.1) }
            let rig = run(fast + slow, hz: hz)
            let after = rig.frames.filter { $0.at > 2.05 }.reduce(0) { $0 + $1.frame.y }
            let most = TrackpadGesture.leadShare * (TrackpadGlide.distance(speed: TrackpadGesture.topSpeed) + TrackpadGesture.topSpeed * TrackpadGesture.shortestLiftDelay)
            XCTAssertLessThanOrEqual(after, most + 40 * 33.6, "at \(Int(hz)) Hz")
            XCTAssertGreaterThan(after, 40 * 33.6, "at \(Int(hz)) Hz")
        }
    }

    /// The window goes to a display with another rate in the middle of a scroll.
    func testAnotherDisplayRateInMidScroll() {
        for (first, second) in [(60.0, 120.0), (120.0, 60.0), (144.0, 60.0)] {
            for at in stride(from: 0.05, through: 1.0, by: 0.05) {
                let rig = GestureRig(hz: first)
                var changed = false
                for (y, time) in Wheel.row(10, every: 0.04) {
                    if !changed, time >= at { rig.run(until: at); rig.change(hz: second); changed = true }
                    rig.wheel(y, at: time)
                }
                if !changed { rig.run(until: at); rig.change(hz: second) }
                rig.finish(from: at)
                let label = "\(Int(first)) to \(Int(second)) Hz at \(at) s"
                XCTAssertEqual(rig.web, 1_000, accuracy: 60, label)
                XCTAssertEqual(rig.native.position, 1_000, accuracy: 70, label)
                XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), label)
            }
        }
    }

    /// The wheel turns back: the page turns with the next frame, nothing of the old way is
    /// caught up on, and both kinds of app go the click's own way back.
    func testTheWheelTurnsBack() throws {
        for hz in [60.0, 120] {
            for turnAt in [0.02, 0.05, 0.1, 0.2, 0.5, 1.2] {
                let rig = GestureRig(hz: hz)
                for (distance, time) in Wheel.row(3, every: 0.005, 200) { rig.wheel(distance, at: time) }
                rig.run(until: turnAt)
                var native = rig.native
                native.settle(at: rig.start + turnAt)
                let (web, page, count) = (rig.web, native.position, rig.frames.count)
                rig.wheel(-100, at: turnAt)
                rig.finish(from: turnAt)
                let label = "back after \(Int(turnAt * 1000)) ms at \(Int(hz)) Hz"
                XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), label)
                XCTAssertTrue(rig.frames.dropFirst(count).allSatisfy { $0.frame.y <= 0 }, "\(label): nothing goes the old way")
                XCTAssertEqual(rig.web - web, -100, accuracy: 12, label)
                // (An AppKit app glides on until the "began" of the next frame.)
                XCTAssertEqual(rig.native.position - page, -100, accuracy: 14 + 3_000 / hz, label)
            }
        }
    }

    /// A click after a scroll that ran out is a scroll of its own, also when nothing reset the
    /// gesture in between (a click that comes between the last frame and the stop it asks for).
    /// It went up to 268 px for a click of 100: the touch began with the old one's speed.
    func testAClickAfterAScrollThatRanOut() {
        for hz in [60.0, 120] {
            let rig = GestureRig(hz: hz)
            for (distance, time) in Wheel.row(3, every: 0.005, 200) { rig.wheel(distance, at: time) }
            rig.run(until: 1.6)
            XCTAssertEqual(rig.gesture.state, .idle)
            let web = rig.web
            rig.wheel(100, at: 1.6)
            rig.finish(from: 1.6)
            XCTAssertEqual(rig.web - web, 100, accuracy: 8, "at \(Int(hz)) Hz")
            XCTAssertNil(TrackpadGestureGrammar.broken(rig.names))
        }
    }

    /// A step of a few pixels has no glide: a touch, and "ended" once it has rested, so that
    /// an AppKit app reads no speed from it.
    func testAFewPixelsAreATouchThatRests() {
        for pixels in [1.0, 2, 3] {
            let rig = run([(pixels, 0)], hz: 120)
            XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), "\(pixels) px: \(rig.names)")
            XCTAssertEqual(rig.web, pixels, accuracy: 1, "\(rig.names)")
            XCTAssertEqual(rig.native.position, pixels, accuracy: 2)
        }
        // Less than a pixel: nothing is opened that would have to be closed.
        let nothing = run([(0.4, 0)], hz: 120)
        XCTAssertEqual(nothing.names, [])
        XCTAssertFalse(nothing.isRunning)
    }

    /// Closed from outside at every moment: what is open gets its end, then the tap that
    /// stops an app's own glide, and the page stands still.
    func testClosedFromOutsideAtAnyMoment() {
        for hz in [60.0, 120] {
            for (name, wheel) in Wheel.all {
                for stopAt in stride(from: 0.003, through: 1.6, by: 0.029) {
                    let rig = GestureRig(hz: hz)
                    for (distance, time) in wheel where time <= stopAt { rig.wheel(distance, at: time) }
                    rig.run(until: stopAt)
                    let wasOpen = rig.gesture.isOpen
                    let count = rig.frames.count
                    let stamp = rig.gesture.lastStamp
                    rig.gesture.close(stops: true, now: rig.start + stopAt) { rig.take($0, at: rig.start + stopAt) }
                    let label = "\(name) at \(Int(hz)) Hz, closed at \(Int(stopAt * 1000)) ms"
                    XCTAssertEqual(rig.frames.count - count, wasOpen ? 3 : 0, label)
                    if wasOpen {
                        XCTAssertEqual(Array(rig.names.suffix(2)), ["mayBegin", "cancelled"], label)
                        XCTAssertTrue(rig.frames.suffix(3).allSatisfy { $0.frame.y == 0 && $0.frame.x == 0 }, label)
                    }
                    XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), label)
                    XCTAssertEqual(rig.gesture.state, .idle, label)
                    XCTAssertGreaterThanOrEqual(rig.gesture.lastStamp, stamp, "\(label): the times never go back")
                    let page = rig.native.position
                    var later = rig.native
                    later.settle(at: rig.start + stopAt + 5)
                    // (After the gesture's own end an AppKit app may still have its last pixel to go.)
                    XCTAssertEqual(later.position, page, accuracy: wasOpen ? 0 : 2, "\(label): no glide goes on")
                }
            }
        }
    }

    /// The pointer went to another place of the app in mid-scroll: the gesture ends there, and
    /// the way that is left goes on at the new place.
    func testLeavingThePlaceGoesOnWithTheWayThatIsLeft() {
        for hz in [60.0, 120] {
            for moveAt in [0.03, 0.12, 0.2, 0.3] {
                let rig = GestureRig(hz: hz)
                for (distance, time) in Wheel.row(3, every: 0.01, 200) { rig.wheel(distance, at: time) }
                rig.run(until: moveAt)
                XCTAssertTrue(rig.gesture.isOpen)
                let count = rig.frames.count
                let ends = rig.gesture.state == .touch ? ["ended", "momentumBegan", "momentumEnded"] : ["momentumEnded"]
                rig.gesture.leavePlace { rig.take($0, at: rig.start + moveAt) }
                XCTAssertEqual(Array(rig.names.dropFirst(count)), ends)
                XCTAssertFalse(rig.native.isGliding, "the old place does not glide on by itself")
                XCTAssertFalse(rig.gesture.isOpen, "nothing is open at the old place")
                rig.gesture.leavePlace { _ in XCTFail("nothing is open: nothing to leave") }
                rig.wheel(100, at: moveAt)
                rig.finish(from: moveAt)
                let label = "after \(Int(moveAt * 1000)) ms at \(Int(hz)) Hz"
                XCTAssertNil(TrackpadGestureGrammar.broken(rig.names), label)
                // The same push goes on in plain events; a click after a pause is a touch of its own.
                let isNewPush = moveAt - 0.02 > TrackpadGesture.longestIntervalInATouch
                XCTAssertEqual(rig.names[count + ends.count], isNewPush ? "mayBegin" : "plain", label)
                XCTAssertEqual(rig.count("began"), isNewPush ? 2 : 1, label)
                XCTAssertEqual(rig.web, 700, accuracy: 70, label)
            }
        }
    }

    /// A device whose events carry both directions: sideways goes along, all of it.
    func testBothDirectionsAtOnce() {
        let rig = GestureRig(hz: 120)
        for index in 0..<4 { rig.wheel(120, x: -60, notch: 120, at: Double(index) * 0.05) }
        rig.finish(from: 0.15)
        XCTAssertNil(TrackpadGestureGrammar.broken(rig.names))
        XCTAssertEqual(rig.web, 480, accuracy: 20)
        XCTAssertEqual(rig.frames.reduce(0) { $0 + $1.frame.x }, -240, accuracy: 12)
    }

    /// The events' line deltas add up to a tenth of their pixels.
    func testTheLineDeltasAddUpToATenthOfThePixels() {
        for (name, wheel) in Wheel.all where name != "turns back" {
            let rig = run(wheel, hz: 120)
            XCTAssertEqual(rig.frames.reduce(0) { $0 + Double($1.frame.lineY) }, rig.web / 10, accuracy: 1, name)
            XCTAssertTrue(rig.frames.allSatisfy { abs(Double($0.frame.lineY) - $0.frame.y / 10) < 1 }, name)
        }
    }

    /// Numbers that are none, a clock that stands still or goes back, an interval of 0:
    /// nothing traps, and the times still go forward.
    func testInsaneNumbersDoNoHarm() {
        var gesture = TrackpadGesture()
        for bad in [Double.nan, .infinity, -.infinity, 0] {
            gesture.input(y: bad, x: 0, notch: 100, at: 10)
            XCTAssertEqual(gesture.state, .idle)
        }
        gesture.input(y: 100, x: .nan, notch: 100, at: 10)
        XCTAssertEqual(gesture.state, .idle)
        var names: [String] = [], stamps: [UInt64] = []
        let emit: (ScrollOutgoingFrame) -> Void = {
            names.append(TrackpadGestureGrammar.name($0))
            stamps.append($0.timestamp ?? 0)
        }
        gesture.input(y: 1e300, x: 1e300, notch: 1e300, at: 10)
        for interval in [0, -1, .nan, .infinity, 0.008, 1e9, 0.008, 0.008, 0.008, 0] {
            _ = gesture.frame(interval: interval, now: 10, emit: emit)
        }
        for now in [9.0, 0, -5, 10.05, 10.2, 10.1] { _ = gesture.frame(interval: 0.008, now: now, emit: emit) }
        gesture.close(stops: true, now: 3, emit: emit)
        XCTAssertNil(TrackpadGestureGrammar.broken(names), "\(names)")
        XCTAssertTrue(zip(stamps.dropFirst(), stamps).allSatisfy { $0 > $1 })
    }
}

// MARK: - The gestures through the poster

/// The same through `ScrollPoster`: what ends a scroll, and what one app after another gets.
final class TrackpadStyleScrollTests: XCTestCase {

    private let click = 33.6 * 6.3

    private func names(_ rig: ScrollClassicRig, for target: pid_t? = nil) -> [String] {
        return zip(rig.recorded, rig.targets).compactMap { item, pid in
            guard target == nil || pid == target else { return nil }
            return TrackpadGestureGrammar.name(item.frame)
        }
    }

    func testAClickRunsOutByItself() {
        let rig = ScrollClassicRig(duration: 3.69, trackpadStyle: true)
        rig.input(click, notch: click, at: 0, targetPID: 100)
        rig.run(until: 3)
        XCTAssertNil(TrackpadGestureGrammar.broken(names(rig)), "\(names(rig))")
        XCTAssertEqual(rig.postedY, click, accuracy: 0.05 * click + 3)
        XCTAssertEqual(rig.stops.count, 1)
        XCTAssertFalse(rig.poster.isGliding)
        XCTAssertEqual(rig.sessions.first?.trackpadStyle, true)
        XCTAssertEqual(rig.sessions.first?.touches, 1)
        XCTAssertFalse(names(rig).contains("mayBegin"), "a scroll that ran out needs no tap")
    }

    /// The Duration and Smooth change nothing: the glide is macOS's own.
    func testTheFeelChangesNothing() {
        let events: [[ScrollClassicRig.Recorded]] = [1.0, 3.69, 5.0].map { duration in
            let rig = ScrollClassicRig(duration: duration, trackpadStyle: true)
            for index in 0..<4 { rig.input(click, notch: click, at: Double(index) * 0.06) }
            rig.run(until: 4)
            return rig.recorded
        }
        XCTAssertEqual(events[0].map { $0.frame.y }, events[1].map { $0.frame.y })
        XCTAssertEqual(events[0].map { $0.frame.y }, events[2].map { $0.frame.y })
    }

    /// Every way a scroll is ended from outside, at every moment: the app has a whole gesture
    /// and the tap that stops its own glide, nothing follows, and the next scroll is a whole
    /// one too, with later times.
    func testEveryStopLeavesWholeGestures() {
        let reasons: [ScrollSystemLog.EndReason] = [.leftClick, .fingerOnTrackpad, .tapRestarted, .stopped]
        for (index, stopAt) in stride(from: 0.004, through: 0.9, by: 0.017).enumerated() {
            for (name, wheel) in Wheel.all {
                let rig = ScrollClassicRig(duration: 3.69, rate: index % 2 == 0 ? 60 : 120, trackpadStyle: true)
                for (distance, time) in wheel where time <= stopAt { rig.input(distance, notch: 100, at: time, targetPID: 100) }
                rig.run(until: stopAt)
                rig.poster.stop(reason: reasons[index % reasons.count])
                let label = "\(name), stopped at \(Int(stopAt * 1000)) ms"
                XCTAssertNil(TrackpadGestureGrammar.broken(names(rig)), label)
                XCTAssertFalse(rig.poster.isGliding, label)
                let count = rig.recorded.count
                rig.poster.stop()
                XCTAssertEqual(rig.recorded.count, count, "\(label): a second stop finds nothing to end")
                rig.input(100, notch: 100, at: stopAt + 0.05, targetPID: 100)
                rig.run(until: stopAt + 3)
                XCTAssertNil(TrackpadGestureGrammar.broken(names(rig)), "\(label), then a click")
                XCTAssertEqual(rig.recorded.dropFirst(count).reduce(0) { $0 + $1.frame.y }, 100, accuracy: 6, "\(label): nothing of the old scroll is left")
                let times = rig.recorded.compactMap(\.frame.timestamp)
                XCTAssertEqual(times.count, rig.recorded.count)
                XCTAssertTrue(zip(times.dropFirst(), times).allSatisfy { $0 > $1 }, "\(label): the times go forward")
            }
        }
    }

    /// A long spin through the poster: one scroll with one touch in the log, and nothing is
    /// left open at its end. (What a stop in the plain part sends to Chrome:
    /// `testAStopInThePlainPartOfASpin`.)
    func testALongSpinIsOneGestureAndEndsAsPlainScrolling() {
        let rig = ScrollClassicRig(duration: 3.69, rate: 120, trackpadStyle: true)
        for (distance, time) in Wheel.realSpin { rig.input(distance, notch: click, at: time, targetPID: 100) }
        rig.run(until: 5)
        XCTAssertEqual(rig.sessions.map(\.touches), [1])
        XCTAssertEqual(names(rig).filter { $0 == "began" }.count, 1)
        XCTAssertEqual(Array(names(rig).suffix(2)), ["plain", "plain"])
        XCTAssertNil(TrackpadGestureGrammar.broken(names(rig)))
    }

    /// A finger on the trackpad ends the wheel's glide: whole, and with the tap (an AppKit app
    /// would glide on by itself against the finger).
    func testAFingerOnTheTrackpadEndsTheGlide() {
        let rig = ScrollClassicRig(duration: 3.69, trackpadStyle: true)
        rig.input(click * 3, notch: click, at: 0)
        rig.run(until: 0.2)
        XCTAssertEqual(names(rig).last, "momentumChanged")
        XCTAssertTrue(ScrollCore.stopWheelGlide(forTrackpadScrollPhase: 1, poster: rig.poster))
        XCTAssertEqual(Array(names(rig).suffix(3)), ["momentumEnded", "mayBegin", "cancelled"])
        let count = rig.recorded.count
        rig.run(until: 2)
        XCTAssertEqual(rig.recorded.count, count, "nothing more is posted")
    }

    /// The wheel goes on over another app: the first one gets the end of its gesture and the
    /// tap, the other one a gesture of its own with nothing of the first one's way.
    func testAnotherAppGetsAGestureOfItsOwn() {
        for moveAt in [0.03, 0.06, 0.12, 0.25, 0.5] {
            let rig = ScrollClassicRig(duration: 3.69, trackpadStyle: true)
            for index in 0..<3 { rig.input(click, notch: click, at: Double(index) * 0.01, targetPID: 100) }
            rig.input(click, notch: click, at: moveAt, targetPID: 200)
            rig.run(until: 4)
            let label = "after \(Int(moveAt * 1000)) ms"
            XCTAssertNil(TrackpadGestureGrammar.broken(names(rig, for: 100)), label)
            XCTAssertNil(TrackpadGestureGrammar.broken(names(rig, for: 200)), label)
            XCTAssertEqual(names(rig, for: 100).last, "cancelled", label)
            XCTAssertEqual(names(rig, for: 200).last, "momentumEnded", label)
            let inTheOther = zip(rig.recorded, rig.targets).filter { $0.1 == 200 }.reduce(0) { $0 + $1.0.frame.y }
            XCTAssertEqual(inTheOther, click, accuracy: 0.05 * click + 3, label)
        }
    }

    /// The pointer moves within the app: near by the gesture goes on, farther away it ends at
    /// its own place (an app keeps a gesture where it began). The same push goes on without
    /// phases then, a new one with a touch.
    func testAnotherPlaceOfTheAppGetsAGestureOfItsOwn() {
        let near = Double(ScrollPoster.gesturePointerSlack) - 2, far = Double(ScrollPoster.gesturePointerSlack) + 2
        for (distance, second, gestures, plain) in [(near, 0.045, 1, false), (far, 0.045, 1, true), (near, 0.2, 2, false), (far, 0.2, 2, false)] {
            let rig = ScrollClassicRig(duration: 3.69, trackpadStyle: true)
            let from = CGPoint(x: 400, y: 300)
            rig.input(click, notch: click, at: 0, place: from, targetPID: 100)
            rig.input(click, notch: click, at: second, place: CGPoint(x: from.x + distance, y: from.y), targetPID: 100)
            rig.run(until: 3)
            XCTAssertEqual(names(rig).filter { $0 == "began" }.count, gestures, "\(distance) points away")
            XCTAssertEqual(names(rig).contains("plain"), plain, "\(distance) points away, \(second) s later")
            XCTAssertEqual(names(rig).filter { $0 == "mayBegin" }.count, gestures - 1)
            XCTAssertNil(TrackpadGestureGrammar.broken(names(rig)))
            XCTAssertEqual(rig.sessions.count, 1, "one scroll all the same")
            XCTAssertEqual(rig.postedY, 2 * click, accuracy: 45)
        }
    }

    /// A hand that spins the wheel moves the pointer: the spin stays one touch. (Every 30 points
    /// used to begin another, and each bounces a page that is at its end.)
    func testAPointerThatMovesDuringASpinMakesNoTouches() {
        for speed in [0.0, 100, 400, 2_000] {
            let rig = ScrollClassicRig(duration: 3.69, rate: 120, trackpadStyle: true)
            for (distance, time) in Wheel.realSpin {
                rig.input(distance, notch: click, at: time, place: CGPoint(x: 400 + speed * time, y: 300), targetPID: 100)
            }
            rig.run(until: 5)
            XCTAssertEqual(names(rig).filter { $0 == "began" }.count, 1, "\(speed) points a second")
            XCTAssertNil(TrackpadGestureGrammar.broken(names(rig)))
            XCTAssertGreaterThan(rig.postedY, 15_000)
        }
    }

    /// The switch goes on or off in mid-scroll: the scroll that runs is ended in its own form,
    /// and what follows is the next click's alone.
    func testTheSwitchInMidScroll() {
        for on in [true, false] {
            for switchAt in stride(from: 0.01, through: 0.6, by: 0.023) {
                var ended: [ScrollSystemLog.EndReason] = []
                ScrollSystemLog.sessionObserverForTests = { ended.append($1) }
                defer { ScrollSystemLog.sessionObserverForTests = nil }
                let rig = ScrollClassicRig(duration: 3.69, trackpadStyle: !on)
                for index in 0..<3 { rig.input(click, notch: click, at: Double(index) * 0.003, targetPID: 100) }
                rig.run(until: switchAt)
                rig.poster.changeFormForTests(simTrackpadEnabled: on)
                let count = rig.recorded.count
                rig.input(click, notch: click, at: switchAt, targetPID: 100)
                rig.run(until: 4)
                let label = "\(on ? "on" : "off") after \(Int(switchAt * 1000)) ms"
                XCTAssertEqual(ended, [.settingChanged, .glidedOut], label)
                let phased = zip(names(rig), rig.recorded).filter { $0.1.frame.scrollPhase != nil }.map(\.0)
                XCTAssertNil(TrackpadGestureGrammar.broken(phased), label)
                let after = rig.recorded.dropFirst(count)
                XCTAssertTrue(after.allSatisfy { ($0.frame.scrollPhase != nil) == on }, label)
                XCTAssertEqual(after.reduce(0) { $0 + $1.frame.y }, click, accuracy: 0.05 * click + 3, label)
            }
        }
    }
}
