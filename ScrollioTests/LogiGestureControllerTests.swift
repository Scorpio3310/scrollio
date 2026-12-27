import XCTest
@testable import Scrollio_Debug

/// LogiGestureController against recording drivers and fake report bytes: when raw XY is
/// armed and cleared, when a hold counts as tracked by the device, what happens when the
/// mouse does not answer, which movement samples reach the app, and when a haptic pulse
/// may be played. No HID device is involved.
final class LogiGestureControllerTests: XCTestCase {

    private struct Write: Equatable, CustomStringConvertible {
        let cid: UInt16
        let flags: UInt8
        var description: String { String(format: "0x%04X<-0x%02X", cid, flags) }
    }

    private struct Haptic: Equatable {
        let functionId: UInt8
        let params: [UInt8]
    }

    private struct Movement: Equatable {
        let cid: UInt16
        let deltaX: Int
        let deltaY: Int
    }

    private static let gesture: UInt16 = 0x00C3
    private static let modeShift: UInt16 = 0x00C4
    private static let back: UInt16 = 0x0053
    /// A divertable control without the raw_xy capability.
    private static let plain: UInt16 = 0x00D7

    private static let arm = Write(cid: gesture, flags: 0x33)

    /// Every setCidReporting write, in order: the session's own and the controller's.
    private var writes: [Write] = []
    private var haptics: [Haptic] = []
    private var movements: [Movement] = []
    private var timers: [(delay: TimeInterval, work: () -> Void)] = []
    private var changes = 0
    /// What the controller wrote to the system log (the session's `log`).
    private var logLines: [String] = []
    /// What the controller wrote to the Logitech Diagnostics window (`trace`).
    private var traceLines: [String] = []
    /// What the session remembers as diverted (`lastApplied`).
    private var diverted: Set<UInt16> = []

    override func setUp() {
        super.setUp()
        writes = []
        haptics = []
        movements = []
        timers = []
        changes = 0
        logLines = []
        traceLines = []
        diverted = []
    }

    private func makeController(
        capable: Set<UInt16> = [gesture, modeShift, back],
        mayEnableHaptics: @escaping () -> Bool = { true }
    ) -> LogiGestureController {
        let controller = LogiGestureController(
            sendReporting: { [unowned self] cid, flags in self.writes.append(Write(cid: cid, flags: flags)) },
            sendHaptic: { [unowned self] functionId, params in
                self.haptics.append(Haptic(functionId: functionId, params: params))
            },
            deliverMovement: { [unowned self] cid, deltaX, deltaY in
                self.movements.append(Movement(cid: cid, deltaX: deltaX, deltaY: deltaY))
            },
            schedule: { [unowned self] delay, work in self.timers.append((delay, work)) },
            onChange: { [unowned self] in self.changes += 1 },
            log: { [unowned self] in self.logLines.append($0) },
            trace: { [unowned self] in self.traceLines.append($0) },
            mayEnableHaptics: mayEnableHaptics
        )
        controller.setRawXYCapableControls(capable)
        return controller
    }

    /// The part of LogiDeviceSession.applyUsage that touches the controller: store the
    /// request, write the divert diff with the flags the controller picks, then reconcile.
    private func applyUsage(
        _ controller: LogiGestureController,
        bound: Set<UInt16>,
        tracking: Set<UInt16>
    ) {
        controller.setRawXYRequest(tracking)
        for cid in bound.subtracting(diverted).sorted() {
            writes.append(Write(cid: cid, flags: controller.reportingFlags(cid: cid, divert: true)))
        }
        for cid in diverted.subtracting(bound).sorted() {
            writes.append(Write(cid: cid, flags: controller.reportingFlags(cid: cid, divert: false)))
        }
        diverted = bound
        controller.reconcile(diverted: bound)
    }

    /// The mouse echoes a setCidReporting request.
    private func acknowledge(_ controller: LogiGestureController, _ write: Write) {
        controller.handleReportingAcknowledgement(cid: write.cid, flags: write.flags)
    }

    private func armedController() -> LogiGestureController {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        acknowledge(controller, Self.arm)
        writes = []
        return controller
    }

    private func fireTimers() {
        let pending = timers
        timers = []
        pending.forEach { $0.work() }
    }

    // MARK: - Arming

