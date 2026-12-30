//
//  ScrollClassicPathTests.swift
//  MosTests
//
//  Smooth scrolling end to end, as the display link runs it. Each wheel event adds
//  max(step, point delta) × speed to a target; the position follows with a lerp whose factor
//  comes from Duration (time-based, 60 Hz reference); ScrollFilter rounds off the start;
//  frames under the dead zone are not posted. (What goes out with "Trackpad-style scrolling":
//  TrackpadGestureTests.)
//
//  Wheel events go in the way ScrollCore builds them. Frames are recorded instead of posted,
//  and the stop the display link asks for is carried out as the main thread does it.
//

import XCTest
@testable import Scrollio_Debug

// MARK: - Rig

/// A poster with its own phase machine and dispatch context, driven by a simulated clock.
final class ScrollClassicRig {

    struct Recorded {
        let time: Double
        let frame: ScrollOutgoingFrame
    }

    let poster: ScrollPoster
    let phases = ScrollPhase()
    /// The default Step, and Speed 2.7 (not the default 6.3): the expected values below
    /// depend on it.
    let step = 33.6
    let speed = 2.7
    let duration: Double
    let deadZone: Double
    let frameInterval: Double
    /// Arbitrary start; must be > 0 (0 means "no event yet" in the poster).
    let start = 100.0
    private(set) var now: Double
    private var nextFrame: Double
    private(set) var isRunning = false

    private(set) var recorded: [Recorded] = []
    /// The process each recorded frame would be posted to (0: none known), frame by frame.
    private(set) var targets: [pid_t] = []
    /// When each stop was asked for (after `start`).
    private(set) var stops: [Double] = []
    /// What the system log line of each finished scroll said.
    private(set) var sessions: [ScrollSystemLog.Session] = []

    init(duration: Double = 4.35, rate: Double = 60, trackpadStyle: Bool = false, deadZone: Double = 1) {
        self.duration = duration
        self.deadZone = deadZone
        frameInterval = 1 / rate
        now = start
        nextFrame = start + frameInterval
        poster = ScrollPoster(phases: phases, dispatchContext: ScrollDispatchContext())
        poster.frameRecorderForTests = { [unowned self] frame in
            self.recorded.append(Recorded(time: self.now, frame: frame))
        }
        poster.targetRecorderForTests = { [unowned self] _, target in
            self.targets.append(target)
        }
        poster.inputClockForTests = { [unowned self] in self.now }
        poster.setConfigForTests(simTrackpadEnabled: trackpadStyle, deadZone: deadZone)
    }

    /// One notch at the default Step and Speed 2.7 (px).
    var notch: Double { return step * speed }

    var transition: Double {
        return OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)
    }

    /// Runs the display frames due up to `time` (seconds after `start`). A frame that finds the
    /// motion finished asks for the stop, which is then carried out at once.
    func run(until time: Double) {
        let target = start + time
        while nextFrame <= target + 1e-9 {
            now = nextFrame
            nextFrame += frameInterval
            guard isRunning else { continue }
            if let request = poster.displayLinkFrameForTests(frameInterval: frameInterval, now: now) {
                sessions.append(poster.sessionLogForTests)
                stops.append(now - start)
                XCTAssertTrue(poster.performRequestedStop(request), "the request is current")
                isRunning = false
            }
        }
        now = target
    }

    /// One vertical wheel event with `pointDelta` px (signed) at `time`, as ScrollCore resolves
    /// it: max(step, |point delta|) × speed (× 5 with dash).
    func wheel(_ pointDelta: Double, at time: Double, dash: Bool = false) {
        let gain = speed * (dash ? 5 : 1)
        let distance = max(step, abs(pointDelta)) * (pointDelta < 0 ? -1 : 1)
        input(distance * gain, notch: step * gain, at: time)
    }

    /// One vertical wheel event that adds `pixels` (already multiplied by speed) at `time`.
    /// `targetPID`: the process it goes to (a scroll that runs for another one ends first).
    func input(_ pixels: Double, notch: Double? = nil, at time: Double, place: CGPoint? = nil, targetPID: pid_t? = nil) {
        run(until: time)
        now = start + time
        poster.inputForTests(
            ScrollPosterInput(y: pixels, x: 0, notch: notch ?? self.notch, duration: transition),
            at: start + time,
            place: place,
            targetPID: targetPID
        )
        isRunning = true
    }

    /// One wheel event as ScrollCore hands it to the poster.
    func input(_ input: ScrollPosterInput, at time: Double) {
        run(until: time)
        now = start + time
        poster.inputForTests(input, at: start + time)
        isRunning = true
    }

    /// One vertical wheel event with a glide time of its own (the feel was changed between
    /// two wheel events).
    func input(_ pixels: Double, notch: Double, at time: Double, duration: Double) {
        run(until: time)
        now = start + time
        poster.inputForTests(
            ScrollPosterInput(y: pixels, x: 0, notch: notch, duration: OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)),
            at: start + time
        )
        isRunning = true
    }

    // MARK: Results

    /// Frames that move the page.
    var moving: [Recorded] { return recorded.filter { $0.frame.y != 0 || $0.frame.x != 0 } }
    var postedY: Double { return recorded.reduce(0) { $0 + $1.frame.y } }
    /// Time (after `start`) of the last frame that moved the page.
    var lastMovement: Double { return (moving.last?.time ?? start) - start }
    /// Longest time between two consecutive frames that moved the page.
    var longestPause: Double {
        let times = moving.map { $0.time }
        return zip(times.dropFirst(), times).map { $0 - $1 }.max() ?? 0
    }

    /// (scroll phase, momentum phase) of every frame that carries phases, without repeats.
    var phaseSequence: [String] {
        var names: [String] = []
        for item in recorded {
            guard let scroll = item.frame.scrollPhase, let momentum = item.frame.momentumPhase else { continue }
            let name = Self.phaseName(scroll: scroll, momentum: momentum)
            if names.last != name { names.append(name) }
        }
        return names
    }

    /// Every frame as "target: phase delta", e.g. "100: began 0", "200: momentumEnded 0".
    var targetedStream: [String] {
        return zip(targets, stream).map { "\($0): \($1)" }
    }

    /// Every frame as "phase delta", e.g. "began 0", "changed 7", "momentumEnded 0".
    var stream: [String] {
        return recorded.map { item in
            let name = Self.phaseName(scroll: item.frame.scrollPhase ?? -1, momentum: item.frame.momentumPhase ?? -1)
            return "\(name) \(Int(item.frame.y))"
        }
    }

    /// The phases of all frames, each with the number of frames in a row that carry it.
    var phaseRuns: [String] {
        var runs: [(String, Int)] = []
        for item in recorded {
            let name = Self.phaseName(scroll: item.frame.scrollPhase ?? -1, momentum: item.frame.momentumPhase ?? -1)
            if runs.last?.0 == name { runs[runs.count - 1].1 += 1 } else { runs.append((name, 1)) }
        }
        return runs.map { "\($0.0) ×\($0.1)" }
    }

    /// Time (after `start`) of the first frame with the given phase name.
    func firstTime(of name: String) -> Double? {
        return recorded.first {
            Self.phaseName(scroll: $0.frame.scrollPhase ?? -1, momentum: $0.frame.momentumPhase ?? -1) == name
        }.map { $0.time - start }
    }

    static func phaseName(scroll: Double, momentum: Double) -> String {
        switch (scroll, momentum) {
        case (1, 0): return "began"
        case (2, 0): return "changed"
        case (4, 0): return "ended"
        case (0, 1): return "momentumBegan"
        case (0, 2): return "momentumChanged"
        case (0, 3): return "momentumEnded"
        case (128, 0): return "mayBegin"
        case (8, 0): return "cancelled"
        default: return "(\(scroll),\(momentum))"
        }
    }
}

// MARK: - Tests

final class ScrollClassicPathTests: XCTestCase {

    /// After the largest frame the page only slows down, and once the frames have fallen under
    /// the dead zone nothing more is posted (no late kick).
    ///
    /// Frames are whole pixels with the fraction carried on, so a frame may be one pixel more
    /// than the one before it (2.4 px a frame goes out as 2, 2, 3, 2, 3) but never more. On a
    /// display faster than 60 Hz the last frames come to less than a pixel each: one goes out
    /// every second or third frame, never further apart than a 60 Hz frame and a half.
    /// A Duration longer than Smooth's glides on under a pixel a frame (its dead zone is
    /// smaller, `ScrollMotion.postingDeadZone`): its last pixels come as far apart as that
    /// speed makes them, and no farther.
    private func assertGlidesOut(_ rig: ScrollClassicRig, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let frames = rig.moving.map { $0.frame.y }
        guard let peak = frames.indices.max(by: { abs(frames[$0]) < abs(frames[$1]) }) else {
            return XCTFail("nothing was posted (\(label))", file: file, line: line)
        }
        for index in (peak + 1)..<frames.count {
            XCTAssertLessThanOrEqual(abs(frames[index]), abs(frames[index - 1]) + 1, "\(label): frame \(index) after the peak", file: file, line: line)
        }
        // The slowest frames that are still posted, in pixels per 60 Hz frame.
        let slowest = ScrollMotion.postingDeadZone(rig.deadZone, transition: rig.transition)
        let framesApart = slowest >= 1 ? 1.5 : 1 / slowest + 1.5
        let longestAllowed = framesApart * max(rig.frameInterval, ScrollMotion.referenceFrameInterval)
        XCTAssertLessThan(rig.longestPause, longestAllowed, "\(label): one run of frames, nothing posted after a pause", file: file, line: line)
    }

