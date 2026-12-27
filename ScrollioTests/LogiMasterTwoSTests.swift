//
//  LogiMasterTwoSTests.swift
//  ScrollioTests
//
//  A user reports (issue 2) that on an MX Master 2S "+" and a press of Back or Forward did
//  nothing. It went away when Logi Options+ was removed, whose background agent had gone on
//  running; how a press gets lost then was not seen. Here a real session talks to
//  `FakeLogiMouse` with the 2S's published tables, over Bluetooth and on a receiver, and
//  each press is followed to what the recorder hears.
//

import XCTest
@testable import Scrollio_Debug

final class LogiMasterTwoSTests: XCTestCase {

    private let manager = LogiSessionManager.shared
    private var heard: [UInt16] = []
    private var observer: NSObjectProtocol?

    override func setUp() {
        super.setUp()
        LogiCenter.shared.installBridge(LogiIntegrationBridge.shared)
        // Nothing is set but what a test sets (the registry is the app's own).
        LogiCenter.shared.setUsage(source: .buttonBinding, codes: [])
        LogiCenter.shared.setUsage(source: .standardButtons, codes: [])
        settle()
        heard = []
        // What the recorder listens to besides its event tap.
        observer = NotificationCenter.default.addObserver(forName: LogiCenter.buttonEventRelay, object: nil, queue: nil) { [weak self] note in
            guard let event = note.userInfo?["event"] as? InputEvent, event.phase == .down else { return }
            self?.heard.append(event.code)
        }
    }

    override func tearDown() {
        observer.map(NotificationCenter.default.removeObserver)
        if manager.isRecording { manager.restoreDivertToBindings() }
        LogiCenter.shared.setUsage(source: .standardButtons, codes: [])
        LogiCenter.shared.installBridge(LogiNoOpBridge.shared)
        super.tearDown()
    }

    private func wait(_ what: String, seconds: TimeInterval = 8, until done: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertTrue(done(), what)
    }

    /// Lets what is queued happen: a pass the registry coalesced, the writes of `session` on
    /// their queue, the mouse's answers on the main queue, and what they lead to in turn.
    private func settle(_ session: LogiDeviceSession? = nil) {
        for _ in 0..<5 {
            session?.reportWriter.drain(timeout: 5)
            var turned = false
            DispatchQueue.main.async { turned = true }
            wait("the main queue") { turned }
        }
    }

    private func connect(_ mouse: FakeLogiMouse) -> LogiDeviceSession {
        let session = mouse.connect(featureCache: TestDefaults.make(for: self))
        wait("discovered") { session.debugReprogInitComplete }
        settle(session)
        return session
    }

    /// The recording as the manager begins it (it has no session of its own here).
    private func record(_ session: LogiDeviceSession) {
        manager.temporarilyDivertAll()
        session.temporarilyDivertAll()
        settle(session)
    }

    private static let links: [(String, FakeLogiMouse.Link)] = [
        ("Bluetooth", .bluetooth),
        ("Unifying", .receiver(product: 0xC52B, slot: 1)),
        ("Bolt", .receiver(product: 0xC548, slot: 2)),
    ]

    /// The 2S's eight controls are read on every link, and Back and Forward can be diverted.
    func testTheControlsOfTheTwoSAreReadOnEveryLink() {
        for (name, link) in Self.links {
            let session = connect(.mxMaster2S(link))
            XCTAssertEqual(session.debugDiscoveredControls.map(\.cid), [0x50, 0x51, 0x52, 0x53, 0x56, 0xC3, 0xC4, 0xD7], name)
            XCTAssertEqual(session.debugDiscoveredControls.filter(\.isDivertable).map(\.cid), [0x52, 0x53, 0x56, 0xC3, 0xC4, 0xD7], name)
            session.teardown()
        }
    }

