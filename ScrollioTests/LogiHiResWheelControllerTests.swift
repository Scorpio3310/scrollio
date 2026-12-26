//
//  LogiHiResWheelControllerTests.swift
//  ScrollioTests
//  The high-resolution mode of the wheel (0x2121): its bytes, and LogiHiResWheelController
//  against fake answers: what it sends and in which order, that it writes nothing unless
//  the mouse is managed and the user switched the mode on, that the event taps know the
//  mode before it is on and until it is off, and that the mode is given back.
//

import XCTest
@testable import Scrollio_Debug

final class LogiHiResWheelProtocolTests: XCTestCase {

    private func report(_ payload: [UInt8]) -> [UInt8] {
        return [0x11, 0xFF, 0x0C, 0x01] + payload
    }

    func testTheCapabilityIsTheMultiplier() {
        XCTAssertEqual(LogiHiResWheelProtocol.parseMultiplier(report([15, 0x0C])), 15)
        XCTAssertEqual(LogiHiResWheelProtocol.parseMultiplier(report([8, 0x00])), 8)
        XCTAssertNil(LogiHiResWheelProtocol.parseMultiplier(report([0, 0x0C])), "no multiplier")
        XCTAssertNil(LogiHiResWheelProtocol.parseMultiplier(report([15])), "short")
    }

    func testTheModeIsThreeBits() {
        XCTAssertEqual(LogiHiResWheelProtocol.parseMode(report([0x02])), 0x02)
        XCTAssertEqual(LogiHiResWheelProtocol.parseMode(report([0xFA])), 0x02, "only the bits the mode has")
        XCTAssertNil(LogiHiResWheelProtocol.parseMode(report([])))
        XCTAssertTrue(LogiHiResWheelProtocol.isHighResolution(0x02))
        XCTAssertFalse(LogiHiResWheelProtocol.isHighResolution(0x05))
        XCTAssertTrue(LogiHiResWheelProtocol.reportsToHIDPP(0x03))
        XCTAssertFalse(LogiHiResWheelProtocol.reportsToHIDPP(0x06))
    }

    func testOnlyTheOneBitChanges() {
        for mode: UInt8 in 0...7 {
            let on = LogiHiResWheelProtocol.mode(mode, highResolution: true)
            let off = LogiHiResWheelProtocol.mode(mode, highResolution: false)
            XCTAssertEqual(on, mode | 0x02)
            XCTAssertEqual(off, mode & ~0x02)
        }
    }

    func testTheFunctionsAndTheFeature() {
        XCTAssertEqual(LogiHiResWheelProtocol.featureId, 0x2121)
        XCTAssertEqual(LogiHiResWheelProtocol.capabilityFunction, 0)
        XCTAssertEqual(LogiHiResWheelProtocol.readModeFunction, 1)
        XCTAssertEqual(LogiHiResWheelProtocol.writeModeFunction, 2)
    }
}

final class LogiHiResWheelControllerTests: XCTestCase {

    /// What went out, in order: requests to the mouse and words to the event taps.
    private enum Step: Equatable {
        case readCapability
        case readMode
        case write(UInt8)
        case route(Int?)
    }

    private var steps: [Step] = []
    private var logs: [String] = []
    private var changes = 0
    private var may = true
    /// What the session manager remembers of the mouse; it outlives a controller.
    private var owes = false
    private var scheduled: [() -> Void] = []

    override func setUp() {
        super.setUp()
        startOver()
    }

    /// Another mouse, nothing sent or remembered yet.
    private func startOver() {
        steps = []
        logs = []
        changes = 0
        may = true
        owes = false
        scheduled = []
    }

    private var writes: [Step] { steps.filter { if case .write = $0 { return true } else { return false } } }
    private var routes: [Step] { steps.filter { if case .route = $0 { return true } else { return false } } }

    private func makeController() -> LogiHiResWheelController {
        return LogiHiResWheelController(
            featureIndex: 0x0C,
            send: { [unowned self] functionId, params in
                switch functionId {
                case 0: self.steps.append(.readCapability)
                case 1: self.steps.append(.readMode)
                default: self.steps.append(.write(params.first ?? 0xFF))
                }
            },
            schedule: { [unowned self] _, work in self.scheduled.append(work) },
            mayUse: { [unowned self] in self.may },
            route: { [unowned self] multiplier in self.steps.append(.route(multiplier)) },
            owesIt: (get: { [unowned self] in self.owes }, set: { [unowned self] in self.owes = $0 }),
            onChange: { [unowned self] in self.changes += 1 },
            log: { [unowned self] in self.logs.append($0) }
        )
    }

