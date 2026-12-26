import XCTest
import os
@testable import Scrollio_Debug

/// How a scroll session ends. The display link thread finds the motion finished, but it
/// does not end the session itself: it asks the main thread, and the request is dropped
/// when a wheel input arrived in the meantime.
///
/// Before, the display link thread called `stop` itself, after giving up the state lock:
/// a wheel tick arriving in that gap was wiped by the reset although its event had already
/// been swallowed, and `stop` touched main-thread state (the display link reference, the
/// running-application cache of ScrollUtils) from the wrong thread.
///
/// Nothing is posted here: frames go to the recorder.
final class ScrollPosterStopHandoffTests: XCTestCase {

    private let frameInterval = 1.0 / 60.0
    private let start = 100.0

    private var phases: ScrollPhase!
    private var poster: ScrollPoster!
    private var frames: [ScrollOutgoingFrame] = []
    private var now = 0.0

    override func setUp() {
        super.setUp()
        phases = ScrollPhase()
        poster = ScrollPoster(phases: phases, dispatchContext: ScrollDispatchContext())
        frames = []
        now = start
        poster.frameRecorderForTests = { [unowned self] frame in
            self.frames.append(frame)
        }
        poster.setConfigForTests(simTrackpadEnabled: false)
    }

    override func tearDown() {
        poster = nil
        phases = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func input(_ y: Double) -> ScrollPosterInput {
        let trans = OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: 3.13)
        return ScrollPosterInput(y: y, x: 0, notch: abs(y), duration: trans)
    }

    private func wheel(_ y: Double) {
        poster.inputForTests(input(y), at: now)
    }

    /// Runs display frames until one asks for the stop (at most 20 simulated seconds).
    private func runUntilStopRequest(file: StaticString = #filePath, line: UInt = #line) -> ScrollStopRequest? {
        for _ in 0..<1200 {
            now += frameInterval
            if let request = poster.displayLinkFrameForTests(frameInterval: frameInterval, now: now) {
                return request
            }
        }
        XCTFail("the motion never asked to stop", file: file, line: line)
        return nil
    }

    /// Runs `count` more frames and returns the requests they make.
    private func runFrames(_ count: Int) -> [ScrollStopRequest] {
        var requests: [ScrollStopRequest] = []
        for _ in 0..<count {
            now += frameInterval
            if let request = poster.displayLinkFrameForTests(frameInterval: frameInterval, now: now) {
                requests.append(request)
            }
        }
        return requests
    }

    private var movedY: Double { return frames.reduce(0) { $0 + $1.y } }

    private func drainMainQueue() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2)
    }

    // MARK: - The request

    func testAFinishedMotionAsksForAStopInsteadOfStopping() throws {
        wheel(40)
        let request = try XCTUnwrap(runUntilStopRequest())

        // The frame only asked: the session state is still there.
        XCTAssertNotEqual(poster.motionStateForTests.current.y, 0)

        XCTAssertTrue(poster.performRequestedStop(request))
        XCTAssertEqual(poster.motionStateForTests.current.y, 0)
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 0)
        XCTAssertEqual(phases.phase, .Idle)
    }

    func testOnlyOneRequestIsMadePerWheelInput() throws {
        wheel(40)
        _ = try XCTUnwrap(runUntilStopRequest())
        XCTAssertTrue(runFrames(30).isEmpty)
    }

    // MARK: - A wheel tick after the request

    /// The regression: the tick used to be wiped by the reset of the stop.
    func testAWheelTickAfterTheRequestIsKept() throws {
        wheel(40)
        let request = try XCTUnwrap(runUntilStopRequest())
        let movedBefore = movedY

        // The tick arrives on the main thread before the requested stop runs there.
        wheel(40)
        XCTAssertFalse(poster.performRequestedStop(request), "a stale request must do nothing")

        let state = poster.motionStateForTests
        XCTAssertEqual(state.buffer.y - state.current.y, 40, accuracy: 1.0, "the tick's distance is still to be scrolled")

        // The display link is still running: it scrolls the tick and then asks again.
        let second = try XCTUnwrap(runUntilStopRequest())
        XCTAssertNotEqual(second.inputSequence, request.inputSequence)
        // (Frames under the dead zone are not posted: the last few pixels stay unsent.)
        XCTAssertEqual(movedY - movedBefore, 37, accuracy: 4.0)
        XCTAssertTrue(poster.performRequestedStop(second))
        XCTAssertEqual(poster.motionStateForTests.current.y, 0)
    }

    func testAStaleRequestStaysStaleAfterLaterInputs() throws {
        wheel(40)
        let request = try XCTUnwrap(runUntilStopRequest())
        wheel(40)
        wheel(40)
        _ = runFrames(5)
        XCTAssertFalse(poster.performRequestedStop(request))
        XCTAssertNotEqual(poster.motionStateForTests.buffer.y, 0)
    }

    // MARK: - A stop from the main thread in between

    /// A click or a tap restart stops the session directly. The request that is still on its
    /// way is stale then: nothing is left to stop, and it must change and post nothing.
    /// (It used to run a second stop on the idle session, which moved the dispatch generation
    /// once more and could drop the closing frame the first stop had just queued.)
    func testARequestAfterADirectStopIsHarmless() throws {
        poster.setConfigForTests(simTrackpadEnabled: true)
        wheel(40)
        let request = try XCTUnwrap(runUntilStopRequest())
        poster.stop()
        let framesAfterDirectStop = frames.count

        XCTAssertFalse(poster.performRequestedStop(request), "stale: the scroll was ended meanwhile")
        XCTAssertEqual(frames.count, framesAfterDirectStop)
        XCTAssertEqual(phases.phase, .Idle)
        XCTAssertEqual(poster.motionStateForTests.current.y, 0)
    }

    // MARK: - The diagnostics line of a Debug build

    /// The drop counters are cumulative: after the first dropped frame every stop wrote the
    /// same line again. A line is written when they changed.
    func testTheDiagnosticsLineIsWrittenOnlyWhenTheDropsChanged() {
        typealias Drops = ScrollPoster.DropCounts
        XCTAssertFalse(Drops().isLogDue(lastLogged: Drops()), "nothing dropped: no line")
        let one = Drops(byGeneration: 1)
        XCTAssertTrue(one.isLogDue(lastLogged: Drops()))
        XCTAssertFalse(one.isLogDue(lastLogged: one), "the same counts: no second line")
        XCTAssertTrue(Drops(byGeneration: 1, byTTL: 2).isLogDue(lastLogged: one))
        XCTAssertTrue(Drops(byGeneration: 1, snapshotFailures: 1).isLogDue(lastLogged: one))
    }

    // MARK: - Threads

    /// The display link callback, run on a background thread like the real one, leaves the
    /// session alone; the stop happens once the main queue runs.
    func testTheDisplayLinkThreadHandsTheStopToTheMainThread() {
        wheel(40)
        let finished = DispatchSemaphore(value: 0)
        let poster = self.poster!
        let frameInterval = self.frameInterval
        var time = now

        DispatchQueue.global(qos: .userInteractive).async {
            for _ in 0..<1200 {
                time += frameInterval
                poster.displayLinkCallbackForTests(frameInterval: frameInterval, now: time)
            }
            finished.signal()
        }
        // The main thread is busy here, as it can be when the real callback fires.
        XCTAssertEqual(finished.wait(timeout: .now() + 10), .success)

        XCTAssertNotEqual(poster.motionStateForTests.current.y, 0,
                          "the background thread must not have ended the session")
        XCTAssertNotEqual(phases.phase, .Idle)

        drainMainQueue()
        XCTAssertEqual(poster.motionStateForTests.current.y, 0)
        XCTAssertEqual(phases.phase, .Idle)
    }

    /// The same with a tick that reaches the main thread first: the queued stop finds itself
    /// stale and the tick survives.
    func testAQueuedStopIsDroppedWhenATickArrivesFirst() {
        wheel(40)
        let finished = DispatchSemaphore(value: 0)
        let poster = self.poster!
        let frameInterval = self.frameInterval
        var time = now

        DispatchQueue.global(qos: .userInteractive).async {
            for _ in 0..<1200 {
                time += frameInterval
                poster.displayLinkCallbackForTests(frameInterval: frameInterval, now: time)
            }
            finished.signal()
        }
        XCTAssertEqual(finished.wait(timeout: .now() + 10), .success)

        // Still on the main thread, ahead of the queued stop.
        poster.inputForTests(input(40), at: start + 1200 * frameInterval)
        drainMainQueue()

        let state = poster.motionStateForTests
        XCTAssertEqual(state.buffer.y - state.current.y, 40, accuracy: 1.0)
    }
}

/// When a replaced display link runs. A recreated link used to be started always: from the
/// screen-change observer (which runs while paused or asleep too) or the keeper it then ran
/// at the display's rate until the next scroll ended, and that scroll's tryStart, finding it
/// running, skipped following the display under the pointer.
///
/// These use real display links (no session, nothing posted); without a display to make
/// or start one they are skipped.
final class ScrollPosterDisplayLinkTests: XCTestCase {

    private var poster: ScrollPoster!

