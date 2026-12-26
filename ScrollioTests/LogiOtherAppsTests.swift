//
//  LogiOtherAppsTests.swift
//  ScrollioTests
//
//  Logitech's own apps (Logi Options+, Logitech Options, G HUB): which processes count as
//  them, how the watch follows them (NSWorkspace's list of running applications, the end of
//  an agent, a second look, a look when a pane appears, the log line at the start and once
//  per change), that it reads nothing under XCTest unless a test hands it its seams, and
//  the line under the card of the Mouse and the Buttons pane.
//  No real app is started or quit, and no mouse is touched: the processes are fixtures.
//

import XCTest
@testable import Scrollio_Debug

final class LogiOtherAppsTests: XCTestCase {

    // MARK: - Fixtures

    /// A watch on fixtures: the processes `programs` returns, NSWorkspace's list of running
    /// applications changed by hand (`listChanged`), a center of its own for the app, exits
    /// followed by hand, log lines collected.
    private final class Rig {
        var programs: [LogiRunningProgram] = []
        var reads = 0
        var lines: [String] = []
        var posts = 0
        var exitHandlers: [pid_t: () -> Void] = [:]
        var cancelled: [pid_t] = []
        /// What the watch hears when the list of running applications changes; nil while
        /// it does not follow the list.
        var listChanged: (() -> Void)?
        var listFollowed = 0
        let app = NotificationCenter()
        private var token: NSObjectProtocol?
        private(set) var watch: LogiOtherAppWatch!

        init(recheckDelay: TimeInterval? = nil) {
            let seams = LogiOtherAppWatch.Seams(
                readPrograms: { [weak self] in
                    guard let self else { return [] }
                    self.reads += 1
                    return self.programs
                },
                followRunningApplications: { [weak self] onChange in
                    guard let self else { return nil }
                    self.listFollowed += 1
                    self.listChanged = onChange
                    return { [weak self] in self?.listChanged = nil }
                },
                appCenter: app,
                watchExit: { [weak self] pid, onExit in
                    self?.exitHandlers[pid] = onExit
                    return { [weak self] in self?.cancelled.append(pid) }
                },
                note: { [weak self] in self?.lines.append($0) },
                recheckDelay: recheckDelay
            )
            watch = LogiOtherAppWatch(seams: seams)
            token = app.addObserver(forName: LogiOtherAppWatch.changedNotification, object: nil, queue: nil) { [weak self] _ in
                self?.posts += 1
            }
        }

        deinit {
            if let token { app.removeObserver(token) }
        }
    }

    /// The rig of the running test: kept until its end (the watch's seams only point at it).
    private var current: Rig?

    private func makeRig(recheckDelay: TimeInterval? = nil) -> Rig {
        let rig = Rig(recheckDelay: recheckDelay)
        current = rig
        return rig
    }

    override func tearDown() {
        current?.watch.stop()
        current = nil
        super.tearDown()
    }