    /// While a button is recorded each press of the 2S reaches the recorder: over Bluetooth
    /// Back and Forward as ordinary mouse buttons (the event tap's), on a receiver over
    /// HID++ like the button behind the wheel.
    func testEveryPressOfARecordingIsHeard() {
        for (name, link) in Self.links {
            let mouse = FakeLogiMouse.mxMaster2S(link)
            let session = connect(mouse)
            record(session)
            var isBluetooth = false
            if case .bluetooth = link { isBluetooth = true }
            for (cid, ordinary, code) in [(UInt16(0x53), UInt16(3), UInt16(1006)), (0x56, 4, 1007)] {
                heard = []
                XCTAssertEqual(mouse.press(cid), isBluetooth ? .ordinary(ordinary) : .hidpp, "\(name) \(cid)")
                XCTAssertEqual(heard, isBluetooth ? [] : [code], "\(name) \(cid)")
                mouse.release()
            }
            heard = []
            XCTAssertEqual(mouse.press(0xC4), .hidpp, name)
            XCTAssertEqual(heard, [1001], "\(name): the button behind the wheel")
            mouse.release()
            manager.restoreDivertToBindings()
            session.restoreDivertToBindings()
            settle(session)
            XCTAssertEqual(mouse.diverted, [], "\(name): every button is given back")
            session.teardown()
        }
    }

    /// An MX Master 3 over Bluetooth declares a keyboard before the mouse. It was skipped as a
    /// keyboard: Scrollio showed a plain mouse, did not hear the button behind the wheel, and
    /// recorded the thumb button as the ⌘Tab it types (issue 14).
    func testAMouseThatDeclaresAKeyboardFirstIsAMouse() {
        let mouse = FakeLogiMouse.mxMaster3OverBluetooth()
        let session = connect(mouse)
        XCTAssertTrue(session.isHIDPPCandidate)
        wait("the panes know the mouse", seconds: 15) { !session.mouseDeviceStates().isEmpty }
        XCTAssertEqual(session.mouseDeviceStates().first.map { MouseArtworkModel.model(forDeviceName: $0.deviceName) }, .mxMaster3)
        record(session)
        for (cid, role) in [(UInt16(0xC4), LogiControlRole.modeShift), (0xC3, .gesture)] {
            heard = []
            XCTAssertEqual(mouse.press(cid), .hidpp)
            XCTAssertEqual(heard.compactMap { LogiCenter.shared.controlRole(forScrollioCode: $0) }, [role])
            mouse.release()
        }
        manager.restoreDivertToBindings()
        session.restoreDivertToBindings()
        settle(session)
        XCTAssertEqual(mouse.diverted, [], "every button is given back")
        session.teardown()
    }

    /// macOS refuses every request to a mouse that types too while the screen is locked. That
    /// is waited for, and a button that was to be given back meanwhile is given back when the
    /// session ends. A mouse that is only a mouse, and any other refusal, wait for nothing.
    func testWhatIsRefusedOnTheLockScreenIsMadeUpForAfterwards() {
        let access = manager.keyboardAccess
        let live = access.isWithheld
        defer { access.isWithheld = live; access.cancel() }
        let mouse = FakeLogiMouse.mxMaster3OverBluetooth()
        let session = connect(mouse)
        record(session)
        XCTAssertTrue(mouse.diverted.contains(0xC3))
        mouse.isWithheld = true
        access.isWithheld = { false }
        session.refreshReportingState()
        settle(session)
        XCTAssertTrue(access.isWaiting, "over by the time the answer came: this mouse was known")
        access.cancel()
        access.isWithheld = { true }
        manager.restoreDivertToBindings()
        session.restoreDivertToBindings()
        settle(session)
        XCTAssertTrue(access.isWaiting)
        XCTAssertTrue(mouse.diverted.contains(0xC3), "the mouse never heard of it")
        mouse.isWithheld = false
        session.teardown()
        settle(session)
        XCTAssertEqual(mouse.diverted, [], "given back at the end")
        access.cancel()

        let locked = FakeLogiMouse.mxMaster3OverBluetooth()
        locked.isWithheld = true
        let early = locked.connect(featureCache: TestDefaults.make(for: self))
        settle(early)
        XCTAssertTrue(access.isWaiting, "from the first look-up on")
        early.teardown()
        access.cancel()

        let plain = FakeLogiMouse.mxMaster2S(.bluetooth)
        let plainSession = connect(plain)
        plain.isWithheld = true
        plainSession.refreshReportingState()
        settle(plainSession)
        XCTAssertFalse(access.isWaiting, "a mouse that declares a mouse first")
        plainSession.teardown()
    }

