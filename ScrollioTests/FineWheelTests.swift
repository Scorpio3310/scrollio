//
//  FineWheelTests.swift
//  ScrollioTests
//  A wheel in its high-resolution mode: how its counts become parts of a click and whole
//  clicks, that a click scrolls as far as one of an ordinary wheel, and what the scroll tap
//  does with such events. The events are built here, with a hardware record of the counts and
//  a sender, as macOS sends them; nothing is posted and no mouse is needed.
//

import XCTest
@testable import Scrollio_Debug

/// macOS's distance for each event of an ordinary wheel, event by event as Apple published it
/// (IOHIDFamily: IOHIDScrollAccelerator::accelerate), written down here a second time: what
/// `WheelAcceleration` has to come near without seeing those events.
private struct OrdinaryWheel {
    private var events: [(gap: Double, clicks: Double)] = []
    private var last = -Double.infinity

    /// Points for an event of `clicks` clicks at `time` (s).
    mutating func event(_ clicks: Double, at time: TimeInterval, scaling: Double) -> Double {
        let gap = (time - last) * 1000
        last = time
        if gap > 500 { events = [] }
        events.append((gap, clicks))
        if events.count > 9 { events.removeFirst() }
        var time = 0.0, sum = 0.0, count = 0.0
        for event in events.reversed() {
            sum += event.clicks
            count += 1
            if event.gap > 150 { time += 150; break }
            time += event.gap
            if time >= 500 { break }
        }
        let mean = min(150, max(1, time / count))
        var speed = max(1.0 / 65536, (2 * mean * mean - 955 * mean + 98369) / 65536 * (sum / count))
        if count > 2 { speed *= count.squareRoot() }
        let x = speed * 67 / 9
        let table: [(Double, Double)] = [(0, 0), (0.4423, 0.375), (4.3077, 16.5), (12, 95), (22.923, 139), (29.231, 148.5), (34.461, 150), (40, 150)]
        var steep = 0.0
        for index in 1..<table.count where x <= table[index].0 || index == table.count - 1 {
            let (from, to) = (table[index - 1], table[index])
            steep = from.1 + (to.1 - from.1) / (to.0 - from.0) * (x - from.0)
            break
        }
        return (x + scaling * (steep - x)) * 96 / 67
    }
}

final class FineWheelTests: XCTestCase {

    private let step = 33.6

    /// Where a wheel stands (clicks) after `time`: turned evenly, or in notches that each
    /// take `push` seconds and spring into place.
    private func position(_ time: Double, rate: Double, push: Double?) -> Double {
        guard let push else { return time * rate }
        let period = 1 / rate, click = (time / period).rounded(.down)
        return click + (1 - cos(.pi * min(1, (time - click * period) / min(push, period)))) / 2
    }

    /// The mean distance of a click (px at Speed 1) of an ordinary wheel and of the same turn
    /// in the high-resolution mode, both reported every 8 ms.
    private func distances(
        rate: Double, multiplier: Double, scaling: Double, push: Double?
    ) -> (ordinary: Double, fine: Double, whole: Double, clicks: Double) {
        let clicks = rate < 10 ? 8.0 : 24.0
        var fine = FineWheel(), ordinary = OrdinaryWheel()
        var ordinaryClicks = 0.0, counts = 0.0, sums = (ordinary: 0.0, fine: 0.0, whole: 0.0, clicks: 0.0)
        var time = 1.0
        while time < 1 + clicks / rate + 0.05 {
            let at = min(clicks, position(time - 1, rate: rate, push: push))
            let newClicks = (at + 0.5).rounded(.down) - ordinaryClicks
            if newClicks > 0 {
                ordinaryClicks += newClicks
                sums.ordinary += max(step, ordinary.event(newClicks, at: time, scaling: scaling))
            }
            let newCounts = (at * multiplier + 1e-6).rounded(.down) - counts
            if newCounts > 0 {
                counts += newCounts
                let turn = fine.turn(newCounts, multiplier: multiplier, scaling: scaling, at: time)
                sums.fine += turn.clicks * max(step, turn.points)
                sums.whole += Double(turn.whole)
                sums.clicks += turn.clicks
            }
            time += 0.008
        }
        return (sums.ordinary / clicks, sums.fine / clicks, sums.whole / clicks, sums.clicks / clicks)
    }

    // MARK: - One click scrolls as far

    /// The point of it all: a click is as long as without the mode, slow and fast, in notches
    /// and spun freely, with 8 and with 15 counts to a click, and at any "Scrolling speed".
    func testAClickScrollsAsFarAsOneOfAnOrdinaryWheel() {
        for multiplier in [15.0, 8.0] {
            for push in [0.05, nil] {
                func check(_ scaling: Double, _ rates: [Double], _ share: Double, line: UInt = #line) {
                    for rate in rates {
                        let click = distances(rate: rate, multiplier: multiplier, scaling: scaling, push: push)
                        XCTAssertEqual(click.fine, click.ordinary, accuracy: click.ordinary * share,
                                       "x\(multiplier), scaling \(scaling), \(rate) clicks/s, \(push == nil ? "free" : "notches")", line: line)
                        XCTAssertEqual(click.clicks, 1, accuracy: 0.001)
                        XCTAssertEqual(click.whole, 1, accuracy: 0.001)
                    }
                }
                // Slow turns: exactly the smallest step.
                check(WheelAcceleration.defaultScaling, [2, 4, 6, 8], 0.0001)
                check(1, [2, 4, 6, 8], 0.0001)
                check(0, [2, 4, 8, 12, 20], 0.0001)
                // Where macOS begins to accelerate, it does so within a few clicks: the page
                // follows a little earlier.
                check(WheelAcceleration.defaultScaling, [10, 12], 0.13)
                check(1, [10, 12], 0.40)
                // Quick turns.
                check(WheelAcceleration.defaultScaling, [15, 20, 30, 60, 125], 0.035)
                check(1, [15, 20, 30, 60, 125], 0.05)
                check(0, [30, 60, 125], 0.05)
                // Two clicks and more in a report.
                check(WheelAcceleration.defaultScaling, [250], 0.25)
            }
        }
    }