    private func settings(_ on: Bool?, managed: Bool = true) -> LogiWheelSettings {
        return LogiWheelSettings(managedByScrollio: managed, highResolution: on)
    }

    private func answerCapability(_ wheel: LogiHiResWheelController, multiplier: UInt8 = 15) {
        wheel.handleResponse(functionId: 0, report: [0x11, 0xFF, 0x0C, 0x01, multiplier, 0x0C])
    }

    private func answerMode(_ wheel: LogiHiResWheelController, _ mode: UInt8) {
        wheel.handleResponse(functionId: 1, report: [0x11, 0xFF, 0x0C, 0x11, mode, 0])
    }

    /// "2 s later", as the main queue would have it.
    private func later() {
        let work = scheduled
        scheduled = []
        work.forEach { $0() }
    }

    /// A mouse that answered its capability and `mode`.
    private func connected(_ desired: LogiWheelSettings, mode: UInt8) -> LogiHiResWheelController {
        let wheel = makeController()
        wheel.start(desired: desired)
        answerCapability(wheel)
        answerMode(wheel, mode)
        return wheel
    }

    /// A mouse in the mode because Scrollio switched it on.
    private func inTheMode() -> LogiHiResWheelController {
        let wheel = connected(settings(true), mode: 0x00)
        answerMode(wheel, 0x02)
        steps = []
        return wheel
    }

    // MARK: - Reading only

    func testNothingIsWrittenWhileTheUserNeverSetIt() {
        for managed in [true, false] {
            for mode: UInt8 in [0x00, 0x02, 0x04, 0x06] {
                startOver()
                let wheel = connected(settings(nil, managed: managed), mode: mode)
                XCTAssertEqual(writes, [], "managed \(managed), mode \(mode)")
                XCTAssertFalse(wheel.isRouted)
                XCTAssertTrue(wheel.isSupported)
                XCTAssertEqual(wheel.value.onMouse, mode & 0x02 != 0)
                wheel.giveBack()
                XCTAssertEqual(writes, [], "nothing to give back")
            }
        }
    }

    func testNothingIsWrittenWhileTheMouseIsNotManaged() {
        for wanted in [true, false] {
            for mode: UInt8 in [0x00, 0x02] {
                startOver()
                let wheel = connected(settings(wanted, managed: false), mode: mode)
                wheel.giveBack()
                XCTAssertEqual(writes, [], "wanted \(wanted), mode \(mode)")
                XCTAssertFalse(routes.contains(.route(15)))
            }
        }
    }

    func testAMultiplierOfOneIsAnOrdinaryWheel() {
        let wheel = makeController()
        wheel.start(desired: settings(true))
        answerCapability(wheel, multiplier: 1)
        XCTAssertFalse(wheel.isSupported)
        XCTAssertEqual(steps, [.readCapability], "not even the mode is read")
        wheel.refresh()
        XCTAssertEqual(steps, [.readCapability])
    }

    // MARK: - Switching it on and off

    /// The event taps know first: a wheel that is slow for a moment, never one that races.
    func testSwitchedOn_theTapsKnowFirst_thenItIsWrittenAndReadBack() {
        let wheel = connected(settings(true), mode: 0x00)
        XCTAssertEqual(steps, [.readCapability, .readMode, .route(nil), .route(15), .write(0x02), .readMode])
        XCTAssertTrue(owes, "a pause right now gives it back")
        XCTAssertEqual(wheel.value.mismatch, .sending)
        steps = []
        answerMode(wheel, 0x02)
        XCTAssertEqual(steps, [.route(15)], "the read-back writes nothing")
        XCTAssertNil(wheel.value.mismatch)
        XCTAssertEqual(wheel.value.onMouse, true)
    }

    func testTheOtherBitsStayAsTheyAre() {
        let wheel = connected(settings(true), mode: 0x04)
        XCTAssertEqual(writes, [.write(0x06)])
        answerMode(wheel, 0x06)
        wheel.apply(settings(false))
        answerMode(wheel, 0x06)
        XCTAssertEqual(writes, [.write(0x06), .write(0x04)])
    }

    func testAWheelThatIsInTheModeAlreadyIsUsed_withoutAWrite() {
        let wheel = connected(settings(true), mode: 0x02)
        XCTAssertEqual(writes, [])
        XCTAssertEqual(routes, [.route(15)])
        XCTAssertTrue(wheel.isRouted)
        XCTAssertTrue(owes, "whoever switched it on: Scrollio used it")
    }