    /// Runs what the main queue holds now (a look queued for the end of the turn).
    private func finishThisTurn() {
        let done = expectation(description: "the main queue's turn")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 5)
    }

    private static let noneLine = "Watching for other Logitech apps: none running"

    private static let optionsPlusAgent = LogiRunningProgram(processIdentifier: 501, executableName: "logioptionsplus_agent")
    private static let optionsPlusApp = LogiRunningProgram(processIdentifier: 502, bundleIdentifier: "com.logi.optionsplus")
    private static let gHubAgent = LogiRunningProgram(processIdentifier: 601, bundleIdentifier: "com.logi.ghub.agent")
    private static let safari = LogiRunningProgram(processIdentifier: 700, bundleIdentifier: "com.apple.Safari")

    // MARK: - Which processes count

    func testTheAppsAndAgentsOfOptionsPlusOptionsAndGHubAreKnownByTheirBundleIdentifiers() {
        let expected: [String: LogiOtherApp] = [
            "com.logi.optionsplus": .optionsPlus,
            "com.logi.cp-dev-mgr": .optionsPlus,
            "com.logi.optionsplus.driverhost": .optionsPlus,
            "com.logitech.Logi-Options": .options,
            "com.logitech.manager.daemon": .options,
            "com.logi.ghub": .gHub,
            "com.logi.ghub.agent": .gHub,
        ]
        XCTAssertEqual(LogiOtherApp.bundleIdentifiers, expected, "one place, these identifiers")
        for (identifier, app) in expected {
            XCTAssertEqual(LogiOtherApp(bundleIdentifier: identifier), app, identifier)
        }
        XCTAssertEqual(LogiOtherApp.optionsPlus.name, "Logi Options+")
        XCTAssertEqual(LogiOtherApp.options.name, "Logitech Options")
        XCTAssertEqual(LogiOtherApp.gHub.name, "Logitech G HUB")
    }

    func testUpdatersHelpersScrollioAndOtherAppsDoNotCount() {
        for identifier in ["com.logi.optionsplus.updater", "com.logi.ghub.updater", "com.logitech.FirmwareUpdateTool",
                           "com.logi.pluginservice", "com.logi.optionsplus.extra", "com.apple.Safari",
                           "com.nikklemenc.Scrollio", "com.nikklemenc.Scrollio.debug", "com.caldis.Mos", ""] {
            XCTAssertNil(LogiOtherApp(bundleIdentifier: identifier), identifier)
        }
        for name in ["logioptionsplus", "logioptionsplus_updater", "lghub", "Safari", "Scrollio Debug", "", "logi"] {
            XCTAssertNil(LogiOtherApp(executableName: name), name)
        }
    }

    /// An agent that launchd started may not be among NSWorkspace's apps: its executable's
    /// name counts too, whole or cut to the kernel's short name (16 characters).
    func testAnAgentIsKnownByItsExecutableNameAlsoCutToTheKernelsShortName() {
        XCTAssertEqual(LogiOtherApp(executableName: "logioptionsplus_agent"), .optionsPlus)
        XCTAssertEqual(LogiOtherApp(executableName: "LogiMgrDaemon"), .options)
        XCTAssertEqual(LogiOtherApp(executableName: "lghub_agent"), .gHub)
        XCTAssertEqual(LogiOtherApp.shortNameLength, 16)
        XCTAssertEqual(LogiOtherApp(executableName: String("logioptionsplus_agent".prefix(16))), .optionsPlus)
        XCTAssertNil(LogiOtherApp(executableName: String("logioptionsplus_agent".prefix(15))), "only the kernel's cut")
    }

    func testEachAppIsNamedOnceInAFixedOrder() {
        let programs = [Self.gHubAgent, Self.safari, Self.optionsPlusApp, Self.optionsPlusAgent]
        XCTAssertEqual(LogiOtherApp.apps(among: programs), [.optionsPlus, .gHub])
        XCTAssertEqual(LogiOtherApp.apps(among: [Self.safari]), [])
        XCTAssertEqual(LogiOtherApp.apps(among: []), [])
    }

    // MARK: - The watch

    func testTheStartReadsOnceAndSaysWhatRunsInOneLogLine() {
        let rig = makeRig()
        rig.programs = [Self.optionsPlusAgent, Self.safari]
        XCTAssertEqual(rig.watch.running, [], "nothing before the start")
        rig.watch.start()
        XCTAssertTrue(rig.watch.isWatching)
        XCTAssertEqual(rig.reads, 1)
        XCTAssertEqual(rig.watch.running, [.optionsPlus])
        XCTAssertEqual(rig.posts, 1)
        XCTAssertEqual(rig.lines, [
            "Other Logitech app running: Logi Options+ (logioptionsplus_agent). "
                + "It takes the same buttons and settings: they may not work as set in Scrollio",
        ])
        // A second start does nothing.
        rig.watch.start()
        XCTAssertEqual(rig.reads, 1)
    }

    /// The log says that the watch started also when it found nothing (QA can see it run).
    func testNothingRunningAtTheStartIsNoNewsButOneLine() {
        let rig = makeRig()
        rig.programs = [Self.safari]
        rig.watch.start()
        XCTAssertEqual(rig.watch.running, [])
        XCTAssertEqual(rig.posts, 0, "nothing changed for the panes")
        XCTAssertEqual(rig.lines, [Self.noneLine])
        XCTAssertEqual(LogiOtherAppWatch.noneAtTheStartLine, Self.noneLine)
    }

    func testAnAppThatKeepsRunningIsNeitherLoggedNorPostedAgain() {
        let rig = makeRig()
        rig.programs = [Self.optionsPlusAgent]
        rig.watch.start()
        // Its window opens and closes while the agent runs: still the one app.
        rig.programs = [Self.optionsPlusAgent, Self.optionsPlusApp]
        rig.watch.refresh()
        rig.programs = [Self.optionsPlusAgent]
        rig.watch.refresh()
        XCTAssertEqual(rig.reads, 3)
        XCTAssertEqual(rig.posts, 1)
        XCTAssertEqual(rig.lines.count, 1)
    }

    /// The regression of the first VM run (macOS 26.6): Logi Options+ and G HUB (stand-ins
    /// with their bundle identifiers, `LSUIElement` as the real apps' agents) were started
    /// while Scrollio ran, and nothing noticed them: NSWorkspace posts no launch or quit
    /// notification for an app without a Dock icon, and the watch listened to those only.
    /// What every app changes is NSWorkspace's list of running applications: the watch
    /// follows the list, and finds what started or quit with no notification at all.
    func testAnAppWithoutADockIconThatStartsOrQuitsIsFoundThroughTheListOfRunningApplications() {
        let rig = makeRig()
        rig.watch.start()
        XCTAssertEqual(rig.listFollowed, 1, "the list is followed from the start")
        XCTAssertEqual(rig.lines, [Self.noneLine])

        rig.programs = [Self.gHubAgent, Self.optionsPlusApp]
        let reads = rig.reads
        rig.listChanged?()
        rig.listChanged?()
        rig.listChanged?()
        XCTAssertEqual(rig.reads, reads, "the look waits for the end of the turn")
        finishThisTurn()
        XCTAssertEqual(rig.reads, reads + 1, "three changes in one turn: one look")
        XCTAssertEqual(rig.watch.running, [.optionsPlus, .gHub])
        XCTAssertEqual(rig.lines.last, "Other Logitech apps running: Logi Options+ (com.logi.optionsplus); "
            + "Logitech G HUB (com.logi.ghub.agent). It takes the same buttons and settings: they may not work as set in Scrollio")

        rig.programs = [Self.gHubAgent]
        rig.listChanged?()
        finishThisTurn()
        XCTAssertEqual(rig.watch.running, [.gHub])
        rig.programs = []
        rig.listChanged?()
        finishThisTurn()
        XCTAssertEqual(rig.watch.running, [])
        XCTAssertEqual(rig.lines.last, "No other Logitech app runs any more")
        XCTAssertEqual(rig.posts, 3)
        XCTAssertEqual(rig.lines.count, 4, "the start's line, then one per change")
        XCTAssertEqual(rig.reads, reads + 3)
    }

    /// A look the list asked for that is still queued when the watch stops reads nothing.
    func testAStopDropsALookTheListAskedFor() {
        let rig = makeRig()
        rig.watch.start()
        let reads = rig.reads
        rig.listChanged?()
        rig.watch.stop()
        finishThisTurn()
        XCTAssertEqual(rig.reads, reads)
        XCTAssertNil(rig.listChanged, "the list is no longer followed")
    }

    /// Settings opening (Scrollio becomes active), a Logitech device coming or going and a
    /// button found taken over are moments to look again.
    func testScrolliosOwnMomentsLookAgain() {
        let rig = makeRig()
        rig.watch.start()
        for name in [NSApplication.didBecomeActiveNotification, LogiCenter.sessionChanged, LogiCenter.conflictChanged] {
            let before = rig.reads
            rig.app.post(name: name, object: nil)
            XCTAssertEqual(rig.reads, before + 1, name.rawValue)
        }
        // Other notifications are not.
        let before = rig.reads
        rig.app.post(name: LogiCenter.mouseStateChanged, object: nil)
        rig.app.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
        XCTAssertEqual(rig.reads, before)
    }

    /// An agent launchd started tells NSWorkspace nothing when it ends: its end is followed
    /// on its process, and it no longer counts even while the kernel still lists it.
    func testTheEndOfAProcessFoundHereIsFollowed() throws {
        let rig = makeRig()
        rig.programs = [Self.optionsPlusAgent, Self.safari]
        rig.watch.start()
        XCTAssertEqual(rig.watch.followedProcesses, [501], "only the Logitech ones")

        let ended = try XCTUnwrap(rig.exitHandlers[501])
        ended()
        XCTAssertEqual(rig.watch.running, [])
        XCTAssertEqual(rig.cancelled, [501])
        XCTAssertEqual(rig.watch.followedProcesses, [])
        XCTAssertEqual(rig.lines.last, "No other Logitech app runs any more")

        // launchd starts it again under another number: found at the next look.
        rig.programs = [LogiRunningProgram(processIdentifier: 777, executableName: "logioptionsplus_agent")]
        rig.app.post(name: LogiCenter.sessionChanged, object: nil)
        XCTAssertEqual(rig.watch.running, [.optionsPlus])
        XCTAssertEqual(rig.watch.followedProcesses, [777])
    }

    func testAProcessThatIsGoneIsNoLongerFollowed() {
        let rig = makeRig()
        rig.programs = [Self.optionsPlusAgent, Self.optionsPlusApp]
        rig.watch.start()
        XCTAssertEqual(rig.watch.followedProcesses, [501, 502])
        rig.programs = [Self.optionsPlusAgent]
        rig.watch.refresh()
        XCTAssertEqual(rig.watch.followedProcesses, [501])
        XCTAssertEqual(rig.cancelled, [502])
    }

    func testStopForgetsWhatRanListensToNothingAndFollowsNoProcess() {
        let rig = makeRig()
        rig.programs = [Self.optionsPlusAgent]
        rig.watch.start()
        let lines = rig.lines.count
        rig.watch.stop()
        XCTAssertFalse(rig.watch.isWatching)
        XCTAssertEqual(rig.watch.running, [], "nothing counts while Scrollio's Logitech part is stopped")
        XCTAssertEqual(rig.posts, 2, "the panes hear that the line goes")
        XCTAssertEqual(rig.lines.count, lines, "no log line: the other app did not change")
        XCTAssertEqual(rig.cancelled, [501])
        XCTAssertEqual(rig.watch.followedProcesses, [])

        let reads = rig.reads
        XCTAssertNil(rig.listChanged, "the list of running applications is no longer followed")
        rig.app.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        rig.watch.refresh()
        XCTAssertEqual(rig.reads, reads, "nothing is read while stopped")
        rig.watch.stop()
        XCTAssertEqual(rig.posts, 2)

        // A new start reads again and says so again.
        rig.watch.start()
        XCTAssertEqual(rig.watch.running, [.optionsPlus])
        XCTAssertEqual(rig.lines.count, lines + 1)
    }

    /// An agent that launchd starts just after Scrollio is found by a second look.
    func testASecondLookFollowsTheStart() {
        let rig = makeRig(recheckDelay: 0.05)
        rig.watch.start()
        XCTAssertEqual(rig.watch.running, [])
        rig.programs = [Self.optionsPlusAgent]
        let found = expectation(forNotification: LogiOtherAppWatch.changedNotification, object: nil, notificationCenter: rig.app)
        wait(for: [found], timeout: 5)
        XCTAssertEqual(rig.watch.running, [.optionsPlus])
        XCTAssertEqual(rig.reads, 2)
    }

    func testAStopCancelsTheSecondLook() {
        let rig = makeRig(recheckDelay: 0.05)
        rig.watch.start()
        rig.watch.stop()
        let later = expectation(description: "after the second look's time")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { later.fulfill() }
        wait(for: [later], timeout: 5)
        XCTAssertEqual(rig.reads, 1)
    }

    /// Under XCTest the app's watch reads nothing, listens to no workspace, follows no
    /// process and takes no second look, whatever a test forgets.
    func testUnderXCTestTheAppsWatchReadsNothing() {
        let seams = LogiOtherAppWatch.Seams.app
        XCTAssertEqual(seams.readPrograms(), [])
        XCTAssertNil(seams.followRunningApplications({}))
        XCTAssertNil(seams.recheckDelay)
        XCTAssertNil(seams.watchExit(getpid(), {}))
        XCTAssertFalse(LogiOtherAppWatch.shared.isWatching, "LogiCenter is not started in the test host")
        XCTAssertEqual(LogiCenter.shared.otherLogitechAppNames(), [])
    }

    func testLogiCenterNamesTheAppsTheWatchFound() {
        let rig = makeRig()
        let center = LogiCenter(manager: LogiSessionManager(), registry: UsageRegistry(sessionProvider: { [] }), otherApps: rig.watch)
        XCTAssertEqual(center.otherLogitechAppNames(), [])
        rig.programs = [Self.gHubAgent, Self.optionsPlusAgent]
        rig.watch.start()
        XCTAssertEqual(center.otherLogitechAppNames(), ["Logi Options+", "Logitech G HUB"])
        XCTAssertEqual(LogiCenter.otherAppsChanged, LogiOtherAppWatch.changedNotification)

        // A pane appears and asks for a look: an agent that told nobody has quit.
        rig.programs = [Self.optionsPlusAgent]
        let reads = rig.reads
        center.lookForOtherLogitechApps()
        XCTAssertEqual(rig.reads, reads + 1)
        XCTAssertEqual(center.otherLogitechAppNames(), ["Logi Options+"])
        rig.watch.stop()
        center.lookForOtherLogitechApps()
        XCTAssertEqual(rig.reads, reads + 1, "nothing is read while the Logitech part is stopped")
    }

    /// The live seams follow NSWorkspace's list by key-value observing: a change of the
    /// observed property reaches the closure on the main thread, also one made on another
    /// thread, and nothing after the stop. (A stand-in object: no app is started.)
    func testTheListIsFollowedByKeyValueObserving() {
        final class List: NSObject {
            @objc dynamic var runningApplications: [String] = []
        }
        let list = List()
        var heard = 0
        var offMain = 0
        let stop = LogiOtherAppWatch.follow(list, \.runningApplications) {
            if !Thread.isMainThread { offMain += 1 }
            heard += 1
        }
        list.runningApplications = ["com.logi.ghub"]
        XCTAssertEqual(heard, 1, "a change on the main thread is heard at once")

        let changed = expectation(description: "changed on another thread")
        DispatchQueue.global().async {
            list.runningApplications = []
            changed.fulfill()
        }
        wait(for: [changed], timeout: 5)
        finishThisTurn()
        XCTAssertEqual(heard, 2)
        XCTAssertEqual(offMain, 0, "always on the main thread")

        stop()
        list.runningApplications = ["com.logi.optionsplus"]
        XCTAssertEqual(heard, 2, "nothing after the stop")
    }

    /// In the app the watch follows NSWorkspace's own list (following it changes nothing on
    /// the Mac; it is stopped at once).
    func testTheLiveSeamsFollowTheWorkspacesList() throws {
        let stop = try XCTUnwrap(LogiOtherAppWatch.Seams.live.followRunningApplications({}))
        stop()
        XCTAssertEqual(LogiOtherAppWatch.Seams.live.recheckDelay, LogiOtherAppWatch.defaultRecheckDelay)
    }

    /// The live reader of the process list: it reads the user's own processes by name (the
    /// test host finds itself), and the live list never holds Scrollio. Reading changes
    /// nothing on the Mac.
    /// A running application answers for its process identifier slowly (the main thread
    /// waited 10 ms and more for all of them at every app that started or quit): only
    /// Logitech's own apps are asked.
    func testOnlyLogitechsAppsAreAskedForTheirProcess() {
        let running: [(identifier: String?, process: pid_t)] = [
            ("com.apple.finder", 11), (nil, 12), ("com.logi.cp-dev-mgr", 13), ("com.nikklemenc.Scrollio", 14),
        ]
        var asked: [pid_t] = []
        let programs = LogiOtherAppWatch.applications(
            among: running, identifier: { $0.identifier }, process: { asked.append($0.process); return $0.process }
        )
        XCTAssertEqual(programs.map(\.processIdentifier), [13])
        XCTAssertEqual(programs.compactMap(\.app), [.optionsPlus])
        XCTAssertEqual(asked, [13])
    }

    func testTheProcessListReadsTheUsersOwnProcessesByName() {
        let own = getpid()
        let name = ProcessInfo.processInfo.processName
        let found = LogiOtherAppWatch.userProcesses { $0 == name }
        XCTAssertTrue(found.contains { $0.processIdentifier == own && $0.executableName == name }, "\(name) finds itself")
        XCTAssertTrue(LogiOtherAppWatch.userProcesses { _ in false }.isEmpty)
        XCTAssertFalse(LogiOtherAppWatch.livePrograms().contains { $0.processIdentifier == own })
        XCTAssertTrue(LogiOtherAppWatch.livePrograms().allSatisfy { $0.app != nil }, "only Logitech's apps are kept")
    }
}