    /// What macOS makes of the counts itself: why they are never taken as they come.
    func testMacOSWouldMakeEachCountAClick() {
        var ordinary = OrdinaryWheel()
        var points = 0.0
        // One slow click: 15 counts, 4 ms apart.
        for count in 0..<15 {
            points += max(1, ordinary.event(1, at: 1 + Double(count) * 0.004, scaling: WheelAcceleration.defaultScaling))
        }
        XCTAssertGreaterThan(points, 10 * step)
    }

    func testAccelerationSwitchedOffIsALineAClick() {
        XCTAssertEqual(WheelAcceleration.points(interval: 20, clicks: 9, scaling: -1), 10)
    }

    // MARK: - Counts held back

    private func turns(_ counts: [Double], multiplier: Double = 15, every interval: Double = 0.01, wheel: inout FineWheel, from start: Double) -> [FineWheelTurn] {
        return counts.enumerated().map { index, count in
            wheel.turn(count, multiplier: multiplier, scaling: WheelAcceleration.defaultScaling, at: start + Double(index) * interval)
        }
    }

    private func clicks(_ turns: [FineWheelTurn]) -> Double { return turns.reduce(0) { $0 + $1.clicks } }
    private func whole(_ turns: [FineWheelTurn]) -> [Int] { return turns.map(\.whole).filter { $0 != 0 } }

    func testAWheelAtRestStartsWithTheSecondCount() {
        var wheel = FineWheel()
        XCTAssertEqual(turns([1, 1, 1], wheel: &wheel, from: 1).map { ($0.clicks * 15).rounded() }, [0, 2, 1])
        var coarse = FineWheel()
        XCTAssertEqual(turns([1], multiplier: 4, wheel: &coarse, from: 1).map(\.clicks), [0.25], "of four counts one is a turn")
    }

    /// A wheel that lies in its notch and trembles moves nothing.
    func testATremblingWheelMovesNothing() {
        var wheel = FineWheel()
        XCTAssertEqual(clicks(turns([1, -1, 1, -1, 1, -1, 1], wheel: &wheel, from: 1)), 0)
    }

    /// A notch springs over by a count and back: no step back, and ten slow clicks are ten.
    func testTheSpringOfANotch_neverTurnsThePageBack_andAddsNothing() {
        var wheel = FineWheel()
        var all: [FineWheelTurn] = []
        for click in 0..<10 {
            all += turns([Double](repeating: 1, count: 16) + [-1], every: 0.003, wheel: &wheel, from: 1 + Double(click) * 0.8)
        }
        XCTAssertFalse(all.contains { $0.clicks < 0 || $0.whole < 0 })
        XCTAssertEqual(clicks(all), 10, accuracy: 0.07)
        XCTAssertEqual(whole(all), [Int](repeating: 1, count: 10))
    }

    /// Pushed half way and let back: the page is where it was.
    func testPushedAndLetBack() {
        var wheel = FineWheel()
        let all = turns([Double](repeating: 1, count: 6) + [Double](repeating: -1, count: 6), wheel: &wheel, from: 1)
        XCTAssertEqual(clicks(all), 0, accuracy: 0.0001)
        XCTAssertEqual(whole(all), [])
    }

    /// Turned the other way after a rest: the page never starts against the hand.
    func testAfterARestThePageStartsTheWayTheWheelTurns() {
        var wheel = FineWheel()
        _ = turns([1, 1, 1, 1, 1, 1, -1, -1, -1], wheel: &wheel, from: 1)
        let after = turns([Double](repeating: 1, count: 8), wheel: &wheel, from: 2)
        XCTAssertFalse(after.contains { $0.clicks < 0 }, "\(after.map(\.clicks))")
        XCTAssertEqual(clicks(after) * 15, 5, accuracy: 0.0001, "three of them made up for what was held")
    }

    func testReset_forgetsWhatWasHeld() {
        var wheel = FineWheel()
        _ = turns([1], wheel: &wheel, from: 1)
        wheel.reset()
        XCTAssertEqual(turns([1, 1], wheel: &wheel, from: 1.01).map { ($0.clicks * 15).rounded() }, [0, 2])
    }

    // MARK: - Whole clicks

    /// At half its way, where an ordinary wheel's click falls; back again it takes as long.
    func testAWholeClickComesAtHalfItsWay() throws {
        var wheel = FineWheel()
        let forward = turns([Double](repeating: 1, count: 30), wheel: &wheel, from: 1)
        XCTAssertEqual(forward.firstIndex { $0.whole != 0 }, 7)
        XCTAssertEqual(whole(forward), [1, 1])
        let back = turns([Double](repeating: -1, count: 30), wheel: &wheel, from: 1.31)
        XCTAssertEqual(whole(back), [-1, -1])
    }