    /// The taps go on reading the counts until the mouse says that the mode is off.
    func testSwitchedOff_theTapsKnowOnceTheMouseSaysSo() {
        for desired in [settings(false), settings(true, managed: false), settings(nil)] {
            startOver()
            let wheel = inTheMode()
            wheel.apply(desired)
            XCTAssertEqual(steps, [.readMode])
            answerMode(wheel, 0x02)
            XCTAssertEqual(steps, [.readMode, .write(0x00), .readMode], "\(desired)")
            XCTAssertTrue(wheel.isRouted)
            answerMode(wheel, 0x00)
            XCTAssertEqual(steps.last, .route(nil))
            XCTAssertFalse(owes)
        }
    }

    func testOffIsWrittenOnceWhereTheMouseHasItOn() {
        let wheel = connected(settings(false), mode: 0x02)
        XCTAssertEqual(writes, [.write(0x00)])
        answerMode(wheel, 0x00)
        wheel.refresh()
        answerMode(wheel, 0x00)
        XCTAssertEqual(writes.count, 1)
        // Another program switches it on later: the user's word was given, "Send Again" repeats it.
        wheel.refresh()
        answerMode(wheel, 0x02)
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(wheel.value.mismatch, .changedElsewhere)
    }

    /// Switched on and off again before the mouse answered: the last word counts.
    func testAChangeDuringARead_isDecidedByTheNextRead() {
        let wheel = connected(settings(true), mode: 0x00)
        wheel.apply(settings(false))
        XCTAssertEqual(writes, [.write(0x02)])
        answerMode(wheel, 0x02)
        XCTAssertEqual(steps.last, .readMode, "the read-back is older than the change: read again")
        answerMode(wheel, 0x02)
        XCTAssertEqual(writes, [.write(0x02), .write(0x00)])
        answerMode(wheel, 0x00)
        XCTAssertEqual(steps.last, .route(nil))
    }

    // MARK: - Other programs

    func testAWheelThatReportsToAnotherProgramIsLeftAlone() {
        for mode: UInt8 in [0x01, 0x03] {
            startOver()
            let wheel = connected(settings(true), mode: mode)
            wheel.giveBack()
            XCTAssertEqual(writes, [])
            XCTAssertFalse(routes.contains(.route(15)))
        }
    }

    func testAnotherProgramSwitchesItOff_theTapsKnowAndNothingIsFoughtOver() {
        let wheel = inTheMode()
        wheel.handleAnswerToAnotherProgram(functionId: 2, report: [0x11, 0xFF, 0x0C, 0x2A, 0x00])
        XCTAssertEqual(steps, [.readMode])
        answerMode(wheel, 0x00)
        XCTAssertEqual(steps, [.readMode, .route(nil)])
        XCTAssertEqual(wheel.value.mismatch, .changedElsewhere)
        XCTAssertFalse(owes)
        // "Send Again" writes it once more.
        wheel.start(desired: settings(true))
        answerMode(wheel, 0x00)
        XCTAssertEqual(writes, [.write(0x02)])
    }

    func testAnAnswerToAnotherProgramThatIsNoNewsAsksForNothing() {
        let wheel = inTheMode()
        wheel.handleAnswerToAnotherProgram(functionId: 1, report: [0x11, 0xFF, 0x0C, 0x1A, 0x02])
        wheel.handleAnswerToAnotherProgram(functionId: 0, report: [0x11, 0xFF, 0x0C, 0x0A, 15, 0x0C])
        XCTAssertEqual(steps, [])
    }

    // MARK: - Giving back

    func testGivenBack_oneWriteAndNoRead() {
        let wheel = inTheMode()
        wheel.giveBack()
        XCTAssertEqual(steps, [.write(0x00), .route(nil)])
        XCTAssertTrue(owes, "only a later read proves that the mouse took it")
        // Whatever comes in now changes nothing.
        answerMode(wheel, 0x02)
        wheel.refresh()
        wheel.reconsider()
        wheel.apply(settings(false))
        later()
        XCTAssertEqual(steps, [.write(0x00), .route(nil)])
    }

    func testAModeScrollioFoundOnAndUsedIsGivenBackToo() {
        let wheel = connected(settings(true), mode: 0x06)
        wheel.giveBack()
        XCTAssertEqual(writes, [.write(0x04)])
    }

    func testPausedWhileTheWriteIsOnItsWay() {
        let wheel = connected(settings(true), mode: 0x00)
        XCTAssertEqual(writes, [.write(0x02)])
        wheel.giveBack()
        XCTAssertEqual(writes, [.write(0x02), .write(0x00)])
        XCTAssertEqual(steps.last, .route(nil))
    }