    // MARK: One notch

    func testOneNotch_startsAtOnceGlidesOutAndPostsNothingUnderTheDeadZone() throws {
        for duration in [3.9, 4.35, 4.6] {
            let label = "Duration \(duration)"
            let rig = ScrollClassicRig(duration: duration)
            // A line-mode wheel reports 10 px for one line; ScrollCore raises it to one step.
            rig.wheel(10, at: 0)
            rig.run(until: 3)

            // The first display frame already moves: one lerp step, rounded off by the filter.
            let first = try XCTUnwrap(rig.moving.first, label)
            XCTAssertEqual(first.time, rig.start + rig.frameInterval, accuracy: 1e-9, label)
            // It goes out in whole pixels; its fraction is carried into the next frame.
            let expected = rig.notch * rig.transition * ScrollMotion.filterWeight(forTransition: rig.transition)
            XCTAssertEqual(first.frame.y, expected.rounded(.towardZero), accuracy: 1e-9, label)
            // ...and it speeds up for a few frames before it slows down.
            let frames = rig.moving.map { $0.frame.y }
            XCTAssertGreaterThan(frames[1], frames[0], label)

            assertGlidesOut(rig, label)
            XCTAssertTrue(rig.moving.allSatisfy { $0.frame.y == $0.frame.y.rounded() && abs($0.frame.y) >= 1 }, "\(label): whole pixels")
            // The exponential tail under one pixel per frame is not posted.
            XCTAssertLessThan(rig.postedY, rig.notch, label)
            XCTAssertGreaterThan(rig.postedY, 0.75 * rig.notch, label)
            XCTAssertEqual(rig.stops.count, 1, label)

            // The log line counts what was posted, and only that.
            let session = try XCTUnwrap(rig.sessions.first, label)
            XCTAssertEqual(session.inputs, 1, label)
            XCTAssertEqual(session.inputDistance, rig.notch, accuracy: 1e-9, label)
            XCTAssertEqual(session.frames, rig.moving.count, label)
            XCTAssertEqual(session.largestFrame, frames.max() ?? -1, accuracy: 1e-9, label)
            XCTAssertEqual(session.postedDistance, frames.reduce(0) { $0 + $1.rounded(.towardZero) }, accuracy: 1e-9, label)
            XCTAssertEqual(session.lastFrameAt, rig.moving.last?.time ?? -1, accuracy: 1e-9, label)
            XCTAssertEqual(session.lastInputAt, rig.start, accuracy: 1e-9, label)
        }
    }

    func testOneNotch_longerDurationGlidesLonger() {
        let ends = [3.9, 4.35, 4.6].map { duration -> Double in
            let rig = ScrollClassicRig(duration: duration)
            rig.wheel(10, at: 0)
            rig.run(until: 3)
            return rig.lastMovement
        }
        XCTAssertLessThan(ends[0], ends[1])
        XCTAssertLessThan(ends[1], ends[2])
        XCTAssertGreaterThan(ends[0], 0.25, "even Duration 3.9 glides for a while")
        // (0.52 s while Float's frames stopped at a pixel a frame, 17 px short; they now go
        // on to where Smooth's stop, 6 px short.)
        XCTAssertLessThan(ends[2], 1.0, "and Duration 4.6 is done within a second")
    }

    // MARK: Several notches

    func testSeveralNotches_addUpToOneGlide() throws {
        let rig = ScrollClassicRig(duration: 4.35)
        for index in 0..<5 { rig.wheel(10, at: Double(index) * 0.05) }
        XCTAssertEqual(rig.poster.motionStateForTests.buffer.y, 5 * rig.notch, accuracy: 1e-9, "steady notches are never cut")
        rig.run(until: 4)

        assertGlidesOut(rig, "five notches")
        XCTAssertLessThan(rig.postedY, 5 * rig.notch)
        XCTAssertGreaterThan(rig.postedY, 5 * rig.notch - 25, "only the tail under the dead zone is missing")
        XCTAssertEqual(rig.stops.count, 1)
        let session = try XCTUnwrap(rig.sessions.first)
        XCTAssertEqual(session.inputs, 5)
        XCTAssertEqual(session.inputDistance, 5 * rig.notch, accuracy: 1e-9)
        XCTAssertEqual(session.lastInputAt - session.startedAt, 0.2, accuracy: 1e-9, "wheel time")
    }

    // MARK: The regression that cost a day

    /// The owner's quick turn of a ratcheted MX Master 4, as measured in the system log:
    /// 5 events within 44 ms of about 430 px each, at Duration 4.5. A free-spin detector took
    /// it for a free-spin, replaced Duration with its own short smoothness and skipped the
    /// filter: the page was dumped out within ~150 ms in frames of up to 800 px, whatever
    /// Duration said. The page has to glide instead.
    func testOwnersQuickBurst_glidesAtTheSetDurationInsteadOfDumping() throws {
        for rate in [60.0, 120.0] {
            let label = "\(rate) Hz"
            let rig = ScrollClassicRig(duration: 4.5, rate: rate)
            for index in 0..<5 { rig.input(428, at: Double(index) * 0.011) }
            rig.run(until: 4)

            let session = try XCTUnwrap(rig.sessions.first, label)
            XCTAssertEqual(session.inputs, 5, label)
            XCTAssertEqual(session.inputDistance, 5 * 428, accuracy: 1e-9, label)
            XCTAssertLessThan(session.largestFrame, 0.35 * 428, "\(label): no frame comes near the size of one input")
            let glide = session.lastFrameAt - session.lastInputAt
            XCTAssertGreaterThan(glide, 0.6, "\(label): the page glides on for several hundred ms")
            XCTAssertLessThan(glide, 2.0, "\(label): and then stops")
            // Everything arrives but the tail under the dead zone.
            XCTAssertGreaterThan(rig.postedY, 5 * 428 - 60, label)
            // Nothing is dumped early: 150 ms after the first event about a quarter is out.
            let early = rig.moving.filter { $0.time - rig.start <= 0.15 }.reduce(0) { $0 + $1.frame.y }
            XCTAssertLessThan(early, 0.35 * 5 * 428, label)
            assertGlidesOut(rig, label)
        }
    }

    // MARK: Direction

    /// Turning the wheel back drops what the old direction still had to go and starts from the
    /// new notch; the filter turns the speed around over a few frames instead of in one.
    func testDirectionReversal_dropsTheOldLeadAndTurnsAroundSmoothly() {
        let poster = ScrollPoster()
        let trans = OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: 4.35)
        let notch = 33.6 * 2.7
        let dt = 1.0 / 60.0
        var time = 0.0
        var output: [Double] = []
        func frames(until end: Double) {
            while time + dt <= end + 1e-9 {
                time += dt
                output.append(poster.advanceForTests(frameInterval: dt).y)
            }
        }
        for index in 0..<3 {
            frames(until: Double(index) * 0.05)
            poster.applyInputForTests(ScrollPosterInput(y: notch, x: 0, notch: notch, duration: trans), at: time)
        }
        frames(until: 0.2)
        let scrolledBefore = poster.motionStateForTests.current.y
        let beforeReversal = output.count
        XCTAssertLessThan(scrolledBefore, 3 * notch - 50, "a good part of the three notches is still ahead")
        poster.applyInputForTests(ScrollPosterInput(y: -notch, x: 0, notch: notch, duration: trans), at: time)
        XCTAssertEqual(poster.motionStateForTests.buffer.y, -notch)
        XCTAssertEqual(poster.motionStateForTests.current.y, 0)
        frames(until: 5)