// MARK: - The line under the card

final class OtherLogitechAppsLineTests: XCTestCase {

    private var savedMouse = LogiMouseSettings.default
    private var savedWheel = LogiWheelSettings.default
    private var savedBindings: [ButtonBinding] = []
    private var running: [String] = []
    private var devices: [LogiMouseDeviceState] = []
    private var deviceName: String?
    /// macOS lists a Logitech mouse, whether or not it answered.
    private var logitechMouseIsListed = false
    private var inputMonitoringIsOff = false
    /// How often a pane asked for a fresh look, and what that look finds (nil: no change).
    private var looks = 0
    private var foundOnLook: [String]?
    /// The macOS pointer settings (its closures point at it: kept for the test).
    private var mac = FakeMacPointer()

    override func setUp() {
        super.setUp()
        savedMouse = Options.shared.logiMouse
        savedWheel = Options.shared.logiWheel
        savedBindings = Options.shared.buttons.binding
        Options.shared.logiMouse = .default
        Options.shared.logiWheel = .default
        Options.shared.buttons.binding = []
        running = []
        devices = []
        deviceName = nil
        logitechMouseIsListed = false
        inputMonitoringIsOff = false
        looks = 0
        foundOnLook = nil
        mac = FakeMacPointer()
    }

    /// The watch's look as a pane asks for it: what it finds is posted, as the watch does.
    private func lookAgain() {
        looks += 1
        guard let found = foundOnLook, found != running else { return }
        running = found
        NotificationCenter.default.post(name: LogiCenter.otherAppsChanged, object: nil)
    }