    func testSeveralClicksInOneReport() {
        var wheel = FineWheel()
        let all = turns([45, 45, 40], every: 0.008, wheel: &wheel, from: 1)
        XCTAssertEqual(whole(all).reduce(0, +), 9)
        XCTAssertEqual(clicks(all) * 15, 130, accuracy: 0.0001)
    }

    // MARK: - Pace

    func testThePaceIsThatOfTheLastClicks_andStartsAnewAfterARest() {
        var wheel = FineWheel()
        // 20 clicks a second: a count every 1/300 s.
        let quick = turns([Double](repeating: 1, count: 15 * 8), every: 1 / 300, wheel: &wheel, from: 1)
        XCTAssertEqual(quick.prefix(14).map(\.pace).max(), 0, "not known before the first whole click")
        XCTAssertEqual(quick.last?.pace ?? 0, 20, accuracy: 0.5)
        let after = turns([1, 1, 1], wheel: &wheel, from: 5)
        XCTAssertEqual(after.last?.pace, 0)
        XCTAssertEqual(after.last?.points, 0)
    }

    // MARK: - The poster's side of it

    /// Three counts are a fifth of a click: the speed they measure to would cut the way a
    /// quick turn still has to go. The wheel says its own speed instead.
    func testTheLeadCapFollowsTheWheelsOwnSpeed() {
        let turn = FineWheelTurn(clicks: 1.0 / 15, whole: 0, points: 80, pace: 60)
        let input = ScrollCore.posterInput(
            smoothedY: turn.clicks * 80, smoothedX: 0, step: step, speed: 2, dash: 1, sidewaysSpeed: 1, duration: 0.158, fine: turn
        )
        XCTAssertEqual(input.wheelSpeed ?? 0, 60 * 80 * 2, accuracy: 0.001)
        XCTAssertEqual(input.fineClicks, 1.0 / 15, accuracy: 0.0001)
        XCTAssertEqual(input.notch, step * 2, accuracy: 0.0001)

        func lead(_ input: ScrollPosterInput, wheelSpeed: Double?) -> Double {
            let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: ScrollDispatchContext())
            var input = input
            input.wheelSpeed = wheelSpeed
            for count in 0..<900 { poster.applyInputForTests(input, at: 1 + Double(count) / 900) }
            return poster.motionStateForTests.buffer.y
        }
        // Nothing moves here (no frame comes), so the whole way in is the lead, up to the cap.
        let horizon = max(ScrollLeadLimiter.minimumHorizon, ScrollLeadLimiter.horizonPerTimeConstant * ScrollMotion.timeConstant(forTransition: 0.158))
        XCTAssertEqual(lead(input, wheelSpeed: input.wheelSpeed), 60 * 80 * 2 * horizon, accuracy: 1)
        // An ordinary wheel's speed is measured as before.
        XCTAssertNil(ScrollCore.posterInput(smoothedY: 80, smoothedX: 0, step: step, speed: 2, dash: 1, sidewaysSpeed: 1, duration: 0.158).wheelSpeed)
    }

    /// All the way through the poster: what goes out for a turn of 24 clicks is as much, and
    /// ends as soon, as for the same turn of an ordinary wheel, at every feel.
    func testAWholeScrollGoesAsFarAndEndsAsSoon() {
        func posted(_ inputs: [(at: Double, input: ScrollPosterInput)]) -> (distance: Double, lastFrame: Double) {
            let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: ScrollDispatchContext())
            var distance = 0.0, lastFrame = 0.0, now = 1.0, next = 0
            poster.frameRecorderForTests = { frame in
                distance += frame.y
                lastFrame = now
            }
            while now < 12 {
                while next < inputs.count, inputs[next].at <= now {
                    poster.inputForTests(inputs[next].input, at: inputs[next].at)
                    next += 1
                }
                let request = poster.displayLinkFrameForTests(frameInterval: 1.0 / 120, now: now)
                if request != nil, next == inputs.count { break }
                now += 1.0 / 120
            }
            poster.stop()
            return (distance, lastFrame)
        }
        for duration in [1.5, 3.13, 3.69, 4.5] {
            let transition = OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)
            for rate in [3.0, 8, 20, 60] {
                var ordinary: [(at: Double, input: ScrollPosterInput)] = [], fine = ordinary
                var ordinaryWheel = OrdinaryWheel(), fineWheel = FineWheel()
                for count in 1...(24 * 15) {
                    let time = 1 + Double(count) / (rate * 15)
                    if count % 15 == 8 {
                        let points = max(step, ordinaryWheel.event(1, at: time, scaling: WheelAcceleration.defaultScaling))
                        ordinary.append((time, ScrollCore.posterInput(
                            smoothedY: points, smoothedX: 0, step: step, speed: 2.7, dash: 1, sidewaysSpeed: 1, duration: transition
                        )))
                    }
                    let turn = fineWheel.turn(1, multiplier: 15, scaling: WheelAcceleration.defaultScaling, at: time)
                    guard turn.clicks != 0 else { continue }
                    fine.append((time, ScrollCore.posterInput(
                        smoothedY: turn.clicks * max(step, turn.points), smoothedX: 0, step: step, speed: 2.7, dash: 1,
                        sidewaysSpeed: 1, duration: transition, fine: turn
                    )))
                }
                let was = posted(ordinary), now = posted(fine)
                XCTAssertGreaterThan(was.distance, 1000)
                XCTAssertEqual(now.distance, was.distance, accuracy: was.distance * 0.05, "Duration \(duration), \(rate) clicks/s")
                // The ordinary wheel's last click falls at half its way: the turn ends half a click
                // later, with less of it still to glide.
                XCTAssertGreaterThan(now.lastFrame, was.lastFrame - 0.05, "Duration \(duration), \(rate) clicks/s")
                XCTAssertLessThan(now.lastFrame, was.lastFrame + 0.5 / rate + 0.05, "Duration \(duration), \(rate) clicks/s")
            }
        }
    }

    func testTheScrollLineSaysHowFarSuchAWheelTurned() {
        var session = ScrollSystemLog.Session()
        session.inputs = 45
        XCTAssertFalse(ScrollSystemLog.message(for: session, ended: .glidedOut).contains("high-resolution"))
        session.fineClicks = 3.02
        XCTAssertTrue(ScrollSystemLog.message(for: session, ended: .glidedOut).hasSuffix("ended: glided out, high-resolution wheel: 3.0 clicks"))
    }
}