        let after = Array(output[beforeReversal...])
        XCTAssertGreaterThan(after[0], 0, "the first frame after the reversal still moves the old way, slower")
        XCTAssertLessThan(after[0], output[beforeReversal - 1])
        guard let lowest = after.indices.min(by: { after[$0] < after[$1] }) else { return XCTFail("no frames") }
        for index in 1...lowest {
            XCTAssertLessThan(after[index], after[index - 1], "frame \(index): the speed turns around steadily")
        }
        XCTAssertLessThan(after.firstIndex { $0 < 0 } ?? .max, 8, "moving the new way within a few frames")
        // Nothing is lost on the way: what the old direction had scrolled, then one notch back.
        XCTAssertEqual(output.reduce(0, +), scrolledBefore - notch, accuracy: 1e-6)
    }

    /// The main wheel and the thumb wheel (or a tilt) turned together: each glides as it does
    /// alone, frame for frame, and a wheel turned back is still turned back after a tick of
    /// the other one. An event without a value on an axis counted as that axis turned back:
    /// it dropped the rest of its glide, and ten clicks with a tick of the thumb wheel every
    /// 100 ms went a third of their way.
    func testATurnOfTheOtherWheel_leavesThisWheelsGlideAlone() {
        typealias Turn = (frame: Int, y: Double, x: Double)
        let trans = OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: 4.35)
        let notch = 33.6 * 2.7
        let dt = 1.0 / 60.0
        func scroll(_ turns: [Turn]) -> (y: [Double], x: [Double]) {
            let poster = ScrollPoster()
            var output = (y: [Double](), x: [Double]())
            for frame in 0..<400 {
                for turn in turns where turn.frame == frame {
                    let input = ScrollPosterInput(y: turn.y, x: turn.x, notch: notch, duration: trans)
                    poster.applyInputForTests(input, at: Double(frame) * dt)
                }
                let step = poster.advanceForTests(frameInterval: dt)
                output.y.append(step.y)
                output.x.append(step.x)
            }
            return output
        }
        let clicks: [Turn] = (0..<10).map { (frame: $0 * 4, y: -notch, x: 0) }
        let back: [Turn] = [(frame: 60, y: notch, x: 0), (frame: 64, y: notch, x: 0)]
        let ticks: [Turn] = (0..<8).map { (frame: 3 + $0 * 6, y: 0, x: notch) } + [(frame: 62, y: 0, x: -notch)]

        let mainWheel = scroll(clicks + back)
        let thumbWheel = scroll(ticks)
        let both = scroll(clicks + back + ticks)

        XCTAssertEqual(both.y, mainWheel.y, "the page's glide")
        XCTAssertEqual(both.x, thumbWheel.x, "the sideways one")
        XCTAssertGreaterThan(both.y.max() ?? 0, 0, "and it did turn back")
        XCTAssertLessThan(both.x.min() ?? 0, 0)
        // Ten clicks go as far as ten clicks do.
        XCTAssertEqual(scroll(clicks + ticks).y.reduce(0, +), scroll(clicks).y.reduce(0, +), accuracy: 1e-6)
    }

    // MARK: Frame rate

    /// The motion takes the same time at 60 and 120 Hz, so the stop comes at the same time.
    /// (How far it goes is `testDistance_isTheSameOnFasterDisplays`.)
    func testStopTime_isTheSameAt60And120Hz() {
        let scenarios: [(String, (ScrollClassicRig) -> Void)] = [
            ("one notch", { $0.wheel(10, at: 0) }),
            ("five notches", { rig in (0..<5).forEach { rig.wheel(10, at: Double($0) * 0.05) } }),
            ("quick burst", { rig in (0..<5).forEach { rig.input(428, at: Double($0) * 0.011) } }),
        ]
        for (name, drive) in scenarios {
            for duration in [3.9, 4.5] {
                let at60 = ScrollClassicRig(duration: duration, rate: 60)
                let at120 = ScrollClassicRig(duration: duration, rate: 120)
                drive(at60)
                drive(at120)
                at60.run(until: 5)
                at120.run(until: 5)
                let stop60 = at60.stops.first ?? -1
                let stop120 = at120.stops.first ?? -2
                // Within the sampling of a few 60 Hz frames: the stop is checked once per frame,
                // and an input between two frames is counted from the next one.
                XCTAssertEqual(stop120, stop60, accuracy: 3.0 / 60.0, "\(name), Duration \(duration)")
                XCTAssertGreaterThan(stop60, 0.5, "\(name), Duration \(duration)")
            }
        }
    }

    // MARK: Distance

    /// How far one input goes, per display rate: (posted px, frames that moved).
    private func glide(of pixels: Double, duration: Double, rate: Double) -> (posted: Double, frames: Int, rig: ScrollClassicRig) {
        let rig = ScrollClassicRig(duration: duration, rate: rate)
        rig.input(pixels, notch: pixels, at: 0)
        rig.run(until: 6)
        return (rig.postedY, rig.moving.count, rig)
    }

    /// One click at the owner's settings (Smooth: Duration 3.69, Step 33.6 × Speed 6.3) on a
    /// 60 Hz display. Each frame used to lose its fraction (CoreGraphics drops it), half a
    /// pixel on average: 192 of the 211.68 px went out. With the fraction carried into the
    /// next frame 205 go out, in the same 26 frames; what is missing is the tail under the
    /// dead zone, which is not posted on purpose.
    func testOneClick_losesOnlyTheTailUnderTheDeadZone() throws {
        let click = 33.6 * 6.3
        let result = glide(of: click, duration: 3.69, rate: 60)
        XCTAssertEqual(result.posted, 205)
        XCTAssertEqual(result.frames, 26)
        let frames = result.rig.moving.map { $0.frame.y }
        XCTAssertTrue(frames.allSatisfy { $0 == $0.rounded() && $0 >= 1 }, "whole pixels: \(frames)")
        assertGlidesOut(result.rig, "one click")
        // The log line the owner reads gives exactly what went out.
        let session = try XCTUnwrap(result.rig.sessions.first)
        XCTAssertEqual(session.inputDistance, click, accuracy: 1e-9)
        XCTAssertEqual(session.postedDistance, 205)
        XCTAssertEqual(session.frames, 26)
    }

    /// The same input goes the same distance on a faster display. It used to go less far (a
    /// 120 Hz display has twice the frames, each losing its fraction, and the dead zone was
    /// compared with a frame's own distance, half as long there): 179 px instead of 192 at
    /// the owner's settings, and nothing at all for a slow scroll with a long glide.
    func testDistance_isTheSameOnFasterDisplays() {
        for duration in [2.0, 3.13, 3.69, 4.35, 4.6, 4.9, 5.0] {
            for pixels in [33.6, 50.4, 90.72, 211.68] {
                let at60 = glide(of: pixels, duration: duration, rate: 60)
                XCTAssertGreaterThan(at60.posted, 0)
                XCTAssertLessThan(at60.posted, pixels)
                for rate in [120.0, 144.0] {
                    let label = "Duration \(duration), \(pixels) px at \(Int(rate)) Hz"
                    let faster = glide(of: pixels, duration: duration, rate: rate)
                    XCTAssertEqual(faster.posted, at60.posted, accuracy: 1, label)
                    XCTAssertTrue(faster.rig.moving.allSatisfy { $0.frame.y == $0.frame.y.rounded() && $0.frame.y >= 1 }, "\(label): whole pixels")
                    assertGlidesOut(faster.rig, label)
                }
            }
        }
    }

    /// Float (Duration 4.6) at Speed 1: every frame of a 120 Hz display is under a pixel. It
    /// used to post nothing: the wheel event was swallowed and the page did not move. Then it
    /// moved 14 or 15 of the click's 33.6 px, and at glide time 5.0 still nothing, at any
    /// display rate: the frames stopped at a pixel a frame, with 17 px (52 at 5.0) left to
    /// go. A long glide now goes on to where Smooth's stops: 27 px, as Smooth's 26.
    func testSlowScrollWithALongGlide_stillMovesOnAFastDisplay() {
        for duration in [4.6, 5.0] {
            for rate in [60.0, 120.0, 144.0] {
                let label = "Duration \(duration) at \(Int(rate)) Hz"
                let result = glide(of: 33.6, duration: duration, rate: rate)
                XCTAssertEqual(result.posted, 27, accuracy: 1, label)
                XCTAssertEqual(result.rig.stops.count, 1, label)
                assertGlidesOut(result.rig, label)
            }
        }
    }

    // MARK: Phases

    func testWithoutTrackpadStyle_noFrameCarriesPhases() {
        let rig = ScrollClassicRig(duration: 4.35, trackpadStyle: false)
        for index in 0..<3 { rig.wheel(10, at: Double(index) * 0.05) }
        rig.wheel(10, at: 0.7)
        rig.run(until: 4)

        XCTAssertFalse(rig.moving.isEmpty)
        XCTAssertTrue(rig.recorded.allSatisfy { $0.frame.scrollPhase == nil && $0.frame.momentumPhase == nil })
        XCTAssertEqual(rig.stops.count, 1)
        XCTAssertEqual(rig.phases.phase, .Idle, "the phase machine still runs and ends idle")
    }

    /// Every frame moves the page, the first one above all: Finder's columns scrolled sideways
    /// for no frame of a scroll whose first one had no distance (issue 25). Up and down and
    /// sideways, with "Trackpad-style scrolling" on too (a sideways scroll carries no phases
    /// then either): one click, a burst, a click after the wheel rested, one while the page
    /// still glides, and a turn back.
    func testWithoutPhases_everyFrameHasADistance() throws {
        for (y, x) in [(1.0, 0.0), (0.0, 1.0)] {
            for rate in [60.0, 120.0] {
                let rig = ScrollClassicRig(rate: rate)
                for (time, sign) in [(0.0, 1.0), (0.02, 1.0), (0.05, 1.0), (0.45, 1.0), (3.0, 1.0), (3.3, -1.0), (6.0, -1.0)] {
                    let pixels = rig.notch * sign
                    rig.input(ScrollPosterInput(y: y * pixels, x: x * pixels, notch: rig.notch, duration: rig.transition), at: time)
                }
                rig.run(until: 10)
                let what = x == 0 ? "up and down at \(rate) Hz" : "sideways at \(rate) Hz"
                let first = try XCTUnwrap(rig.recorded.first, what).frame
                XCTAssertTrue(y == 0 ? first.x > 0 && first.y == 0 : first.y > 0 && first.x == 0, "\(what): the first frame says which way")
                XCTAssertEqual(rig.moving.count, rig.recorded.count, "\(what): no frame without a distance")
                XCTAssertEqual(rig.stops.count, 3, "\(what): each scroll ends as before")
            }
        }
    }

    /// A Step that is no sane number (a hand-edited preference: 1e25 is finite, so the event
    /// is taken) can give frames no `Int64` holds. The line delta is then the largest number
    /// there is, and nothing traps: converting it trapped, with the switch on.
    func testAStepThatIsNoSaneNumber_doesNotTrap() {
        XCTAssertEqual(ScrollOutgoingFrame.wholeLines(1e25), .max)
        XCTAssertEqual(ScrollOutgoingFrame.wholeLines(-1e25), .min)
        XCTAssertEqual(ScrollOutgoingFrame.wholeLines(.nan), 0)
        XCTAssertEqual(ScrollOutgoingFrame.wholeLines(.infinity), 0)
        XCTAssertEqual(ScrollOutgoingFrame.wholeLines(3.9), 3)
        XCTAssertEqual(ScrollOutgoingFrame.wholeLines(-2.2), -2)
        XCTAssertEqual(ScrollOutgoingFrame.wholeLines(0), 0)
        for trackpadStyle in [false, true] {
            let rig = ScrollClassicRig(duration: 3.69, trackpadStyle: trackpadStyle)
            rig.input(1e25, notch: 1e25, at: 0)
            rig.run(until: 0.5)
            rig.poster.stop()
            XCTAssertFalse(rig.moving.isEmpty, "frames went out")
        }
    }

    /// A frame that carries phases is written with its own line delta and fixed-point delta
    /// (a tenth of its pixels) and a scroll count of 0. It used to keep the wheel event's:
    /// each of a click's 26 frames said "one line" (AppKit's legacy `deltaY`), and a count of
    /// 3 or more would have made AppKit multiply every delta. A frame without phases keeps
    /// all three as they are on the wheel event, as it always did.
    func testFrame_withPhases_carriesItsOwnLineDeltaAndNoScrollCount() throws {
        let template = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 3, wheel2: 2, wheel3: 0))
        template.setIntegerValueField(.scrollWheelEventScrollCount, value: 5)
        XCTAssertEqual(template.getIntegerValueField(.scrollWheelEventScrollCount), 5)
        XCTAssertEqual(template.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), 3, accuracy: 0.001)

        let phased = try XCTUnwrap(template.copy())
        var frame = ScrollOutgoingFrame(y: -27, x: 4, scrollPhase: 2, momentumPhase: 0)
        frame.isTrackpadStyle = true
        frame.lineY = -2
        frame.lineX = 0
        frame.write(to: phased)
        XCTAssertEqual(phased.getIntegerValueField(.scrollWheelEventScrollCount), 0)
        XCTAssertEqual(phased.getIntegerValueField(.scrollWheelEventDeltaAxis1), -2, "the frame's own lines")
        XCTAssertEqual(phased.getIntegerValueField(.scrollWheelEventDeltaAxis2), 0)
        XCTAssertEqual(phased.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), -2.7, accuracy: 0.001)
        XCTAssertEqual(phased.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2), 0.4, accuracy: 0.001)
        XCTAssertEqual(phased.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), -27, "the point delta is written last and stays")
        XCTAssertEqual(phased.getIntegerValueField(.scrollWheelEventPointDeltaAxis2), 4)
        let event = try XCTUnwrap(NSEvent(cgEvent: phased))
        XCTAssertEqual(event.scrollingDeltaY, -27)
        XCTAssertEqual(event.scrollingDeltaX, 4)
        XCTAssertTrue(event.hasPreciseScrollingDeltas)

        let plain = try XCTUnwrap(template.copy())
        ScrollOutgoingFrame(y: -27, x: 4).write(to: plain)
        XCTAssertEqual(plain.getIntegerValueField(.scrollWheelEventScrollCount), 5, "without phases: the wheel event's")
        XCTAssertEqual(plain.getIntegerValueField(.scrollWheelEventDeltaAxis1), 3)
        XCTAssertEqual(plain.getIntegerValueField(.scrollWheelEventDeltaAxis2), 2)
        XCTAssertEqual(plain.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), 3, accuracy: 0.001)

        // The one frame with a phase and the switch off (Chrome's "ended" at a stop): as it was.
        let chromes = try XCTUnwrap(template.copy())
        ScrollOutgoingFrame(y: 0, x: 0, scrollPhase: 4, momentumPhase: 0).write(to: chromes)
        XCTAssertEqual(chromes.getDoubleValueField(.scrollWheelEventScrollPhase), 4)
        XCTAssertEqual(chromes.getIntegerValueField(.scrollWheelEventScrollCount), 5)
        XCTAssertEqual(chromes.getIntegerValueField(.scrollWheelEventDeltaAxis1), 3)
    }

    // MARK: Posting

    func testFrame_isWrittenAsAPointDeltaOfTheCopiedEvent() throws {
        let template = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 3, wheel2: 0, wheel3: 0))
        template.timestamp = 1_234
        let event = try XCTUnwrap(template.copy())
        ScrollOutgoingFrame(y: 3.7, x: 0).write(to: event)
        // The fraction is dropped, the line delta and the timestamp of the wheel event stay,
        // phase fields are not touched.
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), 3)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), 3)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventIsContinuous), 1)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventScrollPhase), 0)
        XCTAssertEqual(event.timestamp, 1_234)

        let phased = try XCTUnwrap(template.copy())
        ScrollOutgoingFrame(y: -5, x: 2, scrollPhase: 2, momentumPhase: 0).write(to: phased)
        XCTAssertEqual(phased.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), -5)
        XCTAssertEqual(phased.getIntegerValueField(.scrollWheelEventPointDeltaAxis2), 2)
        XCTAssertEqual(phased.getDoubleValueField(.scrollWheelEventScrollPhase), 2)
        XCTAssertEqual(try XCTUnwrap(NSEvent(cgEvent: phased)).phase, .changed)
        XCTAssertEqual(phased.timestamp, 1_234)

        // A frame's own time: nanoseconds, which AppKit gives as seconds of uptime.
        let timed = try XCTUnwrap(template.copy())
        let now = ScrollEventClock.uptimeNanoseconds()
        ScrollOutgoingFrame(y: 4, x: 0, scrollPhase: 0, momentumPhase: 2, timestamp: now).write(to: timed)
        XCTAssertEqual(timed.timestamp, now)
        let nsEvent = try XCTUnwrap(NSEvent(cgEvent: timed))
        XCTAssertEqual(nsEvent.timestamp, Double(now) / 1e9, accuracy: 1e-6)
        XCTAssertEqual(nsEvent.timestamp, ProcessInfo.processInfo.systemUptime, accuracy: 1.0)
        XCTAssertEqual(nsEvent.momentumPhase, .changed)
    }

    // MARK: The dead zone by Duration

    /// The click the owner tuned by hand, frame by frame: Feel "Smooth" (Duration 3.69),
    /// Step 33.6, Speed 6.3, dead zone 1, trackpad-style events off. A change to the engine
    /// must leave every value of it alone, the time of the stop included. (Speed 6.3 was the
    /// default until 1.0.2; a new install now starts at 6.5, a tick of the slider, which is
    /// the same engine with a click of 212 px. The pin stays on the tuned click.)
    func testTheDefaultClick_isWhatItWas() throws {
        let defaults = OPTIONS_SCROLL_DEFAULT()
        XCTAssertEqual(defaults.duration, 3.69)
        XCTAssertEqual(defaults.step, 33.6)
        XCTAssertEqual(defaults.speed, 6.5)
        XCTAssertEqual(defaults.deadZone, 1)
        XCTAssertFalse(defaults.smoothSimTrackpad)
        let click = defaults.step * 6.3

        let at60 = glide(of: click, duration: defaults.duration, rate: 60)
        XCTAssertEqual(at60.rig.moving.map { $0.frame.y }, [
            7, 13, 15, 16, 16, 16, 15, 14, 12, 11, 10, 9, 8, 7, 6, 5, 5, 4, 3, 3, 2, 2, 2, 2, 1, 1,
        ])
        XCTAssertEqual(at60.posted, 205)
        // One frame after the other from the first display frame on, none skipped.
        for (index, item) in at60.rig.moving.enumerated() {
            XCTAssertEqual(item.time - at60.rig.start, Double(index + 1) / 60, accuracy: 1e-9, "frame \(index)")
        }
        XCTAssertEqual(at60.rig.stops.count, 1)
        XCTAssertEqual(at60.rig.stops.first ?? -1, 40.0 / 60.0, accuracy: 1e-9, "the scroll ends 0.667 s after the click")
        XCTAssertTrue(at60.rig.recorded.allSatisfy { $0.frame.scrollPhase == nil && $0.frame.timestamp == nil })

        for (rate, frames) in [(120.0, 50), (144.0, 59)] {
            let faster = glide(of: click, duration: defaults.duration, rate: rate)
            XCTAssertEqual(faster.posted, 205, "\(Int(rate)) Hz")
            XCTAssertEqual(faster.frames, frames, "\(Int(rate)) Hz")
            XCTAssertEqual(faster.rig.stops.first ?? -1, 40.0 / 60.0, accuracy: 1.0 / 60.0, "\(Int(rate)) Hz")
        }

        // Both dead zones are the stored one, exactly, at Smooth's factor.
        let transition = defaults.durationTransition
        XCTAssertEqual(transition, ScrollMotion.deadZoneReferenceTransition)
        XCTAssertEqual(ScrollMotion.postingDeadZone(defaults.deadZone, transition: transition), 1)
        XCTAssertEqual(ScrollMotion.arrivalDeadZone(defaults.deadZone, transition: transition), 1)
    }

    /// No Duration loses more of a scroll than Smooth does. The frames of a glide used to stop
    /// at a pixel a frame at every Duration, with (dead zone / Duration factor) pixels left
    /// to go: 6 px at Smooth, 17 at Float, 52 at glide time 5.0. One click at Speed 1 is
    /// 33.6 px: it moved 15 px at Float and nothing at 5.0.
    func testALongGlide_losesNoMoreThanSmoothDoes() {
        for speed in [1.0, 2.0, 3.0, 6.3] {
            let click = 33.6 * speed
            for rate in [60.0, 120.0, 144.0] {
                let smooth = glide(of: click, duration: 3.69, rate: rate)
                let lostAtSmooth = click - smooth.posted
                XCTAssertGreaterThan(lostAtSmooth, 5, "Speed \(speed) at \(Int(rate)) Hz")
                XCTAssertLessThan(lostAtSmooth, 8, "Speed \(speed) at \(Int(rate)) Hz")
                for duration in [3.9, 4.35, 4.6, 4.9, 5.0] {
                    let label = "Duration \(duration), Speed \(speed) at \(Int(rate)) Hz"
                    let long = glide(of: click, duration: duration, rate: rate)
                    XCTAssertLessThanOrEqual(click - long.posted, lostAtSmooth + 1, label)
                    XCTAssertLessThan(long.posted, click, "\(label): never more than the click")
                    XCTAssertTrue(long.rig.moving.allSatisfy { $0.frame.y == $0.frame.y.rounded() && $0.frame.y >= 1 }, "\(label): whole pixels")
                    assertGlidesOut(long.rig, label)
                }
            }
        }
    }

    /// And no Duration keeps a scroll open longer after its last frame than Smooth does (a
    /// quarter of a second). It used to stay open until 1 px was left to go: 0.85 s at Float
    /// and 3.5 s at glide time 5.0, with the display link running and nothing arriving.
    func testALongGlide_endsAsSoonAfterItsLastFrameAsSmoothDoes() {
        for trackpadStyle in [false, true] {
            for duration in [3.69, 3.9, 4.35, 4.6, 4.9, 5.0] {
                for speed in [1.0, 6.3] {
                    for rate in [60.0, 120.0] {
                        let label = "Duration \(duration), Speed \(speed) at \(Int(rate)) Hz, trackpad-style \(trackpadStyle)"
                        let rig = ScrollClassicRig(duration: duration, rate: rate, trackpadStyle: trackpadStyle)
                        rig.input(33.6 * speed, notch: 33.6 * speed, at: 0)
                        rig.run(until: 10)
                        XCTAssertEqual(rig.stops.count, 1, label)
                        let open = (rig.stops.first ?? 99) - rig.lastMovement
                        if trackpadStyle {
                            // A gesture is over with its own last event: nothing waits after it.
                            XCTAssertLessThan(open, 0.05, label)
                            XCTAssertEqual(rig.stream.last, "momentumEnded 0", label)
                        } else {
                            XCTAssertGreaterThan(open, 0.15, label)
                            XCTAssertLessThan(open, 0.4, label)
                        }
                    }
                }
            }
        }
    }

    // MARK: The wheel goes on in another app

    /// B2 with the switch off (the default): the rest of the first app's glide is not posted
    /// to the other app. The other app gets its own click, from its beginning, and nothing of
    /// the first one's; the first scroll's line in the log says why it ended.
    func testAnotherApp_theRestOfTheGlideIsNotPostedThere() {
        let click = 33.6 * 6.3
        // What one click alone gives: the default click.
        let alone = ScrollClassicRig(duration: 3.69)
        alone.input(click, notch: click, at: 0)
        alone.run(until: 3)

        var ended: [(inputs: Int, reason: ScrollSystemLog.EndReason)] = []
        ScrollSystemLog.sessionObserverForTests = { ended.append(($0.inputs, $1)) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }
        let rig = ScrollClassicRig(duration: 3.69)
        for index in 0..<3 { rig.input(click, notch: click, at: Double(index) * 0.02, targetPID: 100) }
        rig.run(until: 0.15)
        let inTheFirstApp = rig.postedY
        XCTAssertLessThan(inTheFirstApp, 3 * click - 150, "much of the three clicks is still to come")
        let beforeTheTick = rig.recorded.count
        rig.input(click, notch: click, at: 0.15, targetPID: 200)
        rig.run(until: 3)

        XCTAssertTrue(rig.targets.prefix(beforeTheTick).allSatisfy { $0 == 100 })
        XCTAssertTrue(rig.targets.dropFirst(beforeTheTick).allSatisfy { $0 == 200 })
        // The other app gets exactly what one click alone gives.
        let inTheOtherApp = rig.moving.filter { $0.time - rig.start > 0.15 }.map { $0.frame.y }
        XCTAssertEqual(inTheOtherApp, alone.moving.map { $0.frame.y })
        XCTAssertEqual(rig.postedY - inTheFirstApp, 205)
        XCTAssertEqual(ended.map(\.reason), [.anotherApp, .glidedOut])
        XCTAssertEqual(ended.map(\.inputs), [3, 1])
    }

    /// The same app, another window or pane: nothing ends (as before).
    func testTheSameApp_goesOnWithTheScroll() {
        let click = 33.6 * 6.3
        let rig = ScrollClassicRig(duration: 3.69)
        rig.input(click, notch: click, at: 0, targetPID: 100)
        rig.input(click, notch: click, at: 0.15, targetPID: 100)
        rig.run(until: 3)
        XCTAssertEqual(rig.sessions.count, 1)
        XCTAssertEqual(rig.sessions.first?.inputs, 2)
        XCTAssertTrue(rig.targets.allSatisfy { $0 == 100 })
        XCTAssertGreaterThan(rig.postedY, 2 * click - 10)
    }
}

