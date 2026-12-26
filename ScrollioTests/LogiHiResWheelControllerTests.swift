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
    /// What the session manager remembers of the mouse, the mode it was last seen in; it
    /// outlives a controller.
    private var remembered: UInt8?
    private var owes: Bool { return remembered != nil }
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
        remembered = nil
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
            owesIt: (get: { [unowned self] in self.remembered }, set: { [unowned self] in self.remembered = $0 }),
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

    /// Regression: let go right after it came back, before its mode was read, a mouse was left
    /// in the mode. It gets the ordinary one, with the other two bits as they were last seen.
    func testLetGoBeforeTheModeWasRead() {
        for (lastSeen, ordinary) in [(UInt8(0x02), UInt8(0x00)), (0x06, 0x04)] {
            startOver()
            connected(settings(true), mode: lastSeen).refresh()
            XCTAssertEqual(remembered, lastSeen)
            // It went away in the mode, and comes back.
            steps = []
            let again = makeController()
            again.start(desired: settings(true))
            again.giveBack()
            XCTAssertEqual(steps, [.readCapability, .write(ordinary), .route(nil)])
            XCTAssertTrue(owes, "nobody saw the answer")
        }
        // A mouse whose mode Scrollio never used: nothing is written, whatever it is in.
        startOver()
        let other = makeController()
        other.start(desired: settings(true))
        other.giveBack()
        XCTAssertEqual(writes, [])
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
        remembered = 0x02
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

/// The same with a real session and a mouse on the other end of it (`FakeLogiMouse`), over
/// Bluetooth and on a receiver: what the mouse is asked, in which order, and what it is left
/// with.
final class LogiHiResWheelSessionTests: XCTestCase {

    private let manager = LogiSessionManager.shared
    private var savedSettings = LogiWheelSettings.default
    private var savedUsed: [String: LogiUsedHiResWheel] = [:]
    private var savedMayUse: ((LogiDeviceSession) -> Bool)!
    private var savedChanged: ((LogiDeviceSession, Int?) -> Void)!
    /// What the event taps heard: the counts in one click, or that the wheel is an ordinary one.
    private var taps: [Int?] = []

    private static let links: [(String, FakeLogiMouse.Link)] = [
        ("Bluetooth", .bluetooth),
        ("Unifying", .receiver(product: 0xC52B, slot: 1)),
        ("Bolt", .receiver(product: 0xC548, slot: 2)),
    ]

    override func setUp() {
        super.setUp()
        LogiCenter.shared.installBridge(LogiIntegrationBridge.shared)
        LogiCenter.shared.setUsage(source: .buttonBinding, codes: [])
        LogiCenter.shared.setUsage(source: .standardButtons, codes: [])
        savedSettings = manager.wheelSettings
        savedUsed = manager.usedHighResolution
        savedMayUse = manager.mayUseFineWheel
        savedChanged = manager.fineWheelChanged
        manager.usedHighResolution = [:]
        manager.mayUseFineWheel = { _ in true }
        manager.fineWheelChanged = { [weak self] _, counts in self?.taps.append(counts) }
        taps = []
        settle()
    }

    override func tearDown() {
        manager.wheelSettings = savedSettings
        manager.usedHighResolution = savedUsed
        manager.mayUseFineWheel = savedMayUse
        manager.fineWheelChanged = savedChanged
        LogiCenter.shared.setUsage(source: .buttonBinding, codes: [])
        LogiCenter.shared.installBridge(LogiNoOpBridge.shared)
        super.tearDown()
    }

    private func wait(_ what: String, seconds: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line, until done: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertTrue(done(), what, file: file, line: line)
    }

    /// Lets what is queued happen: the writes of `session`, the mouse's answers and what they
    /// lead to in turn.
    private func settle(_ session: LogiDeviceSession? = nil) {
        for _ in 0..<5 {
            session?.reportWriter.drain(timeout: 5)
            var turned = false
            DispatchQueue.main.async { turned = true }
            wait("the main queue") { turned }
        }
    }

    private func makeMouse(_ link: FakeLogiMouse.Link) -> FakeLogiMouse {
        let mouse = FakeLogiMouse.mxMaster2S(link)
        mouse.features[LogiHiResWheelProtocol.featureId] = 0x0E
        return mouse
    }

    /// Connects the mouse and waits until its wheel and its buttons are known.
    private func connect(_ mouse: FakeLogiMouse) -> LogiDeviceSession {
        let session = mouse.connect(featureCache: TestDefaults.make(for: self))
        wait("the wheel") { session.wheelDeviceStates().first?.highResolution.onMouse != nil }
        wait("the buttons") { session.debugReprogInitComplete }
        settle(session)
        return session
    }

    /// Pause, Quit: the session gives everything back, and the mouse gets it.
    private func letGo(of mouse: FakeLogiMouse, _ session: LogiDeviceSession, deviceGone: Bool = false) {
        mouse.isUnheard = true
        session.teardown(deviceGone: deviceGone)
        settle(session)
    }

    private func wheelWrites(_ mouse: FakeLogiMouse) -> [FakeLogiMouse.Asked] {
        return mouse.asked.filter { if case .setWheelMode = $0 { return true } else { return false } }
    }

    private func settings(managed: Bool, _ highResolution: Bool?) -> LogiWheelSettings {
        return LogiWheelSettings(managedByScrollio: managed, highResolution: highResolution)
    }

    /// A mouse that is not managed, and one whose user never set the mode, are read only: also
    /// when another program left the mode on.
    func testNothingIsWrittenUnlessTheUserSetItOnAManagedMouse() {
        let cases: [(Bool, Bool?, UInt8)] = [(false, true, 0x00), (true, nil, 0x02), (false, nil, 0x02), (true, nil, 0x00), (true, false, 0x00)]
        for (name, link) in Self.links {
            var isBluetooth = false
            if case .bluetooth = link { isBluetooth = true }
            // (All of them once is enough: what is decided does not depend on the link.)
            for (managed, wish, mode) in cases.prefix(isBluetooth ? cases.count : 2) {
                manager.wheelSettings = settings(managed: managed, wish)
                let mouse = makeMouse(link)
                mouse.wheelMode = mode
                let session = connect(mouse)
                letGo(of: mouse, session)
                XCTAssertEqual(wheelWrites(mouse), [], "\(name) \(managed) \(String(describing: wish)) \(mode)")
                XCTAssertEqual(mouse.wheelMode, mode, name)
                XCTAssertFalse(taps.contains { $0 != nil }, name)
            }
        }
        XCTAssertEqual(manager.usedHighResolution, [:])
    }

    /// Switched on: read, the event taps told, written, read back.
    func testSwitchedOnItIsReadWrittenAndReadBack() throws {
        for (name, link) in Self.links {
            manager.wheelSettings = settings(managed: true, true)
            taps = []
            let mouse = makeMouse(link)
            var tapsAtTheWrite: [Int?]?
            manager.fineWheelChanged = { [weak self, unowned mouse] _, counts in
                self?.taps.append(counts)
                if counts != nil, tapsAtTheWrite == nil {
                    XCTAssertEqual(mouse.wheelMode, 0x00, "\(name): the taps know before the mode is on")
                    tapsAtTheWrite = self?.taps
                }
            }
            let session = connect(mouse)
            wait("\(name): the read-back") { session.wheelDeviceStates().first?.highResolution.onMouse == true }
            let wheel = mouse.asked.filter { $0 != .buttonCount }
            XCTAssertEqual(wheel, [.wheelCapability, .wheelMode, .setWheelMode(0x02), .wheelMode], name)
            XCTAssertEqual(taps.last, 15, name)
            XCTAssertNotNil(tapsAtTheWrite, name)
            let state = try XCTUnwrap(session.wheelDeviceStates().first)
            XCTAssertTrue(state.supportsHighResolution, name)
            XCTAssertNil(state.highResolution.mismatch, name)
            XCTAssertEqual(manager.usedHighResolution, [state.id: LogiUsedHiResWheel(featureIndex: 0x0E, mode: 0x02)], name)

            // The switch goes off while the mouse is there.
            session.applyWheelSettings(settings(managed: true, false))
            wait("\(name): off") { session.wheelDeviceStates().first?.highResolution.onMouse == false }
            XCTAssertEqual(mouse.wheelMode, 0x00, name)
            XCTAssertEqual(taps.last, .some(nil), name)
            XCTAssertEqual(manager.usedHighResolution, [:], name)
            letGo(of: mouse, session)
        }
    }

    /// Pause and Quit give the ordinary mode back first, before the controllers that know of it
    /// go and before the buttons: giving those back can take 200 ms, in which the wheel would
    /// race.
    func testTheOrdinaryModeIsGivenBackBeforeTheButtons() throws {
        for (name, link) in Self.links {
            manager.wheelSettings = settings(managed: true, true)
            LogiCenter.shared.setUsage(source: .buttonBinding, codes: [1000, 1001])
            settle()
            let mouse = makeMouse(link)
            let session = connect(mouse)
            wait("\(name): on") { mouse.wheelMode == 0x02 && mouse.diverted.isSuperset(of: [0xC3, 0xC4]) }
            settle(session)
            let before = mouse.asked.count
            letGo(of: mouse, session)
            XCTAssertEqual(mouse.wheelMode, 0x00, name)
            XCTAssertEqual(mouse.diverted, [], name)
            let after = Array(mouse.asked[before...])
            XCTAssertEqual(after.first, .setWheelMode(0x00), "\(name): \(after)")
            XCTAssertEqual(Set(after.dropFirst().map { "\($0)" }), ["giveBack(195)", "giveBack(196)"], name)
            XCTAssertEqual(taps.last, .some(nil), name)
        }
    }

    /// A mouse that is gone gets nothing written, and the event taps go on knowing its wheel: it
    /// may come back in the mode. "Let Scrollio manage this mouse" goes off meanwhile: back
    /// again it gets its ordinary mode, before its buttons are looked at.
    func testAMouseThatWasAwayWhileTheSwitchWentOffGetsItsOrdinaryMode() throws {
        for (name, link) in Self.links {
            manager.wheelSettings = settings(managed: true, true)
            let mouse = makeMouse(link)
            let session = connect(mouse)
            wait("\(name): on") { session.wheelDeviceStates().first?.highResolution.onMouse == true }
            let id = try XCTUnwrap(session.wheelDeviceStates().first?.id)
            let before = mouse.asked.count
            letGo(of: mouse, session, deviceGone: true)
            XCTAssertEqual(mouse.asked.count, before, "\(name): nothing is written to a mouse that is gone")
            XCTAssertEqual(mouse.wheelMode, 0x02, name)
            XCTAssertEqual(taps.last, 15, name)
            XCTAssertEqual(Array(manager.usedHighResolution.keys), [id], name)

            manager.wheelSettings = settings(managed: false, true)
            let again = connect(mouse)
            wait("\(name): given back") { again.wheelDeviceStates().first?.highResolution.onMouse == false }
            XCTAssertEqual(mouse.wheelMode, 0x00, name)
            XCTAssertEqual(manager.usedHighResolution, [:], name)
            XCTAssertEqual(taps.last, .some(nil), name)
            XCTAssertEqual(mouse.asked.first, .wheelCapability, "\(name): the wheel is looked at first")
            letGo(of: mouse, again)
        }
    }

    /// Switched off and on the mouse lost the mode, while the event taps still read its wheel
    /// by counts: it would stand nearly still. It is looked at before the buttons and gets the
    /// mode again.
    func testAMouseThatComesBackWithoutTheModeGetsItAgain() {
        for (name, link) in Self.links {
            manager.wheelSettings = settings(managed: true, true)
            let mouse = makeMouse(link)
            let session = connect(mouse)
            wait("\(name): on") { session.wheelDeviceStates().first?.highResolution.onMouse == true }
            letGo(of: mouse, session, deviceGone: true)
            mouse.wheelMode = 0x00
            taps = []
            let again = connect(mouse)
            wait("\(name): on again") { again.wheelDeviceStates().first?.highResolution.onMouse == true }
            XCTAssertEqual(mouse.wheelMode, 0x02, name)
            XCTAssertEqual(taps.last, 15, name)
            XCTAssertEqual(mouse.asked.first, .wheelCapability, "\(name): the wheel is looked at first")
            letGo(of: mouse, again)
        }
        // A mouse Scrollio never used the mode on: its buttons first, as they always were.
        manager.usedHighResolution = [:]
        let mouse = makeMouse(.bluetooth)
        let session = connect(mouse)
        XCTAssertEqual(mouse.asked.first, .buttonCount)
        letGo(of: mouse, session)
    }

    /// Two mice of one receiver send macOS their wheels through one source: a second one that
    /// connects ends the mode of the first and never gets it, and the one that is left alone
    /// may have it.
    func testTwoMiceOfOneReceiverHaveOrdinaryWheels() {
        manager.wheelSettings = settings(managed: true, true)
        let first = makeMouse(.receiver(product: 0xC548, slot: 2)), second = makeMouse(.receiver(product: 0xC548, slot: 3))
        second.isConnected = false
        first.neighbour = second
        let session = connect(first)
        wait("on") { session.wheelDeviceStates().first?.highResolution.onMouse == true }
        XCTAssertEqual(taps.last, 15)

        second.isConnected = true
        second.receiverTellsOfTheLink()
        wait("the second mouse", seconds: 20) { second.asked.contains(.buttonCount) && first.wheelMode == 0x00 }
        settle(session)
        XCTAssertEqual(taps.last, .some(nil))
        XCTAssertEqual(wheelWrites(second), [])

        first.isConnected = false
        first.receiverTellsOfTheLink()
        wait("the second one alone", seconds: 20) { second.wheelMode == 0x02 }
        XCTAssertEqual(taps.last, 15)
        first.isUnheard = true
        letGo(of: second, session)
        XCTAssertEqual(second.wheelMode, 0x00)
    }

    /// A mouse that goes away in the mode may come back in it, so the event taps go on reading
    /// its wheel by counts, until another mouse of the receiver is in use: that one's wheel is
    /// an ordinary one. Back again, the first has the mode as before.
    func testAnotherMouseInPlaceOfTheOneThatWentAwayInTheMode() {
        manager.wheelSettings = settings(managed: true, true)
        let first = makeMouse(.receiver(product: 0xC548, slot: 2)), other = FakeLogiMouse.mxMaster2S(.receiver(product: 0xC548, slot: 3))
        other.isConnected = false
        first.neighbour = other
        let session = connect(first)
        wait("on") { session.wheelDeviceStates().first?.highResolution.onMouse == true }

        first.isConnected = false
        first.receiverTellsOfTheLink()
        settle(session)
        XCTAssertEqual(taps.last, 15, "it may come back in the mode")

        other.isConnected = true
        other.receiverTellsOfTheLink()
        wait("the other mouse", seconds: 20) { self.taps.last == .some(nil) }
        XCTAssertEqual(first.wheelMode, 0x02, "nobody could give it back")
        XCTAssertEqual(manager.usedHighResolution.count, 1)

        other.isConnected = false
        other.receiverTellsOfTheLink()
        first.isConnected = true
        first.receiverTellsOfTheLink()
        wait("the first one again", seconds: 20) { self.taps.last == 15 }
        letGo(of: first, session)
        XCTAssertEqual(first.wheelMode, 0x00)
        XCTAssertEqual(manager.usedHighResolution.count, 1, "nobody saw the answer")
    }

    /// Regression: a mouse on a receiver that woke up in the mode was let go within half a
    /// second (Pause, Quit), before its features were looked up again: nothing was written, and
    /// its wheel raced until Scrollio ran again. Over Bluetooth the same right at the connect.
    func testAMouseLetGoRightAfterItWokeUpGetsItsOrdinaryMode() throws {
        for (name, link) in Self.links {
            var isBluetooth = false
            if case .bluetooth = link { isBluetooth = true }
            for after in [0.0, 0.05, 0.3, 0.6] {
                let label = "\(name), \(after) s after it woke up"
                manager.usedHighResolution = [:]
                manager.wheelSettings = settings(managed: true, true)
                let mouse = makeMouse(link)
                var session = connect(mouse)
                wait("\(label): on") { session.wheelDeviceStates().first?.highResolution.onMouse == true }
                if isBluetooth {
                    letGo(of: mouse, session, deviceGone: true)
                    session = mouse.connect(featureCache: TestDefaults.make(for: self))
                } else {
                    mouse.isConnected = false
                    mouse.receiverTellsOfTheLink()
                    settle(session)
                    mouse.isConnected = true
                    mouse.receiverTellsOfTheLink()
                }
                XCTAssertEqual(mouse.wheelMode, 0x02, "\(label): it kept the mode")
                RunLoop.main.run(until: Date().addingTimeInterval(after))
                letGo(of: mouse, session)
                XCTAssertEqual(mouse.wheelMode, 0x00, label)
                XCTAssertEqual(taps.last, .some(nil), label)
            }
        }
    }

    /// Regression: a mouse came back in the mode and two look-ups of its wheel got no answer.
    /// That was taken for "it has no such wheel": the event taps took each count for a click,
    /// nobody looked again, and a pause left the mode on. The taps go on reading the counts,
    /// and the wheel is looked up again.
    func testALookUpWithoutAnAnswerIsNoAnswer() throws {
        for (name, link) in [Self.links[0], Self.links[2]] {
            manager.usedHighResolution = [:]
            manager.wheelSettings = settings(managed: true, true)
            let mouse = makeMouse(link)
            let session = connect(mouse)
            wait("\(name): on") { session.wheelDeviceStates().first?.highResolution.onMouse == true }
            letGo(of: mouse, session, deviceGone: true)
            mouse.lostLookUps = [LogiHiResWheelProtocol.featureId: 2]
            taps = []
            let again = mouse.connect(featureCache: TestDefaults.make(for: self))
            wait("\(name): looked up again", seconds: 25) { again.wheelDeviceStates().first?.highResolution.onMouse == true }
            XCTAssertEqual(mouse.lostLookUps, [LogiHiResWheelProtocol.featureId: 0], name)
            XCTAssertFalse(taps.contains(nil), "\(name): never an ordinary wheel meanwhile: \(taps)")
            letGo(of: mouse, again)
            XCTAssertEqual(mouse.wheelMode, 0x00, name)
        }
    }

    /// The mouse itself says that it has no such wheel (another one of the model, or in the same
    /// slot): the taps know at once, nothing is written to it and nobody looks again.
    func testAMouseThatSaysItHasNoSuchWheel() {
        for (name, link) in Self.links {
            manager.usedHighResolution = [:]
            manager.wheelSettings = settings(managed: true, true)
            let mouse = makeMouse(link)
            let session = connect(mouse)
            wait("\(name): on") { session.wheelDeviceStates().first?.highResolution.onMouse == true }
            letGo(of: mouse, session, deviceGone: true)
            mouse.features[LogiHiResWheelProtocol.featureId] = nil
            taps = []
            let again = mouse.connect(featureCache: TestDefaults.make(for: self))
            wait("\(name): an ordinary wheel") { self.taps.last == .some(nil) }
            XCTAssertEqual(manager.usedHighResolution, [:], name)
            wait("\(name): its buttons") { again.debugReprogInitComplete }
            letGo(of: mouse, again)
            XCTAssertEqual(wheelWrites(mouse), [], name)
        }
    }
}