    /// A renewal waits for a button that is down.
    func testAHeldButtonIsKnown() {
        let mouse = FakeLogiMouse.mxMaster3OverBluetooth()
        let session = connect(mouse)
        record(session)
        XCTAssertFalse(session.hasButtonDown)
        mouse.press(0xC3)
        XCTAssertTrue(session.hasButtonDown)
        mouse.release()
        XCTAssertFalse(session.hasButtonDown)
        manager.restoreDivertToBindings()
        session.teardown()
    }

    /// Only a keyboard is on the receiver: "Switch to Computer 2" from a key or the Shortcut
    /// Ring is a mouse's action, and it must not send the keyboard to the other computer.
    func testAMouseActionNeverReachesAKeyboard() {
        let keyboard = FakeLogiMouse.keyboard(product: 0xC548, slot: 1)
        let session = keyboard.connect(featureCache: TestDefaults.make(for: self))
        wait("looked at") { session.debugHandshakeComplete && !session.debugDiscoveryInFlight && !session.debugDiscoveredControls.isEmpty }
        settle(session)
        let before = keyboard.requests.count
        for name in ["logiHost2", "logiSmartShiftToggle", "logiDPICycleUp"] { session.executeLogiAction(name) }
        settle(session)
        XCTAssertEqual(keyboard.requests.count, before, "nothing is asked of it")
        session.teardown()

        let mouse = FakeLogiMouse.mxMaster2S(.receiver(product: 0xC548, slot: 1))
        mouse.features[0x1814] = 0x0B
        let mouseSession = connect(mouse)
        mouseSession.executeLogiAction("logiHost2")
        settle(mouseSession)
        XCTAssertTrue(mouse.requests.contains { $0.feature == 0x0B && $0.function == 1 }, "a mouse goes")
        mouseSession.teardown()
    }

    /// A mouse is paired into the slot a keyboard had: it was left alone as the keyboard until
    /// Scrollio started anew.
    func testAMouseInTheSlotOfAnUnpairedKeyboardIsAMouse() {
        let device = FakeLogiMouse.keyboard(product: 0xC548, slot: 1)
        let session = device.connect(featureCache: TestDefaults.make(for: self))
        wait("looked at") { session.debugHandshakeComplete && !session.debugDiscoveryInFlight && !session.debugDiscoveredControls.isEmpty }
        settle(session)
        XCTAssertFalse(session.debugReprogInitComplete, "a keyboard is left alone")

        device.isConnected = false
        device.receiverTellsItWasUnpaired()
        settle(session)
        let mouse = FakeLogiMouse.mxMaster2S(.receiver(product: 0xC548, slot: 1))
        device.features = mouse.features
        device.controls = mouse.controls
        device.isConnected = true
        device.receiverTellsOfTheLink()
        wait("the mouse is taken over") { session.debugReprogInitComplete }
        XCTAssertEqual(session.debugDiscoveredControls.count, 8)
        session.teardown()
    }