    func testSettingOffKeepsTodaysBytes() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture, Self.back], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.back, flags: 0x03), Write(cid: Self.gesture, flags: 0x03)])

        applyUsage(controller, bound: [], tracking: [])
        XCTAssertEqual(Array(writes.suffix(2)), [Write(cid: Self.back, flags: 0x02), Write(cid: Self.gesture, flags: 0x02)])
        XCTAssertTrue(timers.isEmpty)
        XCTAssertTrue(controller.armedCIDs.isEmpty)
    }

    func testArmsOnlyRequestedControlsWithTheCapability() {
        let controller = makeController()
        // The gesture button is requested and capable, Back is capable but not requested,
        // the plain control is requested but cannot do it.
        applyUsage(
            controller,
            bound: [Self.gesture, Self.back, Self.plain],
            tracking: [Self.gesture, Self.plain]
        )
        XCTAssertEqual(writes, [
            Write(cid: Self.back, flags: 0x03),
            Write(cid: Self.gesture, flags: 0x33),
            Write(cid: Self.plain, flags: 0x03),
        ])
    }

    func testDeviceWithoutAnyCapableControlIsNeverArmed() {
        let controller = makeController(capable: [])
        XCTAssertFalse(controller.supportsRawXY)
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x03)])
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))
    }

    func testARequestedControlThatIsNotDivertedGetsNoWrite() {
        let controller = makeController()
        applyUsage(controller, bound: [], tracking: [Self.gesture])
        XCTAssertEqual(writes, [])
        XCTAssertTrue(timers.isEmpty)
    }

    func testAHoldIsOnlyTrackedOnceTheMouseAcknowledged() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [Self.arm])

        // Pressed before the echo arrived: this hold stays on the pointer path.
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))
        controller.buttonUp(cid: Self.gesture)

        acknowledge(controller, Self.arm)
        XCTAssertEqual(controller.armedCIDs, [Self.gesture])
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        XCTAssertTrue(controller.hasTrackedHold)
        controller.buttonUp(cid: Self.gesture)
        XCTAssertFalse(controller.hasTrackedHold)
    }

    func testAnEchoOfADifferentRequestDoesNotArm() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        controller.handleReportingAcknowledgement(cid: Self.gesture, flags: 0x03)
        controller.handleReportingAcknowledgement(cid: Self.modeShift, flags: 0x33)
        XCTAssertTrue(controller.armedCIDs.isEmpty)
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))
    }

    // MARK: - Setting toggled, binding removed

    func testTurningTheSettingOnArmsAControlThatIsAlreadyDiverted() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x03)])

        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes.last, Self.arm)
        XCTAssertEqual(writes.count, 2)

        // Applying the same state again sends nothing, waiting for the echo or after it.
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        acknowledge(controller, Self.arm)
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes.count, 2)
    }

    func testTurningTheSettingOffKeepsTheDivertAndClearsRawXY() {
        let controller = armedController()
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x23)])
        XCTAssertTrue(controller.armedCIDs.isEmpty)
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))

        // From here on the control is a plain diverted button again.
        applyUsage(controller, bound: [], tracking: [])
        XCTAssertEqual(writes.last, Write(cid: Self.gesture, flags: 0x02))
    }

    func testRemovingTheBindingDisarmsInOneWrite() {
        let controller = armedController()
        applyUsage(controller, bound: [], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x22)])
        XCTAssertTrue(controller.armedCIDs.isEmpty)
    }

    func testRemovingTheBindingWhileStillArmingAlsoDisarms() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        applyUsage(controller, bound: [], tracking: [])
        XCTAssertEqual(writes, [Self.arm, Write(cid: Self.gesture, flags: 0x22)])

        // The timeout of the abandoned arm request does nothing.
        fireTimers()
        XCTAssertEqual(writes.count, 2)
        XCTAssertTrue(controller.rejectedCIDs.isEmpty)
    }

    func testReassertingAnArmedControlKeepsItArmed() {
        let controller = armedController()
        // Recording mode and the re-assert after an external clear write every bound control again.
        XCTAssertEqual(controller.reportingFlags(cid: Self.gesture, divert: true), 0x33)
        XCTAssertEqual(controller.armedCIDs, [Self.gesture])
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        XCTAssertTrue(timers.count == 1, "only the first arm request started a timeout")
    }

    // MARK: - Fallback to pointer movement

    func testNoAcknowledgementFallsBackToPointerMovement() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(timers.count, 1)
        XCTAssertEqual(timers.first?.delay, LogiGestureController.acknowledgeTimeout)

        fireTimers()

        // Still diverted, raw XY stated off: the pointer moves, so the motion tap sees it.
        XCTAssertEqual(writes, [Self.arm, Write(cid: Self.gesture, flags: 0x23)])
        XCTAssertEqual(controller.rejectedCIDs, [Self.gesture])
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))

        // A late echo of the arm request does not bring it back.
        acknowledge(controller, Self.arm)
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))

        // Later usage passes do not try again by themselves.
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes.count, 2)
    }

    func testAnAcknowledgedRequestIsNotTimedOut() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        acknowledge(controller, Self.arm)
        fireTimers()
        XCTAssertEqual(writes, [Self.arm])
        XCTAssertEqual(controller.armedCIDs, [Self.gesture])
        XCTAssertTrue(controller.rejectedCIDs.isEmpty)
    }

    /// An error while the arm is the one write waiting for its echo is the arm's: back to
    /// the pointer path at once.
    func testAnErrorFromTheMouseFallsBackToPointerMovement() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture, Self.modeShift], tracking: [Self.gesture])
        acknowledge(controller, Write(cid: Self.modeShift, flags: 0x03))
        writes = []

        controller.handleReportingError()

        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x23)])
        XCTAssertEqual(controller.rejectedCIDs, [Self.gesture])
        // The timeout that was still pending finds nothing to do.
        fireTimers()
        XCTAssertEqual(writes.count, 1)
    }

    /// An error names no control. With an unrelated divert write waiting next to the arm (an
    /// app switch sends both in one pass) it cannot be placed: the arm is not refused for
    /// it. Echoed, the arm is armed; refused, it gets no echo and falls back at its timeout.
    func testAnErrorThatCannotBePlacedRefusesNoArm() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture, Self.modeShift], tracking: [Self.gesture])
        writes = []
        logLines = []

        controller.handleReportingError()
        XCTAssertEqual(writes, [])
        XCTAssertTrue(controller.rejectedCIDs.isEmpty)
        acknowledge(controller, Self.arm)
        fireTimers()
        XCTAssertEqual(controller.armedCIDs, [Self.gesture], "the error was the divert's")
        XCTAssertEqual(logLines, [])

        let refused = makeController()
        diverted = []
        applyUsage(refused, bound: [Self.gesture, Self.modeShift], tracking: [Self.gesture])
        writes = []
        refused.handleReportingError()
        XCTAssertTrue(refused.rejectedCIDs.isEmpty)
        acknowledge(refused, Write(cid: Self.modeShift, flags: 0x03))
        fireTimers()
        XCTAssertEqual(refused.rejectedCIDs, [Self.gesture], "no echo: the timeout falls back")
        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x23)])
    }

    func testAnErrorWithNothingWaitingChangesNothing() {
        let controller = armedController()
        controller.handleReportingError()
        XCTAssertEqual(writes, [])
        XCTAssertEqual(controller.armedCIDs, [Self.gesture])
    }

    /// A control the mouse refused stays on the pointer path while the mouse stays
    /// connected, however often it leaves the request and comes back (the app in front
    /// whose own binding takes the button out of the tracked set, and the next app): no
    /// write, no wait, no line. A mouse that connects again starts with a new controller,
    /// which tries again.
    func testARejectedControlIsNotTriedAgainUntilTheMouseConnectsAgain() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        fireTimers()
        writes = []
        logLines = []

        for _ in 0..<3 {
            applyUsage(controller, bound: [Self.gesture], tracking: [])
            applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        }
        XCTAssertEqual(writes, [], "already stated as diverted without raw XY")
        XCTAssertEqual(controller.rejectedCIDs, [Self.gesture])
        XCTAssertTrue(timers.isEmpty)
        XCTAssertEqual(logLines, [])
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))

        let reconnected = makeController()
        diverted = []
        applyUsage(reconnected, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [Self.arm])
    }

    /// The user turns a "Let the mouse track the gesture" switch on (off and on again): the
    /// next request asks the mouse once more for the controls it refused, with one line.
    /// Only that does; a controller made later has nothing to forget.
    func testTurningATrackingSwitchOnAsksAgainForARefusedControl() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        fireTimers()
        XCTAssertEqual(controller.rejectedCIDs, [Self.gesture])
        writes = []
        logLines = []

        applyUsage(controller, bound: [Self.gesture], tracking: [])
        LogiGestureController.retryRefusedControls()
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [Self.arm], "armed once more")
        XCTAssertTrue(controller.rejectedCIDs.isEmpty)
        XCTAssertEqual(logLines, ["raw XY: 1 control(s) the mouse refused asked again: a tracking switch was turned on"])
        acknowledge(controller, Self.arm)
        XCTAssertEqual(controller.armedCIDs, [Self.gesture])

        writes = []
        logLines = []
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [])
        XCTAssertEqual(logLines, [], "said once per switch")
    }

    /// Writes that only follow the request (the app in front changes what is tracked) put
    /// no line in the system log: the divert's own writes never did, and a line per switch
    /// of apps kept a trail of them. A refusal is still written there.
    func testFollowingTheRequestWritesNoLineButARefusalDoes() {
        let controller = armedController()
        logLines = []
        for _ in 0..<3 {
            applyUsage(controller, bound: [Self.gesture], tracking: [])
            applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
            acknowledge(controller, Self.arm)
        }
        XCTAssertEqual(writes.count, 6)
        XCTAssertEqual(controller.armedCIDs, [Self.gesture])
        XCTAssertEqual(logLines, [])

        applyUsage(controller, bound: [Self.gesture, Self.modeShift], tracking: [Self.gesture, Self.modeShift])
        controller.handleReportingError()
        XCTAssertEqual(logLines, ["raw XY: CID 0x00C4 refused by the device, using pointer movement"])
    }

    // MARK: - Teardown

    func testTeardownDisarmsArmedAndArmingControlsOnly() {
        let controller = makeController()
        applyUsage(
            controller,
            bound: [Self.gesture, Self.modeShift, Self.plain],
            tracking: [Self.gesture, Self.modeShift]
        )
        acknowledge(controller, Self.arm)  // the mode-shift button is still waiting for its echo
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        writes = []

        controller.disarmAll()

        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x22), Write(cid: Self.modeShift, flags: 0x22)])
        XCTAssertTrue(controller.armedCIDs.isEmpty)
        XCTAssertFalse(controller.hasTrackedHold)

        // The session then gives the remaining diverted controls back with the plain bytes.
        XCTAssertEqual(controller.reportingFlags(cid: Self.plain, divert: false), 0x02)
        // Nothing is armed any more, so a second teardown sends nothing.
        writes = []
        controller.disarmAll()
        fireTimers()
        XCTAssertEqual(writes, [])
    }

    func testTeardownWithoutRawXYSendsNothingItself() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        writes = []
        controller.disarmAll()
        XCTAssertEqual(writes, [])
        XCTAssertEqual(controller.reportingFlags(cid: Self.gesture, divert: false), 0x02)
    }

    // MARK: - Raw XY left on the device

    func testALeftoverIsClearedWhenScrollioDivertsTheControlWithoutTracking() {
        let controller = makeController()
        // getCidReporting during discovery: diverted + raw XY, from a Scrollio that died.
        controller.noteDeviceReporting(cid: Self.gesture, reportingFlags: 0x11)
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x23)])

        // Settled: later writes are the plain ones again.
        applyUsage(controller, bound: [], tracking: [])
        XCTAssertEqual(writes.last, Write(cid: Self.gesture, flags: 0x02))
    }

    /// macOS did not let "disarm" out (a password was being typed): the mouse still tracks the
    /// button, and the next give-back ends that too.
    func testARefusedDisarmIsStatedAgain() {
        let controller = makeController()
        controller.setRawXYRequest([Self.gesture])
        XCTAssertEqual(controller.reportingFlags(cid: Self.gesture, divert: true), 0x33)
        let refused = controller.reportingFlags(cid: Self.gesture, divert: false)
        XCTAssertEqual(refused, 0x22)
        controller.noteRefusedWrite(cid: Self.gesture, flags: refused)
        XCTAssertEqual(controller.reportingFlags(cid: Self.gesture, divert: false), 0x22)
        XCTAssertEqual(controller.reportingFlags(cid: Self.gesture, divert: false), 0x02, "said once")
    }

    func testALeftoverIsReArmedWhenTrackingIsWanted() {
        let controller = makeController()
        controller.noteDeviceReporting(cid: Self.gesture, reportingFlags: 0x11)
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [Self.arm])
        // Not tracked on the device's word alone: the echo is still required.
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))
    }

    func testALeftoverReportedLaterIsClearedByTheNextUsagePass() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        writes = []
        controller.noteDeviceReporting(cid: Self.gesture, reportingFlags: 0x11)
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.gesture, flags: 0x23)])
    }

    func testALeftoverOnAControlScrollioDoesNotDivertIsLeftAlone() {
        let controller = makeController()
        controller.noteDeviceReporting(cid: Self.gesture, reportingFlags: 0x11)
        applyUsage(controller, bound: [Self.back], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.back, flags: 0x03)])
        controller.disarmAll()
        XCTAssertEqual(writes.count, 1, "another app may be using raw XY on that control")
    }

    func testRawXYBitsAreNeverStatedForAControlWithoutTheCapability() {
        let controller = makeController()
        // Whatever that bit meant in the answer: the plain control only ever gets the plain bytes.
        controller.noteDeviceReporting(cid: Self.plain, reportingFlags: 0x11)
        applyUsage(controller, bound: [Self.plain], tracking: [Self.plain])
        applyUsage(controller, bound: [Self.plain], tracking: [])
        applyUsage(controller, bound: [], tracking: [])
        XCTAssertEqual(writes, [Write(cid: Self.plain, flags: 0x03), Write(cid: Self.plain, flags: 0x02)])
    }

    func testTheDevicesOwnReportOfAnArmedControlIsNotALeftover() {
        let controller = armedController()
        controller.noteDeviceReporting(cid: Self.gesture, reportingFlags: 0x11)
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [])
        XCTAssertEqual(controller.armedCIDs, [Self.gesture])
    }

    func testForgettingAControlLetsTheNextPassArmItAgain() {
        let controller = armedController()
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))

        // The divert was cleared from outside; the session re-applies the binding.
        controller.forget(cid: Self.gesture)
        XCTAssertFalse(controller.hasTrackedHold)
        diverted = []
        applyUsage(controller, bound: [Self.gesture], tracking: [Self.gesture])
        XCTAssertEqual(writes, [Self.arm])
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture), "tracked again only after the new echo")
    }

    // MARK: - Movement

    func testFirstSampleOfEveryHoldIsDropped() {
        let controller = armedController()

        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 900, deltaY: -700)  // the jump OpenLogi saw
        controller.handleRawXY(deltaX: -4, deltaY: 1)
        controller.handleRawXY(deltaX: -6, deltaY: 0)
        controller.buttonUp(cid: Self.gesture)

        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 500, deltaY: 500)
        controller.handleRawXY(deltaX: 2, deltaY: 3)

        XCTAssertEqual(movements, [
            Movement(cid: Self.gesture, deltaX: -4, deltaY: 1),
            Movement(cid: Self.gesture, deltaX: -6, deltaY: 0),
            Movement(cid: Self.gesture, deltaX: 2, deltaY: 3),
        ])
    }

    func testMovementWithoutATrackedHoldIsIgnored() {
        let controller = armedController()
        controller.handleRawXY(deltaX: 5, deltaY: 5)
        controller.handleRawXY(deltaX: 5, deltaY: 5)

        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.buttonUp(cid: Self.gesture)
        controller.handleRawXY(deltaX: 5, deltaY: 5)
        controller.handleRawXY(deltaX: 5, deltaY: 5)

        XCTAssertEqual(movements, [])
    }

    func testAHoldThatIsNotTrackedGetsNoMovement() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 5, deltaY: 5)
        controller.handleRawXY(deltaX: 5, deltaY: 5)
        XCTAssertEqual(movements, [])
    }

    func testZeroMovementIsNotDelivered() {
        let controller = armedController()
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 0, deltaY: 0)  // first sample
        controller.handleRawXY(deltaX: 0, deltaY: 0)
        controller.handleRawXY(deltaX: 0, deltaY: -1)
        XCTAssertEqual(movements, [Movement(cid: Self.gesture, deltaX: 0, deltaY: -1)])
    }

    func testReportBytesReachTheHoldWithTheirSign() throws {
        let controller = armedController()
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        let samples: [[UInt8]] = [
            [0x11, 0xFF, 0x09, 0x10, 0x00, 0x00, 0x00, 0x00, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
            [0x11, 0xFF, 0x09, 0x10, 0xFF, 0xEC, 0x00, 0x05, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        ]
        for bytes in samples {
            let delta = try XCTUnwrap(LogiGestureProtocol.rawXYDelta(bytes))
            controller.handleRawXY(deltaX: delta.deltaX, deltaY: delta.deltaY)
        }
        XCTAssertEqual(movements, [Movement(cid: Self.gesture, deltaX: -20, deltaY: 5)])
    }

    func testTwoTrackedButtonsEachDropTheirOwnFirstSample() {
        let controller = makeController()
        applyUsage(controller, bound: [Self.gesture, Self.modeShift], tracking: [Self.gesture, Self.modeShift])
        acknowledge(controller, Self.arm)
        acknowledge(controller, Write(cid: Self.modeShift, flags: 0x33))

        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 1, deltaY: 0)
        XCTAssertTrue(controller.buttonDown(cid: Self.modeShift))
        controller.handleRawXY(deltaX: 2, deltaY: 0)
        controller.handleRawXY(deltaX: 3, deltaY: 0)
        controller.buttonUp(cid: Self.gesture)
        controller.handleRawXY(deltaX: 4, deltaY: 0)

        XCTAssertEqual(movements, [
            Movement(cid: Self.gesture, deltaX: 2, deltaY: 0),
            Movement(cid: Self.gesture, deltaX: 3, deltaY: 0),
            Movement(cid: Self.modeShift, deltaX: 3, deltaY: 0),
            Movement(cid: Self.modeShift, deltaX: 4, deltaY: 0),
        ])
    }

    func testAHoldInProgressStaysTrackedWhenTheSettingIsTurnedOff() {
        let controller = armedController()
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 9, deltaY: 9)

        // The mouse applies the change at the next press, so this hold keeps reporting.
        applyUsage(controller, bound: [Self.gesture], tracking: [])
        controller.handleRawXY(deltaX: -3, deltaY: 0)
        XCTAssertEqual(movements, [Movement(cid: Self.gesture, deltaX: -3, deltaY: 0)])

        controller.buttonUp(cid: Self.gesture)
        XCTAssertFalse(controller.buttonDown(cid: Self.gesture))
    }

    func testADuplicateButtonDownStartsTheHoldOver() {
        let controller = armedController()
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 9, deltaY: 9)
        XCTAssertTrue(controller.buttonDown(cid: Self.gesture))
        controller.handleRawXY(deltaX: 7, deltaY: 7)
        controller.handleRawXY(deltaX: 1, deltaY: 1)
        XCTAssertEqual(movements, [Movement(cid: Self.gesture, deltaX: 1, deltaY: 1)])
    }

    // MARK: - Capabilities

    func testCapabilityChangesAreAnnounced() {
        let controller = makeController(capable: [])
        XCTAssertEqual(changes, 0)
        controller.setRawXYCapableControls([Self.gesture])
        XCTAssertTrue(controller.supportsRawXY)
        XCTAssertEqual(changes, 1)
        controller.setRawXYCapableControls([Self.gesture, Self.back])
        controller.setRawXYCapableControls([Self.gesture, Self.back])
        XCTAssertEqual(changes, 1, "still supported: nothing new to show")
    }

    // MARK: - Haptics

    private func hapticReport(functionId: UInt8, payload: [UInt8]) -> [UInt8] {
        var bytes: [UInt8] = [0x11, 0xFF, 0x21, (functionId << 4) | 0x01] + payload
        while bytes.count < 20 { bytes.append(0) }
        return bytes
    }

    /// Mask with every known waveform (bits 0...14 and 27), like an MX Master 4.
    private static let allWaveforms: [UInt8] = [0, 0, 0, 0, 0x08, 0x00, 0x7F, 0xFF]

    private func hapticController(
        enabledFlags: UInt8 = 0x01,
        waveforms: [UInt8] = allWaveforms,
        mayEnableHaptics: @escaping () -> Bool = { true }
    ) -> LogiGestureController {
        let controller = makeController(mayEnableHaptics: mayEnableHaptics)
        controller.setHapticFeature(index: 0x21)
        controller.handleHapticResponse(functionId: 0, report: hapticReport(functionId: 0, payload: waveforms))
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [enabledFlags, 60]))
        haptics = []
        return controller
    }

    func testFindingTheHapticFeatureReadsCapabilitiesAndState() {
        let controller = makeController()
        XCTAssertFalse(controller.supportsHaptics)
        let changesBefore = changes

        controller.setHapticFeature(index: 0x21)

        XCTAssertTrue(controller.supportsHaptics)
        XCTAssertEqual(changes, changesBefore + 1)
        XCTAssertEqual(haptics, [Haptic(functionId: 0, params: []), Haptic(functionId: 1, params: [])])
        XCTAssertNil(controller.hapticsEnabled)

        // The same index again changes nothing and asks nothing.
        controller.setHapticFeature(index: 0x21)
        XCTAssertEqual(haptics.count, 2)
    }

    func testCuesPlayTheirWaveformWhenHapticsAreOn() {
        let controller = hapticController()
        XCTAssertTrue(controller.play(.lockIn))
        XCTAssertTrue(controller.play(.commit))
        XCTAssertEqual(haptics, [Haptic(functionId: 4, params: [0x04]), Haptic(functionId: 4, params: [0x01])])
    }

    func testPowerSavingDoesNotBlockTheCue() {
        // bit0 enabled + bit1 power save: still the user's choice to have haptics on.
        let controller = hapticController(enabledFlags: 0x03)
        XCTAssertTrue(controller.play(.lockIn))
    }

    func testNoPulseWithoutTheHapticFeature() {
        let controller = makeController()
        XCTAssertFalse(controller.play(.lockIn))
        XCTAssertFalse(controller.play(.commit))
        controller.refreshHaptics()
        XCTAssertEqual(haptics, [])
    }

    /// A mouse without haptics (MX Master 3/3S, MX Anywhere 3/3S, MX Vertical) is asked for a
    /// cue at every place the ring lights and at every gesture: the log says once while it
    /// is connected that it has none, not once per cue. It says so again after it connects
    /// again (a new controller).
    func testAMouseWithoutHapticsIsNamedInTheLogOncePerConnection() {
        let controller = makeController()
        for _ in 0..<5 {
            XCTAssertFalse(controller.play(.lockIn))
        }
        XCTAssertFalse(controller.play(.commit))
        XCTAssertEqual(logLines, ["Haptic cue lockIn skipped: this mouse has no haptic feature"])

        logLines = []
        XCTAssertFalse(makeController().play(.commit))
        XCTAssertEqual(logLines, ["Haptic cue commit skipped: this mouse has no haptic feature"])
    }

    /// A ring sweep asks for a cue at every place it lights. Pulses that play go to the
    /// Diagnostics window, not the system log; with the haptics off on the mouse and off in
    /// Scrollio's mouse settings, the log says once that cues are skipped (the rest go to the
    /// Diagnostics window), and once more only after a pulse played in between.
    func testCuesWriteAtMostOneLineToTheSystemLog() {
        let on = hapticController()
        logLines = []
        traceLines = []
        for _ in 0..<5 {
            XCTAssertTrue(on.play(.lockIn))
        }
        XCTAssertEqual(logLines, [])
        XCTAssertEqual(traceLines.count, 5)

        var mayEnable = false
        let off = hapticController(enabledFlags: 0x00, mayEnableHaptics: { mayEnable })
        logLines = []
        traceLines = []
        for _ in 0..<5 {
            XCTAssertFalse(off.play(.lockIn))
        }
        let skipped = "Haptic cue lockIn skipped: haptics are off on the mouse and switched off in Scrollio's mouse settings"
        XCTAssertEqual(logLines, [skipped])
        XCTAssertEqual(traceLines, Array(repeating: skipped, count: 4))

        // Allowed again: the next cue switches them on and plays; switched off on the mouse
        // and in the settings once more, the skip is said again, once.
        mayEnable = true
        XCTAssertFalse(off.play(.lockIn))
        off.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 60]))
        XCTAssertEqual(off.hapticsEnabled, true)
        mayEnable = false
        off.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 60]))
        logLines = []
        for _ in 0..<3 {
            XCTAssertFalse(off.play(.lockIn))
        }
        XCTAssertEqual(logLines, [skipped])
    }

    /// An MX Master 4 that never ran Options+ reports its haptics off at full intensity.
    /// A cue is only asked for while "Haptic feedback" is on, so the mouse is switched on.
    func testACueSwitchesHapticsOnWhenTheMouseHasThemOff_keepingTheIntensity() {
        let controller = hapticController(enabledFlags: 0x00)
        XCTAssertEqual(controller.hapticsEnabled, false)

        // The "off" is what the mouse said at connect time: the state is read again first
        // (this test used to expect the switch-on at once, written from that old copy).
        XCTAssertFalse(controller.play(.lockIn), "the cue waits for the fresh state")
        XCTAssertEqual(haptics, [Haptic(functionId: 1, params: [])], "a read, no write yet")
        haptics = []
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 60]))
        XCTAssertEqual(haptics, [
            Haptic(functionId: 2, params: [0x01, 60, 0]),
            Haptic(functionId: 4, params: [0x04]),
        ], "switched on with the reported intensity, then the pulse")
        XCTAssertEqual(controller.hapticsEnabled, true)

        haptics = []
        XCTAssertTrue(controller.play(.commit))
        XCTAssertEqual(haptics, [Haptic(functionId: 4, params: [0x01])], "switched on once")
    }

    func testSwitchingOnKeepsPowerSavingAndNeverSendsIntensityZero() {
        // [flags, intensity, 0]: the third byte is what the zero padding of the request sent before.
        XCTAssertEqual(LogiGestureProtocol.hapticSwitchOnParams(flags: 0x00, level: 100), [0x01, 100, 0])
        XCTAssertEqual(LogiGestureProtocol.hapticSwitchOnParams(flags: 0x02, level: 40), [0x03, 40, 0], "power saving stays")
        XCTAssertEqual(LogiGestureProtocol.hapticSwitchOnParams(flags: 0x00, level: 0), [0x01, 60, 0], "intensity 0 would stay silent")
        XCTAssertEqual(LogiGestureProtocol.hapticSwitchOnParams(flags: 0x01, level: 200), [0x01, 100, 0])
    }

    /// Once the user switched haptics off in the Mouse settings, a cue never switches them
    /// back on: it is skipped instead.
    func testACueNeverSwitchesHapticsOnOnceTheUserSwitchedThemOff() {
        let controller = hapticController(enabledFlags: 0x00, mayEnableHaptics: { false })
        XCTAssertFalse(controller.play(.lockIn))
        XCTAssertFalse(controller.play(.commit))
        XCTAssertEqual(haptics, [], "no setState, no pulse into a switched-off motor")
        XCTAssertEqual(controller.hapticsEnabled, false)
    }

    func testAWaitingCueAlsoRespectsTheUsersOff() {
        let controller = makeController(mayEnableHaptics: { false })
        controller.setHapticFeature(index: 0x21)
        controller.handleHapticResponse(functionId: 0, report: hapticReport(functionId: 0, payload: Self.allWaveforms))
        XCTAssertFalse(controller.play(.lockIn))
        haptics = []
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 100]))
        XCTAssertEqual(haptics, [])
    }

    func testWithHapticsOnACuePlaysWhateverTheSetting() {
        // The mouse has them on (Options+, or Scrollio not managing the mouse): only the
        // switch-on is held back, the cue itself plays.
        let controller = hapticController(enabledFlags: 0x01, mayEnableHaptics: { false })
        XCTAssertTrue(controller.play(.lockIn))
        XCTAssertEqual(haptics, [Haptic(functionId: 4, params: [0x04])])
    }

    func testThePolicyIsAskedWhenTheCueFindsHapticsOff() {
        var allowed = false
        let controller = hapticController(enabledFlags: 0x00, mayEnableHaptics: { allowed })
        XCTAssertFalse(controller.play(.lockIn))
        XCTAssertEqual(haptics, [], "not allowed: not even a read")
        allowed = true  // the user cleared the choice: today's behaviour again
        XCTAssertFalse(controller.play(.lockIn), "allowed: waits for the fresh state")
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 60]))
        XCTAssertEqual(haptics, [
            Haptic(functionId: 1, params: []),
            Haptic(functionId: 2, params: [0x01, 60, 0]),
            Haptic(functionId: 4, params: [0x04]),
        ])
    }

    func testNothingIsSwitchedOnWithoutACue() {
        let controller = hapticController(enabledFlags: 0x00)
        controller.refreshHaptics()
        XCTAssertFalse(haptics.contains { $0.functionId == 2 })
    }

    func testAWaveformTheMouseDoesNotListFallsBackToARelatedOne() {
        // Only waveform 1 (Damp State Change): the light cue uses it too.
        let controller = hapticController(waveforms: [0, 0, 0, 0, 0x00, 0x00, 0x00, 0x02])
        XCTAssertTrue(controller.play(.lockIn))
        XCTAssertTrue(controller.play(.commit))
        XCTAssertEqual(haptics, [Haptic(functionId: 4, params: [0x01]), Haptic(functionId: 4, params: [0x01])])
    }

    func testNoPulseWhenTheMouseListsNoneOfTheCandidates() {
        // Only waveform 0x0A (Firework).
        let controller = hapticController(waveforms: [0, 0, 0, 0, 0x00, 0x00, 0x04, 0x00])
        XCTAssertFalse(controller.play(.lockIn))
        XCTAssertFalse(controller.play(.commit))
        XCTAssertEqual(haptics, [])
    }

    func testAnEmptyWaveformListStillTriesTheIntendedWaveform() {
        let controller = hapticController(waveforms: [0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(controller.play(.lockIn))
        XCTAssertEqual(haptics, [Haptic(functionId: 4, params: [0x04])])
    }

    func testACueAskedForBeforeTheMouseAnsweredPlaysWhenTheAnswerArrives() {
        let controller = makeController()
        controller.setHapticFeature(index: 0x21)
        // Only the capabilities answer arrived.
        controller.handleHapticResponse(functionId: 0, report: hapticReport(functionId: 0, payload: Self.allWaveforms))
        haptics = []

        XCTAssertFalse(controller.play(.lockIn), "nothing is played blind")
        XCTAssertEqual(haptics, [Haptic(functionId: 1, params: [])], "the missing state is asked for again")

        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x01, 60]))
        XCTAssertEqual(haptics.last, Haptic(functionId: 4, params: [0x04]), "the waiting cue plays with the answer")
        haptics = []
        // Only once.
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x01, 60]))
        XCTAssertEqual(haptics, [])
        XCTAssertTrue(controller.play(.lockIn))
    }

    func testAWaitingCueIsDroppedWhenTheAnswerComesTooLate() {
        let controller = makeController()
        controller.setHapticFeature(index: 0x21)
        controller.handleHapticResponse(functionId: 0, report: hapticReport(functionId: 0, payload: Self.allWaveforms))
        timers = []
        XCTAssertFalse(controller.play(.commit))
        XCTAssertEqual(timers.last?.delay, LogiGestureController.pendingCueLifetime)
        timers.last?.work()
        haptics = []

        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x01, 60]))
        XCTAssertEqual(haptics, [], "a pulse long after the gesture would only confuse")
    }

    func testAWaitingCueSwitchesHapticsOnToo() {
        let controller = makeController()
        controller.setHapticFeature(index: 0x21)
        controller.handleHapticResponse(functionId: 0, report: hapticReport(functionId: 0, payload: Self.allWaveforms))
        XCTAssertFalse(controller.play(.lockIn))
        haptics = []
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 100]))
        XCTAssertEqual(haptics, [Haptic(functionId: 2, params: [0x01, 100, 0]), Haptic(functionId: 4, params: [0x04])])
    }

    func testStateFollowsWhatTheMouseReportsLater() {
        let controller = hapticController()
        controller.refreshHaptics()
        XCTAssertEqual(haptics, [Haptic(functionId: 1, params: [])], "the waveform list is read once")
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 60]))
        XCTAssertEqual(controller.hapticsEnabled, false)
    }

    func testNothingTheControllerSendsCanChangeIntensityOrPowerSaving() {
        let controller = hapticController(enabledFlags: 0x02)   // off, power saving on, intensity 60
        controller.refreshHaptics()
        _ = controller.play(.lockIn)
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x02, 60]))
        _ = controller.play(.commit)
        controller.handleHapticResponse(functionId: 4, report: hapticReport(functionId: 4, payload: [0x04]))

        XCTAssertTrue(haptics.contains { $0.functionId == LogiGestureProtocol.hapticSetStateFunction }, "\(haptics)")
        for request in haptics where request.functionId == LogiGestureProtocol.hapticSetStateFunction {
            XCTAssertEqual(request.params, [0x03, 60, 0], "only the on bit changes")
        }
        for request in haptics {
            XCTAssertTrue([0, 1, 2, 4].contains(request.functionId), "function \(request.functionId)")
        }
    }

    func testLosingTheFeatureForgetsItsState() {
        let controller = hapticController()
        controller.setHapticFeature(index: nil)
        XCTAssertFalse(controller.supportsHaptics)
        XCTAssertNil(controller.hapticsEnabled)
        XCTAssertFalse(controller.play(.lockIn))
        XCTAssertEqual(haptics, [])
    }

    /// The switch-on writes the mouse's flags and intensity back with the on bit set. It
    /// used to take them from the copy made at connect time: a strength the user changed
    /// elsewhere since then was written back to the old value. Now the state is read first.
    func testSwitchingOnUsesTheStateAsItIsNowNotAsItWasAtConnectTime() {
        let controller = hapticController(enabledFlags: 0x00)   // at connect: off, intensity 60
        XCTAssertFalse(controller.play(.lockIn))
        haptics = []
        // Since then the user chose intensity 30 and power saving elsewhere.
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x02, 30]))
        XCTAssertEqual(haptics, [
            Haptic(functionId: 2, params: [0x03, 30, 0]),
            Haptic(functionId: 4, params: [0x04]),
        ])
    }

    /// The fresh read can show that the haptics were switched on meanwhile: then nothing is
    /// written, the cue just plays.
    func testACueWritesNothingWhenTheFreshStateSaysOn() {
        let controller = hapticController(enabledFlags: 0x00)
        XCTAssertFalse(controller.play(.commit))
        haptics = []
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x01, 80]))
        XCTAssertEqual(haptics, [Haptic(functionId: 4, params: [0x01])])
        XCTAssertEqual(controller.hapticsEnabled, true)
    }

    /// Only a state answer lets a waiting cue switch the haptics on: another answer (the
    /// waveform list) says nothing about the state.
    func testOnlyAStateAnswerReleasesACueThatFoundHapticsOff() {
        let controller = hapticController(enabledFlags: 0x00)
        XCTAssertFalse(controller.play(.lockIn))
        haptics = []
        controller.handleHapticResponse(functionId: 0, report: hapticReport(functionId: 0, payload: Self.allWaveforms))
        XCTAssertEqual(haptics, [], "no switch-on from the old copy")
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 60]))
        XCTAssertEqual(haptics.first, Haptic(functionId: 2, params: [0x01, 60, 0]))
    }

    /// No answer in time: the cue is dropped and nothing was written.
    func testACueThatFoundHapticsOffIsDroppedWhenTheMouseDoesNotAnswer() {
        let controller = hapticController(enabledFlags: 0x00)
        timers = []
        XCTAssertFalse(controller.play(.lockIn))
        XCTAssertEqual(timers.last?.delay, LogiGestureController.pendingCueLifetime)
        timers.last?.work()
        haptics = []
        controller.handleHapticResponse(functionId: 1, report: hapticReport(functionId: 1, payload: [0x00, 60]))
        XCTAssertEqual(haptics, [], "a late answer switches nothing on")
    }

    // MARK: - Manager

    func testManagerPlaysNothingForAButtonNoMouseOwns() {
        let manager = LogiSessionManager()
        XCTAssertFalse(manager.playGestureHaptic(.lockIn, forScrollioCode: 1000))
        XCTAssertFalse(manager.supportsGestureDeviceTracking)
        XCTAssertFalse(manager.supportsGestureHaptics)
    }

    func testManagerStoresTheTrackingRequestAndReportsChanges() {
        let manager = LogiSessionManager()
        XCTAssertTrue(manager.gestureTrackingCodes.isEmpty)
        XCTAssertTrue(manager.setGestureTrackingCodes([1000]))
        XCTAssertFalse(manager.setGestureTrackingCodes([1000]), "unchanged: nothing to re-apply")
        XCTAssertEqual(manager.gestureTrackingCodes, [1000])
        XCTAssertTrue(manager.setGestureTrackingCodes([]))
    }
}