// MARK: - A slow turn

/// A wheel turned slowly in its high-resolution mode, all the way through the poster. Every
/// part of a click by itself is slower than the dead zone: its frames were dropped while the
/// position moved on, so a page at a low Speed hardly moved, or not at all.
final class FineWheelSlowTurnTests: XCTestCase {

    /// Speed and what a held key makes of it ("Scroll slower": 0.2).
    private static let gains: [(speed: Double, dash: Double)] = [(1, 1), (3, 1), (6.5, 0.2), (6.5, 1), (1, 0.2)]

    /// One click of an ordinary wheel, on a 60 Hz display.
    private func ordinaryClick(speed: Double, dash: Double, duration: Double, rate: Double = 60) -> ScrollClassicRig {
        let rig = ScrollClassicRig(duration: duration, rate: rate)
        rig.input(ScrollCore.posterInput(
            smoothedY: rig.step, smoothedX: 0, step: rig.step, speed: speed, dash: dash, sidewaysSpeed: 1, duration: rig.transition
        ), at: 0)
        rig.run(until: 6)
        return rig
    }

    /// The same click in 15 counts, `gap` seconds apart.
    private func fineClick(gap: Double, speed: Double, dash: Double, duration: Double, rate: Double = 60) -> ScrollClassicRig {
        let rig = ScrollClassicRig(duration: duration, rate: rate)
        var wheel = FineWheel()
        for count in 0..<15 {
            let turn = wheel.turn(1, multiplier: 15, scaling: WheelAcceleration.defaultScaling, at: 1 + Double(count) * gap)
            guard turn.clicks != 0 else { continue }
            rig.input(ScrollCore.posterInput(
                smoothedY: turn.clicks * max(rig.step, turn.points), smoothedX: 0, step: rig.step, speed: speed, dash: dash,
                sidewaysSpeed: 1, duration: rig.transition, fine: turn
            ), at: Double(count) * gap)
        }
        rig.run(until: 15 * gap + 6)
        return rig
    }

    /// Regression: 15 parts of a click, 120 ms apart, moved the page by 0 px of 34 at Speed 1,
    /// by 27 of 101 at Speed 3, and by nothing with Scroll slower held. They go as far as one
    /// click now, and no further than was asked for, however slowly they come: up to the half
    /// second after which a wheel counts as at rest.
    func testFifteenPartsOfAClickGoAsFarAsOneClick() throws {
        for duration in [2.0, 3.13, 3.69, 4.6] {
            for rate in [60.0, 120] {
                for (speed, dash) in Self.gains {
                    let ordinary = ordinaryClick(speed: speed, dash: dash, duration: duration, rate: rate).postedY
                    let asked = 33.6 * speed * dash
                    for gap in [0.03, 0.066, 0.12, 0.2, 0.26, 0.4] {
                        let label = "Duration \(duration), \(Int(rate)) Hz, Speed \(speed) x \(dash), \(gap) s apart"
                        let fine = fineClick(gap: gap, speed: speed, dash: dash, duration: duration, rate: rate)
                        XCTAssertGreaterThanOrEqual(fine.postedY, ordinary, label)
                        XCTAssertGreaterThanOrEqual(fine.postedY, asked * 0.92 - 2, label)
                        XCTAssertLessThanOrEqual(fine.postedY, asked, label)
                        XCTAssertTrue(fine.moving.allSatisfy { $0.frame.y >= 1 && $0.frame.y == $0.frame.y.rounded() }, "\(label): whole pixels")
                        XCTAssertEqual(fine.stops.count, 1, "\(label): one scroll, one line in the log")
                        XCTAssertEqual(try XCTUnwrap(fine.sessions.first).postedDistance, fine.postedY, label)
                    }
                }
            }
        }
    }

    /// A click that snaps over at once ends as one of an ordinary wheel does: the glide after
    /// the wheel stopped still leaves its last pixels, and the page does not creep.
    func testAQuickClickGlidesOutAsEver() {
        for duration in [2.0, 3.13, 3.69, 4.6] {
            for speed in [3.0, 6.5] {
                let label = "Duration \(duration), Speed \(speed)"
                let ordinary = ordinaryClick(speed: speed, dash: 1, duration: duration)
                let fine = fineClick(gap: 0.004, speed: speed, dash: 1, duration: duration)
                XCTAssertEqual(fine.postedY, ordinary.postedY, accuracy: 1, label)
                XCTAssertEqual(fine.lastMovement, ordinary.lastMovement, accuracy: 0.056 + 0.02, label)
                XCTAssertEqual(fine.stops.count, 1, label)
            }
        }
    }