// MARK: - Which apps get gestures

/// "Trackpad-style scrolling" sends the same gestures to every app, but not to the few where
/// a wheel has to stay a wheel. And the folders Scrollio may look at on disk.
final class TrackpadStyleAppsTests: XCTestCase {

    /// The apps where a wheel has to stay a wheel (they tell a mouse from a trackpad by the
    /// phase: the wheel then pans a map instead of zooming, orbits a 3D view, or does not
    /// scroll at all), by their exact ids: nothing that merely begins the same way, and no
    /// browser among them.
    func testAppsWhereAWheelMustStayAWheel() throws {
        XCTAssertEqual(ScrollUtils.wheelOnlyBundleIdentifiers, [
            "com.apple.Maps", "com.apple.findmy", "com.apple.iCal", "com.apple.ScreenContinuity",
            "org.blenderfoundation.blender", "org.godotengine.godot",
        ])
        // An event without a process, and one that goes to this very app: neither is one.
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        XCTAssertFalse(ScrollUtils().isLeftAWheel(event))
        event.setIntegerValueField(.eventTargetUnixProcessID, value: Int64(ProcessInfo.processInfo.processIdentifier))
        XCTAssertFalse(ScrollUtils().isLeftAWheel(event))
    }

    /// Whether trackpad-style events are on for an app: its own setting when it keeps its own.
    func testTrackpadStyleIsOn_isTheAppsOwnSettingOrTheGlobalOne() {
        let global = OPTIONS_SCROLL_DEFAULT()
        let app = Application(path: "/Applications/Editor.app")
        for (globalOn, inherit, ownOn, expected) in [
            (true, true, false, true), (false, true, true, false),
            (true, false, false, false), (false, false, true, true),
        ] {
            global.smoothSimTrackpad = globalOn
            app.inherit = inherit
            app.scroll.smoothSimTrackpad = ownOn
            XCTAssertEqual(ScrollPoster.trackpadStyleIsOn(application: app, global: global), expected, "global \(globalOn), inherit \(inherit), own \(ownOn)")
        }
        global.smoothSimTrackpad = true
        XCTAssertTrue(ScrollPoster.trackpadStyleIsOn(application: nil, global: global))
        global.smoothSimTrackpad = false
        XCTAssertFalse(ScrollPoster.trackpadStyleIsOn(application: nil, global: global))
    }