    /// Easy-Switch, and the mouse stayed: it starts as at a connect.
    func testStartedAgainAfterItWasGivenBack() {
        let wheel = inTheMode()
        wheel.giveBack()
        steps = []
        wheel.start(desired: settings(true))
        answerMode(wheel, 0x00)
        XCTAssertEqual(writes, [.write(0x02)])
    }

    /// Scrollio crashed: the next start remembers nothing, finds the mode on, uses it and
    /// gives it back at quit.
    func testAfterACrash_theModeIsUsedAndGivenBack() {
        let wheel = connected(settings(true), mode: 0x02)
        XCTAssertTrue(wheel.isRouted)
        wheel.giveBack()
        XCTAssertEqual(writes, [.write(0x00)])
    }

    /// "Let Scrollio manage this mouse" goes off while the mouse sleeps: it wakes up in the mode,
    /// with another controller, and gets its ordinary mode back all the same.
    func testNotManagedAnyMoreWhileTheMouseWasAway() {
        _ = inTheMode()
        XCTAssertTrue(owes)
        let again = connected(settings(true, managed: false), mode: 0x02)
        XCTAssertEqual(writes, [.write(0x00)])
        answerMode(again, 0x00)
        XCTAssertEqual(steps.last, .route(nil))
        XCTAssertFalse(owes)
    }

    // MARK: - The event taps cannot read the wheel (yet)

    func testItWaitsUntilTheWheelsEventsCanBeToldApart() {
        may = false
        let wheel = connected(settings(true), mode: 0x00)
        XCTAssertEqual(writes, [])
        wheel.reconsider()
        XCTAssertEqual(writes, [])
        may = true
        wheel.reconsider()
        answerMode(wheel, 0x00)
        XCTAssertEqual(writes, [.write(0x02)])
        answerMode(wheel, 0x02)
        steps = []
        wheel.reconsider()
        XCTAssertEqual(steps, [], "in use, and still may: nothing to ask")
    }

    /// A second mouse connects to the receiver, then goes again.
    func testNoLongerToldApart_theOrdinaryModeUntilItIsAgain() {
        let wheel = inTheMode()
        may = false
        wheel.reconsider()
        answerMode(wheel, 0x02)
        XCTAssertEqual(writes, [.write(0x00)])
        XCTAssertTrue(wheel.isRouted, "until the mouse says so")
        answerMode(wheel, 0x00)
        XCTAssertFalse(wheel.isRouted)
        XCTAssertNil(wheel.value.mismatch, "the pane gives no reason, only what the mouse has")
        may = true
        wheel.reconsider()
        answerMode(wheel, 0x00)
        answerMode(wheel, 0x02)
        XCTAssertEqual(writes, [.write(0x00), .write(0x02)])
        XCTAssertTrue(wheel.isRouted)
    }

    /// Found on at the start, before the mice were read: a moment's wait, not a write.
    func testFoundOnBeforeTheMiceWereRead() {
        may = false
        let wheel = connected(settings(true), mode: 0x02)
        XCTAssertEqual(writes, [])
        may = true
        wheel.reconsider()
        answerMode(wheel, 0x02)
        XCTAssertTrue(wheel.isRouted)
        later()
        XCTAssertEqual(writes, [])
    }

    /// Found on, and nobody can read it: the wheel would race for good.
    func testFoundOnAndNeverReadable_theOrdinaryModeIsWritten() {
        may = false
        let wheel = connected(settings(true), mode: 0x02)
        later()
        XCTAssertEqual(writes, [.write(0x00)])
        answerMode(wheel, 0x00)
        XCTAssertFalse(wheel.isRouted)
        XCTAssertEqual(writes.count, 1)
    }

    /// Two receivers of one model without a serial number are one mouse to macOS's events.
    func testTwoReceiversOfOneModelCannotBeToldApart() {
        func twin(_ serial: Bool, _ others: [(UInt16, Bool)]) -> Bool {
            return LogiSessionManager.isTwin(of: (0xC548, serial), among: others.map { (productId: $0.0, hasSerialNumber: $0.1) })
        }
        XCTAssertFalse(twin(false, []))
        XCTAssertTrue(twin(false, [(0xC548, false)]))
        XCTAssertFalse(twin(false, [(0xC52B, false)]), "another model")
        XCTAssertFalse(twin(false, [(0xC548, true)]))
        XCTAssertFalse(twin(true, [(0xC548, true), (0xC548, false)]))
    }