    /// A mouse's buttons are recorded before the Mouse and the Buttons pane name the mouse:
    /// the card follows once some twenty features were looked up, one after the other, and one
    /// lost answer holds that up for seconds. The line about Logi Options+ waited for the
    /// card, so it was missing while the button behind the wheel was "detected" already.
    func testAButtonIsHeardBeforeThePanesNameTheMouse() {
        let mouse = FakeLogiMouse.mxMaster2S(.bluetooth)
        mouse.features[0x2201] = 0x12  // pointer speed: the card needs a mouse with one such setting
        mouse.lostLookUps = [0x19B0: 1]  // the first of the optional look-ups
        let session = connect(mouse)
        record(session)
        XCTAssertEqual(mouse.press(0xC4), .hidpp)
        XCTAssertEqual(heard, [1001], "the button behind the wheel is heard")
        XCTAssertEqual(session.mouseDeviceStates().count, 0, "the panes know no mouse yet")
        mouse.release()
        wait("the lost look-up is asked again and the panes know the mouse", seconds: 15) {
            !session.mouseDeviceStates().isEmpty
        }
        session.teardown()
    }

    /// Another app had Back and Forward diverted before the recording: Scrollio gives them
    /// back first, so they arrive as ordinary buttons; diverted again right after (its agent
    /// runs), the press comes over HID++ and is heard all the same.
    func testABackButtonHeldByAnotherAppIsHeard() {
        let mouse = FakeLogiMouse.mxMaster2S(.bluetooth)
        mouse.diverted = [0x53, 0x56]
        let session = connect(mouse)
        XCTAssertEqual(mouse.diverted, [0x53, 0x56], "nothing is set: another app's divert is left alone")
        record(session)
        XCTAssertEqual(mouse.press(0x53), .ordinary(3))
        mouse.diverted = [0x53, 0x56]
        XCTAssertEqual(mouse.press(0x53), .hidpp)
        XCTAssertEqual(heard, [1006])
        session.teardown()
    }

    /// GetControlInfo for Back gets lost twice on a receiver: Back is not among the controls
    /// and is not diverted, so it stays an ordinary button, which the event tap records.
    func testABackButtonWhoseDescriptionIsLostStaysAnOrdinaryButton() {
        let mouse = FakeLogiMouse.mxMaster2S(.receiver(product: 0xC52B, slot: 1))
        mouse.silent = [0x53]
        let session = connect(mouse)
        XCTAssertFalse(session.debugDiscoveredControls.contains { $0.cid == 0x53 })
        record(session)
        XCTAssertEqual(mouse.press(0x53), .ordinary(3))
        XCTAssertEqual(mouse.press(0x56), .hidpp)
        session.teardown()
    }

    /// The bug found on the way: over Bluetooth a Back button is set under its standard
    /// number. A divert left on the mouse for another app was never taken back for it, so
    /// the press came over HID++, where only bindings of the Logitech code count: the button
    /// was dead although it had an action. The same on a receiver for a button that was set
    /// over Bluetooth.
    func testABackButtonThatIsSetIsTakenBackFromAnotherApp() {
        for (name, link) in Self.links {
            let mouse = FakeLogiMouse.mxMaster2S(link)
            mouse.diverted = [0x53, 0x56]
            LogiCenter.shared.setUsage(source: .standardButtons, codes: [3])
            settle()
            let session = connect(mouse)
            XCTAssertEqual(mouse.diverted, [0x56], "\(name): Back is set in Scrollio, Forward is not")
            XCTAssertEqual(mouse.press(0x53), .ordinary(3), name)
            XCTAssertEqual(mouse.writes.map(\.cid), [0x53], "\(name): one write, for the one button")
            // A later pass writes nothing: what is known about the button is older than that write.
            session.applyUsage([3])
            settle(session)
            XCTAssertEqual(mouse.writes.count, 1, name)
            session.teardown()
        }
    }