    override func tearDown() {
        Options.shared.logiMouse = savedMouse
        Options.shared.logiWheel = savedWheel
        Options.shared.buttons.binding = savedBindings
        super.tearDown()
    }

    private func mousePane() -> MousePreferencesViewController {
        let controller = MousePreferencesViewController()
        controller.deviceSource = MouseDeviceSource(
            deviceStates: { [unowned self] in self.devices },
            refresh: {},
            otherApps: { [unowned self] in self.running },
            lookForOtherApps: { [unowned self] in self.lookAgain() },
            hasLogitechMouse: { [unowned self] in self.logitechMouseIsListed },
            inputMonitoringIsOff: { [unowned self] in self.inputMonitoringIsOff }
        )
        controller.pointerSettings = mac.settings
        controller.readbackSettleTime = 0
        _ = controller.view
        controller.reloadDevices()
        return controller
    }

    private func buttonsPane() -> PreferencesButtonsViewController {
        let pane = PreferencesButtonsViewController()
        pane.deviceSource = ButtonsDeviceSource(
            captureStatus: { _ in .normal },
            deviceName: { [unowned self] in self.deviceName },
            isBusy: { false },
            refresh: {},
            warnBluetoothButton: { _ in },
            otherApps: { [unowned self] in self.running },
            lookForOtherApps: { [unowned self] in self.lookAgain() },
            hasLogitechMouse: { [unowned self] in self.logitechMouseIsListed },
            inputMonitoringIsOff: { [unowned self] in self.inputMonitoringIsOff }
        )
        pane.scrollHoldKeys = { [] }
        pane.holdKeysThatCatch = { [] }
        pane.startRecording = { _ in }
        pane.stopRecording = {}
        pane.presentOpenTarget = { _, _, _ in }
        pane.openActionMenu = { _ in }
        pane.presentPlaceMenu = { _, _ in }
        pane.showPane = { _ in }
        pane.paneUndoManager = UndoManager()
        _ = pane.view
        return pane
    }