    /// The mouse came back and is looked at before its buttons; at the end of the optional
    /// features it is started once more: a read, and no second write.
    func testStartedTwice_writesOnce() {
        owes = true
        let wheel = connected(settings(true), mode: 0x00)
        XCTAssertEqual(writes, [.write(0x02)])
        wheel.start(desired: settings(true))
        answerMode(wheel, 0x02)
        answerMode(wheel, 0x02)
        XCTAssertEqual(writes.count, 1)
        XCTAssertTrue(wheel.isRouted)
        XCTAssertNil(wheel.value.mismatch)
    }

    // MARK: - Refusals and lost answers

    func testAWriteTheMouseRefuses_isNotRepeated() {
        let wheel = connected(settings(true), mode: 0x00)
        wheel.handleError(functionId: 2, errorCode: 0x05)
        answerMode(wheel, 0x00)
        XCTAssertEqual(steps.last, .route(nil), "the taps read an ordinary wheel again")
        XCTAssertEqual(wheel.value.mismatch, .refused)
        XCTAssertFalse(owes)
        wheel.refresh()
        answerMode(wheel, 0x00)
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(wheel.value.mismatch, .refused)
    }

    func testAWriteTheMouseDidNotKeep() {
        let wheel = connected(settings(true), mode: 0x00)
        answerMode(wheel, 0x00)
        XCTAssertEqual(wheel.value.mismatch, .notKept)
        XCTAssertEqual(steps.last, .route(nil))
        XCTAssertEqual(writes.count, 1)
    }

    /// Off was written and the mouse stays in the mode: its counts are read on, and no write
    /// follows the other.
    func testTheOrdinaryModeWasNotTaken() {
        let wheel = inTheMode()
        wheel.apply(settings(false))
        answerMode(wheel, 0x02)
        answerMode(wheel, 0x02)
        XCTAssertEqual(writes, [.write(0x00)])
        XCTAssertTrue(wheel.isRouted)
        XCTAssertTrue(owes)
        XCTAssertEqual(wheel.value.mismatch, .notKept)
        wheel.refresh()
        answerMode(wheel, 0x02)
        XCTAssertEqual(writes.count, 2, "asked again, it tries once more")
    }

    /// An answer that was still on its way says the old mode; the read-back comes after it.
    func testALateAnswerIsPutRightByTheNext() {
        let wheel = connected(settings(true), mode: 0x00)
        answerMode(wheel, 0x00)
        XCTAssertFalse(wheel.isRouted)
        answerMode(wheel, 0x02)
        XCTAssertTrue(wheel.isRouted, "a wheel in the mode is always read by its counts")
        XCTAssertTrue(owes)
    }

    func testALostAnswerIsAskedForAgain_threeTimes() {
        let wheel = makeController()
        wheel.start(desired: settings(true))
        later()
        XCTAssertEqual(steps, [.readCapability, .readCapability])
        answerCapability(wheel)
        later()
        later()
        XCTAssertEqual(steps.suffix(3), [.readMode, .readMode, .readMode])
        later()
        later()
        XCTAssertEqual(steps.count, 5, "then it is left until the next look")
        XCTAssertEqual(wheel.value.mismatch, .noAnswer)
        XCTAssertEqual(writes, [])
        wheel.refresh()
        answerMode(wheel, 0x00)
        XCTAssertEqual(writes, [.write(0x02)], "still undecided: now it is")
    }

    func testTheTimeoutOfAnAnsweredReadDoesNothing() {
        _ = inTheMode()
        later()
        XCTAssertEqual(steps, [])
    }

    func testAMouseWithoutTheCapabilityIsNotAskedAgain() {
        let wheel = makeController()
        wheel.start(desired: settings(true))
        wheel.handleError(functionId: 0, errorCode: 0x07)
        later()
        wheel.refresh()
        XCTAssertEqual(steps, [.readCapability])
        XCTAssertFalse(wheel.isSupported)
    }

    // MARK: - The log

    func testEveryDecisionIsALine() {
        let wheel = connected(settings(true), mode: 0x00)
        XCTAssertTrue(logs.contains { $0.contains("multiplier 15") }, "\(logs)")
        XCTAssertTrue(logs.contains { $0.contains("off, wanted on; writing on") }, "\(logs)")
        answerMode(wheel, 0x02)
        let count = logs.count
        wheel.refresh()
        answerMode(wheel, 0x02)
        XCTAssertEqual(logs.count, count, "nothing new, no line")
        wheel.giveBack()
        XCTAssertTrue(logs.last?.contains("Given back") == true, "\(logs)")
    }
}