    func testMayLookIntoBundle_onlyInTheApplicationsFoldersAndSystem() {
        let home = "/Users/someone"
        func may(_ path: String) -> Bool { return ScrollUtils.mayLookIntoBundle(atPath: path, homeDirectory: home) }
        XCTAssertTrue(may("/Applications/Google Chrome.app"))
        XCTAssertTrue(may("/Applications/Utilities/Terminal.app"))
        XCTAssertTrue(may("/Applications/Setapp/Editor.app"))
        XCTAssertTrue(may("/System/Applications/Notes.app"))
        XCTAssertTrue(may("/System/Library/CoreServices/Finder.app"))
        XCTAssertTrue(may("/Users/someone/Applications/Chrome Apps.localized/Mail.app"))

        XCTAssertFalse(may("/Users/someone/Documents/Editor.app"))
        XCTAssertFalse(may("/Users/someone/Desktop/Editor.app"))
        XCTAssertFalse(may("/Users/someone/Downloads/Editor.app"))
        XCTAssertFalse(may("/Users/other/Applications/Editor.app"), "another user's")
        XCTAssertFalse(may("/Users/someone/ApplicationsOld/Editor.app"))
        XCTAssertFalse(may("/Volumes/Share/Editor.app"))
        XCTAssertFalse(may("/System/Volumes/Data/Users/someone/Documents/Editor.app"), "the data volume leads to every user's folders")
        XCTAssertFalse(may("/Applications/../Users/someone/Documents/Editor.app"))
        XCTAssertFalse(may("/Applications"))
        XCTAssertFalse(may("Applications/Editor.app"))
        XCTAssertFalse(may(""))
    }
}