    private func shown(in content: NSStackView) -> [NSView] {
        return content.arrangedSubviews.filter { !$0.isHidden }
    }

    // MARK: - The sentence

    func testTheSentenceNamesOneAppOrSeveral() {
        XCTAssertNil(OtherLogitechApps.sentence(names: []))
        XCTAssertEqual(
            OtherLogitechApps.sentence(names: ["Logi Options+"]),
            "Logi Options+ keeps running after you quit it, so a Logitech mouse may not work as set. "
                + "Turn it off in System Settings › General › Login Items & Extensions, then restart your Mac."
        )
        XCTAssertEqual(
            OtherLogitechApps.sentence(names: ["Logi Options+", "Logitech G HUB"], locale: Locale(identifier: "en_US")),
            "Logi Options+ and Logitech G HUB keep running after you quit them, so a Logitech mouse may not work as set. "
                + "Turn them off in System Settings › General › Login Items & Extensions, then restart your Mac."
        )
    }

    /// Two lines under the card at most, whichever of the apps it is.
    func testTheLineOfOneAppTakesTwoLines() {
        let one = NSTextField(labelWithString: "Xg")
        one.font = PreferencesGroupedForm.explanationFont
        let line = OtherLogitechAppsLine(width: PreferencesButtonsViewController.boxWidth)
        for app in LogiOtherApp.allCases {
            line.show(names: [app.name])
            XCTAssertLessThan(line.label.fittingSize.height, 2.5 * one.fittingSize.height, app.name)
        }
    }