    override func setUp() {
        super.setUp()
        poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: ScrollDispatchContext())
    }

    override func tearDown() {
        poster.stop()
        poster.stopKeeper()
        poster = nil
        super.tearDown()
    }

    private func requireDisplayLink() throws {
        guard poster.isAvailable else { throw XCTSkip("no display link can be made here") }
    }

    private func requireRunning() throws {
        guard poster.isDisplayLinkRunningForTests else { throw XCTSkip("the display link cannot be started here") }
    }

    func testTheRule() {
        XCTAssertFalse(ScrollPoster.startsRecreatedDisplayLink(replacedWasRunning: false, scrollWaiting: false))
        XCTAssertTrue(ScrollPoster.startsRecreatedDisplayLink(replacedWasRunning: true, scrollWaiting: false))
        XCTAssertTrue(ScrollPoster.startsRecreatedDisplayLink(replacedWasRunning: false, scrollWaiting: true))
    }

    /// A display change while nothing scrolls (or while paused): the new link waits.
    func testAnIdleLinkThatIsReplacedStaysIdle() throws {
        poster.create()
        try requireDisplayLink()
        XCTAssertFalse(poster.isDisplayLinkRunningForTests)
        let replaced = poster.displayLinkForTests

        XCTAssertTrue(poster.recreateDisplayLink())
        XCTAssertTrue(poster.isAvailable)
        XCTAssertTrue(poster.displayLinkForTests !== replaced, "a new link")
        XCTAssertFalse(poster.isDisplayLinkRunningForTests, "nothing would stop it before the next scroll ends")

        // The next wheel event starts it, as before.
        poster.tryStart()
        try requireRunning()
    }

    /// A display change during a glide: the glide goes on with the new link.
    func testALinkReplacedDuringAGlideRuns() throws {
        poster.create()
        try requireDisplayLink()
        poster.tryStart()
        try requireRunning()
        poster.clearRecreateCooldownForTests()
        let replaced = poster.displayLinkForTests

        XCTAssertTrue(poster.recreateDisplayLink())
        XCTAssertTrue(poster.displayLinkForTests !== replaced)
        XCTAssertTrue(poster.isDisplayLinkRunningForTests)
        if let replaced = replaced {
            XCTAssertFalse(replaced.isRunning, "the replaced link is stopped")
        }

        poster.stop()
        XCTAssertFalse(poster.isDisplayLinkRunningForTests)
    }

    /// The keeper finds no link: it makes one and leaves it to the next scroll.
    func testTheKeeperMakesAMissingLinkWithoutStartingIt() throws {
        XCTAssertFalse(poster.isAvailable)
        poster.healthCheckForTests()
        try requireDisplayLink()
        XCTAssertFalse(poster.isDisplayLinkRunningForTests)
    }

    /// A wheel event that finds no link at all: the new link starts at once.
    func testAWheelEventWithoutALinkStartsTheNewOne() throws {
        XCTAssertFalse(poster.isAvailable)
        poster.tryStart()
        try requireDisplayLink()
        let startedByTheWheelEvent = poster.isDisplayLinkRunningForTests
        if !startedByTheWheelEvent, let link = poster.displayLinkForTests,
           link.start() != kCVReturnSuccess {
            throw XCTSkip("the display link cannot be started here")
        }
        XCTAssertTrue(startedByTheWheelEvent)
    }

    // MARK: - With a stand-in for the display (these run with the display off too)

    private func wheelEvent(targetPID: Int64 = 4242) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        event.setIntegerValueField(.eventTargetUnixProcessID, value: targetPID)
        return event
    }

    private func input(_ y: Double = 211.68) -> ScrollPosterInput {
        return ScrollPosterInput(y: y, x: 0, notch: abs(y), duration: OPTIONS_SCROLL_DEFAULT().durationTransition)
    }

    /// `stop()` ends the display link. (The test with a real link is skipped while the
    /// display is off, and a `stop()` that left the link running went unnoticed there.)
    func testStopEndsTheDisplayLink() throws {
        let display = FakeDisplay(for: poster)
        XCTAssertTrue(poster.create())
        let link = try XCTUnwrap(display.made.first)
        XCTAssertFalse(link.isRunning, "made, not started")
        XCTAssertTrue(poster.tryStart())
        XCTAssertTrue(link.isRunning)
        XCTAssertEqual(link.follows, 1, "tied to the display under the pointer before it runs")

        poster.stop()

        XCTAssertFalse(link.isRunning)
        XCTAssertFalse(poster.isDisplayLinkRunningForTests)
        XCTAssertTrue(poster.isAvailable, "stopped, not thrown away")
        XCTAssertTrue(poster.displayLinkForTests === link)
    }

    /// B5: the new link is made first. When none can be made (the display went off) the link
    /// in use stays, running if it ran. It used to be released before the try.
    func testALinkInUseStaysWhenNoNewOneCanBeMade() throws {
        let display = FakeDisplay(for: poster)
        poster.create()
        poster.tryStart()
        let inUse = try XCTUnwrap(display.made.first)
        XCTAssertTrue(inUse.isRunning)

        display.isOn = false
        poster.clearRecreateCooldownForTests()
        XCTAssertTrue(poster.recreateDisplayLink(), "the cooldown let it try")

        XCTAssertTrue(poster.displayLinkForTests === inUse, "the link in use is still there")
        XCTAssertTrue(inUse.isRunning, "and still runs")
        XCTAssertEqual(inUse.stops, 0)
        XCTAssertTrue(poster.isAvailable)

        // The display is back: the next try replaces it, and the replaced one is stopped.
        display.isOn = true
        poster.clearRecreateCooldownForTests()
        XCTAssertTrue(poster.recreateDisplayLink())
        let replacement = try XCTUnwrap(display.made.last)
        XCTAssertTrue(poster.displayLinkForTests === replacement)
        XCTAssertFalse(inUse.isRunning)
        XCTAssertTrue(replacement.isRunning, "a glide goes on with the new link")
    }

    /// B5: with the display off every try fails. The log gets the first failure and the
    /// first success after it: it used to get an error line per try, one every 5 s.
    func testADisplayLinkThatCannotBeMadeIsLoggedOnceAndOnceWhenItWorksAgain() {
        let display = FakeDisplay(for: poster)
        display.isOn = false

        XCTAssertFalse(poster.create())
        XCTAssertFalse(poster.create())
        XCTAssertFalse(poster.create())
        XCTAssertEqual(display.tries, 3)
        XCTAssertEqual(poster.healthLinesForTests, [
            ScrollPoster.displayLinkFailureLine(result: -6661, keepsTheLinkInUse: false),
        ])
        XCTAssertTrue(poster.healthLinesForTests.first?.contains("wheel events go through unsmoothed") ?? false)
        XCTAssertFalse(poster.isAvailable)

        display.isOn = true
        XCTAssertTrue(poster.create())
        XCTAssertTrue(poster.create())
        XCTAssertEqual(poster.healthLinesForTests.count, 2)
        XCTAssertEqual(poster.healthLinesForTests.last, "ScrollPoster: a display link could be made again, after 3 failed tries")

        // And a new line the next time it fails.
        display.isOn = false
        XCTAssertFalse(poster.create())
        XCTAssertEqual(poster.healthLinesForTests.count, 3)
        XCTAssertTrue(poster.healthLinesForTests.last?.contains("the link in use stays") ?? false)
    }

    /// B5: while no link can be made the keeper tries less and less often (it tried every
    /// 5 s for as long as the display was off).
    func testTheKeeperBacksOffWhileNoLinkCanBeMade() {
        let display = FakeDisplay(for: poster)
        display.isOn = false
        var triedAt: [Double] = []
        // The keeper looks every 5 s, for five minutes.
        for look in 0...60 {
            let before = display.tries
            poster.healthCheckForTests(now: 1_000 + Double(look) * ScrollPoster.keeperInterval)
            if display.tries > before { triedAt.append(Double(look) * ScrollPoster.keeperInterval) }
        }
        XCTAssertEqual(triedAt, [0, 5, 15, 35, 75, 135, 195, 255], "5, 10, 20, 40, then every 60 s")
        XCTAssertEqual(poster.healthLinesForTests.count, 1, "one line for all of them")

        // A display wakes: tried at once, whatever the keeper's wait. Made, not started.
        display.isOn = true
        let before = display.tries
        poster.screensDidWake()
        XCTAssertEqual(display.tries, before + 1)
        XCTAssertTrue(poster.isAvailable)
        XCTAssertFalse(poster.isDisplayLinkRunningForTests, "the next wheel event starts it")
        XCTAssertEqual(poster.healthLinesForTests.count, 2)

        // With a link in place a display that wakes changes nothing.
        poster.screensDidWake()
        XCTAssertEqual(display.tries, before + 1)
    }

    /// B5: a wheel event tries at once after the keeper's failed try (it used to be refused
    /// for 3 s and went through unsmoothed), and wheel events themselves try once per cooldown.
    func testAWheelEventTriesAtOnceAfterTheKeepersFailedTry() {
        let display = FakeDisplay(for: poster)
        display.isOn = false
        poster.healthCheckForTests(now: 1_000)
        XCTAssertEqual(display.tries, 1)

        display.isOn = true
        XCTAssertTrue(poster.tryStart(), "the wheel event's own try is not refused")
        XCTAssertEqual(display.tries, 2)
        XCTAssertTrue(poster.isDisplayLinkRunningForTests)
    }

    func testWheelEventsTryOncePerCooldownWhileNoLinkCanBeMade() {
        let display = FakeDisplay(for: poster)
        display.isOn = false
        for _ in 0..<50 {
            XCTAssertFalse(poster.tryStart())
        }
        XCTAssertEqual(display.tries, 1, "not one try per wheel event")
    }

    /// C1: a wheel event that finds no display link is not taken, and nothing of the poster
    /// is touched. It used to be fed first: the scroll counted as open, with trackpad-style
    /// events a "began" went out that never got its "ended", and the distance waited in the
    /// buffer while the event went through as well.
    func testAWheelEventWithoutADisplayLinkIsNotTakenAndLeavesNothingBehind() throws {
        let display = FakeDisplay(for: poster)
        display.isOn = false
        var frames: [ScrollOutgoingFrame] = []
        poster.frameRecorderForTests = { frames.append($0) }
        poster.setConfigForTests(simTrackpadEnabled: true)

        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))

        XCTAssertFalse(poster.isGliding, "no scroll was opened")
        XCTAssertTrue(poster.sessionLogForTests.isEmpty)
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 0, "no distance waits for a link")
        XCTAssertEqual(frames, [], "no \"began\" without its \"ended\"")

        // The display is back: the next event is smoothed, and only its own distance.
        display.isOn = true
        poster.clearRecreateCooldownForTests()
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertTrue(poster.isGliding)
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 211.68, accuracy: 1e-9)
        XCTAssertTrue(poster.isDisplayLinkRunningForTests)
    }

    /// C2: a link that exists but cannot be started (its display is gone) and cannot be
    /// replaced does not take the event either. It used to count as "available": the event
    /// was swallowed and nothing was posted.
    func testALinkThatCannotBeStartedDoesNotTakeTheWheelEvent() throws {
        let display = FakeDisplay(for: poster)
        poster.create()
        display.startResult = kCVReturnDisplayLinkNotRunning
        display.made.first?.startResult = kCVReturnDisplayLinkNotRunning

        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))

        XCTAssertTrue(poster.isAvailable, "a link exists")
        XCTAssertFalse(poster.isDisplayLinkRunningForTests)
        XCTAssertFalse(poster.isGliding)
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 0)

        // A link that starts again takes the next event.
        display.startResult = kCVReturnSuccess
        poster.clearRecreateCooldownForTests()
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertTrue(poster.isDisplayLinkRunningForTests)
    }

    /// C6: a distance that is no finite number (a stored Step of 1e308 times Speed) is not
    /// taken. It used to be taken: no frame could move toward it, the scroll never ended and
    /// the display link ran on.
    func testAnInputThatIsNotAFiniteNumberIsNotTaken() throws {
        let display = FakeDisplay(for: poster)
        for bad in [Double.infinity, -.infinity, .nan] {
            XCTAssertFalse(ScrollPosterInput(y: bad, x: 0, notch: 211.68, duration: 0.158).isUsable)
            XCTAssertFalse(ScrollPosterInput(y: 10, x: bad, notch: 211.68, duration: 0.158).isUsable)
            XCTAssertFalse(ScrollPosterInput(y: 10, x: 0, notch: bad, duration: 0.158).isUsable)
            XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: ScrollPosterInput(y: bad, x: 0, notch: 211.68, duration: 0.158)))
        }
        XCTAssertTrue(ScrollPosterInput(y: 10, x: -3, notch: 211.68, duration: 0.158).isUsable)
        XCTAssertFalse(poster.isGliding)
        XCTAssertEqual(display.tries, 0, "not even a display link was asked for")
    }

    /// The safety net: a display link that runs on with nothing posted and no wheel event is
    /// stopped by the keeper, whatever kept it running, and an open scroll is ended.
    func testTheKeeperStopsADisplayLinkThatRunsOnWithNothingToDo() throws {
        let display = FakeDisplay(for: poster)
        var ended: [ScrollSystemLog.EndReason] = []
        ScrollSystemLog.sessionObserverForTests = { ended.append($1) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }
        poster.frameRecorderForTests = { _ in }
        poster.setConfigForTests(simTrackpadEnabled: false)
        let start = ScrollPoster.monotonicNow()
        XCTAssertTrue(poster.tryStart())
        let link = try XCTUnwrap(display.made.first)
        // A scroll that can never end: the display link runs, and its frames find nothing to post.
        poster.inputForTests(ScrollPosterInput(y: 0.2, x: 0, notch: 0.2, duration: 0.158), at: start)
        XCTAssertTrue(poster.isGliding)

        // Frames keep coming (the link is not stuck), the last wheel event was 4 s ago: left alone.
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: start + 3.9)
        poster.healthCheckForTests(now: start + 4)
        XCTAssertTrue(link.isRunning)
        XCTAssertEqual(display.tries, 1)

        // Still nothing 9 s after it: stopped, the scroll ended, one line in the log.
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: start + 8.9)
        poster.healthCheckForTests(now: start + 9)
        XCTAssertFalse(link.isRunning, "the app idles again")
        XCTAssertFalse(poster.isGliding)
        XCTAssertEqual(ended, [.keeper])
        XCTAssertEqual(poster.healthLinesForTests.count, 1)
        XCTAssertTrue(poster.healthLinesForTests.first?.contains("with nothing posted and no wheel event") ?? false, "\(poster.healthLinesForTests)")
        XCTAssertEqual(display.tries, 1, "stopped, not replaced")
    }

    /// A scroll that posts frames or gets wheel events is never taken for idle.
    func testTheKeeperLeavesAScrollThatPostsAlone() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        poster.setConfigForTests(simTrackpadEnabled: false)
        let start = ScrollPoster.monotonicNow()
        XCTAssertTrue(poster.tryStart())
        let link = try XCTUnwrap(display.made.first)
        var now = start
        // A wheel that turns for 20 s, a click every 0.3 s, the keeper looking every 5 s.
        var nextClick = start
        var nextLook = start + ScrollPoster.keeperInterval
        while now < start + 20 {
            now += 1.0 / 60.0
            if now >= nextClick {
                poster.inputForTests(input(), at: now)
                nextClick += 0.3
            }
            poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
            if now >= nextLook {
                poster.healthCheckForTests(now: now)
                nextLook += ScrollPoster.keeperInterval
            }
        }
        XCTAssertTrue(link.isRunning)
        XCTAssertTrue(poster.isGliding)
        XCTAssertEqual(poster.healthLinesForTests, [])
        XCTAssertEqual(display.tries, 1)
    }

    /// The keeper's older rule still holds: a link that runs and sends no frame is replaced.
    func testTheKeeperReplacesALinkThatIsStuck() throws {
        let display = FakeDisplay(for: poster)
        let start = ScrollPoster.monotonicNow()
        XCTAssertTrue(poster.tryStart())
        let stuck = try XCTUnwrap(display.made.first)
        poster.clearRecreateCooldownForTests()

        poster.healthCheckForTests(now: start + 3)

        XCTAssertEqual(display.made.count, 2)
        XCTAssertFalse(stuck.isRunning)
        XCTAssertEqual(display.made.last?.isRunning, true, "the replacement runs: the replaced one did")
        XCTAssertTrue(poster.healthLinesForTests.first?.contains("stuck") ?? false)

        // Still no frame and nobody scrolls: the next look stops it for good, instead of
        // putting a new running link in its place every 5 s.
        poster.clearRecreateCooldownForTests()
        poster.healthCheckForTests(now: ScrollPoster.monotonicNow() + 8)
        XCTAssertEqual(display.made.count, 2, "not replaced again")
        XCTAssertEqual(display.made.last?.isRunning, false)
        XCTAssertFalse(poster.isDisplayLinkRunningForTests)
    }

    /// A scroll that is open while its display link does not run gets no frame and never
    /// ends by itself: the keeper ends it.
    func testTheKeeperEndsAScrollWhoseDisplayLinkDoesNotRun() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        let link = try XCTUnwrap(display.made.first)
        link.isRunning = false   // as a replaced link that could not be started

        poster.healthCheckForTests()

        XCTAssertFalse(poster.isGliding)
        XCTAssertTrue(poster.healthLinesForTests.first?.contains("does not run") ?? false)
    }

    // MARK: - A link that runs and sends no frames (Mos #1025, #1040)

    /// A link that "runs" and sends no frame took every wheel event, and only the keeper
    /// replaced it, after more than 2 s without a frame at a look every 5 s: the wheel was
    /// dead for up to 7 s, again and again while the new link was silent too. Now an event
    /// that comes `silentLinkLimit` (0.1 s) or more after one was taken, with no frame since,
    /// is not taken (the tap lets it go on raw, in the user's direction), the link is
    /// replaced at once, and the following events go on raw until a frame comes; then they
    /// are smoothed again, by themselves. One line in the log for it all.
    func testALinkThatRunsButSendsNoFramesLetsTheWheelThroughAndIsReplacedAtOnce() throws {
        let display = FakeDisplay(for: poster)
        var ended: [ScrollSystemLog.EndReason] = []
        ScrollSystemLog.sessionObserverForTests = { ended.append($1) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }

        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()), "taken: a link was started for it")
        let silent = try XCTUnwrap(display.made.first)
        XCTAssertTrue(silent.isRunning)
        clock += 0.05
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()), "a new link may take a moment for its first frame")
        XCTAssertEqual(display.made.count, 1)

        // 0.11 s after the first taken event, and still no frame.
        clock += 0.06
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()), "not taken: it goes on raw")
        drainMainQueue()
        XCTAssertEqual(display.made.count, 2, "replaced: the first silence waits for no cooldown")
        let replacement = try XCTUnwrap(display.made.last)
        XCTAssertFalse(silent.isRunning)
        XCTAssertTrue(replacement.isRunning, "running, so that its first frame can tell")
        XCTAssertFalse(poster.isGliding, "the scroll that waited for frames is over: no late jump when they come")
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 0)
        XCTAssertEqual(ended, [.silentLink])
        XCTAssertEqual(poster.healthLinesForTests, [ScrollPoster.silentLinkLine(after: 0.1)])
        XCTAssertEqual(poster.notTakenReason, .silentDisplayLink)

        // The following ones too, while no frame comes; not a new link per event, and the
        // keeper adds nothing of its own (no line, no link).
        for _ in 0..<5 {
            clock += 0.02
            XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        }
        drainMainQueue()
        // On the keeper's clock, 3 s after the last wheel event (taken right after it, so
        // that a stall of the test cannot make it look idle).
        let base = ScrollPoster.monotonicNow()
        poster.healthCheckForTests(now: base + 3)
        XCTAssertEqual(display.made.count, 2)
        XCTAssertTrue(replacement.isRunning)
        XCTAssertEqual(poster.healthLinesForTests.count, 1, "one line for the whole time")

        // The new link sends a frame: smoothing again.
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: clock)
        clock += 0.01
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertTrue(poster.isGliding)
        XCTAssertEqual(display.made.count, 2)
        XCTAssertEqual(poster.healthLinesForTests.count, 1)
    }

    // MARK: - The right to post events

    /// The right to post events is read off the main thread and its answer applied on it:
    /// waits for the reads asked for so far and their answers.
    private func settlePostEventAccess() {
        let settled = expectation(description: "the right was read and its answer applied")
        ScrollPoster.postEventAccessQueue.async { DispatchQueue.main.async { settled.fulfill() } }
        wait(for: [settled], timeout: 2)
    }

    /// Without the Post Event right the system drops every event Scrollio posts, and
    /// posting says nothing, while the Accessibility access may show as allowed. The right is
    /// read when the cores start (launch, wake, resume: they start the keeper) and at each
    /// look of the keeper; without it nothing is smoothed and the wheel goes on raw.
    func testWithoutTheRightToPostEventsNothingIsSmoothed() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var allowed = false
        var asked = 0
        poster.postEventAccess = { asked += 1; return allowed }
        var told = 0
        let observer = NotificationCenter.default.addObserver(
            forName: ScrollPoster.postEventAccessDidChangeNotification, object: poster, queue: nil
        ) { _ in told += 1 }
        defer {
            NotificationCenter.default.removeObserver(observer)
            poster.stopKeeper()
        }

        poster.startKeeper()
        // Read off the main thread: the answer is not there before the main thread has it.
        XCTAssertTrue(poster.canPostEvents)
        settlePostEventAccess()

        XCTAssertEqual(asked, 1, "read when the cores start")
        XCTAssertFalse(poster.canPostEvents)
        XCTAssertEqual(told, 1, "the menu bar and General are told")
        XCTAssertEqual(poster.healthLinesForTests, [ScrollPoster.postEventAccessMissingLine])
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()), "not taken: it goes on raw")
        XCTAssertEqual(poster.notTakenReason, .noPostEventAccess)
        XCTAssertFalse(poster.isGliding)
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 0)
        XCTAssertEqual(display.tries, 0, "no display link either")

        // The keeper reads it again while it is missing: nothing new, nothing said.
        poster.healthCheckForTests()
        settlePostEventAccess()
        XCTAssertEqual(asked, 2)
        XCTAssertEqual(told, 1)
        XCTAssertEqual(poster.healthLinesForTests.count, 1)
        // Given back (Scrollio removed from the Accessibility list and added again): smoothing again.
        allowed = true
        poster.healthCheckForTests()
        settlePostEventAccess()
        XCTAssertTrue(poster.canPostEvents)
        XCTAssertEqual(told, 2)
        XCTAssertEqual(poster.healthLinesForTests.last, ScrollPoster.postEventAccessBackLine)
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertTrue(poster.isGliding)

        // With the right there the keeper still asks at each look: taken away while
        // Scrollio runs, the glide ends and the next event goes on raw (it was taken, and
        // its frames dropped, until the next wake or resume).
        allowed = false
        poster.healthCheckForTests()
        settlePostEventAccess()
        XCTAssertEqual(asked, 4)
        XCTAssertFalse(poster.canPostEvents)
        XCTAssertEqual(told, 3)
        XCTAssertFalse(poster.isGliding, "the glide ends: its frames would be dropped")
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertEqual(poster.notTakenReason, .noPostEventAccess)
    }

    /// macOS posts `com.apple.accessibility.api` when the Accessibility list changes
    /// (Scrollio removed and added again): the right is read again a moment later while
    /// the cores run, not only at the keeper's next look; while they are stopped, not.
    func testAChangedAccessibilityListReadsTheRightAgainWhileTheCoresRun() {
        var asked = 0
        poster.postEventAccess = { asked += 1; return true }
        func waitPastTheDelay() {
            let past = expectation(description: "past the delay")
            DispatchQueue.main.asyncAfter(deadline: .now() + AppDelegate.accessibilityCheckDelay + 0.2) { past.fulfill() }
            wait(for: [past], timeout: 3)
            settlePostEventAccess()
        }

        XCTAssertNil(poster.accessibilityListObserver)
        poster.accessibilityListDidChange()
        waitPastTheDelay()
        XCTAssertEqual(asked, 0, "the cores do not run: their start reads it")

        poster.startKeeper()
        defer { poster.stopKeeper() }
        settlePostEventAccess()
        XCTAssertEqual(asked, 1)
        XCTAssertNotNil(poster.accessibilityListObserver, "the notification is listened to")
        poster.accessibilityListDidChange()
        waitPastTheDelay()
        XCTAssertEqual(asked, 2)

        poster.stopKeeper()
        poster.accessibilityListDidChange()
        waitPastTheDelay()
        XCTAssertEqual(asked, 2)
    }

    /// Under XCTest the right is never asked of macOS: the default says yes.
    func testTheRightToPostEventsIsNotAskedOfMacOSUnderTests() {
        XCTAssertTrue(poster.postEventAccess())
        XCTAssertTrue(ScrollPoster.shared.canPostEvents)
    }

    /// The frame that ends a silence finds no scroll and the wheel still: the link, started
    /// for that frame only, is stopped again (the next wheel event starts it). It ran on
    /// with nothing to do.
    func testALinkStartedOnlyToSeeAFrameIsStoppedByItsFirstFrame() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        clock += 0.2
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        drainMainQueue()
        let replacement = try XCTUnwrap(display.made.last)
        XCTAssertTrue(replacement.isRunning)

        // The wheel was let go: no event since the one that went on raw.
        clock += 0.3
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: clock)
        drainMainQueue()

        XCTAssertFalse(replacement.isRunning, "nothing scrolls: the app idles again")
        clock += 0.5
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()), "smoothed again")
        XCTAssertTrue(replacement.isRunning)
        XCTAssertEqual(display.made.count, 2)
    }

    /// The rule never takes a link that sends its frames for a silent one, however long the
    /// wheel turns, nor a link that was stopped before its first frame came.
    func testALinkThatSendsItsFramesIsNeverTakenForSilent() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        // A wheel that turns for 3 s, an event every 0.05 s, a frame every 60th of a second.
        var nextEvent = clock
        let end = clock + 3
        while clock < end {
            clock += 1.0 / 60.0
            if clock >= nextEvent {
                XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
                nextEvent += 0.05
            }
            poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: clock)
        }
        // A click ends a scroll before its first frame came; the next scroll, long after, is taken.
        poster.stop(reason: .leftClick)
        clock += 1
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        poster.stop(reason: .leftClick)
        clock += 5
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertEqual(display.made.count, 1)
        XCTAssertEqual(poster.healthLinesForTests, [])
    }

    // MARK: - A late first frame, a silence that stays (round 2)

    /// The test's own clock for wheel events and frames.
    private final class SimClock {
        var now = 1_000.0
    }

    private func drainMainQueue() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2)
    }

    /// What the main queue holds now runs (a waiter of XCTest costs tens of milliseconds
    /// under load, too much for a few hundred turns).
    private func runMainQueue() {
        var reached = false
        DispatchQueue.main.async { reached = true }
        var turns = 0
        while !reached && turns < 500 {
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
            turns += 1
        }
        XCTAssertTrue(reached, "the main queue ran")
    }

    /// Turns the wheel on `sim`'s clock until `end`: a wheel event at each of `events`, and
    /// the display's links send their first frame `firstFrame` s after each start (never
    /// when nil), then one every 60th of a second while they run. The main queue runs
    /// after each event and each frame, as the run loop would.
    /// - Returns: whether each event was taken.
    private func turnTheWheel(_ events: [CFTimeInterval], firstFrame: CFTimeInterval?, until end: CFTimeInterval,
                              sim: SimClock) throws -> [Bool] {
        var taken: [Bool] = []
        var pending = events[...]
        var seen: (link: ObjectIdentifier, starts: Int)?
        var nextFrame = CFTimeInterval.infinity
        let step = 0.005
        while sim.now < end {
            sim.now += step
            if let link = poster.displayLinkForTests as? FakeScrollDisplayLink {
                let id = ObjectIdentifier(link)
                if seen?.link != id || seen?.starts != link.starts {
                    // Made or started since the last step: its first frame is due from now.
                    seen = (id, link.starts)
                    nextFrame = sim.now + (firstFrame ?? .infinity)
                }
                if link.isRunning, sim.now >= nextFrame {
                    poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: sim.now)
                    nextFrame = sim.now + 1.0 / 60.0
                    runMainQueue()
                }
            }
            if let next = pending.first, sim.now >= next {
                pending = pending.dropFirst()
                taken.append(poster.smooth(event: try wheelEvent(), input: input()))
                runMainQueue()
            }
        }
        return taken
    }

    /// A link's first frame can come 0.1 s or more after its start (a 24-30 Hz display, a
    /// loaded Mac). The rule took it for silent, and the frame that ended the silence
    /// stopped the link while the wheel still turned: the next event started it cold, and
    /// it was silent again. Every 0.3 s a scroll was cut and events went raw, a new link and
    /// a line each time, and smoothing never showed. Now one episode at most, then smooth.
    func testALateFirstFrameGivesOneEpisodeAtMostWhileTheWheelTurns() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        let sim = SimClock()
        poster.inputClockForTests = { sim.now }
        let events = stride(from: sim.now + 0.01, to: sim.now + 2, by: 0.03).map { $0 }

        let taken = try turnTheWheel(events, firstFrame: 0.15, until: sim.now + 2.1, sim: sim)

        XCTAssertLessThanOrEqual(display.made.count, 2, "one replacement at most")
        XCTAssertEqual(poster.healthLinesForTests.count, 1, "one line")
        XCTAssertEqual(Array(taken.suffix(40)), Array(repeating: true, count: 40), "then every event is smoothed")
        XCTAssertLessThanOrEqual(taken.filter { !$0 }.count, 7, "raw only until the first frame came")
    }

    /// The same with single flicks a few seconds apart: each flick's scroll ends and stops
    /// the link, and the next flick starts it cold, its first frame 0.15 s late again. After
    /// the first episode a late first frame is waited for (it was seen to come), not taken
    /// for silence; the flicks after it are smoothed whole.
    func testALateFirstFrameGivesOneEpisodeAtMostAcrossFlicks() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        let sim = SimClock()
        poster.inputClockForTests = { sim.now }
        let start = sim.now
        let flicks = (0..<4).map { start + 0.01 + Double($0) * 4 }
        let events = flicks.flatMap { flick in (0..<6).map { flick + Double($0) * 0.03 } }

        let taken = try turnTheWheel(events, firstFrame: 0.15, until: start + 16, sim: sim)

        XCTAssertEqual(taken.count, 24)
        XCTAssertLessThanOrEqual(display.made.count, 2, "one replacement at most")
        XCTAssertEqual(poster.healthLinesForTests.count, 1, "one line")
        XCTAssertEqual(Array(taken.suffix(18)), Array(repeating: true, count: 18), "the later flicks are smoothed whole")
    }

    /// Making a link asks the window server and starts a thread: not inside the scroll tap's
    /// callback, which holds every wheel event of the system meanwhile. The event goes on
    /// raw first; the new link is made from the main queue right after.
    func testASilentLinkIsReplacedAfterTheEventWentOn() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        clock += 0.11

        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertEqual(display.made.count, 1, "no link made in the callback")
        XCTAssertFalse(try XCTUnwrap(display.made.first).isRunning, "the silent one is stopped at once")

        drainMainQueue()
        XCTAssertEqual(display.made.count, 2)
        XCTAssertTrue(try XCTUnwrap(display.made.last).isRunning)
    }

    /// A silent link's replacement has a cooldown of its own: the screen change's new link a
    /// second after a display change (AppDelegate) is not refused by it. It was, for 3 s, and
    /// the link made during the change stayed.
    func testASilentReplacementLeavesTheScreenChangesNewLinkAlone() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        // The link the cores' start made (enable()), which no cooldown counts.
        XCTAssertTrue(poster.create())
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        clock += 0.11
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        drainMainQueue()
        XCTAssertEqual(display.made.count, 2)

        XCTAssertTrue(poster.recreateDisplayLink(), "not refused")
        XCTAssertEqual(display.made.count, 3)
    }

    /// A silence that every new link keeps (Mos #1040: "restarting fixes it"): the wheel
    /// went on raw for hours and nothing but one log line said so. After three new links in
    /// a row without a frame, smoothing counts as off: the menu bar and General are told
    /// (`displaySendsFrames`), once. The first frame ends it, and they are told again.
    func testThreeNewLinksWithoutAFrameSaySmoothScrollingIsOff() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        let sim = SimClock()
        poster.inputClockForTests = { sim.now }
        var told = 0
        let observer = NotificationCenter.default.addObserver(
            forName: ScrollPoster.displayFramesDidChangeNotification, object: poster, queue: nil
        ) { _ in told += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        let start = sim.now
        let events = stride(from: start + 0.01, to: start + 10, by: 0.05).map { $0 }

        // Links that never send a frame; a replacement every 3 s while the wheel turns.
        _ = try turnTheWheel(events.filter { $0 < start + 6 }, firstFrame: nil, until: start + 6, sim: sim)
        XCTAssertEqual(display.made.count, 3, "the first link and two replacements")
        XCTAssertTrue(poster.displaySendsFrames, "two are not enough")
        XCTAssertEqual(told, 0)
        _ = try turnTheWheel(events.filter { $0 >= start + 6 }, firstFrame: nil, until: start + 10, sim: sim)
        XCTAssertEqual(display.made.count, 5)
        XCTAssertFalse(poster.displaySendsFrames, "the third replacement without a frame")
        XCTAssertEqual(told, 1, "told once, not at the fourth")
        XCTAssertEqual(poster.healthLinesForTests, [ScrollPoster.silentLinkLine(after: 0.1), ScrollPoster.noDisplayFramesLine])

        // A frame: smoothing again, and they are told.
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: sim.now)
        runMainQueue()
        XCTAssertTrue(poster.displaySendsFrames)
        XCTAssertEqual(told, 2)
        XCTAssertEqual(poster.healthLinesForTests.last, ScrollPoster.displayFramesBackLine)
        sim.now += 0.01
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
    }

    /// "No display frames", once said, outlives a pause or a sleep (the cores' stop and
    /// start forget the silence, not what it showed): the first frame after it ends it.
    func testNoDisplayFramesLastsUntilAFrameComes() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        let sim = SimClock()
        poster.inputClockForTests = { sim.now }
        let start = sim.now
        let events = stride(from: start + 0.01, to: start + 7, by: 0.05).map { $0 }
        _ = try turnTheWheel(events, firstFrame: nil, until: start + 7, sim: sim)
        XCTAssertFalse(poster.displaySendsFrames)

        poster.stop()
        poster.stopKeeper()
        poster.startKeeper()
        runMainQueue()
        XCTAssertFalse(poster.displaySendsFrames, "a resume alone does not show a frame")
        sim.now += 1
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()), "a fresh start: taken")
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: sim.now)
        runMainQueue()
        XCTAssertTrue(poster.displaySendsFrames, "its first frame ends it")
        XCTAssertGreaterThanOrEqual(display.made.count, 4)
    }

    /// While a silent link is not replaced (once per 3 s), it follows the display of each
    /// wheel event, as a link that is started does: moved to a display that works (the
    /// pointer left a silent Sidecar or DisplayLink display), its frames come and smoothing
    /// is back at once. It stayed on the silent display for up to 3 s, every event raw.
    func testASilentLinkFollowsTheDisplayOfEachWheelEvent() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        clock += 0.11
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        drainMainQueue()
        let replacement = try XCTUnwrap(display.made.last)
        XCTAssertEqual(replacement.followedPoints, [])

        clock += 0.03
        let elsewhere = try wheelEvent()
        elsewhere.location = CGPoint(x: 3_000, y: 200)
        XCTAssertFalse(poster.smooth(event: elsewhere, input: input()), "still silent")
        XCTAssertEqual(display.made.count, 2, "not replaced again within 3 s")
        XCTAssertEqual(replacement.followedPoints, [CGPoint(x: 3_000, y: 200)], "it follows the event's display")
    }

    /// The frame that ends a silence while the wheel still turns leaves the link running:
    /// the next event is smoothed with it at once. It stopped the link, and the next event
    /// started it cold, to wait for a first frame once more.
    func testTheFrameThatEndsASilenceMidSpinLeavesTheLinkRunning() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        clock += 0.11
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        drainMainQueue()
        let replacement = try XCTUnwrap(display.made.last)
        clock += 0.03
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))

        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: clock)
        drainMainQueue()
        XCTAssertTrue(replacement.isRunning, "the wheel turned 0 s ago")
        let starts = replacement.starts
        clock += 0.03
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        XCTAssertEqual(replacement.starts, starts, "no cold start")
        XCTAssertEqual(display.made.count, 2)
    }

    /// A silence that no frame ended (the wheel stopped; the keeper stopped the link; Pause,
    /// sleep) does not outlive the cores' stop and start: the first event after a resume or
    /// a wake is smoothed with the link the start made. It went on raw, and that link was
    /// thrown away for another.
    func testASilenceDoesNotOutliveTheKeepersStopAndStart() throws {
        let display = FakeDisplay(for: poster)
        poster.frameRecorderForTests = { _ in }
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        clock += 0.11
        XCTAssertFalse(poster.smooth(event: try wheelEvent(), input: input()))
        drainMainQueue()
        poster.stop()
        poster.stopKeeper()
        poster.startKeeper()
        poster.clearRecreateCooldownForTests()
        let made = display.made.count
        clock += 10

        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()), "taken")
        drainMainQueue()
        XCTAssertEqual(display.made.count, made, "no new link")
    }

    /// The keeper finds a link stuck (no frame for over 2 s while it runs) with a scroll
    /// open: a flick of which no frame came, and no later wheel event to tell. The scroll is
    /// ended first: the new link used to glide its distance out 2 to 5 s after the hand moved.
    func testTheKeeperEndsTheScrollOfAStuckLinkBeforeItReplacesIt() throws {
        let display = FakeDisplay(for: poster)
        var posted = 0
        poster.frameRecorderForTests = { _ in posted += 1 }
        var ended: [ScrollSystemLog.EndReason] = []
        ScrollSystemLog.sessionObserverForTests = { ended.append($1) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }
        XCTAssertTrue(poster.create())
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        let base = ScrollPoster.monotonicNow()

        poster.healthCheckForTests(now: base + 3)

        XCTAssertFalse(poster.isGliding)
        XCTAssertEqual(ended, [.silentLink])
        XCTAssertEqual(display.made.count, 2, "replaced as before")
        // The new link's first frame (it waits for the next wheel event: nothing scrolls).
        posted = 0
        XCTAssertEqual(display.made.last?.isRunning, false)
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: base + 3)
        XCTAssertEqual(posted, 0, "nothing arrives late")
        XCTAssertFalse(poster.isGliding)
    }

    /// C5: two stops in a row. The second finds nothing to end and must not move the
    /// dispatch generation again: it could drop the closing frame the first had just queued.
    func testASecondStopInARowLeavesTheClosingFrameOfTheFirstAlone() throws {
        let context = ScrollDispatchContext()
        let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
        let display = FakeDisplay(for: poster)
        var posted: [(phase: Double, pid: pid_t)] = []
        let lock = NSLock()
        context.postObserverForTests = { event, pid in
            lock.lock()
            posted.append((event.getDoubleValueField(.scrollWheelEventScrollPhase), pid))
            lock.unlock()
        }
        func generation() throws -> UInt64 {
            context.capture(event: try wheelEvent())
            defer { context.clearContext() }
            return try XCTUnwrap(context.preparePostingSnapshot()).generation
        }
        let before = try generation()
        poster.isLeftAWheel = { _ in false }
        poster.hardwareRecordComesOff = { true }
        try withSettings(switchOn: true) {
            XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        }
        // A frame: the touch has begun, and what was posted so far has reached the app.
        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: ScrollPoster.monotonicNow())
        context.waitForPostQueueForTests()

        poster.stop(reason: .tapRestarted)   // the tap's restart
        poster.stop(reason: .tapRestarted)   // and its "disabled" event, in the same turn
        poster.stop()

        XCTAssertEqual(try generation(), before + 1, "one scroll ended: one step")
        context.waitForPostQueueForTests()
        lock.lock()
        let phases = posted.map(\.phase)
        lock.unlock()
        XCTAssertEqual(phases.suffix(3), [4, 128, 8], "the closing \"ended\" and its tap were posted, not dropped")
        XCTAssertEqual(phases.filter { $0 == 4 }.count, 1)
        XCTAssertEqual(context.diagnosticsSnapshot().droppedFramesByGeneration, 0)
        XCTAssertEqual(display.made.first?.isRunning, false)
    }

    /// B2 through the poster's real entry, with events that carry their target: a wheel
    /// event for another process ends the scroll that runs before anything of it is taken.
    /// Every frame of the first scroll goes to the first process, the second scroll is one
    /// of its own, and the display link runs on for it.
    func testAWheelEventForAnotherProcessEndsTheScrollThatRunsFirst() throws {
        let savedApplication = ScrollCore.shared.application
        ScrollCore.shared.application = nil
        defer { ScrollCore.shared.application = savedApplication }
        let context = ScrollDispatchContext()
        let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
        let display = FakeDisplay(for: poster)
        var posted: [pid_t] = []
        let lock = NSLock()
        context.postObserverForTests = { _, pid in
            lock.lock()
            posted.append(pid)
            lock.unlock()
        }
        func postedSoFar() -> [pid_t] {
            context.waitForPostQueueForTests()
            lock.lock()
            defer { lock.unlock() }
            return posted
        }
        var ended: [ScrollSystemLog.EndReason] = []
        ScrollSystemLog.sessionObserverForTests = { ended.append($1) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }
        var now = ScrollPoster.monotonicNow()
        func frames(_ count: Int) {
            for _ in 0..<count {
                now += 1.0 / 60.0
                poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
            }
        }

        XCTAssertTrue(poster.smooth(event: try wheelEvent(targetPID: 100), input: input()))
        frames(6)
        XCTAssertEqual(context.targetPID, 100)
        let inTheFirst = postedSoFar()
        XCTAssertGreaterThan(inTheFirst.count, 3)
        XCTAssertTrue(inTheFirst.allSatisfy { $0 == 100 })
        XCTAssertGreaterThan(poster.motionStateForTests.buffer.y - poster.motionStateForTests.current.y, 50, "its glide still runs")

        XCTAssertTrue(poster.smooth(event: try wheelEvent(targetPID: 200), input: input()))

        XCTAssertEqual(ended, [.anotherApp])
        XCTAssertEqual(context.targetPID, 200)
        XCTAssertEqual(poster.sessionLogForTests.inputs, 1, "a scroll of its own")
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 211.68, accuracy: 1e-9, "with nothing of the first one's glide")
        XCTAssertEqual(display.made.last?.isRunning, true, "the display link runs for it")
        frames(6)
        let all = postedSoFar()
        XCTAssertGreaterThan(all.count, inTheFirst.count + 3)
        XCTAssertTrue(all.dropFirst(inTheFirst.count).allSatisfy { $0 == 200 }, "\(all)")
        XCTAssertEqual(context.diagnosticsSnapshot().droppedFramesByTTL, 0)
        poster.stop()
    }

    /// B1 through the poster's real entry: "Trackpad-style scrolling" is switched off (from
    /// the keyboard) while a touch is open, and the wheel goes on in the same process. The
    /// touch gets its "ended" before any frame of the next event; that event's scroll is one
    /// of its own, without phases. The scroll used to be taken over as it was: frames
    /// without phases followed the "began", and no "ended" ever came.
    func testSwitchingTrackpadStyleOffInMidScrollClosesTheTouchFirst() throws {
        let savedApplication = ScrollCore.shared.application
        let savedSwitch = Options.shared.scroll.smoothSimTrackpad
        ScrollCore.shared.application = nil
        defer {
            ScrollCore.shared.application = savedApplication
            Options.shared.scroll.smoothSimTrackpad = savedSwitch
        }
        let context = ScrollDispatchContext()
        let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
        poster.isLeftAWheel = { _ in false }
        poster.hardwareRecordComesOff = { true }
        let display = FakeDisplay(for: poster)
        var posted: [(scroll: Double, momentum: Double)] = []
        let lock = NSLock()
        context.postObserverForTests = { event, _ in
            lock.lock()
            posted.append((event.getDoubleValueField(.scrollWheelEventScrollPhase), event.getDoubleValueField(.scrollWheelEventMomentumPhase)))
            lock.unlock()
        }
        func postedSoFar() -> [(scroll: Double, momentum: Double)] {
            context.waitForPostQueueForTests()
            lock.lock()
            defer { lock.unlock() }
            return posted
        }
        var ended: [ScrollSystemLog.EndReason] = []
        ScrollSystemLog.sessionObserverForTests = { ended.append($1) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }
        var now = ScrollPoster.monotonicNow()
        func frames(_ count: Int) {
            for _ in 0..<count {
                now += 1.0 / 60.0
                poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
            }
        }

        Options.shared.scroll.smoothSimTrackpad = true
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        frames(2)
        let touch = postedSoFar()
        XCTAssertEqual(touch.first?.scroll, 1, "began")
        XCTAssertEqual(touch.last?.scroll, 2, "the touch is open")

        Options.shared.scroll.smoothSimTrackpad = false
        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        frames(4)

        XCTAssertEqual(ended, [.settingChanged])
        let after = Array(postedSoFar().dropFirst(touch.count))
        XCTAssertEqual(after.prefix(3).map(\.scroll), [4, 128, 8], "the touch got its \"ended\" first, and the tap that follows a forced end")
        XCTAssertGreaterThan(after.count, 5)
        XCTAssertTrue(after.dropFirst(3).allSatisfy { $0.scroll == 0 && $0.momentum == 0 }, "then frames without phases: \(after)")
        XCTAssertEqual(poster.sessionLogForTests.inputs, 1, "a scroll of its own")
        XCTAssertEqual(poster.motionStateForTests.buffer.y, 211.68, accuracy: 1e-9)
        XCTAssertEqual(display.made.last?.isRunning, true, "the display link runs for it")
        poster.stop()
    }

    /// B2: `stop()` waits until its closing frames went out (for its deadline at most; here
    /// the deadline is out of the way). A finger begins to
    /// scroll on the trackpad while the wheel's touch is open: the tap's callback ends the
    /// wheel's scroll and then lets the trackpad's "began" through. The closing "ended" used
    /// to be posted from another queue some time after `stop()` had returned, so nothing
    /// kept it ahead of that "began". The post is slow here (20 ms): without the wait
    /// `stop()` is back long before the frame is out.
    func testAStopReturnsAfterItsClosingFrameWentOut() throws {
        let savedApplication = ScrollCore.shared.application
        let savedSwitch = Options.shared.scroll.smoothSimTrackpad
        ScrollCore.shared.application = nil
        Options.shared.scroll.smoothSimTrackpad = true
        defer {
            ScrollCore.shared.application = savedApplication
            Options.shared.scroll.smoothSimTrackpad = savedSwitch
        }
        let context = ScrollDispatchContext()
        let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
        poster.isLeftAWheel = { _ in false }
        poster.hardwareRecordComesOff = { true }
        _ = FakeDisplay(for: poster)
        var posted: [Double] = []
        let lock = NSLock()
        context.closingFrameDeadline = 10   // the post is slow on purpose
        context.postObserverForTests = { event, _ in
            Thread.sleep(forTimeInterval: 0.02)
            lock.lock()
            posted.append(event.getDoubleValueField(.scrollWheelEventScrollPhase))
            lock.unlock()
        }
        var waits = 0
        context.waitObserverForTests = { waits += 1 }

        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        var now = ScrollPoster.monotonicNow()
        for _ in 0..<2 {
            now += 1.0 / 60.0
            poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
        }
        XCTAssertEqual(waits, 0, "no frame of a running scroll is waited for")
        // What was posted so far has reached the app ("began" and two "changed").
        context.waitForPostQueueForTests()

        XCTAssertTrue(ScrollCore.stopWheelGlide(forTrackpadScrollPhase: 1, poster: poster))

        // Read at once, without waiting for the queue.
        lock.lock()
        let phases = posted
        lock.unlock()
        XCTAssertEqual(Array(phases.suffix(3)), [4, 128, 8], "the closing \"ended\" and its tap are out when stop() returns: \(phases)")
        XCTAssertEqual(phases.first, 1)
        XCTAssertEqual(waits, 1)

        // A stop with nothing to close waits for nothing.
        poster.stop()
        XCTAssertEqual(waits, 1)
    }

    /// B2, the other side: without trackpad-style phases a stop queues nothing an app waits
    /// for, and it does not wait on the post queue at all. The queue is blocked here (a post
    /// that does not return until the test lets it): a stop that touched the queue would
    /// hang. This is the switch-off path inside the tap callback, which must stay as it was.
    func testAStopWithoutPhasesDoesNotWaitForTheQueue() throws {
        let savedApplication = ScrollCore.shared.application
        let savedSwitch = Options.shared.scroll.smoothSimTrackpad
        ScrollCore.shared.application = nil
        Options.shared.scroll.smoothSimTrackpad = false
        defer {
            ScrollCore.shared.application = savedApplication
            Options.shared.scroll.smoothSimTrackpad = savedSwitch
        }
        let context = ScrollDispatchContext()
        let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
        _ = FakeDisplay(for: poster)
        let gate = DispatchSemaphore(value: 0)
        let entered = DispatchSemaphore(value: 0)
        var enteredOnce = false
        context.postObserverForTests = { _, _ in
            if !enteredOnce {
                enteredOnce = true
                entered.signal()
            }
            gate.wait()
        }
        var waits = 0
        context.waitObserverForTests = { waits += 1 }

        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        var now = ScrollPoster.monotonicNow()
        for _ in 0..<3 {
            now += 1.0 / 60.0
            poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
        }
        XCTAssertEqual(entered.wait(timeout: .now() + 5), .success, "a post is under way and does not return")

        poster.stop(reason: .leftClick)

        XCTAssertEqual(waits, 0)
        XCTAssertFalse(poster.isGliding)
        for _ in 0..<64 { gate.signal() }
        context.waitForPostQueueForTests()
    }

    // MARK: - With the switch off a wheel event asks nothing new under the lock

    /// What "Trackpad-style scrolling" asks about a wheel event (does the app take gestures,
    /// does the hardware record come off?) is asked only with the switch on.
    func testWithTheSwitchOffNoWheelEventAsksAboutGestures() throws {
        func asked(switchOn: Bool) throws -> [Int] {
            var asked = [0, 0]
            try withSettings(switchOn: switchOn) {
                let context = ScrollDispatchContext()
                let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
                poster.isLeftAWheel = { _ in asked[0] += 1; return false }
                poster.hardwareRecordComesOff = { asked[1] += 1; return true }
                _ = FakeDisplay(for: poster)
                context.postObserverForTests = { _, _ in }
                var now = ScrollPoster.monotonicNow()
                for _ in 0..<3 {
                    XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
                    for _ in 0..<2 {
                        now += 1.0 / 60.0
                        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
                    }
                }
                XCTAssertEqual(poster.sessionLogForTests.inputs, 3, "one scroll of three wheel events")
                poster.stop()
                context.waitForPostQueueForTests()
            }
            return asked
        }
        XCTAssertEqual(try asked(switchOn: false), [0, 0], "the switch is off: nothing is asked")
        XCTAssertEqual(try asked(switchOn: true), [3, 3], "on: once per wheel event")
    }

    // MARK: - The stop's wait for its closing frames has a deadline

    /// A post that does not come back: the stop waits for its closing frame, but only for
    /// its deadline (50 ms), and says so in the `app` log, once, not at every stop. It used
    /// to wait without an end, inside the tap's callback, where an event tap that does not
    /// answer holds up all input. The frames are not lost: they go out, the gestures whole,
    /// when the queue moves again.
    func testAStopWaitsNoLongerThanItsDeadlineAndSaysSoOnce() throws {
        try withSettings(switchOn: true) {
            let context = ScrollDispatchContext()
            let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
            poster.isLeftAWheel = { _ in false }
            poster.hardwareRecordComesOff = { true }
            _ = FakeDisplay(for: poster)
            XCTAssertEqual(context.closingFrameDeadline, 0.05)
            var posted: [Double] = []
            let lock = NSLock()
            let gate = DispatchSemaphore(value: 0)
            let held = DispatchSemaphore(value: 0)
            var holds = true
            context.postObserverForTests = { event, _ in
                lock.lock()
                posted.append(event.getDoubleValueField(.scrollWheelEventScrollPhase))
                let holdNow = holds
                holds = false
                lock.unlock()
                if holdNow {
                    held.signal()
                    gate.wait()
                }
            }
            func stillWaitLines() -> Int {
                return poster.healthLinesForTests.filter { $0 == ScrollPoster.closingFramesStillWaitLine }.count
            }

            func scroll() throws {
                XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
                poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: ScrollPoster.monotonicNow())
            }
            try scroll()
            XCTAssertEqual(held.wait(timeout: .now() + 5), .success, "the post of \"began\" does not come back")
            let before = ProcessInfo.processInfo.systemUptime
            poster.stop(reason: .leftClick)
            let took = ProcessInfo.processInfo.systemUptime - before

            XCTAssertGreaterThan(took, 0.04, "it waited for its closing frame")
            XCTAssertLessThan(took, 2, "and gave up at the deadline")
            XCTAssertFalse(poster.isGliding)
            XCTAssertEqual(stillWaitLines(), 1)

            // The next scroll and its stop find the queue still held: no second line.
            try scroll()
            poster.stop(reason: .leftClick)
            XCTAssertEqual(stillWaitLines(), 1, "one line while the post hangs, not one per stop")

            // The post comes back: everything that opens or closes a gesture goes out, in order.
            gate.signal()
            context.waitForPostQueueForTests()
            lock.lock()
            let all = posted
            lock.unlock()
            XCTAssertEqual(all, [1, 4, 128, 8, 128, 1, 4, 128, 8], "two whole touches, each ended by a click: its tap follows (the second comes soon: \"may begin\" first)")
        }
    }

    /// The same over Chrome, the one app whose stop posts a frame with the switch off (its
    /// "ended"). That frame is queued behind the post that does not return, and the stop
    /// still does not wait: the wait is for a scroll with trackpad phases only.
    func testAStopOverChromeWithoutPhasesDoesNotWaitForTheQueue() throws {
        let savedApplication = ScrollCore.shared.application
        let savedSwitch = Options.shared.scroll.smoothSimTrackpad
        ScrollCore.shared.application = nil
        Options.shared.scroll.smoothSimTrackpad = false
        defer {
            ScrollCore.shared.application = savedApplication
            Options.shared.scroll.smoothSimTrackpad = savedSwitch
        }
        let context = ScrollDispatchContext()
        let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
        poster.isEventTargetingChrome = { _ in true }
        _ = FakeDisplay(for: poster)
        let gate = DispatchSemaphore(value: 0)
        let entered = DispatchSemaphore(value: 0)
        var enteredOnce = false
        var phases: [Double] = []
        let lock = NSLock()
        context.postObserverForTests = { event, _ in
            lock.lock()
            phases.append(event.getDoubleValueField(.scrollWheelEventScrollPhase))
            let first = !enteredOnce
            enteredOnce = true
            lock.unlock()
            if first { entered.signal() }
            gate.wait()
        }
        var waits = 0
        context.waitObserverForTests = { waits += 1 }

        XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
        var now = ScrollPoster.monotonicNow()
        for _ in 0..<3 {
            now += 1.0 / 60.0
            poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
        }
        XCTAssertEqual(entered.wait(timeout: .now() + 5), .success, "a post is under way and does not return")

        let before = ProcessInfo.processInfo.systemUptime
        poster.stop(reason: .leftClick)
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - before, 0.03, "the stop came back at once")

        XCTAssertEqual(waits, 0, "no wait, although Chrome's \"ended\" is queued")
        XCTAssertFalse(poster.isGliding)
        for _ in 0..<64 { gate.signal() }
        context.waitForPostQueueForTests()
        lock.lock()
        XCTAssertEqual(phases.last, 4, "Chrome's \"ended\" went out, in its turn")
        lock.unlock()
    }

    /// A long spin that is stopped in its plain part, or has run out in it: Chrome gets the
    /// "ended" that a scroll without phases always ends with there, another app gets nothing
    /// more. Stopped in the touch, both get the end of a gesture and the tap, and Chrome no
    /// second "ended". The times of all of it go forward.
    func testAStopInThePlainPartOfASpin() throws {
        try withSettings(switchOn: true) {
            for isChrome in [false, true] {
                for (frames, more, closing) in [(60, 0, isChrome ? [4.0] : []), (60, 240, isChrome ? [4] : []), (3, 0, [4, 128, 8])] {
                    let context = ScrollDispatchContext()
                    let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
                    poster.isEventTargetingChrome = { _ in isChrome }
                    poster.isLeftAWheel = { _ in false }
                    poster.hardwareRecordComesOff = { true }
                    var now = ScrollPoster.monotonicNow()
                    poster.inputClockForTests = { now }
                    _ = FakeDisplay(for: poster)
                    var phases: [Double] = []
                    var times: [UInt64] = []
                    let lock = NSLock()
                    context.postObserverForTests = { event, _ in
                        lock.lock()
                        phases.append(event.getDoubleValueField(.scrollWheelEventScrollPhase))
                        times.append(event.timestamp)
                        lock.unlock()
                    }
                    for frame in 0..<(frames + more) {
                        if frame < frames { XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input())) }
                        now += 1.0 / 60.0
                        poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
                    }
                    context.waitForPostQueueForTests()
                    lock.lock()
                    let count = phases.count
                    lock.unlock()
                    poster.stop(reason: .leftClick)
                    context.waitForPostQueueForTests()
                    lock.lock()
                    XCTAssertEqual(phases.filter { $0 == 1 }.count, 1, "one touch")
                    XCTAssertEqual(Array(phases.dropFirst(count)), closing, "Chrome \(isChrome), after \(frames) + \(more) frames")
                    XCTAssertTrue(zip(times.dropFirst(), times).allSatisfy { $0 > $1 }, "Chrome \(isChrome), after \(frames) + \(more) frames")
                    lock.unlock()
                }
            }
        }
    }

    // MARK: - Frames that open or close a gesture are not dropped by a stop

    /// One click on the real path with one slow post: the post of a frame that moves the page
    /// does not return. The display frames run on and queue the last "momentum ended" behind
    /// it; then a click stops the scroll. The stop moves the generation on, which drops the
    /// waiting frames that only move the page; the stop itself queues nothing (for it the
    /// gesture is over). The waiting "momentum ended" has to go out all the same.
    func testAClosingFrameSurvivesAStopThatComesWhileItWaits() throws {
        try withSettings(switchOn: true) {
            let context = ScrollDispatchContext()
            let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
            // (The post is held on purpose here: the stop's wait gets time for it.)
            context.closingFrameDeadline = 10
            poster.isLeftAWheel = { _ in false }
            poster.hardwareRecordComesOff = { true }
            _ = FakeDisplay(for: poster)
            var posted: [String] = []
            let lock = NSLock()
            let gate = DispatchSemaphore(value: 0)
            let held = DispatchSemaphore(value: 0)
            context.postObserverForTests = { event, _ in
                let name = ScrollClassicRig.phaseName(scroll: event.getDoubleValueField(.scrollWheelEventScrollPhase),
                                                      momentum: event.getDoubleValueField(.scrollWheelEventMomentumPhase))
                lock.lock()
                posted.append(name)
                let isTheSlowOne = name == "momentumChanged" && posted.filter { $0 == name }.count == 1
                lock.unlock()
                if isTheSlowOne {
                    held.signal()
                    _ = gate.wait(timeout: .now() + 5)
                }
            }

            XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
            var now = ScrollPoster.monotonicNow()
            var request: ScrollStopRequest?
            for _ in 0..<240 {
                now += 1.0 / 60.0
                if let made = poster.displayLinkFrameForTests(frameInterval: 1.0 / 60.0, now: now) {
                    request = made
                    break
                }
            }
            XCTAssertNotNil(request, "the scroll has run out: its last event is queued")
            XCTAssertEqual(held.wait(timeout: .now() + 5), .success, "a moving frame's post is under way")
            XCTAssertTrue(context.hasWaitingGestureFrames, "\"momentum ended\" waits behind it")

            // The slow post returns a moment after the click.
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.02) { gate.signal() }
            poster.stop(reason: .leftClick)

            // Read at once: the stop waited for the frame that closes the gesture.
            lock.lock()
            let all = posted
            lock.unlock()
            XCTAssertNil(TrackpadGestureGrammar.broken(all), "\(all)")
            XCTAssertEqual(all.last, "momentumEnded")
            XCTAssertFalse(context.hasWaitingGestureFrames)
            context.waitForPostQueueForTests()
        }
    }

    /// The same for a gesture whose "momentum began" still waits when a click stops the scroll:
    /// the app gets it, without its distance (the scroll was stopped), and then the stop's
    /// "momentum ended". The glide's other frames from before the stop are dropped, as ever.
    func testAWaitingMomentumBeganIsPostedWithoutItsDistanceAfterAStop() throws {
        try withSettings(switchOn: true) {
            let context = ScrollDispatchContext()
            let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
            // (The post is held on purpose here: the stop's wait gets time for it.)
            context.closingFrameDeadline = 10
            poster.isLeftAWheel = { _ in false }
            poster.hardwareRecordComesOff = { true }
            _ = FakeDisplay(for: poster)
            var posted: [(name: String, y: Int64)] = []
            let lock = NSLock()
            let gate = DispatchSemaphore(value: 0)
            let held = DispatchSemaphore(value: 0)
            var holds = true
            context.postObserverForTests = { event, _ in
                let name = ScrollClassicRig.phaseName(scroll: event.getDoubleValueField(.scrollWheelEventScrollPhase),
                                                      momentum: event.getDoubleValueField(.scrollWheelEventMomentumPhase))
                lock.lock()
                posted.append((name, event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)))
                let holdNow = holds && name == "changed"
                if holdNow { holds = false }
                lock.unlock()
                if holdNow {
                    held.signal()
                    _ = gate.wait(timeout: .now() + 5)
                }
            }

            XCTAssertTrue(poster.smooth(event: try wheelEvent(), input: input()))
            var now = ScrollPoster.monotonicNow()
            for _ in 0..<8 {
                now += 1.0 / 60.0
                poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
            }
            XCTAssertEqual(held.wait(timeout: .now() + 5), .success, "the first \"changed\" is being posted; the rest waits")

            DispatchQueue.global().asyncAfter(deadline: .now() + 0.02) { gate.signal() }
            poster.stop(reason: .leftClick)

            lock.lock()
            let all = posted
            lock.unlock()
            XCTAssertEqual(all.map(\.name), ["began", "changed", "ended", "momentumBegan", "momentumEnded", "mayBegin", "cancelled"], "\(all)")
            XCTAssertEqual(all.first { $0.name == "momentumBegan" }?.y, 0, "the glide's first step is not made after the stop")
            context.waitForPostQueueForTests()
        }
    }

    // MARK: - The real path with "Trackpad-style scrolling" on

    /// One frame as it would be posted: what the app reads on the event.
    private struct PostedFrame {
        var scroll: Double
        var momentum: Double
        var y: Int64
        var timestamp: UInt64
        var pid: pid_t
        var isContinuous: Int64
        var lines: Int64 = 0
        var fixedLines: Double = 0
        var scrollCount: Int64 = 0
        /// Whether the event carries a hardware record (nil: this macOS cannot be asked).
        var hasRecord: Bool?
        /// The sideways point delta, and where the pointer was (global x).
        var x: Int64 = 0
        var pointerX: CGFloat = 0
        var name: String { return ScrollClassicRig.phaseName(scroll: scroll, momentum: momentum) }
        var hasPhase: Bool { return scroll != 0 || momentum != 0 }
    }

    /// The wheel event's own time, and where the clock of the frames' own times starts.
    private static let wheelTime: UInt64 = 1_000_000_000
    private static let firstFrameTime: UInt64 = 5_000_000_000
    private static let wheelScrollCount: Int64 = 3

    /// The default click: every frame that moves the page, with the switch off (pinned by
    /// `ScrollClassicPathTests.testTheDefaultClick_isWhatItWas`).
    private static let defaultClick: [Int64] = [
        7, 13, 15, 16, 16, 16, 15, 14, 12, 11, 10, 9, 8, 7, 6, 5, 5, 4, 3, 3, 2, 2, 2, 2, 1, 1,
    ]

    /// One click of the wheel as the scroll tap hands it over: a CGEvent with a target through
    /// `smooth(event:input:)`, the switch read from the settings (the caller sets them), and
    /// display frames until the scroll has ended by itself. Returns the events that would be
    /// posted, the scroll's log entry, and how often it was asked whether the app is one where
    /// a wheel stays a wheel.
    /// `leftAWheel`: that answer. `takesRecordOff`: what the launch's self-test found.
    /// `chrome`: whether the app counts as Chrome itself (it gets an "ended" at a stop with
    /// the switch off).
    private func oneClick(leftAWheel: Bool = false, chrome: Bool = false, takesRecordOff: Bool = true,
                          file: StaticString = #filePath, line: UInt = #line) throws -> (frames: [PostedFrame], session: ScrollSystemLog.Session?, asked: Int) {
        let context = ScrollDispatchContext()
        let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
        poster.hardwareRecordComesOff = { takesRecordOff }
        poster.isEventTargetingChrome = { _ in chrome }
        var asked = 0
        poster.isLeftAWheel = { _ in
            asked += 1
            return leftAWheel
        }
        _ = FakeDisplay(for: poster)
        var now = Double(Self.firstFrameTime) / 1e9
        poster.inputClockForTests = { now }
        var posted: [PostedFrame] = []
        let lock = NSLock()
        context.postObserverForTests = { event, pid in
            lock.lock()
            posted.append(PostedFrame(
                scroll: event.getDoubleValueField(.scrollWheelEventScrollPhase),
                momentum: event.getDoubleValueField(.scrollWheelEventMomentumPhase),
                y: event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1),
                timestamp: event.timestamp,
                pid: pid,
                isContinuous: event.getIntegerValueField(.scrollWheelEventIsContinuous),
                lines: event.getIntegerValueField(.scrollWheelEventDeltaAxis1),
                fixedLines: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
                scrollCount: event.getIntegerValueField(.scrollWheelEventScrollCount),
                hasRecord: ScrollHardwareRecord.isCarried(by: event)
            ))
            lock.unlock()
        }
        var sessions: [ScrollSystemLog.Session] = []
        ScrollSystemLog.sessionObserverForTests = { session, _ in sessions.append(session) }
        defer { ScrollSystemLog.sessionObserverForTests = nil }

        let wheel = try wheelEvent(targetPID: 4242)
        wheel.timestamp = Self.wheelTime
        // A wheel event that counts as the third of a row of fast ones: AppKit would
        // multiply the deltas of a precise event that carries this count.
        wheel.setIntegerValueField(.scrollWheelEventScrollCount, value: Self.wheelScrollCount)
        // A real wheel event carries a hardware record (its own time, one notch).
        try attachHardwareRecord(to: wheel)
        XCTAssertTrue(poster.smooth(event: wheel, input: input()), file: file, line: line)
        for _ in 0..<240 {
            now += 1.0 / 60.0
            if let request = poster.displayLinkFrameForTests(frameInterval: 1.0 / 60.0, now: now) {
                // The frames come here without the 16 ms between them: let the post queue
                // catch up before the stop (it drops what still waits from before it).
                context.waitForPostQueueForTests()
                XCTAssertTrue(poster.performRequestedStop(request), file: file, line: line)
                break
            }
        }
        XCTAssertFalse(poster.isGliding, "the scroll ended by itself", file: file, line: line)
        context.waitForPostQueueForTests()
        lock.lock()
        defer { lock.unlock() }
        XCTAssertTrue(posted.allSatisfy { $0.pid == 4242 }, "every frame goes to the wheel event's process", file: file, line: line)
        XCTAssertTrue(posted.allSatisfy { $0.isContinuous == 1 }, file: file, line: line)
        if posted.contains(where: { $0.scroll == 1 }) {
            XCTAssertNil(TrackpadGestureGrammar.broken(posted.map(\.name)), file: file, line: line)
            XCTAssertEqual(Double(posted.reduce(0) { $0 + $1.y }), 211.68, accuracy: 4, "a click goes its whole way", file: file, line: line)
        } else {
            XCTAssertEqual(posted.filter { $0.y != 0 }.map(\.y), Self.defaultClick, "without gestures: the default click", file: file, line: line)
        }
        return (posted, sessions.last, asked)
    }

    // MARK: A run through the real path on a simulated clock

    /// Wheel events as the scroll tap hands them over (CGEvents with a target, through
    /// `smooth(event:input:)`: the switch read from the settings, the form decided per
    /// event) and display frames at 60 Hz between them, all on one simulated clock. What
    /// would be posted is collected as the app would read it.
    private final class RealRun {
        let context = ScrollDispatchContext()
        let poster: ScrollPoster
        private(set) var asked = 0
        private(set) var sessions: [(session: ScrollSystemLog.Session, reason: ScrollSystemLog.EndReason)] = []
        private var posted: [PostedFrame] = []
        private let lock = NSLock()
        private let base = 5_000.0
        private var now = 5_000.0
        private var nextFrame = 5_000.0 + 1.0 / 60.0
        /// When each posted event was handed over (seconds after the start), event by event.
        private(set) var postedAt: [Double] = []
        /// The Duration (the feel) of the wheel events.
        var duration = OPTIONS_SCROLL_DEFAULT().duration

        init(display: (ScrollPoster) -> Void) {
            let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
            self.poster = poster
            poster.isEventTargetingChrome = { _ in false }
            poster.hardwareRecordComesOff = { true }
            poster.isLeftAWheel = { [unowned self] _ in
                self.asked += 1
                return false
            }
            display(poster)
            poster.inputClockForTests = { [unowned self] in self.now }
            context.postObserverForTests = { [unowned self] event, pid in
                self.lock.lock()
                self.posted.append(PostedFrame(
                    scroll: event.getDoubleValueField(.scrollWheelEventScrollPhase),
                    momentum: event.getDoubleValueField(.scrollWheelEventMomentumPhase),
                    y: event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1),
                    timestamp: event.timestamp,
                    pid: pid,
                    isContinuous: event.getIntegerValueField(.scrollWheelEventIsContinuous),
                    lines: event.getIntegerValueField(.scrollWheelEventDeltaAxis1),
                    fixedLines: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
                    scrollCount: event.getIntegerValueField(.scrollWheelEventScrollCount),
                    hasRecord: ScrollHardwareRecord.isCarried(by: event),
                    x: event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2),
                    pointerX: event.location.x
                ))
                self.postedAt.append(self.now - self.base)
                self.lock.unlock()
            }
            ScrollSystemLog.sessionObserverForTests = { [weak self] session, reason in
                self?.sessions.append((session, reason))
            }
        }

        /// Seconds after the start.
        var time: Double { return now - base }

        /// Runs the display frames due up to `time` (seconds after the start). After each
        /// frame the post queue catches up: the frames come here without real time between
        /// them, and a stop drops what still waits from before it.
        func run(until time: Double) {
            let target = base + time
            while nextFrame <= target + 1e-9 {
                now = nextFrame
                nextFrame += 1.0 / 60.0
                guard poster.isGliding else { continue }
                let request = poster.displayLinkFrameForTests(frameInterval: 1.0 / 60.0, now: now)
                context.waitForPostQueueForTests()
                if let request = request {
                    poster.performRequestedStop(request)
                    context.waitForPostQueueForTests()
                }
            }
            now = max(now, target)
        }

        /// One wheel event at `time`: `y` and `x` are the distances ScrollCore resolved.
        @discardableResult
        func wheel(
            at time: Double, y: Double = 211.68, x: Double = 0, pid: Int64 = 4242, pointerX: CGFloat = 400, fineClicks: Double = 0
        ) throws -> Bool {
            run(until: time)
            let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
            event.setIntegerValueField(.eventTargetUnixProcessID, value: pid)
            event.location = CGPoint(x: pointerX, y: 300)
            event.timestamp = 1_000_000_000
            var input = ScrollPosterInput(y: y, x: x, notch: max(abs(y), abs(x)),
                                          duration: OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration))
            if fineClicks > 0 {
                // A part of a click of a wheel in its high-resolution mode (`ScrollCore.posterInput`).
                input.notch /= fineClicks
                input.fineClicks = fineClicks
            }
            let taken = poster.smooth(event: event, input: input)
            context.waitForPostQueueForTests()
            return taken
        }

        /// What was posted so far.
        var frames: [PostedFrame] {
            context.waitForPostQueueForTests()
            lock.lock()
            defer { lock.unlock() }
            return posted
        }

        /// Ends the run: the observer of the scroll log is taken down.
        func finish() -> [PostedFrame] {
            let all = frames
            ScrollSystemLog.sessionObserverForTests = nil
            return all
        }
    }

    /// The run's observer of the scroll log is taken down when the test ends, however it
    /// ends: a test that threw before `finish()` left it pointing at the run, and the next
    /// test that ended a scroll crashed the host.
    private func realRun() -> RealRun {
        addTeardownBlock { ScrollSystemLog.sessionObserverForTests = nil }
        return RealRun { _ = FakeDisplay(for: $0) }
    }

    // MARK: A sideways scroll carries no phases

    /// What counts as mainly sideways: more distance sideways than up-down, or an up-down
    /// event while Scrollio's "scroll sideways" key turns the frames sideways.
    func testIsMainlySideways() {
        XCTAssertTrue(ScrollPoster.isMainlySideways(y: 0, x: 212, sidewaysKey: false), "the thumb wheel, Shift")
        XCTAssertTrue(ScrollPoster.isMainlySideways(y: 0, x: -212, sidewaysKey: false))
        XCTAssertTrue(ScrollPoster.isMainlySideways(y: 40, x: -212, sidewaysKey: false))
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: 212, x: 0, sidewaysKey: false))
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: -212, x: 40, sidewaysKey: false))
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: 212, x: 212, sidewaysKey: false), "as far both ways: not mainly sideways")
        XCTAssertTrue(ScrollPoster.isMainlySideways(y: 212, x: 0, sidewaysKey: true), "the key turns an up-down event sideways")
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: 212, x: 40, sidewaysKey: true), "an event with both is posted as it is")
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: 0, x: 0, sidewaysKey: true))

        // While a scroll runs, an event with both deltas keeps its kind unless the other
        // axis leads two to one.
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: 190, x: 212, sidewaysKey: false, running: false), "an up-down scroll runs: it stays one")
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: 100, x: 200, sidewaysKey: false, running: false))
        XCTAssertTrue(ScrollPoster.isMainlySideways(y: 100, x: 201, sidewaysKey: false, running: false), "more than two to one: it turns")
        XCTAssertTrue(ScrollPoster.isMainlySideways(y: 212, x: 190, sidewaysKey: false, running: true), "a sideways scroll runs: it stays one")
        XCTAssertTrue(ScrollPoster.isMainlySideways(y: 200, x: 101, sidewaysKey: false, running: true))
        XCTAssertFalse(ScrollPoster.isMainlySideways(y: 200, x: 100, sidewaysKey: false, running: true), "two to one: it turns")
        // An event with one delta (an ordinary wheel, the thumb wheel, Shift) is judged the
        // same whatever runs.
        for running in [Bool?.none, true, false] {
            XCTAssertTrue(ScrollPoster.isMainlySideways(y: 0, x: 212, sidewaysKey: false, running: running))
            XCTAssertTrue(ScrollPoster.isMainlySideways(y: 0, x: -1, sidewaysKey: false, running: running))
            XCTAssertFalse(ScrollPoster.isMainlySideways(y: 212, x: 0, sidewaysKey: false, running: running))
            XCTAssertFalse(ScrollPoster.isMainlySideways(y: -1, x: 0, sidewaysKey: false, running: running))
            XCTAssertTrue(ScrollPoster.isMainlySideways(y: 212, x: 0, sidewaysKey: true, running: running))
            XCTAssertFalse(ScrollPoster.isMainlySideways(y: 0, x: 0, sidewaysKey: false, running: running))
        }
    }

    /// A device whose events carry both deltas and wobble about the diagonal (a trackball,
    /// a wheel that tilts while it turns): twelve events 25 ms apart, alternately a little
    /// more up-down and a little more sideways. Decided anew at every event, each flip ended
    /// the scroll with what was left of it (316 of 2,410 px arrived, in 12 scrolls). An
    /// event with both deltas now keeps the running scroll's kind unless the other axis
    /// leads two to one: one scroll, and the page moves as far as with the switch off.
    func testTheRealPath_aDeviceThatWobblesAboutTheDiagonalKeepsItsScroll() throws {
        func run(switchOn: Bool, firstSideways: Bool) throws -> (frames: [PostedFrame], reasons: [ScrollSystemLog.EndReason]) {
            var result: ([PostedFrame], [ScrollSystemLog.EndReason]) = ([], [])
            try withSettings(switchOn: switchOn) {
                let run = realRun()
                for index in 0..<12 {
                    let moreSideways = (index % 2 == 0) == firstSideways
                    XCTAssertTrue(try run.wheel(at: Double(index) * 0.025, y: moreSideways ? 190 : 211.68, x: moreSideways ? 211.68 : 190))
                }
                run.run(until: 5)
                let frames = run.finish()
                result = (frames, run.sessions.map(\.reason))
            }
            return result
        }
        for firstSideways in [false, true] {
            let off = try run(switchOn: false, firstSideways: firstSideways)
            let offY = off.frames.reduce(0) { $0 + $1.y }, offX = off.frames.reduce(0) { $0 + $1.x }
            XCTAssertGreaterThan(offY, 2_300)
            XCTAssertGreaterThan(offX, 2_300)
            let on = try run(switchOn: true, firstSideways: firstSideways)
            let label = "the first event more \(firstSideways ? "sideways" : "up-down")"
            XCTAssertEqual(on.reasons, [.glidedOut], "\(label): one scroll, not one per flip")
            // (A sideways scroll goes out as with the switch off, to the pixel; a gesture ends
            // where the wheel asked it to, give or take what a lift costs.)
            let slack = firstSideways ? 0 : 0.05 * Double(offY)
            XCTAssertEqual(Double(on.frames.reduce(0) { $0 + $1.y }), Double(offY), accuracy: slack, "\(label): as far up-down as with the switch off")
            XCTAssertEqual(Double(on.frames.reduce(0) { $0 + $1.x }), Double(offX), accuracy: slack, "\(label): and sideways")
            // The scroll keeps the kind of its first event to the end.
            XCTAssertEqual(on.frames.contains { $0.hasPhase }, !firstSideways, label)
            if !firstSideways { XCTAssertNil(TrackpadGestureGrammar.broken(on.frames.map(\.name)), label) }
        }
    }

    /// One sideways click with the switch on: no posted event
    /// carries a phase, every one keeps the wheel event's time, line delta and hardware
    /// record (the switch-off stream), nothing is asked about the app, and the log says
    /// why. (With phases a sideways scroll is a swipe to the app: back a page in Chrome and
    /// Firefox, the next tab in iTerm2.)
    func testTheRealPath_aSidewaysScrollCarriesNoPhases() throws {
        try withSettings(switchOn: true) {
            let thumb = realRun()
            XCTAssertTrue(try thumb.wheel(at: 0, y: 0, x: 211.68))
            thumb.run(until: 3)
            let sideways = thumb.finish()
            XCTAssertEqual(sideways.filter { $0.x != 0 }.map(\.x), Self.defaultClick, "the default click, sideways")
            XCTAssertTrue(sideways.allSatisfy { $0.y == 0 })
            XCTAssertFalse(sideways.contains { $0.hasPhase }, "no phase")
            XCTAssertTrue(sideways.allSatisfy { $0.timestamp == 1_000_000_000 && $0.lines == 1 }, "the wheel event's fields")
            XCTAssertEqual(thumb.asked, 0, "nothing is asked about the app")
            XCTAssertEqual(thumb.sessions.count, 1)
            XCTAssertEqual(thumb.sessions.first?.session.trackpadStyle, false)
            XCTAssertEqual(thumb.sessions.first?.session.trackpadStyleSideways, true)
            XCTAssertEqual(thumb.sessions.first?.session.trackpadStyleWithheld, false)
            // Scrollio's own "scroll sideways" key: an up-down event whose frames go out sideways.
            let run = realRun()
            run.poster.updateShifting(enable: true)
            XCTAssertTrue(try run.wheel(at: 0))
            run.run(until: 3)
            let frames = run.finish()
            XCTAssertEqual(frames.filter { $0.x != 0 }.map(\.x), Self.defaultClick)
            XCTAssertFalse(frames.contains { $0.hasPhase || $0.y != 0 })
            XCTAssertEqual(run.sessions.first?.session.trackpadStyleSideways, true)
        }
        // With the switch off nothing is new: the log does not call the scroll sideways.
        try withSettings(switchOn: false) {
            let run = realRun()
            XCTAssertTrue(try run.wheel(at: 0, y: 0, x: 211.68))
            run.run(until: 3)
            let frames = run.finish()
            XCTAssertEqual(frames.filter { $0.x != 0 }.map(\.x), Self.defaultClick)
            XCTAssertEqual(run.sessions.first?.session.trackpadStyleSideways, false)
            XCTAssertEqual(ScrollSystemLog.message(for: try XCTUnwrap(run.sessions.first?.session), ended: .glidedOut).contains("trackpad-style off,"), true)
        }
    }

    /// With the switch off a sideways click leaves the glide of an up-down one alone: both go
    /// their whole way, in one scroll. (150 ms apart the first went 166 of its 205 px.)
    func testTheRealPath_withTheSwitchOff_aSidewaysClickLeavesTheUpDownGlideAlone() throws {
        try withSettings(switchOn: false) {
            let click = Self.defaultClick.reduce(0, +)
            for gap in [0.05, 0.15, 0.3] {
                let run = realRun()
                XCTAssertTrue(try run.wheel(at: 0))
                XCTAssertTrue(try run.wheel(at: gap, y: 0, x: 211.68))
                run.run(until: 3)
                let frames = run.finish()
                let label = "\(Int((gap * 1000).rounded())) ms apart"
                // (Its last pixels go out with the other's: a little more than the click alone.)
                XCTAssertTrue((click...212).contains(frames.reduce(0) { $0 + $1.y }), "\(label): \(frames.map(\.y))")
                XCTAssertTrue((click...212).contains(frames.reduce(0) { $0 + $1.x }), "\(label): \(frames.map(\.x))")
                XCTAssertFalse(frames.contains { $0.hasPhase }, label)
                XCTAssertEqual(run.sessions.map(\.reason), [.glidedOut], label)
            }
        }
    }

    /// The wheel turns from up-down to sideways and back in mid-scroll (the thumb wheel
    /// during the main wheel's glide, Shift pressed between two clicks), at every moment: no event that moves the page sideways carries a phase, every gesture the
    /// app got is whole, and the scroll that was running is closed before the other begins.
    func testTheRealPath_turningSidewaysAndBackLeavesWholeGesturesAndNoSidewaysPhase() throws {
        try withSettings(switchOn: true) {
            var runs = 0
            for gap in stride(from: 0.01, through: 0.9, by: 0.03) {
                for upDownFirst in [true, false] {
                    let run = realRun()
                    let label = "\(upDownFirst ? "up-down first" : "sideways first"), \(Int((gap * 1000).rounded())) ms apart"
                    var time = 0.0
                    for index in 0..<4 {
                        let sideways = (index % 2 == 0) != upDownFirst
                        XCTAssertTrue(try run.wheel(at: time, y: sideways ? 0 : 211.68, x: sideways ? 211.68 : 0), label)
                        time += gap
                    }
                    run.run(until: time + 3)
                    let frames = run.finish()
                    runs += 1
                    if let broken = TrackpadGestureGrammar.broken(frames.filter(\.hasPhase).map(\.name)) {
                        XCTFail("\(label): \(broken)")
                    }
                    XCTAssertFalse(frames.contains { $0.x != 0 && $0.hasPhase }, "\(label): a sideways event with a phase")
                    XCTAssertFalse(frames.contains { $0.x != 0 && $0.y != 0 }, "\(label): one scroll at a time")
                    // (10 ms apart, an up-down scroll can be over before a display frame moved it.)
                    if gap > 0.02 || !upDownFirst {
                        XCTAssertTrue(frames.contains { $0.y != 0 && $0.hasPhase }, "\(label): the up-down scroll has its phases")
                    }
                    XCTAssertFalse(frames.contains { $0.y != 0 && !$0.hasPhase }, "\(label): an up-down event without a phase")
                    XCTAssertFalse(poster(run).isGliding, label)
                    let turned = run.sessions.filter { $0.reason == .axisChanged }.count
                    XCTAssertEqual(turned + run.sessions.filter { $0.reason == .glidedOut }.count, run.sessions.count, "\(label): \(run.sessions.map(\.reason))")
                    XCTAssertFalse(run.sessions.contains { $0.reason == .settingChanged }, label)
                }
            }
            XCTAssertEqual(runs, 30 * 2)
        }
    }

    /// The "scroll sideways" key goes down while a scroll with phases glides on, without a
    /// wheel event: its frames would turn sideways with their phases on. The scroll is ended
    /// (its gesture closed) and nothing follows. A scroll without phases goes on, in the
    /// direction it has.
    func testTheRealPath_theSidewaysKeyInMidScrollEndsAScrollWithPhases() throws {
        try withSettings(switchOn: true) {
            let run = realRun()
            XCTAssertTrue(try run.wheel(at: 0))
            run.run(until: 0.1)
            XCTAssertTrue(run.poster.isGliding)
            run.poster.updateShifting(enable: true)
            XCTAssertFalse(run.poster.isGliding, "ended")
            run.run(until: 2)
            let frames = run.finish()
            XCTAssertNil(TrackpadGestureGrammar.broken(frames.map(\.name)))
            XCTAssertFalse(frames.contains { $0.x != 0 }, "nothing went out sideways")
            XCTAssertEqual(run.sessions.map(\.reason), [.axisChanged])
        }
        try withSettings(switchOn: false) {
            let run = realRun()
            XCTAssertTrue(try run.wheel(at: 0))
            run.run(until: 0.1)
            run.poster.updateShifting(enable: true)
            XCTAssertTrue(run.poster.isGliding, "off: the scroll goes on")
            run.run(until: 2)
            let frames = run.finish()
            XCTAssertEqual(frames.filter { $0.y != 0 }.map(\.y), Self.defaultClick, "and up-down, to its end")
            XCTAssertFalse(frames.contains { $0.x != 0 })
            XCTAssertEqual(run.sessions.map(\.reason), [.glidedOut])
        }
    }

    /// Letting go of "Scroll sideways" (or pressing it) while a scroll without phases glides
    /// leaves that scroll its direction to its end: the rest of a sideways glide went up or
    /// down. The scroll is as long as it is without the change, frame by frame.
    func testTheRealPath_theSidewaysKeyInMidScrollLeavesTheGlideItsDirection() throws {
        for switchOn in [false, true] {
            try withSettings(switchOn: switchOn) {
                for held in [true, false] {
                    // (With the switch on an up-down scroll has phases: ended, see above.)
                    if switchOn && !held { continue }
                    for changedAt in [0.17, 0.3, 0.6] {
                        var runs: [[PostedFrame]] = []
                        for changes in [false, true] {
                            let run = realRun()
                            run.poster.updateShifting(enable: held)
                            for click in 0..<3 {
                                XCTAssertTrue(try run.wheel(at: Double(click) * 0.08))
                            }
                            run.run(until: changedAt)
                            if changes {
                                run.poster.updateShifting(enable: !held)
                                XCTAssertTrue(run.poster.isGliding, "the scroll goes on")
                            }
                            run.run(until: 4)
                            runs.append(run.finish())
                            XCTAssertEqual(run.sessions.map(\.reason), [.glidedOut])
                        }
                        let label = "\(held ? "let go" : "pressed") after \(changedAt) s, trackpad-style \(switchOn ? "on" : "off")"
                        XCTAssertEqual(runs[1].map(\.y), runs[0].map(\.y), label)
                        XCTAssertEqual(runs[1].map(\.x), runs[0].map(\.x), label)
                        XCTAssertFalse(runs[1].contains { held ? $0.y != 0 : $0.x != 0 }, "\(label): turned")
                        XCTAssertGreaterThan(runs[1].reduce(0) { $0 + $1.y + $1.x }, 600, label)
                    }
                }
            }
        }
    }

    /// The next turn of the wheel after the key was let go (or pressed) in a glide goes the
    /// new way from its first frame: the glide that was left is ended there, as a scroll
    /// with phases is, and nothing of it goes the new way.
    func testTheRealPath_theNextClickAfterTheSidewaysKeyGoesTheNewWay() throws {
        try withSettings(switchOn: false) {
            let click = Self.defaultClick
            for held in [true, false] {
                let run = realRun()
                run.poster.updateShifting(enable: held)
                XCTAssertTrue(try run.wheel(at: 0))
                run.run(until: 0.2)
                run.poster.updateShifting(enable: !held)
                XCTAssertTrue(try run.wheel(at: 0.25))
                XCTAssertTrue(run.poster.isGliding)
                run.run(until: 3)
                let frames = run.finish()
                let label = held ? "let go" : "pressed"
                let (before, after) = held ? (frames.map(\.x), frames.map(\.y)) : (frames.map(\.y), frames.map(\.x))
                XCTAssertEqual(after.filter { $0 != 0 }, click, "\(label): the new click, whole")
                let left = before.filter { $0 != 0 }
                XCTAssertEqual(left, Array(click.prefix(left.count)), "\(label): the first one, up to the new click")
                XCTAssertLessThan(left.count, click.count, label)
                XCTAssertEqual(run.sessions.map(\.reason), [.axisChanged, .glidedOut], label)
            }
        }
    }

    /// What does not turn with the key goes on across it as it did: a turn of the thumb wheel
    /// joins the glide (each axis by itself), and a key that is pressed again in the same
    /// glide changes nothing. After the scroll's end the key's place counts at once.
    func testTheRealPath_theThumbWheelAndAKeyPressedAgainLeaveTheGlideAlone() throws {
        try withSettings(switchOn: false) {
            let thumb = realRun()
            XCTAssertTrue(try thumb.wheel(at: 0))
            thumb.run(until: 0.1)
            thumb.poster.updateShifting(enable: true)
            XCTAssertTrue(try thumb.wheel(at: 0.15, y: 0, x: 211.68))
            thumb.run(until: 3)
            let both = thumb.finish()
            XCTAssertEqual(thumb.sessions.map(\.reason), [.glidedOut])
            XCTAssertTrue((205...212).contains(both.reduce(0) { $0 + $1.y }), "\(both.map(\.y))")
            XCTAssertTrue((205...212).contains(both.reduce(0) { $0 + $1.x }), "\(both.map(\.x))")

            // Only sideways turns so far: nothing of the scroll turns with the key.
            let sideways = realRun()
            XCTAssertTrue(try sideways.wheel(at: 0, y: 0, x: 211.68))
            sideways.run(until: 0.1)
            sideways.poster.updateShifting(enable: true)
            XCTAssertTrue(try sideways.wheel(at: 0.15))
            sideways.run(until: 3)
            XCTAssertFalse(sideways.finish().contains { $0.y != 0 }, "the main wheel goes sideways at once")
            XCTAssertEqual(sideways.sessions.map(\.reason), [.glidedOut], "in the scroll that runs")

            let again = realRun()
            again.poster.updateShifting(enable: true)
            XCTAssertTrue(try again.wheel(at: 0))
            again.run(until: 0.1)
            again.poster.updateShifting(enable: false)
            again.run(until: 0.15)
            again.poster.updateShifting(enable: true)
            XCTAssertTrue(try again.wheel(at: 0.2))
            again.run(until: 3)
            XCTAssertFalse(again.finish().contains { $0.y != 0 })
            XCTAssertEqual(again.sessions.map(\.reason), [.glidedOut], "one scroll")

            let ended = realRun()
            ended.poster.updateShifting(enable: true)
            XCTAssertTrue(try ended.wheel(at: 0))
            ended.run(until: 0.1)
            ended.poster.updateShifting(enable: false)
            ended.poster.stop(reason: .leftClick)
            let sent = ended.frames.count
            XCTAssertTrue(try ended.wheel(at: 0.5))
            ended.run(until: 3)
            let next = ended.finish().dropFirst(sent)
            XCTAssertEqual(next.map(\.y).filter { $0 != 0 }, Self.defaultClick)
            XCTAssertFalse(next.contains { $0.x != 0 })
        }
    }

    /// A wheel in its high-resolution mode keeps its scroll open between two slow parts of a
    /// click (`noteFineTurnLocked`). "Scroll sideways" pressed or let go there is what it is in
    /// a glide: what was turned keeps its direction, the next part of the click goes the new
    /// way, and neither half of the click is lost in the dead zone.
    func testTheRealPath_theSidewaysKeyBetweenTwoSlowPartsOfAClick() throws {
        try withSettings(switchOn: false) {
            for held in [true, false] {
                let run = realRun(), part = 33.6 / 15
                run.poster.updateShifting(enable: held)
                for count in 0..<15 {
                    if count == 8 { run.poster.updateShifting(enable: !held) }
                    XCTAssertTrue(try run.wheel(at: Double(count) * 0.12, y: part, fineClicks: 1.0 / 15))
                }
                run.run(until: 5)
                let frames = run.finish()
                let label = held ? "let go" : "pressed"
                let (before, after) = held ? (frames.map(\.x), frames.map(\.y)) : (frames.map(\.y), frames.map(\.x))
                XCTAssertTrue((14...17).contains(before.reduce(0, +)), "\(label): 17.9 px were asked for before, \(before)")
                XCTAssertTrue((13...15).contains(after.reduce(0, +)), "\(label): 15.7 px were asked for after, \(after)")
                let turned = try XCTUnwrap(after.firstIndex { $0 != 0 }, label)
                XCTAssertFalse(before[turned...].contains { $0 != 0 }, "\(label): nothing of the first half goes out after that")
                XCTAssertEqual(run.sessions.map(\.reason), [.axisChanged, .glidedOut], label)
            }
        }
    }

    private func poster(_ run: RealRun) -> ScrollPoster { return run.poster }

    /// A click in mid-scroll, through the real path: what the app reads on the three
    /// closing events. "Ended", then scroll phase 128 and 8, none with a momentum phase or a
    /// distance in any delta field, each with a time of its own, none with the wheel's
    /// hardware record, all to the app that had the touch, and all out when the stop returns.
    func testTheRealPath_aClickInATouch_postsEndedAndTheTwoFingerTap() throws {
        try withSettings(switchOn: true) {
            let run = realRun()
            XCTAssertTrue(try run.wheel(at: 0))
            run.run(until: 0.04)
            let before = run.frames.count
            run.poster.stop(reason: .leftClick)
            // (`frames` lets the queue catch up; the wait of the stop itself is held by
            // `testAStopReturnsAfterItsClosingFrameWentOut`.)
            let closing = Array(run.frames.dropFirst(before))
            XCTAssertEqual(closing.map(\.scroll), [4, 128, 8])
            XCTAssertTrue(closing.allSatisfy { $0.momentum == 0 && $0.y == 0 && $0.x == 0 && $0.lines == 0 && $0.fixedLines == 0 })
            XCTAssertTrue(closing.allSatisfy { $0.pid == 4242 && $0.isContinuous == 1 && $0.scrollCount == 0 })
            XCTAssertEqual(closing.map(\.timestamp), closing.map(\.timestamp).sorted())
            XCTAssertEqual(Set(closing.map(\.timestamp)).count, 3)
            XCTAssertGreaterThan(closing[0].timestamp, run.frames[before - 1].timestamp)
            if ScrollHardwareRecord.comesOff {
                XCTAssertTrue(closing.allSatisfy { $0.hasRecord == false })
            }
            run.run(until: 2)
            let frames = run.finish()
            XCTAssertEqual(frames.count, before + 3, "nothing after the tap")
            XCTAssertNil(TrackpadGestureGrammar.broken(frames.map(\.name)))
            XCTAssertEqual(run.sessions.map(\.reason), [.leftClick])
            XCTAssertEqual(try XCTUnwrap(NSEvent(cgEvent: try tapEvent(phase: 128))).phase, .mayBegin, "128 is \"may begin\" to AppKit")
            XCTAssertEqual(try XCTUnwrap(NSEvent(cgEvent: try tapEvent(phase: 8))).phase, .cancelled, "8 is \"cancelled\"")
        }
    }

    /// An event written as a frame of the tap is, to AppKit, the phase it says.
    private func tapEvent(phase: Double) throws -> CGEvent {
        let event = try wheelEvent()
        var frame = ScrollOutgoingFrame(y: 0, x: 0, scrollPhase: phase, momentumPhase: 0)
        frame.isTrackpadStyle = true
        frame.write(to: event)
        return event
    }

    /// Gives an event a hardware record as a wheel's event has one. Skips the test on a
    /// macOS where the record cannot be made or read (the functions are private).
    private func attachHardwareRecord(to event: CGEvent) throws {
        let calls = try XCTUnwrap(ScrollHardwareRecord.readingCalls, "this macOS has the three functions")
        let record = try XCTUnwrap(calls.createScroll(nil, mach_absolute_time(), 0, 1, 0, 0))
        calls.set(event, record)
        Unmanaged<AnyObject>.fromOpaque(record).release()
        XCTAssertEqual(ScrollHardwareRecord.isCarried(by: event), true)
    }

    /// Sets the Scrolling pane's switch and the entry of the app under the pointer for one
    /// test, and puts both back.
    private func withSettings(switchOn: Bool, application: Application? = nil, _ body: () throws -> Void) rethrows {
        let savedApplication = ScrollCore.shared.application
        let savedSwitch = Options.shared.scroll.smoothSimTrackpad
        ScrollCore.shared.application = application
        Options.shared.scroll.smoothSimTrackpad = switchOn
        defer {
            ScrollCore.shared.application = savedApplication
            Options.shared.scroll.smoothSimTrackpad = savedSwitch
        }
        try body()
    }

    private func phaseRuns(_ frames: [PostedFrame]) -> [String] {
        var runs: [(String, Int)] = []
        for frame in frames {
            if runs.last?.0 == frame.name { runs[runs.count - 1].1 += 1 } else { runs.append((frame.name, 1)) }
        }
        return runs.map { "\($0.0) ×\($0.1)" }
    }

    /// A display link that runs and sends no frame leaves the gesture open: the keeper's look
    /// finds it, and what is open is closed for the app before the link is replaced.
    func testTheRealPath_withoutFramesTheKeeperClosesTheGesture() throws {
        for (stopAt, end) in [(0.045, "ended"), (0.2, "momentumEnded")] {
            try withSettings(switchOn: true) {
                let run = realRun()
                XCTAssertTrue(try run.wheel(at: 0))
                run.run(until: stopAt)
                let before = run.frames.count
                // No display frame from here on. The keeper looks 1.5 s later: too soon.
                run.poster.healthCheckForTests(now: 5_000 + stopAt + 1.5)
                XCTAssertEqual(run.frames.count, before)
                XCTAssertTrue(run.poster.isGliding, "the gesture is still open")
                run.poster.healthCheckForTests(now: 5_000 + stopAt + 3)
                XCTAssertFalse(run.poster.isGliding)
                let frames = run.finish()
                XCTAssertEqual(frames.dropFirst(before).map(\.name), [end, "mayBegin", "cancelled"])
                XCTAssertNil(TrackpadGestureGrammar.broken(frames.map(\.name)))
                XCTAssertEqual(run.sessions.map(\.reason), [.silentLink])
            }
        }
    }

    /// A click over any app: one touch and its glide. The posted events carry the phases, and
    /// every one its own time (the wheel event's time is on none of them).
    func testTheRealPath_aClickIsATouchAndItsGlide() throws {
        try withSettings(switchOn: true) {
            let result = try oneClick()
            XCTAssertEqual(phaseRuns(result.frames).map { $0.components(separatedBy: " ")[0] },
                           ["began", "changed", "ended", "momentumBegan", "momentumChanged", "momentumEnded"])
            XCTAssertGreaterThan(result.frames.first?.y ?? 0, 0, "\"began\" is the first frame that moves the page")
            try assertOwnFields(result.frames)
            XCTAssertEqual(result.asked, 1, "asked once per wheel event")
            XCTAssertEqual(result.session?.trackpadStyle, true)
            XCTAssertEqual(result.session?.touches, 1)
        }
    }

    /// What every posted event of "Trackpad-style scrolling" reads: a time of
    /// its own (not the wheel event's, later than the event before it), its own line delta
    /// and fixed-point delta (a tenth of its pixels; the wheel event's said one line on every
    /// frame), and a scroll count of 0 (the wheel event's was 3).
    private func assertOwnFields(_ frames: [PostedFrame], file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertFalse(frames.isEmpty, file: file, line: line)
        let times = frames.map(\.timestamp)
        XCTAssertTrue(times.allSatisfy { $0 > Self.firstFrameTime }, "every frame its own time, none the wheel event's", file: file, line: line)
        XCTAssertEqual(times, times.sorted(), file: file, line: line)
        XCTAssertEqual(Set(times).count, times.count, "no two frames the same time", file: file, line: line)
        XCTAssertTrue(frames.allSatisfy { $0.scrollCount == 0 }, "scroll count 0", file: file, line: line)
        XCTAssertTrue(frames.allSatisfy { abs($0.fixedLines - Double($0.y) / 10) < 0.001 }, "the fixed-point delta is the frame's", file: file, line: line)
        XCTAssertTrue(frames.allSatisfy { abs(Double($0.lines) - Double($0.y) / 10) < 1 }, "the line delta is the frame's", file: file, line: line)
        XCTAssertEqual(Double(frames.reduce(0) { $0 + $1.lines }), Double(frames.reduce(0) { $0 + $1.y }) / 10, accuracy: 1, file: file, line: line)
    }

    /// Nothing falls between that "ended" and the "began" that follows. A display frame tries
    /// to run at the moment the far wheel event is being stored: it has to wait until that
    /// event is stored, and then begins the new touch (the 0.2 s it waits make it a new push:
    /// the same push would go on without phases). The "ended" and the rest of the wheel event
    /// used to be two stretches under the lock: a frame that ran between them found no touch
    /// to belong to, and its distance was lost.
    func testTheRealPath_noDisplayFrameFallsBetweenATouchsEndedAndTheNextBegan() throws {
        try withSettings(switchOn: true) {
            let context = ScrollDispatchContext()
            let poster = ScrollPoster(phases: ScrollPhase(), dispatchContext: context)
            poster.isLeftAWheel = { _ in false }
            poster.hardwareRecordComesOff = { true }
            _ = FakeDisplay(for: poster)
            var posted: [(scroll: Double, momentum: Double, x: CGFloat, y: Int64)] = []
            let lock = NSLock()
            context.postObserverForTests = { event, _ in
                lock.lock()
                posted.append((event.getDoubleValueField(.scrollWheelEventScrollPhase),
                               event.getDoubleValueField(.scrollWheelEventMomentumPhase), event.location.x,
                               event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)))
                lock.unlock()
            }
            func wheel(atX x: CGFloat) throws -> CGEvent {
                let event = try wheelEvent()
                event.location = CGPoint(x: x, y: 300)
                return event
            }
            var now = ScrollPoster.monotonicNow()
            XCTAssertTrue(poster.smooth(event: try wheel(atX: 400), input: input()))
            for _ in 0..<3 {
                now += 1.0 / 60.0
                poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: now)
            }
            context.waitForPostQueueForTests()

            // The display link's thread wants a frame while the far event is being stored.
            let frameTime = now + 1.0 / 60.0
            let frameDone = DispatchSemaphore(value: 0)
            var ranWhileTheEventWasStored: Bool?
            context.captureObserverForTests = {
                context.captureObserverForTests = nil
                DispatchQueue.global(qos: .userInteractive).async {
                    poster.displayLinkCallbackForTests(frameInterval: 1.0 / 60.0, now: frameTime)
                    frameDone.signal()
                }
                ranWhileTheEventWasStored = frameDone.wait(timeout: .now() + 0.2) == .success
            }
            XCTAssertTrue(poster.smooth(event: try wheel(atX: 900), input: input()))

            XCTAssertEqual(ranWhileTheEventWasStored, false, "the frame waited for the lock")
            XCTAssertEqual(frameDone.wait(timeout: .now() + 5), .success, "and ran once the event was stored")
            context.waitForPostQueueForTests()
            lock.lock()
            let all = posted
            lock.unlock()
            let ended = try XCTUnwrap(all.firstIndex { $0.scroll == 4 })
            XCTAssertEqual(all[ended].x, 400, "the touch ended at its own place")
            XCTAssertEqual(all.dropFirst(ended + 1).prefix(2).map(\.scroll), [0, 0])
            XCTAssertEqual(all.dropFirst(ended + 1).prefix(2).map(\.momentum), [1, 3], "a glide that ends at once: the app does not glide on by itself")
            XCTAssertTrue(all.dropFirst(ended + 1).prefix(2).allSatisfy { $0.x == 400 }, "at the touch's own place")
            // The frame that waited begins the touch at the new place.
            let after = Array(all.dropFirst(ended + 3))
            XCTAssertEqual(after.map(\.scroll), [128, 1])
            XCTAssertTrue(after.allSatisfy { $0.x == 900 })
            XCTAssertGreaterThan(after.reduce(0) { $0 + $1.y }, 0, "its distance went out")
            context.waitForPostQueueForTests()
            poster.stop()
        }
    }

    /// Over an app where a wheel has to stay a wheel, and on a Mac where the hardware record
    /// does not come off a frame (before macOS 27, a failed self-test): no phase on any posted
    /// event and the wheel event's time and record, exactly the switch-off stream; the log
    /// says the switch is on but nothing was sent.
    func testTheRealPath_whereNoGesturesGo_isTheSwitchOffStream() throws {
        try withSettings(switchOn: true) {
            for (leftAWheel, takesRecordOff) in [(true, true), (false, false)] {
                let result = try oneClick(leftAWheel: leftAWheel, takesRecordOff: takesRecordOff)
                XCTAssertFalse(result.frames.contains { $0.hasPhase })
                XCTAssertTrue(result.frames.allSatisfy { $0.timestamp == Self.wheelTime })
                XCTAssertTrue(result.frames.allSatisfy { $0.scrollCount == Self.wheelScrollCount }, "without phases: the wheel event's scroll count")
                XCTAssertTrue(result.frames.allSatisfy { $0.lines == 1 }, "and its line delta")
                XCTAssertTrue(result.frames.allSatisfy { $0.hasRecord == true }, "and its record")
                XCTAssertEqual(result.session?.trackpadStyle, false)
                XCTAssertEqual(result.session?.trackpadStyleWithheld, true)
            }
        }
        // The same stream with the switch off, and then nothing is asked about the app.
        try withSettings(switchOn: false) {
            let off = try oneClick()
            XCTAssertFalse(off.frames.contains { $0.hasPhase })
            XCTAssertTrue(off.frames.allSatisfy { $0.timestamp == Self.wheelTime })
            XCTAssertTrue(off.frames.allSatisfy { $0.scrollCount == Self.wheelScrollCount && $0.lines == 1 }, "off: the wheel event's fields stay")
            XCTAssertEqual(off.asked, 0, "asked only while the switch is on")
            XCTAssertEqual(off.session?.trackpadStyle, false)
            XCTAssertEqual(off.session?.trackpadStyleWithheld, false)
        }
    }

    /// No posted event of a gesture carries the wheel event's hardware record: WebKit makes a
    /// glide of its own from the record on "momentum began" and drops the glide it is sent
    /// (36 of a click's 205 px arrived in a WKWebView). Without phases every frame keeps it.
    func testTheRealPath_noEventOfAGestureCarriesTheWheelsHardwareRecord() throws {
        try XCTSkipUnless(ScrollHardwareRecord.comesOff, "the record is not taken off on this macOS (\(ScrollHardwareRecord.system.outcome))")
        try withSettings(switchOn: true) {
            let result = try oneClick()
            XCTAssertTrue(result.frames.allSatisfy { $0.hasPhase })
            XCTAssertTrue(result.frames.allSatisfy { $0.hasRecord == false })
        }
        try withSettings(switchOn: false) {
            let off = try oneClick(chrome: true)
            XCTAssertEqual(off.frames.last?.name, "ended")
            XCTAssertTrue(off.frames.allSatisfy { $0.hasRecord == true }, "off: every frame keeps the record, Chrome's \"ended\" too")
        }
    }

    /// With the switch off Chrome gets an "ended" at every stop (from Mos: "only [4, 0] lets
    /// Chrome recover"). It is the one frame with a phase on that path, and it is written as
    /// it always was: the wheel event's time, line delta and scroll count. Nothing of
    /// "Trackpad-style scrolling" is on it.
    func testTheRealPath_switchOff_chromesEndedIsWhatItWas() throws {
        try withSettings(switchOn: false) {
            let result = try oneClick(chrome: true)
            let last = try XCTUnwrap(result.frames.last)
            XCTAssertEqual(last.name, "ended")
            XCTAssertEqual(last.y, 0)
            XCTAssertFalse(result.frames.dropLast().contains { $0.hasPhase }, "no other frame has a phase")
            XCTAssertTrue(result.frames.allSatisfy { $0.timestamp == Self.wheelTime }, "the wheel event's time, on the \"ended\" too")
            XCTAssertTrue(result.frames.allSatisfy { $0.scrollCount == Self.wheelScrollCount && $0.lines == 1 }, "and its scroll count and line delta")
            XCTAssertEqual(result.asked, 0)

            let other = try oneClick()
            XCTAssertFalse(other.frames.contains { $0.hasPhase }, "any other app: no \"ended\"")
        }
    }

    /// An app that keeps its own settings (the Apps pane): its own switch counts, not the
    /// Scrolling pane's. An app that uses the Scrolling pane's settings follows that one.
    func testTheRealPath_anAppsOwnSwitchCounts() throws {
        let own = Application(path: "/Applications/Editor.app")
        own.inherit = false

        own.scroll.smoothSimTrackpad = true
        try withSettings(switchOn: false, application: own) {
            let result = try oneClick()
            XCTAssertTrue(result.frames.contains { $0.hasPhase }, "on for this app, off in the Scrolling pane")
        }
        own.scroll.smoothSimTrackpad = false
        try withSettings(switchOn: true, application: own) {
            let result = try oneClick()
            XCTAssertFalse(result.frames.contains { $0.hasPhase }, "off for this app, on in the Scrolling pane")
            XCTAssertEqual(result.asked, 0)
        }
        own.inherit = true
        try withSettings(switchOn: true, application: own) {
            let result = try oneClick()
            XCTAssertTrue(result.frames.contains { $0.hasPhase }, "the app uses the Scrolling pane's settings")
        }
    }

    // MARK: - The app's own display link class, on a real CVDisplayLink

    private final class FrameCounter {
        private var lock = os_unfair_lock_s()
        private var frames = 0
        func add() {
            os_unfair_lock_lock(&lock)
            frames += 1
            os_unfair_lock_unlock(&lock)
        }
        var count: Int {
            os_unfair_lock_lock(&lock)
            defer { os_unfair_lock_unlock(&lock) }
            return frames
        }
    }

    /// `ScrollCVDisplayLink` starts, runs and stops a real link. A link for the main display
    /// can be made while the display sleeps (one for the active displays cannot), so this
    /// runs then too: it is the one test of the real class in a run with the display off.
    func testTheRealLinkClassStartsRunsAndStops() throws {
        var made: CVDisplayLink?
        guard CVDisplayLinkCreateWithCGDisplay(CGMainDisplayID(), &made) == kCVReturnSuccess, let cvLink = made else {
            throw XCTSkip("no display link can be made here")
        }
        let counter = FrameCounter()
        CVDisplayLinkSetOutputCallback(cvLink, { _, _, _, _, _, context in
            if let context = context {
                Unmanaged<FrameCounter>.fromOpaque(context).takeUnretainedValue().add()
            }
            return kCVReturnSuccess
        }, Unmanaged.passUnretained(counter).toOpaque())
        let link = ScrollCVDisplayLink(cvLink)
        defer { link.stop() }

        XCTAssertFalse(link.isRunning)
        link.followDisplayUnderPointer()
        guard link.start() == kCVReturnSuccess else {
            throw XCTSkip("the display link cannot be started here")
        }
        XCTAssertTrue(link.isRunning)
        let deadline = Date().addingTimeInterval(3)
        while counter.count < 3 && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        XCTAssertGreaterThanOrEqual(counter.count, 3, "its callback gets the frames")
        XCTAssertGreaterThan(link.nominalHz, 1)

        link.stop()
        XCTAssertFalse(link.isRunning)
        let afterTheStop = counter.count
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(counter.count, afterTheStop, "no frame after the stop")
    }

    /// The link the app makes: for the active displays, or none with CoreVideo's result.
    func testTheRealLinkIsMadeForTheActiveDisplays_orNotAtAll() {
        let made = ScrollCVDisplayLink.make(output: { _, _, _, _, _, _ in kCVReturnSuccess })
        if let link = made.link {
            XCTAssertEqual(made.result, kCVReturnSuccess)
            XCTAssertFalse(link.isRunning, "made, not started")
        } else {
            XCTAssertNotEqual(made.result, kCVReturnSuccess, "the display is off: -6661")
        }
    }
}