    /// A button Scrollio diverts itself (Back is set as the Logitech button too, on a
    /// receiver) is not given back for its standard number.
    func testABackButtonScrollioDivertsIsNotGivenBack() {
        let state = [LogiDeviceSession.QueriedControlState(cid: 0x53, reportingFlags: 0x01, reportingQueried: true)]
        func held(_ codes: Set<UInt16>, targets: Set<UInt16> = [], ledger: LogiDivertLedger = LogiDivertLedger()) -> Set<UInt16> {
            return LogiDeviceSession.standardButtonsHeldElsewhere(
                aggregateScrollioCodes: codes, targets: targets, controls: state, ledger: ledger
            )
        }
        XCTAssertEqual(held([3]), [0x53])
        XCTAssertEqual(held([4]), [])
        XCTAssertEqual(held([1006]), [], "the Logitech code has a path of its own")
        XCTAssertEqual(held([3, 1006], targets: [0x53]), [])
        var ledger = LogiDivertLedger()
        ledger.diverted = [0x53]
        XCTAssertEqual(held([3], ledger: ledger), [], "Scrollio's own divert")
        ledger = LogiDivertLedger()
        ledger.noteWrite(cid: 0x53, divert: false)
        XCTAssertEqual(held([3], ledger: ledger), [], "given back since the mouse was asked")
    }

    /// Which buttons the bootstrap names: set under a standard number, with an action, or a
    /// key to hold.
    func testTheStandardButtonsThatAreSet() {
        func binding(_ code: UInt16, _ action: String, type: EventType = .mouse) -> ButtonBinding {
            return ButtonBinding(
                triggerEvent: RecordedEvent(type: type, code: code, modifiers: 0, deviceFilter: nil),
                systemShortcutName: action, isEnabled: !action.isEmpty
            )
        }
        XCTAssertEqual(LogiUsageBootstrap.standardButtonCodes(
            bindings: [binding(3, "missionControl"), binding(4, ""), binding(5, "copy"), binding(1006, "copy"), binding(2, "copy", type: .keyboard)],
            holdKeys: [ScrollHotkey(type: .mouse, code: 2), ScrollHotkey(type: .keyboard, code: 4), ScrollHotkey(type: .mouse, code: 1007)]
        ), [2, 3])
    }

    /// The same from the settings on: an action for Back in Buttons takes it back from
    /// another app, one that only an app has takes its button while that app is in front,
    /// and a key of Scrolling › While you hold a key counts too, also an app's own.
    func testTheSettingsTakeAHeldButtonBack() {
        let savedBindings = Options.shared.buttons.binding
        let savedApplications = Options.shared.application.applications
        let savedSlow = Options.shared.scroll.slow
        let savedZoom = Options.shared.scroll.zoom
        defer {
            Options.shared.buttons.binding = savedBindings
            Options.shared.application.applications = savedApplications
            Options.shared.scroll.slow = savedSlow
            Options.shared.scroll.zoom = savedZoom
            ButtonUtils.shared.invalidateCache()
            LogiUsageBootstrap.refreshButtonUsage(front: nil)
        }
        func binding(_ code: UInt16) -> ButtonBinding {
            return ButtonBinding(
                triggerEvent: RecordedEvent(type: .mouse, code: code, modifiers: 0, deviceFilter: nil), systemShortcutName: "copy"
            )
        }
        func set() -> Set<UInt16> {
            return Set((2...4).filter { LogiCenter.shared.usages(of: $0).contains(.standardButtons) })
        }
        let figma = Application(path: "/Applications/Figma.app")
        figma.setOwnButtonBindings([binding(4)])
        Options.shared.buttons.binding = [binding(3)]
        Options.shared.scroll.slow = nil
        Options.shared.scroll.zoom = nil
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [figma], matchKey: "path")
        LogiUsageBootstrap.refreshButtonUsage(front: nil)
        XCTAssertEqual(set(), [3])
        settle()

        let mouse = FakeLogiMouse.mxMaster2S(.bluetooth)
        mouse.diverted = [0x53, 0x56]
        let session = connect(mouse)
        XCTAssertEqual(mouse.diverted, [0x56], "Back has an action, Forward has none here")
        XCTAssertEqual(mouse.press(0x53), .ordinary(3))
        session.teardown()