    func testTheRecordersHintNamesTheApps() {
        XCTAssertNil(OtherLogitechApps.recorderHint(names: []))
        XCTAssertEqual(OtherLogitechApps.recorderHint(names: ["Logi Options+"]),
                       "Nothing happens? Logi Options+ may be taking this button in the background.")
        XCTAssertEqual(
            OtherLogitechApps.recorderHint(names: ["Logi Options+", "Logitech G HUB"], locale: Locale(identifier: "en_US")),
            "Nothing happens? Logi Options+ and Logitech G HUB may be taking this button in the background."
        )
    }

    func testWithoutALogitechMouseTheLineNamesNothing() {
        XCTAssertEqual(OtherLogitechApps.shownNames(running: ["Logi Options+"], logitechMouseConnected: true), ["Logi Options+"])
        XCTAssertEqual(OtherLogitechApps.shownNames(running: ["Logi Options+"], logitechMouseConnected: false), [])
        XCTAssertEqual(OtherLogitechApps.shownNames(running: [], logitechMouseConnected: true), [])
    }

    func testTheLineHasTheOrangeSignAndReadsAsItsSentence() throws {
        let line = OtherLogitechAppsLine(width: 460)
        XCTAssertTrue(line.isHidden)
        XCTAssertTrue(line.show(names: ["Logi Options+"]))
        XCTAssertFalse(line.isHidden)
        XCTAssertFalse(line.show(names: ["Logi Options+"]), "the same again changes nothing")
        let text = line.label.attributedStringValue
        let sign = try XCTUnwrap(text.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment)
        XCTAssertNotNil(sign.image)
        XCTAssertEqual(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor, .systemOrange)
        XCTAssertTrue(text.string.hasSuffix("Login Items & Extensions, then restart your Mac."))
        let start = text.length - 1
        XCTAssertEqual(text.attribute(.foregroundColor, at: start, effectiveRange: nil) as? NSColor, .secondaryLabelColor,
                       "the text in the colour of any explanation")
        XCTAssertEqual(line.label.accessibilityLabel(), line.sentence)

        XCTAssertTrue(line.show(names: []))
        XCTAssertTrue(line.isHidden)
        XCTAssertNil(line.sentence)
    }

    // MARK: - Mouse

    func testTheMousePaneShowsTheLineUnderTheCardWhileAnAppRunsAndAMouseIsConnected() throws {
        running = ["Logi Options+"]
        devices = [MouseDeviceFixtures.mxMaster4()]
        let controller = mousePane()
        let content = try XCTUnwrap(controller.headerView.superview as? NSStackView)
        let line = try XCTUnwrap(controller.otherAppsLine)
        XCTAssertEqual(Array(shown(in: content).prefix(3)), [controller.headerView!, line, controller.managedSection!])
        XCTAssertEqual(line.sentence, OtherLogitechApps.sentence(names: ["Logi Options+"]))
        XCTAssertEqual(content.customSpacing(after: controller.headerView), PreferencesGroupedForm.noteSpacing,
                       "close under the card, as a note under its box")
        XCTAssertEqual(controller.view.frame.size, controller.view.fittingSize)
    }

    /// Input Monitoring is off for Scrollio: no Logitech mouse is recognized then, so the
    /// line shows without one, and before what an app of Logitech's does.
    func testTheLineSaysFirstThatInputMonitoringIsOff() throws {
        inputMonitoringIsOff = true
        let mouse = mousePane()
        XCTAssertFalse(mouse.otherAppsLine.isHidden)
        XCTAssertEqual(mouse.otherAppsLine.sentence, InputMonitoringAccess.sentence)
        XCTAssertEqual(mouse.view.frame.size, mouse.view.fittingSize)
        let buttons = buttonsPane()
        XCTAssertEqual(buttons.otherAppsLine.sentence, InputMonitoringAccess.sentence)

        running = ["Logi Options+"]
        devices = [MouseDeviceFixtures.mxMaster4()]
        XCTAssertEqual(mousePane().otherAppsLine.sentence, InputMonitoringAccess.sentence)

        running = []
        inputMonitoringIsOff = false
        NotificationCenter.default.post(name: InputMonitoringAccess.didChangeNotification, object: nil)
        XCTAssertTrue(mouse.otherAppsLine.isHidden, "switched on again")
        XCTAssertTrue(buttons.otherAppsLine.isHidden)
    }

    func testTheMousePaneHasNoLineWithoutALogitechMouseOrWithoutTheApp() {
        running = ["Logi Options+"]
        let withoutMouse = mousePane()
        XCTAssertTrue(withoutMouse.otherAppsLine.isHidden, "the app takes nothing Scrollio sets")

        running = []
        devices = [MouseDeviceFixtures.mxMaster4()]
        let withoutApp = mousePane()
        XCTAssertTrue(withoutApp.otherAppsLine.isHidden)
    }