// MARK: - A stand-in for the display

/// A display link that is none: it runs when started, and counts what was asked of it.
// MARK: - The hardware record of a frame

/// What the stand-in functions of `testASelfTestThatFails_keepsTheRecord` remember (a C
/// function pointer cannot capture).
private enum ScrollHardwareRecordStandIns {
    static var firstRead: CGEvent?
    static var attachedTo: CGEvent?
}

/// Offline: events are built and read, nothing is posted.
final class ScrollHardwareRecordTests: XCTestCase {

    /// On the macOS the removal was run on, the launch's self-test passes; on an older one
    /// it is not tried.
    func testThisMac_passesTheSelfTestOrDoesNotTry() {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        if major >= ScrollHardwareRecord.testedFromMacOS {
            XCTAssertEqual(ScrollHardwareRecord.system.outcome, .comesOff)
            XCTAssertTrue(ScrollHardwareRecord.comesOff)
        } else {
            XCTAssertEqual(ScrollHardwareRecord.system.outcome, .notTried(macOS: major))
            XCTAssertFalse(ScrollHardwareRecord.comesOff)
        }
    }

    /// The record comes off a copy; the event it was copied from keeps its own (copies share
    /// one record object, so it is never changed in place).
    func testTheRecordComesOffACopyAndStaysOnTheOriginal() throws {
        try XCTSkipUnless(ScrollHardwareRecord.comesOff, "\(ScrollHardwareRecord.system.outcome)")
        let calls = try XCTUnwrap(ScrollHardwareRecord.readingCalls)
        let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        XCTAssertEqual(ScrollHardwareRecord.isCarried(by: wheel), false, "a made event has none")
        let record = try XCTUnwrap(calls.createScroll(nil, mach_absolute_time(), 0, 1, 0, 0))
        calls.set(wheel, record)
        Unmanaged<AnyObject>.fromOpaque(record).release()
        let frame = try XCTUnwrap(wheel.copy())
        XCTAssertEqual(ScrollHardwareRecord.isCarried(by: frame), true, "a copy carries the record")

        ScrollHardwareRecord.remove(from: frame)
        XCTAssertEqual(ScrollHardwareRecord.isCarried(by: frame), false)
        XCTAssertEqual(ScrollHardwareRecord.isCarried(by: wheel), true, "the wheel event keeps its own")
        XCTAssertEqual(frame.getIntegerValueField(.scrollWheelEventDeltaAxis1), 1, "nothing else of the event changes")
        XCTAssertEqual(frame.timestamp, wheel.timestamp)
    }