// MARK: - The system log

/// The diagnostics the owner reads with `log show` (docs/troubleshooting.md, "Diagnostics"): they have to say
/// what really happened, and cost nothing per event.
final class ScrollSystemLogTests: XCTestCase {

    /// macOS 27 hides menu item images unless asked: the action menu keeps its symbols.
    func testActionMenuKeepsItsSymbolsVisible() {
        let menu = NSMenu()
        ShortcutManager.buildShortcutMenu(into: menu, target: self, action: #selector(NSObject.copy))
        ShortcutManager.addSymbols(to: menu)
        var withImage = 0
        func check(_ menu: NSMenu) {
            for item in menu.items {
                if item.image != nil {
                    withImage += 1
                    if #available(macOS 27.0, *) {
                        XCTAssertEqual(item.preferredImageVisibility, .visible, item.title)
                    }
                }
                if let submenu = item.submenu { check(submenu) }
            }
        }
        check(menu)
        XCTAssertGreaterThan(withImage, 40, "categories and actions carry symbols")
    }

    override func tearDown() {
        ScrollSystemLog.passthroughObserverForTests = nil
        ScrollSystemLog.resetPassthroughForTests()
        super.tearDown()
    }

    /// An app with its own Duration: the line used to give the global Duration instead.
    func testSessionLine_givesTheDurationTheWheelEventsUsed() throws {
        XCTAssertEqual(Options.shared.scroll.duration, OPTIONS_SCROLL_DEFAULT().duration, "the global Duration is the default")
        for duration in [2.0, 4.6] {
            let rig = ScrollClassicRig(duration: duration)
            rig.wheel(10, at: 0)
            rig.run(until: 3)
            let session = try XCTUnwrap(rig.sessions.first)
            XCTAssertEqual(session.duration, duration, accuracy: 0.005)
            let line = ScrollSystemLog.message(for: session, ended: .glidedOut)
            XCTAssertTrue(line.contains(String(format: "Duration %.2f", duration)), line)
        }
    }

    func testSessionLine_saysWhetherTheScrollWentOutAsGestures() {
        var session = ScrollSystemLog.Session()
        session.inputs = 6
        session.touches = 1
        XCTAssertTrue(ScrollSystemLog.message(for: session, ended: .glidedOut).contains("trackpad-style off, ended"))
        session.trackpadStyleWithheld = true
        XCTAssertTrue(ScrollSystemLog.message(for: session, ended: .glidedOut).contains("trackpad-style off (not sent to this app), ended"))
        session.trackpadStyleWithheld = false
        session.trackpadStyle = true
        XCTAssertTrue(ScrollSystemLog.message(for: session, ended: .glidedOut).contains("trackpad-style on (1 gesture), ended"))
        session.touches = 3
        XCTAssertTrue(ScrollSystemLog.message(for: session, ended: .glidedOut).contains("trackpad-style on (3 gestures), ended"))
    }