    /// A user with an MX Master 2S and the agent of Logi Options+ running saw no line. It
    /// showed only once the mouse had answered everything Scrollio asks it (never for a wired
    /// one): a mouse that macOS lists is enough.
    func testTheLineShowsForAMouseThatHasNotAnswered() throws {
        running = ["Logi Options+"]
        logitechMouseIsListed = true
        let sentence = OtherLogitechApps.sentence(names: ["Logi Options+"])
        let mouse = mousePane()
        XCTAssertFalse(mouse.otherAppsLine.isHidden)
        XCTAssertEqual(mouse.otherAppsLine.sentence, sentence)
        XCTAssertEqual(mouse.view.frame.size, mouse.view.fittingSize)
        let buttons = buttonsPane()
        XCTAssertFalse(buttons.otherAppsLine.isHidden)
        XCTAssertEqual(buttons.otherAppsLine.sentence, sentence)

        // It answers: the same line.
        devices = [MouseDeviceFixtures.mxMaster4()]
        deviceName = "MX Master 4"
        NotificationCenter.default.post(name: LogiCenter.mouseStateChanged, object: nil)
        XCTAssertEqual(mouse.otherAppsLine.sentence, sentence)
        XCTAssertEqual(buttons.otherAppsLine.sentence, sentence)
    }

    /// The mouse comes, goes or is left to macOS while the pane is open.
    func testBothPanesFollowTheMiceMacOSLists() {
        running = ["Logi Options+"]
        let mouse = mousePane(), buttons = buttonsPane()
        XCTAssertTrue(mouse.otherAppsLine.isHidden)
        XCTAssertTrue(buttons.otherAppsLine.isHidden)
        for isListed in [true, false] {
            logitechMouseIsListed = isListed
            NotificationCenter.default.post(name: MiceCenter.didChange, object: nil)
            // (The Mouse pane follows on the next turn of the main queue.)
            var turned = false
            DispatchQueue.main.async { turned = true }
            let end = Date().addingTimeInterval(5)
            while !turned, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            XCTAssertEqual(mouse.otherAppsLine.isHidden, !isListed)
            XCTAssertEqual(buttons.otherAppsLine.isHidden, !isListed)
        }
    }

    func testTheMousePaneFollowsTheAppAndTheMouse() {
        devices = [MouseDeviceFixtures.mxMaster4()]
        let controller = mousePane()
        let height = controller.view.frame.height
        XCTAssertTrue(controller.otherAppsLine.isHidden)

        running = ["Logi Options+"]
        NotificationCenter.default.post(name: LogiCenter.otherAppsChanged, object: nil)
        XCTAssertFalse(controller.otherAppsLine.isHidden)
        XCTAssertGreaterThan(controller.view.frame.height, height, "the pane grows by the line")

        devices = []
        NotificationCenter.default.post(name: LogiCenter.mouseStateChanged, object: nil)
        XCTAssertTrue(controller.otherAppsLine.isHidden, "the mouse left")

        devices = [MouseDeviceFixtures.mxMaster4()]
        NotificationCenter.default.post(name: LogiCenter.mouseStateChanged, object: nil)
        XCTAssertFalse(controller.otherAppsLine.isHidden)

        running = []
        NotificationCenter.default.post(name: LogiCenter.otherAppsChanged, object: nil)
        XCTAssertTrue(controller.otherAppsLine.isHidden)
        XCTAssertEqual(controller.view.frame.height, height)
    }

    /// Second half of the VM run's regression: an agent that is no app starts while
    /// Settings is open, and Scrollio stays the active app, so nothing announces it. The
    /// pane looks again when it appears.
    func testTheMousePaneLooksAgainWhenItAppears() {
        devices = [MouseDeviceFixtures.mxMaster4()]
        let controller = mousePane()
        XCTAssertEqual(looks, 0)
        XCTAssertTrue(controller.otherAppsLine.isHidden)

        foundOnLook = ["Logi Options+"]
        controller.viewWillAppear()
        XCTAssertEqual(looks, 1)
        XCTAssertFalse(controller.otherAppsLine.isHidden)
        XCTAssertEqual(controller.otherAppsLine.sentence, OtherLogitechApps.sentence(names: ["Logi Options+"]))
    }

    // MARK: - Buttons

    func testTheButtonsPaneLooksAgainWhenItAppears() {
        deviceName = "MX Master 4"
        let pane = buttonsPane()
        XCTAssertEqual(looks, 0)
        XCTAssertTrue(pane.otherAppsLine.isHidden)

        foundOnLook = ["Logitech G HUB"]
        pane.viewWillAppear()
        XCTAssertEqual(looks, 1)
        XCTAssertFalse(pane.otherAppsLine.isHidden)
        XCTAssertEqual(pane.otherAppsLine.sentence, OtherLogitechApps.sentence(names: ["Logitech G HUB"]))
    }

    func testTheButtonsPaneShowsTheLineUnderTheCard() throws {
        running = ["Logi Options+"]
        deviceName = "MX Master 4"
        let pane = buttonsPane()
        let content = try XCTUnwrap(pane.headerView.superview as? NSStackView)
        let line = try XCTUnwrap(pane.otherAppsLine)
        XCTAssertEqual(Array(shown(in: content).prefix(3)), [pane.headerView!, line, pane.list!])
        XCTAssertEqual(line.sentence, OtherLogitechApps.sentence(names: ["Logi Options+"]))
        XCTAssertEqual(content.customSpacing(after: pane.headerView), PreferencesGroupedForm.noteSpacing)
    }