    /// A macOS older than the one it was run on: nothing is looked up or called.
    func testAnOlderMacOS_isNotTried() {
        var looked = 0
        let found = ScrollHardwareRecord.prepare(macOSMajor: 26) {
            looked += 1
            return ScrollHardwareRecord.load()
        }
        XCTAssertEqual(found.outcome, .notTried(macOS: 26))
        XCTAssertNil(found.calls)
        XCTAssertEqual(looked, 0)
    }

    /// A function that is missing: named, and nothing is used.
    func testAMissingFunction_isNamed() {
        let loaded = ScrollHardwareRecord.load { library, name in
            name == "CGEventCopyIOHIDEvent" ? nil : ScrollHardwareRecord.systemResolver(library, name)
        }
        XCTAssertNil(loaded.calls)
        XCTAssertEqual(loaded.missing, "CGEventCopyIOHIDEvent")
        let found = ScrollHardwareRecord.prepare(macOSMajor: 27) { loaded }
        XCTAssertEqual(found.outcome, .missing("CGEventCopyIOHIDEvent"))
        XCTAssertNil(found.calls)
    }

    /// A step of the self-test that fails: the removal is not used. (A setter that does not
    /// take a record off, as an older macOS might: the record stays.)
    func testASelfTestThatFails_keepsTheRecord() throws {
        let real = try XCTUnwrap(ScrollHardwareRecord.load().calls)
        let ignoresNULL: ScrollHardwareRecord.SetRecord = { event, record in
            guard let record = record else { return }
            ScrollHardwareRecord.load().calls?.set(event, record)
        }
        let stays = ScrollHardwareRecord.Calls(set: ignoresNULL, copy: real.copy, createScroll: real.createScroll)
        XCTAssertEqual(ScrollHardwareRecord.check(stays), .failed("the record stayed on the event it was taken off"))
        let found = ScrollHardwareRecord.prepare(macOSMajor: 27) { (stays, nil) }
        XCTAssertNil(found.calls, "not used")

        let readsNothing: ScrollHardwareRecord.CopyRecord = { _ in nil }
        let blind = ScrollHardwareRecord.Calls(set: real.set, copy: readsNothing, createScroll: real.createScroll)
        XCTAssertEqual(ScrollHardwareRecord.check(blind), .failed("a record attached to an event could not be read back"))

        // A copy that does not carry the record of the event it was copied from: the
        // reader answers for the first event it is asked about, and for no other.
        ScrollHardwareRecordStandIns.firstRead = nil
        let readsTheOriginalOnly: ScrollHardwareRecord.CopyRecord = { event in
            if ScrollHardwareRecordStandIns.firstRead == nil { ScrollHardwareRecordStandIns.firstRead = event }
            guard ScrollHardwareRecordStandIns.firstRead === event else { return nil }
            return ScrollHardwareRecord.load().calls?.copy(event)
        }
        let notOnACopy = ScrollHardwareRecord.Calls(set: real.set, copy: readsTheOriginalOnly, createScroll: real.createScroll)
        XCTAssertEqual(ScrollHardwareRecord.check(notOnACopy), .failed("a copy of the event did not carry its record"))
        ScrollHardwareRecordStandIns.firstRead = nil

        // A setter that takes the record off the original too (it changes the shared
        // record in place): the step that guards "the wheel event keeps its own".
        ScrollHardwareRecordStandIns.attachedTo = nil
        let stripsTheOriginalToo: ScrollHardwareRecord.SetRecord = { event, record in
            guard let calls = ScrollHardwareRecord.load().calls else { return }
            if record != nil {
                ScrollHardwareRecordStandIns.attachedTo = event
                calls.set(event, record)
            } else {
                calls.set(event, nil)
                if let original = ScrollHardwareRecordStandIns.attachedTo { calls.set(original, nil) }
            }
        }
        let inPlace = ScrollHardwareRecord.Calls(set: stripsTheOriginalToo, copy: real.copy, createScroll: real.createScroll)
        XCTAssertEqual(ScrollHardwareRecord.check(inPlace), .failed("taking the record off a copy took it off the event it was copied from"))
        XCTAssertNil(ScrollHardwareRecord.prepare(macOSMajor: 27) { (inPlace, nil) }.calls, "not used")
        ScrollHardwareRecordStandIns.attachedTo = nil

        let makesNothing: ScrollHardwareRecord.CreateScrollRecord = { _, _, _, _, _, _ in nil }
        let empty = ScrollHardwareRecord.Calls(set: real.set, copy: real.copy, createScroll: makesNothing)
        XCTAssertEqual(ScrollHardwareRecord.check(empty), .failed("no hardware record could be made"))
    }