    /// An ordinary wheel in the scroll after such a turn: nothing of it is left.
    func testTheNextScrollOfAnOrdinaryWheelIsAsItAlwaysWas() {
        let alone = ordinaryClick(speed: 1, dash: 1, duration: 3.69)
        let rig = fineClick(gap: 0.12, speed: 1, dash: 1, duration: 3.69)
        let before = rig.postedY, at = 15 * 0.12 + 7
        rig.input(ScrollCore.posterInput(
            smoothedY: rig.step, smoothedX: 0, step: rig.step, speed: 1, dash: 1, sidewaysSpeed: 1, duration: rig.transition
        ), at: at)
        rig.run(until: at + 6)
        XCTAssertEqual(rig.postedY - before, alone.postedY)
        XCTAssertEqual(rig.stops.count, 2)
    }
}

// MARK: - The scroll tap

final class FineWheelCallbackTests: XCTestCase {

    private var inputs: [ScrollPosterInput] = []
    private var savedScroll: OPTIONS_SCROLL_DEFAULT!
    private var savedAllowlist = false
    private var savedApplication: Application?
    private var savedCurrentApplication: Application?
    private var savedReader = FineWheelReader()
    private var record: ScrollHardwareRecord.Calls!

    private let mouse: UInt64 = 4_296_404_853
    private let other: UInt64 = 4_296_400_001
    /// The clock of the events built here (s).
    private var now = 1000.0

    private var scroll: OPTIONS_SCROLL_DEFAULT { return Options.shared.scroll }

    override func setUpWithError() throws {
        try super.setUpWithError()
        record = try XCTUnwrap(ScrollHardwareRecord.load().calls, "macOS has the functions an event's record is made with")
        savedScroll = Options.shared.scroll
        savedAllowlist = Options.shared.application.allowlist
        savedApplication = ScrollCore.shared.application
        savedCurrentApplication = ScrollCore.shared.currentApplication
        let scroll = OPTIONS_SCROLL_DEFAULT()
        scroll.smooth = true
        scroll.reverse = false
        scroll.smoothSimTrackpad = false
        Options.shared.scroll = scroll
        Options.shared.application.allowlist = false
        ScrollCore.shared.application = nil
        ScrollCore.shared.currentApplication = nil
        ScrollCore.shared.handover = ScrollHandover()
        ScrollCore.shared.toggleScroll = false
        ScrollCore.shared.blockSmooth = false
        ScrollCore.shared.dashAmplification = 1
        savedReader = ScrollCore.shared.fineWheel
        ScrollCore.shared.fineWheel = FineWheelReader()
        ScrollUtils.shared.treatAsRemoteForTests(sourcePID: nil)
        inputs = []
        ScrollCore.posterInputObserverForTests = { [unowned self] in self.inputs.append($0) }
        MouseEventGate.setFineWheels(.init(senders: [mouse: 15]))
    }

    override func tearDown() {
        MouseEventGate.setFineWheels(.init())
        ScrollCore.posterInputObserverForTests = nil
        ScrollCore.shared.fineWheel = savedReader
        ScrollCore.shared.handover = ScrollHandover()
        ScrollCore.shared.toggleScroll = false
        ScrollCore.shared.dashAmplification = 1
        ScrollCore.shared.application = savedApplication
        ScrollCore.shared.currentApplication = savedCurrentApplication
        Options.shared.scroll = savedScroll
        Options.shared.application.allowlist = savedAllowlist
        super.tearDown()
    }