        LogiUsageBootstrap.refreshButtonUsage(front: ShortcutRingChoice.FrontApp(bundlePath: figma.path))
        XCTAssertEqual(set(), [3, 4], "Forward has an action in Figma")
        LogiUsageBootstrap.refreshButtonUsage(front: nil)
        XCTAssertEqual(set(), [3])

        Options.shared.scroll.slow = ScrollHotkey(type: .mouse, code: 2)
        LogiUsageBootstrap.refreshButtonUsage(front: nil)
        XCTAssertEqual(set(), [2, 3])
        Options.shared.scroll.slow = nil
        // Zoom, which has no key until one is recorded, as the others.
        Options.shared.scroll.zoom = ScrollHotkey(type: .mouse, code: 2)
        LogiUsageBootstrap.refreshButtonUsage(front: nil)
        XCTAssertEqual(set(), [2, 3])
        Options.shared.scroll.zoom = nil
        figma.scroll.block = ScrollHotkey(type: .mouse, code: 4)
        figma.inherit = true
        LogiUsageBootstrap.refreshButtonUsage(front: nil)
        XCTAssertEqual(set(), [3], "Figma scrolls as Scrolling says")
        figma.inherit = false
        LogiUsageBootstrap.refreshButtonUsage(front: nil)
        XCTAssertEqual(set(), [3, 4])
    }

    /// The two lines a report of a missing button is settled from.
    func testTheLinesOfTheLog() {
        var controls = FakeLogiMouse.mxMaster2S(.bluetooth).controls.map {
            LogiDeviceSession.ControlInfo(
                cid: $0.cid, taskId: $0.task, flags: UInt16($0.flags), isDivertable: $0.flags & 0x20 != 0, reportingQueried: true
            )
        }
        controls[3].reportingFlags = 0x01
        controls[4].targetCID = 0x00C3
        controls[6].reportingQueried = false
        func report(_ transport: LogiTransportIdentity, _ link: String) -> LogiButtonsReport {
            return LogiButtonsReport(link: link, transport: transport, controls: controls, reported: 9, featureIndex: 0x0A)
        }
        XCTAssertEqual(
            report(.bleDirect, "over Bluetooth").line,
            "Buttons over Bluetooth: 8 of 9 read, buttons feature at index 0x0A; come from the mouse itself when Scrollio asks: "
                + "0x00C3 Gesture, 0x00C4 Smart Shift, 0x00D7 Virtual Gesture; arrive as ordinary buttons: 0x0052 Middle, 0x0053 Back, "
                + "0x0056 Forward; cannot be asked for: 0x0050 Left, 0x0051 Right; found diverted: 0x0053 Back; "
                + "found remapped: 0x0056 Forward to 0x00C3 Gesture; state not read: 0x00C4 Smart Shift"
        )
        let receiver = report(.receiver, "through a Unifying Receiver")
        XCTAssertEqual(receiver.ordinary, [])
        XCTAssertEqual(
            LogiButtonsReport.recordingLine(asked: [0x53, 0x56], report: receiver),
            "Recording a button through a Unifying Receiver: asked the mouse for 0x0053 Back, 0x0056 Forward"
        )
        XCTAssertTrue(LogiButtonsReport.recordingLine(asked: nil, report: receiver).contains("was not asked"))
    }

    /// A mouse that nobody else uses gets no write for a standard button that is set.
    func testAFreeMouseGetsNoWriteForAStandardButton() {
        for (name, link) in Self.links {
            let mouse = FakeLogiMouse.mxMaster2S(link)
            LogiCenter.shared.setUsage(source: .standardButtons, codes: [2, 3, 4])
            settle()
            let session = connect(mouse)
            XCTAssertEqual(mouse.writes.count, 0, name)
            session.teardown()
        }
    }
}