    /// The `app` log says once what the launch found; every outcome but a pass is a problem line.
    func testTheLaunchLine_saysWhatWasFound() {
        let passed = ScrollHardwareRecord.launchLine(.comesOff)
        XCTAssertFalse(passed.isProblem)
        XCTAssertTrue(passed.text.contains("is taken off every event of a gesture"))
        for outcome in [ScrollHardwareRecord.Outcome.notTried(macOS: 15), .missing("SLEventSetIOHIDEvent"), .failed("a step")] {
            let line = ScrollHardwareRecord.launchLine(outcome)
            // Not tried on an older macOS is by design, no fault: a note. The other two are problems.
            XCTAssertEqual(line.isProblem, outcome != .notTried(macOS: 15), "\(outcome)")
            XCTAssertTrue(line.text.contains("scrolls go out as with the switch off"), line.text)
            var notes: [String] = [], problems: [String] = []
            ScrollHardwareRecord.announce(outcome, note: { notes.append($0) }, problem: { problems.append($0) })
            XCTAssertEqual(notes, line.isProblem ? [] : [line.text], "\(outcome)")
            XCTAssertEqual(problems, line.isProblem ? [line.text] : [], "\(outcome)")
        }
        var notes: [String] = [], problems: [String] = []
        ScrollHardwareRecord.announce(.comesOff, note: { notes.append($0) }, problem: { problems.append($0) })
        XCTAssertEqual(notes, [passed.text])
        XCTAssertEqual(problems, [])
        XCTAssertTrue(ScrollHardwareRecord.launchLine(.notTried(macOS: 15)).text.contains("on macOS 15 it is not tried"))
        XCTAssertTrue(ScrollHardwareRecord.launchLine(.missing("SLEventSetIOHIDEvent")).text.contains("macOS has no SLEventSetIOHIDEvent here"))
        XCTAssertTrue(ScrollHardwareRecord.launchLine(.failed("a step")).text.contains("failed (a step)"))
    }
}