    /// An event as macOS makes it for `counts` of the main wheel (and `sideways` of the thumb
    /// wheel): the counts in its record, and deltas that take each of them for a click.
    private func event(
        _ counts: Double, sideways: Double = 0, sender: UInt64? = nil, natural: Bool = false, shift: Bool = false, hasRecord: Bool = true
    ) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0))
        func write(_ turned: Double, _ line: CGEventField, _ point: CGEventField, _ fixed: CGEventField) {
            let lines = natural ? -turned * 4 : turned * 4
            event.setIntegerValueField(line, value: Int64(lines))
            event.setDoubleValueField(point, value: lines * 10)
            event.setDoubleValueField(fixed, value: lines)
        }
        // With Shift macOS puts the main wheel's deltas on the sideways axis.
        write(shift ? sideways : counts, .scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1)
        write(shift ? counts : sideways, .scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
        event.setIntegerValueField(.eventTargetUnixProcessID, value: 1)
        event.setIntegerValueField(FineWheelReader.invertedField, value: natural ? 1 : 0)
        event.setIntegerValueField(MouseEventGate.senderField, value: Int64(bitPattern: sender ?? mouse))
        event.flags = shift ? .maskShift : []
        if hasRecord {
            let made = try XCTUnwrap(record.createScroll(nil, mach_absolute_time(), sideways, counts, 0, 0))
            record.set(event, made)
            Unmanaged<AnyObject>.fromOpaque(made).release()
        } else {
            record.set(event, nil)
        }
        now += 0.004
        event.timestamp = UInt64(now * 1_000_000_000)
        return event
    }

    /// One slow click of an ordinary wheel.
    private func ordinaryClick(_ way: Double = 1) throws -> CGEvent {
        let event = try event(0, sender: other)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(way))
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: way)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: way / 10)
        return event
    }

    /// The scroll tap's answer; the events that go on.
    @discardableResult
    private func tap(_ events: [CGEvent]) -> [CGEvent] {
        return events.compactMap {
            ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .scrollWheel, $0, nil)?.takeUnretainedValue()
        }
    }

    /// The wheel rests (`FineWheel.restAfter`).
    private func rest() { now += 1 }

    /// The key "Zoom" and such a wheel: the counts of a click zoom as far as one slow click of
    /// an ordinary wheel, and nothing scrolls. (By the deltas each count would be a click or
    /// two.) With Natural scrolling and with Shift held as well.
    func testFifteenCountsWithZoomHeldZoomAsFarAsOneClick() throws {
        let world = PinchZoomControllerTests.World()
        PinchZoomController.setTestingShared(world.controller)
        ScrollCore.shared.zoomClock = { world.now }
        ScrollCore.shared.handleScrollAction(role: .zoom, isDown: true)
        defer {
            ScrollCore.shared.handleScrollAction(role: .zoom, isDown: false)
            ScrollCore.shared.settingsWereReplaced()   // no turn remembered
            ScrollCore.shared.zoomClock = { ScrollPoster.monotonicNow() }
            PinchZoomController.setTestingShared(nil)
        }
        XCTAssertTrue(tap([try ordinaryClick()]).isEmpty)
        world.run(frames: 60)
        let one = world.scale
        XCTAssertEqual(one, pow(2, 1.0 / 6), accuracy: 1e-9)

        for (natural, shift) in [(false, false), (true, false), (false, true)] {
            rest()
            world.posts = []
            for _ in 0..<15 {
                XCTAssertTrue(tap([try event(1, natural: natural, shift: shift)]).isEmpty)
                world.run(frames: 1)
            }
            world.run(frames: 60)
            XCTAssertEqual(world.scale, one, accuracy: 1e-9, "Natural scrolling: \(natural), Shift: \(shift)")
        }
        XCTAssertTrue(inputs.isEmpty, "nothing scrolls")
    }

    private func oneClick(_ way: Double = 1, natural: Bool = false, shift: Bool = false) throws -> [CGEvent] {
        return try (0..<15).map { _ in try event(way, natural: natural, shift: shift) }
    }

    private func lines(_ event: CGEvent) -> [Double] {
        return [Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1)), event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1),
                event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)]
    }

    // MARK: - Smoothed: parts of a click

    /// Fifteen counts scroll as far as one click of an ordinary wheel, whatever the feel, the
    /// held key and the direction; without the change they went fifteen clicks and more.
    func testFifteenCountsScrollAsFarAsOneClick() throws {
        for (speed, dash, reverse) in [(1.0, 1.0, false), (2.7, 1.0, false), (1.0, 5.0, true), (3.0, 0.2, true)] {
            for way in [1.0, -1.0] {
                Options.shared.scroll.speed = speed
                Options.shared.scroll.reverse = reverse
                ScrollCore.shared.dashAmplification = dash
                rest()
                inputs = []
                XCTAssertEqual(tap([try ordinaryClick(way)]).count, 0)
                let ordinary = try XCTUnwrap(inputs.first)
                XCTAssertNil(ordinary.wheelSpeed)

                rest()
                inputs = []
                XCTAssertEqual(tap(try oneClick(way)).count, 0, "nothing goes on by itself")
                XCTAssertEqual(inputs.count, 14, "the first count is held back")
                XCTAssertEqual(inputs.reduce(0) { $0 + $1.y }, ordinary.y, accuracy: 0.001, "speed \(speed), dash \(dash), reverse \(reverse), \(way)")
                XCTAssertEqual(inputs.reduce(0) { $0 + $1.fineClicks }, 1, accuracy: 0.001)
                XCTAssertEqual(inputs.last?.notch, ordinary.notch)
            }
        }
    }

    /// Regression: with "Smallest step" under a pixel a slow click asked for nothing. macOS
    /// gives a click of an ordinary wheel a point at least.
    func testWithASmallestStepUnderAPointAClickIsAPoint() throws {
        Options.shared.scroll.step = 0.01
        for speed in [1.0, 6.5] {
            Options.shared.scroll.speed = speed
            rest()
            inputs = []
            tap([try ordinaryClick()])
            let ordinary = try XCTUnwrap(inputs.first).y
            XCTAssertEqual(ordinary, speed, accuracy: 0.001)
            rest()
            inputs = []
            for _ in 0..<15 {
                now += 0.02
                tap([try event(1)])
            }
            XCTAssertEqual(inputs.reduce(0) { $0 + $1.y }, ordinary, accuracy: 0.01 * speed)
        }
    }

    /// Natural scrolling: the record says how the wheel turned, the deltas how the page goes.
    func testThePageGoesTheWayOfTheDeltas() throws {
        tap(try oneClick(1, natural: true))
        XCTAssertLessThan(inputs.reduce(0) { $0 + $1.y }, 0)
        XCTAssertEqual(abs(inputs.reduce(0) { $0 + $1.y }), scroll.step * scroll.speed, accuracy: 0.001)
    }

    /// An event too small for any delta still has its count, and its direction.
    func testAnEventWithoutDeltas() throws {
        for (counts, natural, way) in [(1.0, false, 1.0), (1.0, true, -1.0), (-1.0, false, -1.0), (-1.0, true, 1.0)] {
            rest()
            inputs = []
            let events = try (0..<3).map { _ -> CGEvent in
                let event = try event(counts, natural: natural)
                ScrollEvent.clearY(ScrollEvent(with: event))
                return event
            }
            tap(events)
            XCTAssertEqual(inputs.count, 2)
            XCTAssertEqual(inputs.reduce(0) { $0 + $1.y }, way * 0.2 * scroll.step * scroll.speed, accuracy: 0.001, "\(counts) \(natural)")
        }
    }

    /// "Scroll sideways" held: the poster turns the page sideways, by parts of a click as well.
    func testScrollSidewaysStaysFine() throws {
        ScrollCore.shared.toggleScroll = true
        XCTAssertEqual(tap(try oneClick()).count, 0)
        XCTAssertEqual(inputs.count, 14)
    }

    // MARK: - Everything else: whole clicks

    func testUnsmoothed_oneWholeClickGoesOnAndTheCountsAreSwallowed() throws {
        Options.shared.scroll.smooth = false
        let events = try oneClick()
        let on = tap(events)
        XCTAssertEqual(on.count, 1)
        XCTAssertTrue(on.first === events[7], "at half its way")
        XCTAssertEqual(lines(events[7]), [1, 1, 0.1], accuracy: 0.001)
        XCTAssertEqual(inputs.count, 0)
        // And back, turned round by "Reverse wheel direction".
        Options.shared.scroll.reverse = true
        rest()
        let back = tap(try oneClick(-1))
        XCTAssertEqual(back.map(lines), [[1, 1, 0.1]], accuracy: 0.001)
    }

    func testTrackpadStyle_getsOneOrdinaryClick() throws {
        try XCTSkipUnless(ScrollHardwareRecord.isTriedHere, "\"Trackpad-style scrolling\" sends nothing on this macOS")
        Options.shared.scroll.smoothSimTrackpad = true
        XCTAssertEqual(tap(try oneClick()).count, 0)
        XCTAssertEqual(inputs.map(\.y), [scroll.step * scroll.speed])
        XCTAssertNil(inputs.first?.wheelSpeed, "its pace is measured from the clicks, as ever")
    }

    /// Shift: macOS makes the main wheel's turn a sideways event. The page gets whole clicks,
    /// and the thumb wheel's settings stay out of it.
    func testShift_oneWholeClickSideways() throws {
        let events = try oneClick(1, shift: true)
        XCTAssertEqual(tap(events).count, 0)
        XCTAssertEqual(inputs.map(\.x), [scroll.step * scroll.speed])
        XCTAssertEqual(inputs.map(\.y), [0])
        Options.shared.scroll.smooth = false
        rest()
        let on = tap(try oneClick(1, shift: true))
        XCTAssertEqual(on.count, 1)
        XCTAssertEqual(on.first?.getIntegerValueField(.scrollWheelEventDeltaAxis2), 1)
        XCTAssertEqual(on.first?.getIntegerValueField(.scrollWheelEventDeltaAxis1), 0)
    }

    /// The poster takes nothing (here for a Step no scroll can work with): one ordinary click
    /// goes on, in the event's own direction, and never the deltas of the counts.
    func testThePosterRefuses_oneWholeClickGoesOn() throws {
        Options.shared.scroll.step = 1e308
        Options.shared.scroll.speed = 1e6
        Options.shared.scroll.reverse = true
        let on = tap(try oneClick())
        XCTAssertEqual(on.map(lines), [[-1, -1, -0.1]], accuracy: 0.001)
        XCTAssertEqual(inputs.count, 0)
    }

    /// A quick turn: whole clicks as long as macOS would make them.
    func testAWholeClickOfAQuickTurn() throws {
        Options.shared.scroll.smooth = false
        var on: [CGEvent] = []
        for _ in 0..<10 { on += tap([try event(8), try event(7)]) }
        let last = try XCTUnwrap(on.last)
        let points = last.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        XCTAssertGreaterThan(points, 60)
        XCTAssertEqual(last.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), points / 10, accuracy: 0.06)
        XCTAssertEqual(Double(last.getIntegerValueField(.scrollWheelEventDeltaAxis1)), points / 10, accuracy: 0.56)
    }

    // MARK: - What is not a turn of that wheel

    /// The thumb wheel of the same mouse: its record has no vertical count.
    func testTheThumbWheelIsLeftAlone() throws {
        tap([try event(0, sideways: 1)])
        let fine = inputs
        MouseEventGate.setFineWheels(.init())
        inputs = []
        tap([try event(0, sideways: 1)])
        XCTAssertEqual(fine.map(\.x), inputs.map(\.x))
        XCTAssertEqual(inputs.count, 1)
        XCTAssertNil(fine.first?.wheelSpeed)
    }

    /// Both wheels in one event: the main wheel's first count is held back, the other goes on.
    func testAHeldCountTakesNoOtherWheelWithIt() throws {
        tap([try event(1, sideways: 1)])
        XCTAssertEqual(inputs.map(\.y), [0])
        XCTAssertGreaterThan(inputs.first?.x ?? 0, 0)
        // The same where nothing is smoothed: the event goes on without the main wheel.
        Options.shared.scroll.smooth = false
        rest()
        let on = tap([try event(1, sideways: 1), try event(1, sideways: 1)])
        XCTAssertEqual(on.map(lines), [[0, 0, 0], [0, 0, 0]], accuracy: 0.001)
        XCTAssertTrue(on.allSatisfy { $0.getIntegerValueField(.scrollWheelEventDeltaAxis2) == 4 })
    }

    /// A held count is no scroll: the trackpad's glide goes on. The next one takes it over.
    func testAHeldCountEndsNothing() throws {
        _ = ScrollCore.shared.handover.trackpadEvent(scrollPhase: 0, momentumPhase: ScrollHandover.momentumBegan, hasDelta: true)
        XCTAssertEqual(tap([try event(1)]).count, 0)
        XCTAssertEqual(ScrollCore.shared.handover.state, .glide)
        tap([try event(1)])
        XCTAssertEqual(ScrollCore.shared.handover.state, .wheelTookOver(dropped: 0))
    }

    /// The "ended" of a trackpad's glide comes with the wheel's first counts in it, right
    /// before the wheel's own event: they count once.
    func testTheEndOfATrackpadGlideCarriesTheCounts_whichCountOnce() throws {
        let ended = try event(4)
        ended.setDoubleValueField(.scrollWheelEventMomentumPhase, value: ScrollHandover.momentumEnded)
        XCTAssertNil(MouseEventGate.fineMultiplier(ended))
        let on = tap([ended, try event(4)])
        XCTAssertEqual(on.map(lines), [[0, 0, 0]], accuracy: 0.001)
        XCTAssertEqual(inputs.reduce(0) { $0 + $1.fineClicks }, 4.0 / 15, accuracy: 0.001)
    }

    /// Nobody is in the mode: an event is taken as it always was, whatever its record says.
    func testWithoutSuchAMouse_nothingChanges() throws {
        MouseEventGate.setFineWheels(.init())
        tap([try event(1)])
        XCTAssertEqual(inputs.map(\.y), [max(scroll.step, 40) * scroll.speed])
        XCTAssertNil(inputs.first?.wheelSpeed)
        XCTAssertEqual(inputs.first?.fineClicks, 0)
        // And another mouse beside one that is.
        MouseEventGate.setFineWheels(.init(senders: [mouse: 15]))
        tap([try event(1, sender: other)])
        XCTAssertEqual(inputs.map(\.y), [max(scroll.step, 40) * scroll.speed, max(scroll.step, 40) * scroll.speed])
    }

    // MARK: - The record

    func testTheCountsOfAnEvent() throws {
        XCTAssertTrue(WheelCounts.isReadable)
        XCTAssertEqual(WheelCounts.read?(try event(7)), 7)
        XCTAssertEqual(WheelCounts.read?(try event(-128, sideways: 3)), -128)
        XCTAssertEqual(WheelCounts.read?(try event(0, sideways: 3)), 0)
        XCTAssertNil(WheelCounts.read?(try event(1, hasRecord: false)) ?? nil)
        XCTAssertNil(WheelCounts.makeReader(resolver: { _, name in
            name == "IOHIDEventGetFloatValue" ? nil : ScrollHardwareRecord.systemResolver("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", name)
        }), "a missing function: no reader, and the mode is never switched on")
    }

    /// No counts to read: a count for each event, never the race, and the word goes out once.
    func testEventsWithoutARecord() throws {
        let told = expectation(description: "told that the counts are missing")
        told.assertForOverFulfill = true
        ScrollCore.shared.fineWheel.unreadable = { told.fulfill() }
        tap(try (0..<2).map { _ in try event(1, hasRecord: false) } + [try event(1)])
        tap(try (0..<8).map { _ in try event(4, hasRecord: false) })
        XCTAssertEqual(inputs.reduce(0) { $0 + $1.fineClicks }, 11.0 / 15, accuracy: 0.001)
        XCTAssertEqual(tap([try event(0, sideways: 1, hasRecord: false)]).count, 0)
        XCTAssertGreaterThan(inputs.last?.x ?? 0, 0, "the thumb wheel's")
        wait(for: [told], timeout: 5)
    }

    func testScrollingSpeedIsReadWhenAskedFor_neverForAnEvent() throws {
        let saved = FineWheelReader.systemScaling
        defer { FineWheelReader.systemScaling = saved }
        XCTAssertNil(saved(), "nothing of the Mac's settings is read under XCTest")
        var reads = 0
        FineWheelReader.systemScaling = { reads += 1; return 1 }
        XCTAssertEqual(ScrollCore.shared.fineWheel.scaling, WheelAcceleration.defaultScaling)
        tap(try oneClick())
        XCTAssertEqual(reads, 0)
        ScrollCore.shared.fineWheel.readScaling()
        XCTAssertEqual(ScrollCore.shared.fineWheel.scaling, 1)
        XCTAssertEqual(reads, 1)
    }

    /// Two such mice do not mix their counts.
    func testAnotherMouseStartsAnew() throws {
        MouseEventGate.setFineWheels(.init(senders: [mouse: 15, other: 8]))
        tap([try event(1), try event(1, sender: other), try event(1)])
        XCTAssertEqual(inputs.count, 0, "each at rest, each with one count")
        // Nor does a count held before the tap was stopped (`ScrollCore.disable`) count after.
        ScrollCore.shared.fineWheel.reset()
        tap([try event(1)])
        XCTAssertEqual(inputs.count, 0)
        tap([try event(1)])
        XCTAssertEqual(inputs.count, 1)
    }
}

private func XCTAssertEqual(_ a: [Double], _ b: [Double], accuracy: Double, file: StaticString = #filePath, line: UInt = #line) {
    guard a.count == b.count, zip(a, b).allSatisfy({ abs($0 - $1) <= accuracy }) else {
        return XCTFail("\(a) is not \(b)", file: file, line: line)
    }
}

private func XCTAssertEqual(_ a: [[Double]], _ b: [[Double]], accuracy: Double, file: StaticString = #filePath, line: UInt = #line) {
    guard a.count == b.count, zip(a, b).allSatisfy({ x, y in x.count == y.count && zip(x, y).allSatisfy { abs($0 - $1) <= accuracy } }) else {
        return XCTFail("\(a) is not \(b)", file: file, line: line)
    }
}