    func testTheButtonsPaneFollowsTheAppAndTheMouse() throws {
        deviceName = "MX Master 4"
        let pane = buttonsPane()
        let content = try XCTUnwrap(pane.headerView.superview as? NSStackView)
        let height = pane.view.frame.height
        XCTAssertTrue(pane.otherAppsLine.isHidden)

        running = ["Logi Options+", "Logitech G HUB"]
        NotificationCenter.default.post(name: LogiCenter.otherAppsChanged, object: nil)
        XCTAssertFalse(pane.otherAppsLine.isHidden)
        XCTAssertEqual(pane.otherAppsLine.sentence, OtherLogitechApps.sentence(names: running))
        XCTAssertGreaterThan(pane.view.frame.height, height)

        // The mouse leaves: the card is about no Logitech mouse, and the line goes.
        deviceName = nil
        NotificationCenter.default.post(name: LogiCenter.mouseStateChanged, object: nil)
        XCTAssertTrue(pane.otherAppsLine.isHidden)
        XCTAssertEqual(content.customSpacing(after: pane.headerView), PreferencesGroupedForm.boxSpacing,
                       "the card and the list as far apart as without the line")

        deviceName = "MX Master 4"
        running = []
        NotificationCenter.default.post(name: LogiCenter.mouseStateChanged, object: nil)
        XCTAssertTrue(pane.otherAppsLine.isHidden)
        XCTAssertEqual(pane.view.frame.height, height)
    }
}

// MARK: - Pictures

/// Draws the Mouse and the Buttons pane with the line, light and dark, when asked to
/// (`TEST_RUNNER_SCROLLIO_SHOTS_DIR`).
final class OtherLogitechAppsRenderTests: XCTestCase {

    private var savedMouse = LogiMouseSettings.default
    private var savedWheel = LogiWheelSettings.default
    private var savedBindings: [ButtonBinding] = []
    private let mac = FakeMacPointer()

    override func setUp() {
        super.setUp()
        savedMouse = Options.shared.logiMouse
        savedWheel = Options.shared.logiWheel
        savedBindings = Options.shared.buttons.binding
    }

    override func tearDown() {
        Options.shared.logiMouse = savedMouse
        Options.shared.logiWheel = savedWheel
        Options.shared.buttons.binding = savedBindings
        super.tearDown()
    }

    func testRenderTheLine() throws {
        let directory = try RenderShots.directory(for: "the line about Logitech's own apps", subfolder: "other-logitech-apps")
        Options.shared.logiMouse = .default
        Options.shared.logiWheel = LogiWheelSettings(managedByScrollio: true)
        Options.shared.buttons.binding = []

        for (name, running) in [
            ("one", ["Logi Options+"]), ("two", ["Logi Options+", "Logitech G HUB"]), ("not-answered", ["Logi Options+"]),
            ("input-monitoring-off", []),
        ] {
            // (Without that right no Logitech mouse is recognized.)
            let isOff = running.isEmpty
            let mouse = MousePreferencesViewController()
            // macOS lists the mouse, and it has not answered Scrollio.
            let isListed = name == "not-answered"
            let devices = isOff || isListed ? [] : [MouseDeviceFixtures.mxMaster4()]
            mouse.deviceSource = MouseDeviceSource(
                deviceStates: { devices }, refresh: {}, otherApps: { running }, hasLogitechMouse: { isListed },
                inputMonitoringIsOff: { isOff }
            )
            mouse.pointerSettings = mac.settings
            mouse.readbackSettleTime = 0
            _ = mouse.view
            mouse.reloadDevices()
            try render(mouse.view, name: "mouse-\(name)", into: directory)

            let buttons = PreferencesButtonsViewController()
            buttons.deviceSource = ButtonsDeviceSource(
                captureStatus: { _ in .normal }, deviceName: { devices.first?.deviceName }, isBusy: { false }, refresh: {},
                warnBluetoothButton: { _ in }, otherApps: { running }, hasLogitechMouse: { isListed },
                inputMonitoringIsOff: { isOff }
            )
            buttons.scrollHoldKeys = { [] }
            buttons.holdKeysThatCatch = { [] }
            buttons.startRecording = { _ in }
            buttons.stopRecording = {}
            buttons.openActionMenu = { _ in }
            buttons.paneUndoManager = UndoManager()
            _ = buttons.view
            try render(buttons.view, name: "buttons-\(name)", into: directory)
        }
    }

    /// Writes `<name>-light.png` and `<name>-dark.png`, as the Mouse tab's render test does.
    private func render(_ view: NSView, name: String, into directory: URL) throws {
        let host = NSView(frame: view.frame)
        host.addSubview(view)
        defer { view.removeFromSuperview() }
        for (suffix, appearanceName) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
            host.appearance = appearance
            view.layoutSubtreeIfNeeded()
            view.display()
            let bounds = view.bounds
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: bounds))
            view.cacheDisplay(in: bounds, to: rep)
            let image = NSImage(size: bounds.size)
            image.addRepresentation(try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            )))
            let canvas = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            canvas.size = bounds.size
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: canvas))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            appearance.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                bounds.fill()
            }
            rep.draw(in: bounds)
            NSGraphicsContext.restoreGraphicsState()
            let png = try XCTUnwrap(canvas.representation(using: .png, properties: [:]))
            try png.write(to: directory.appendingPathComponent("\(name)-\(suffix).png"))
        }
    }
}