    func testDurationForTransition_invertsTheSliderMapping() {
        for duration in stride(from: 1.0, through: 5.0, by: 0.05) {
            let transition = OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)
            XCTAssertEqual(ScrollSystemLog.duration(forTransition: transition), duration, accuracy: 0.005, "\(duration)")
        }
    }

    /// Smoothing switched off: the reason used to read "one axis not smoothed", and the
    /// branch meant for this case could never run.
    func testWheelEventWithSmoothingOff_isLoggedAsSmoothingOff() throws {
        let saved = Options.shared.scroll.smooth
        defer { Options.shared.scroll.smooth = saved }
        Options.shared.scroll.smooth = false
        var reasons: [ScrollSystemLog.PassthroughReason] = []
        ScrollSystemLog.passthroughObserverForTests = { reasons.append($0) }
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))

        let result = ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .scrollWheel, event, nil)

        XCTAssertNotNil(result, "the event goes on unchanged")
        XCTAssertEqual(reasons, [.smoothingOff])
    }

    func testPassthroughReason_saysWhetherSmoothingWasOnAtAll() {
        XCTAssertEqual(ScrollCore.passthroughReason(smoothingEnabled: false), .smoothingOff)
        XCTAssertEqual(ScrollCore.passthroughReason(smoothingEnabled: true), .axisNotSmoothed)
    }

    // MARK: A wheel event the poster cannot take, through the scroll tap

    /// The scroll tap with the shared poster on a stand-in for the display, the settings a
    /// wheel event is smoothed with, and no app rule. Call `restore` at the end.
    private func scrollTapWithAStandInDisplay() -> (display: FakeDisplay, restore: () -> Void) {
        let poster = ScrollPoster.shared
        let savedFactory = poster.makeDisplayLink
        let saved = (Options.shared.scroll.smooth, Options.shared.scroll.reverse, Options.shared.scroll.smoothHorizontal,
                     Options.shared.scroll.step, Options.shared.application.allowlist, ScrollCore.posterInputObserverForTests)
        poster.stop()
        poster.dropDisplayLinkForTests()
        poster.clearRecreateCooldownForTests()
        let display = FakeDisplay(for: poster)
        Options.shared.scroll.smooth = true
        Options.shared.scroll.reverse = false
        Options.shared.application.allowlist = false
        ScrollCore.posterInputObserverForTests = nil
        ScrollCore.shared.blockSmooth = false
        ScrollCore.shared.toggleScroll = false
        ScrollCore.shared.handover = ScrollHandover()
        ScrollUtils.shared.treatAsRemoteForTests(sourcePID: nil)
        return (display, {
            poster.stop()
            poster.dropDisplayLinkForTests()
            poster.makeDisplayLink = savedFactory
            poster.clearRecreateCooldownForTests()
            Options.shared.scroll.smooth = saved.0
            Options.shared.scroll.reverse = saved.1
            Options.shared.scroll.smoothHorizontal = saved.2
            Options.shared.scroll.step = saved.3
            Options.shared.application.allowlist = saved.4
            ScrollCore.posterInputObserverForTests = saved.5
        })
    }

    private func wheelEvent(lines y: Int64, x: Int64 = 0) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: y)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(y))
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: Double(y * 10))
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: x)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: Double(x))
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: Double(x * 10))
        return event
    }

    private func tap(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        return ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .scrollWheel, event, nil)
    }

    /// C1 through the tap: with no display link (the display is off) the wheel event goes
    /// on as it came and the poster is left alone. It used to be fed to the poster as well.
    func testWheelEventWithoutADisplayLink_goesOnAndThePosterIsLeftAlone() throws {
        let (display, restore) = scrollTapWithAStandInDisplay()
        defer { restore() }
        display.isOn = false
        var reasons: [ScrollSystemLog.PassthroughReason] = []
        ScrollSystemLog.passthroughObserverForTests = { reasons.append($0) }
        let event = try wheelEvent(lines: -2)

        let result = tap(event)

        XCTAssertTrue(result?.takeUnretainedValue() === event, "the event goes on")
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), -2, "with its distance")
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1), -20)
        XCTAssertEqual(reasons, [.noDisplayLink])
        XCTAssertFalse(ScrollPoster.shared.isGliding, "the poster was not fed")
        XCTAssertEqual(ScrollPoster.shared.motionStateForTests.buffer.y, 0)
    }

    /// The same with one axis smoothed and the other let through: the axis the poster could
    /// not take stays in the event (it was cleared, and its distance was lost).
    func testWheelEventWithoutADisplayLink_keepsTheAxisThePosterCouldNotTake() throws {
        let (display, restore) = scrollTapWithAStandInDisplay()
        defer { restore() }
        Options.shared.scroll.smoothHorizontal = false
        var reasons: [ScrollSystemLog.PassthroughReason] = []
        ScrollSystemLog.passthroughObserverForTests = { reasons.append($0) }

        display.isOn = false
        let unsmoothed = try wheelEvent(lines: -2, x: 3)
        XCTAssertNotNil(tap(unsmoothed))
        XCTAssertEqual(unsmoothed.getIntegerValueField(.scrollWheelEventDeltaAxis1), -2, "vertical: not taken, so it stays")
        XCTAssertEqual(unsmoothed.getIntegerValueField(.scrollWheelEventDeltaAxis2), 3)
        XCTAssertEqual(reasons, [.axisNotSmoothed, .noDisplayLink])

        // With a display link the poster takes the vertical axis and the event goes on with the other.
        display.isOn = true
        ScrollPoster.shared.clearRecreateCooldownForTests()
        let smoothed = try wheelEvent(lines: -2, x: 3)
        XCTAssertNotNil(tap(smoothed))
        XCTAssertEqual(smoothed.getIntegerValueField(.scrollWheelEventDeltaAxis1), 0, "vertical: the poster posts it")
        XCTAssertEqual(smoothed.getIntegerValueField(.scrollWheelEventDeltaAxis2), 3)
        XCTAssertTrue(ScrollPoster.shared.isGliding)
    }

    /// With a display link the event is swallowed and the poster glides.
    func testWheelEventWithADisplayLink_isTakenByThePoster() throws {
        let (display, restore) = scrollTapWithAStandInDisplay()
        defer { restore() }
        var reasons: [ScrollSystemLog.PassthroughReason] = []
        ScrollSystemLog.passthroughObserverForTests = { reasons.append($0) }

        XCTAssertNil(tap(try wheelEvent(lines: -1)), "swallowed: the poster posts the frames")

        XCTAssertEqual(reasons, [])
        XCTAssertTrue(ScrollPoster.shared.isGliding)
        XCTAssertEqual(ScrollPoster.shared.motionStateForTests.buffer.y, -33.6 * Options.shared.scroll.speed, accuracy: 1e-9)
        XCTAssertEqual(display.made.first?.isRunning, true)
    }

    /// A display link that runs and sends no frames (Mos #1025, #1040): the wheel event that
    /// finds it so goes on raw, in the user's direction ("Reverse wheel direction" on here),
    /// and the log says why. It used to be swallowed, with nothing posted.
    func testWheelEventWhileTheDisplayLinkSendsNoFrames_goesOnRawInTheUsersDirection() throws {
        let (display, restore) = scrollTapWithAStandInDisplay()
        let poster = ScrollPoster.shared
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        let savedVertical = Options.shared.scroll.reverseVertical
        defer {
            // A frame ends the silence: the shared poster is left as it was found. What
            // that frame queued on the main queue runs here, not in a later test.
            poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: clock)
            drainMainQueue()
            poster.inputClockForTests = nil
            Options.shared.scroll.reverseVertical = savedVertical
            restore()
        }
        Options.shared.scroll.reverse = true
        Options.shared.scroll.reverseVertical = true
        var reasons: [ScrollSystemLog.PassthroughReason] = []
        ScrollSystemLog.passthroughObserverForTests = { reasons.append($0) }

        XCTAssertNil(tap(try wheelEvent(lines: -1)), "taken: its link was just started")
        clock += 0.15
        let raw = try wheelEvent(lines: -2)
        XCTAssertTrue(tap(raw)?.takeUnretainedValue() === raw, "the event goes on")
        XCTAssertEqual(raw.getIntegerValueField(.scrollWheelEventDeltaAxis1), 2, "unsmoothed, reversed as the user wants it")
        XCTAssertEqual(raw.getDoubleValueField(.scrollWheelEventPointDeltaAxis1), 20)
        XCTAssertEqual(reasons, [.silentDisplayLink])
        drainMainQueue()
        XCTAssertEqual(display.made.count, 2, "the link was replaced")
        XCTAssertFalse(poster.isGliding)
    }

    private func drainMainQueue() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2)
    }

    /// "Scroll sideways" on a key other than Shift (here a mouse button or ⌥: the event
    /// carries no Shift) and an event that goes on raw: only the poster turns the wheel
    /// sideways, so the raw event stays vertical and must take the vertical rule of "Reverse
    /// wheel direction". It took the horizontal one, and scrolled against the user's
    /// setting. With Shift, macOS turns the event sideways itself: the horizontal rule fits.
    func testARawEventWhileScrollingSidewaysWithoutShift_takesTheVerticalReverseRule() throws {
        let (_, restore) = scrollTapWithAStandInDisplay()
        let poster = ScrollPoster.shared
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        let saved = (Options.shared.scroll.reverseVertical, Options.shared.scroll.reverseHorizontal)
        defer {
            poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: clock)
            drainMainQueue()
            poster.inputClockForTests = nil
            ScrollCore.shared.toggleScroll = false
            Options.shared.scroll.reverseVertical = saved.0
            Options.shared.scroll.reverseHorizontal = saved.1
            restore()
        }
        Options.shared.scroll.reverse = true
        Options.shared.scroll.reverseVertical = true
        Options.shared.scroll.reverseHorizontal = false
        Options.shared.scroll.smoothHorizontal = true
        ScrollCore.shared.toggleScroll = true

        XCTAssertNil(tap(try wheelEvent(lines: -1)), "taken: smoothed sideways")
        clock += 0.15
        let raw = try wheelEvent(lines: -2)
        XCTAssertTrue(tap(raw)?.takeUnretainedValue() === raw, "the event goes on (the link is silent)")
        XCTAssertEqual(raw.getIntegerValueField(.scrollWheelEventDeltaAxis1), 2, "vertical, reversed by the vertical rule")
        XCTAssertEqual(raw.getDoubleValueField(.scrollWheelEventPointDeltaAxis1), 20)
        XCTAssertEqual(raw.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), 2)

        // With Shift held the same raw event is turned sideways by macOS: the horizontal rule.
        clock += 0.02
        let shifted = try wheelEvent(lines: -2)
        shifted.flags = .maskShift
        XCTAssertTrue(tap(shifted)?.takeUnretainedValue() === shifted)
        XCTAssertEqual(shifted.getIntegerValueField(.scrollWheelEventDeltaAxis1), -2, "not reversed: the horizontal rule is off")
    }

    /// The rule alone: the event's own vertical delta takes the vertical rule, except while
    /// "Scroll sideways" holds with Shift (macOS turns that event sideways).
    func testReversesRawVertical() {
        for (vertical, horizontal) in [(false, false), (true, false), (false, true), (true, true)] {
            XCTAssertEqual(ScrollCore.reversesRawVertical(shiftsToSideways: false, carriesShift: false,
                                                          reverseVertical: vertical, reverseHorizontal: horizontal), vertical)
            XCTAssertEqual(ScrollCore.reversesRawVertical(shiftsToSideways: false, carriesShift: true,
                                                          reverseVertical: vertical, reverseHorizontal: horizontal), vertical)
            XCTAssertEqual(ScrollCore.reversesRawVertical(shiftsToSideways: true, carriesShift: false,
                                                          reverseVertical: vertical, reverseHorizontal: horizontal), vertical,
                           "a button or ⌥: the event stays vertical")
            XCTAssertEqual(ScrollCore.reversesRawVertical(shiftsToSideways: true, carriesShift: true,
                                                          reverseVertical: vertical, reverseHorizontal: horizontal), horizontal,
                           "Shift: macOS turns it sideways")
        }
    }

    /// C6 through the tap: a stored Step that is no finite number. The event goes on
    /// unsmoothed and the poster is not fed (it used to take a distance no frame can reach:
    /// nothing moved, the scroll never ended, the display link ran on).
    func testWheelEventWithAStepThatIsNoNumber_goesOnUnsmoothed() throws {
        let (display, restore) = scrollTapWithAStandInDisplay()
        defer { restore() }
        var reasons: [ScrollSystemLog.PassthroughReason] = []
        ScrollSystemLog.passthroughObserverForTests = { reasons.append($0) }
        for step in [Double.infinity, .nan, 1e308] {
            Options.shared.scroll.step = step
            let event = try wheelEvent(lines: -2)
            XCTAssertTrue(tap(event)?.takeUnretainedValue() === event, "Step \(step)")
            XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), -2, "Step \(step)")
        }
        XCTAssertEqual(reasons, [.unusableSettings, .unusableSettings, .unusableSettings])
        XCTAssertFalse(ScrollPoster.shared.isGliding)
        XCTAssertEqual(display.tries, 0)
        XCTAssertEqual(ScrollSystemLog.PassthroughReason.unusableSettings.text, "Step or Speed is not a finite number")
    }

    /// Scrollio's own frames come back to the tap marked: they go on untouched (not smoothed
    /// again, not reversed, not counted).
    func testScrolliosOwnFrames_passTheTapUntouched() throws {
        let (_, restore) = scrollTapWithAStandInDisplay()
        defer { restore() }
        Options.shared.scroll.reverse = true
        var reasons: [ScrollSystemLog.PassthroughReason] = []
        ScrollSystemLog.passthroughObserverForTests = { reasons.append($0) }
        let frame = try wheelEvent(lines: -2)
        ScrollOutgoingFrame(y: -17, x: 0).write(to: frame)
        ScrollUtils.shared.markSyntheticSmoothEvent(frame)

        XCTAssertTrue(tap(frame)?.takeUnretainedValue() === frame)

        XCTAssertEqual(frame.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), -17, "not reversed")
        XCTAssertEqual(frame.getIntegerValueField(.scrollWheelEventDeltaAxis1), -2)
        XCTAssertEqual(reasons, [])
        XCTAssertFalse(ScrollPoster.shared.isGliding, "not smoothed again")
    }

    // MARK: Why a scroll ended

    /// The scroll's line says why it ended. It used to say "ended MomentumEnd" for every
    /// scroll, the ones a click or a finger cut short among them.
    func testSessionLine_saysWhyTheScrollEnded() {
        var session = ScrollSystemLog.Session()
        session.inputs = 1
        session.inputDistance = 211.68
        session.frames = 26
        session.postedDistance = 205
        session.largestFrame = 16
        session.transition = 0.158
        XCTAssertEqual(
            ScrollSystemLog.message(for: session, ended: .glidedOut),
            "scroll: 1 wheel events 212 px in -> 26 frames 205 px out (largest 16), wheel 0 ms, glide after the last event 0 ms, Duration 3.69 (tau 97 ms), trackpad-style off, ended: glided out"
        )
        let reasons: [ScrollSystemLog.EndReason: String] = [
            .glidedOut: "glided out", .leftClick: "left click", .fingerOnTrackpad: "a finger on the trackpad",
            .anotherApp: "the wheel went on in another app", .settingChanged: "trackpad-style was switched",
            .axisChanged: "the wheel turned between up-down and sideways",
            .tapRestarted: "the scroll tap was restarted", .keeper: "ended by the keeper", .stopped: "stopped",
        ]
        for (reason, text) in reasons {
            XCTAssertTrue(ScrollSystemLog.message(for: session, ended: reason).hasSuffix(", ended: \(text)"), text)
        }
    }

    /// Each way a scroll ends gives its own reason.
    func testEveryWayAScrollEnds_isToldApartInTheLog() {
        var ended: [ScrollSystemLog.EndReason] = []
        ScrollSystemLog.sessionObserverForTests = { ended.append($1) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }
        func scroll() -> ScrollClassicRig {
            let rig = ScrollClassicRig(duration: 3.69)
            rig.input(211.68, notch: 211.68, at: 0, targetPID: 100)
            rig.run(until: 0.1)
            return rig
        }
        let glides = scroll()
        glides.run(until: 3)
        XCTAssertTrue(ScrollCore.stopWheelGlide(forTrackpadScrollPhase: 1, poster: scroll().poster))
        scroll().poster.stop(reason: .leftClick)
        scroll().poster.stop(reason: .tapRestarted)
        scroll().poster.stop()
        scroll().input(211.68, notch: 211.68, at: 0.1, targetPID: 200)
        scroll().poster.changeFormForTests(simTrackpadEnabled: true)

        XCTAssertEqual(ended, [.glidedOut, .fingerOnTrackpad, .leftClick, .tapRestarted, .stopped, .anotherApp, .settingChanged])
    }

    /// One line per reason every few seconds, with the count of the events it stands for;
    /// the detail is only built for a line that is written.
    func testPassthrough_isRateLimitedPerReasonAndBuildsNothingWhileQuiet() {
        ScrollSystemLog.resetPassthroughForTests()
        var built = 0
        let detail = { () -> String in built += 1; return "x" }

        let first = ScrollSystemLog.notePassthrough(.smoothingOff, now: 100, detail: detail)
        XCTAssertEqual(first, "wheel events let through unsmoothed (1): smoothing is off for this event (x)")
        for step in 1...50 {
            XCTAssertNil(ScrollSystemLog.notePassthrough(.smoothingOff, now: 100 + Double(step) * 0.05, detail: detail))
        }
        XCTAssertEqual(built, 1, "no detail string per event")
        XCTAssertNotNil(ScrollSystemLog.notePassthrough(.trackpad, now: 101), "another reason has its own limit")
        let next = ScrollSystemLog.notePassthrough(.smoothingOff, now: 100 + ScrollSystemLog.passthroughInterval, detail: detail)
        XCTAssertEqual(next, "wheel events let through unsmoothed (51): smoothing is off for this event (x)")
    }

    /// The thumb wheel's line, one per roll: the tuning of its functions is read from it on the
    /// owner's machine, so its wording is part of the contract.
    func testThumbWheelLine_saysWhatTheWheelSentAndWhatRan() {
        var roll = ScrollSystemLog.ThumbWheelRoll(id: 1, settings: ThumbWheelSettings(function: .tabs), at: 10)
        roll.events = 14
        roll.lastEventAt = 10.62
        roll.longestGap = 0.085
        roll.lines = -9
        roll.fixed = -9.4
        roll.largestFixed = 1.25
        roll.points = -212
        roll.largestPoints = 31
        roll.directionChanges = 1
        roll.stepsNext = 3
        roll.stepsPrevious = 1
        roll.travel = 14
        XCTAssertEqual(
            ScrollSystemLog.thumbWheelMessage(for: roll),
            "thumb wheel: 14 events in 620 ms (longest gap 85 ms), lines -9, fixed -9.40 (largest 1.25), points -212 (largest 31), 1 direction change, not continuous, switch tabs x1.00, travel 14.0: 3 steps next, 1 previous; ticks held 0, dropped 0"
        )

        var one = ScrollSystemLog.ThumbWheelRoll(id: 2, settings: .default, at: 5)
        one.add(ThumbWheelEvent(lineDelta: 1, fixedDelta: 1, pointDelta: 10, isContinuous: true), at: 5)
        XCTAssertEqual(
            ScrollSystemLog.thumbWheelMessage(for: one),
            "thumb wheel: 1 event in 0 ms (longest gap 0 ms), lines 1, fixed 1.00 (largest 1.00), points 10 (largest 10), 0 direction changes, continuous, scroll sideways x1.00, travel 0.0: 0 steps"
        )

        var swapped = ScrollSystemLog.ThumbWheelRoll(id: 3, settings: ThumbWheelSettings(function: .volume, speed: 1.5, swapsDirection: true), at: 0)
        swapped.add(ThumbWheelEvent(lineDelta: 2, fixedDelta: 2.25, pointDelta: 24, isContinuous: false), travel: -1.5, at: 0)
        swapped.add(ThumbWheelEvent(lineDelta: -1, fixedDelta: -0.5, pointDelta: -31, isContinuous: true), travel: 1.5, at: 0.05)
        swapped.add(ThumbWheelEvent(lineDelta: -1, fixedDelta: -0.5, pointDelta: -9, isContinuous: false), travel: 1.5, at: 0.08)
        swapped.pendingSteps = 2
        swapped.stepsRan(-1)
        XCTAssertEqual(swapped.pendingSteps, 1, "one still to run: not counted")
        XCTAssertEqual(
            ScrollSystemLog.thumbWheelMessage(for: swapped),
            "thumb wheel: 3 events in 80 ms (longest gap 50 ms), lines 0, fixed 1.25 (largest 2.25), points -16 (largest 31), 1 direction change, partly continuous (1 of 3), volume x1.50 swapped, travel 4.5: 1 step previous; ticks held 0, dropped 0"
        )
        swapped.stepsRan(2)
        XCTAssertTrue(ScrollSystemLog.thumbWheelMessage(for: swapped).hasSuffix(": 2 steps next, 1 previous; ticks held 0, dropped 0"))
        swapped.pendingSteps = 13
        swapped.stepsDropped(12)
        XCTAssertEqual(swapped.pendingSteps, 1)
        XCTAssertTrue(ScrollSystemLog.thumbWheelMessage(for: swapped).hasSuffix("volume x1.50 swapped, travel 4.5: 2 steps next, 1 previous, 12 dropped; ticks held 0, dropped 0"),
                      "the steps the pacer dropped, only when there are any")
        XCTAssertEqual(
            ThumbWheelFunction.allCases.map(\.logName),
            ["scroll sideways", "zoom", "switch tabs", "switch desktops", "back and forward", "volume"]
        )
    }
}