final class FakeScrollDisplayLink: ScrollDisplayLink {
    var isRunning = false
    var startResult: CVReturn = kCVReturnSuccess
    private(set) var starts = 0
    private(set) var stops = 0
    private(set) var follows = 0
    /// The places of `followDisplay(at:)`, in order.
    private(set) var followedPoints: [CGPoint] = []
    var nominalHz = 60.0
    var followedDisplayHz = 60.0

    func start() -> CVReturn {
        starts += 1
        if startResult == kCVReturnSuccess { isRunning = true }
        return startResult
    }

    func stop() {
        stops += 1
        isRunning = false
    }

    func followDisplayUnderPointer() {
        follows += 1
    }

    func followDisplay(at point: CGPoint) {
        followedPoints.append(point)
    }
}

/// Makes the display links of a poster. `isOn` false: none can be made, as while the display
/// is off (CoreVideo's -6661).
final class FakeDisplay {
    var isOn = true
    /// What a link made from now on answers to `start()`.
    var startResult: CVReturn = kCVReturnSuccess
    private(set) var made: [FakeScrollDisplayLink] = []
    private(set) var tries = 0

    init(for poster: ScrollPoster) {
        // The poster keeps its display alive.
        poster.makeDisplayLink = { [self] in
            self.tries += 1
            guard self.isOn else { return (nil, -6661) }
            let link = FakeScrollDisplayLink()
            link.startResult = self.startResult
            self.made.append(link)
            return (link, kCVReturnSuccess)
        }
    }
}
