//
//  DesktopSwitcherTests.swift
//  ScrollioTests
//
//  "Switching speed" (Gestures › Desktops): the setting, and the swipe "Desktop on the
//  Left" and "Desktop on the Right" send with it. The dock swipe, the clock and the row of
//  desktops are fakes: nothing reaches the Dock.
//

import XCTest
@testable import Scrollio_Debug

final class DesktopSwitcherTests: XCTestCase {

    private enum Sent: Equatable {
        case begin(DockSwipeAxis)
        case update(Double)
        case end(Double)
        case cancel
    }

    private var sent: [Sent] = []
    private var now: TimeInterval = 100
    private var waiting: [(at: TimeInterval, work: () -> Void)] = []
    private var row: DesktopRow? = DesktopRow(display: "A", count: 3, current: 1)
    private var speed = DesktopSwitchSpeed.faster
    private var isAvailable = true
    private var lines: [String] = []
    private var synthesizer: DockSwipeSynthesizer!
    private var switcher: DesktopSwitcher!

    override func setUp() {
        super.setUp()
        synthesizer = DockSwipeSynthesizer()
        synthesizer.setTestingDriver(DockSwipeDriver(
            isAvailable: { [unowned self] in isAvailable },
            begin: { [unowned self] in sent.append(.begin($0)) },
            update: { [unowned self] in sent.append(.update($0)) },
            end: { [unowned self] in sent.append(.end($0)) },
            cancel: { [unowned self] in sent.append(.cancel) }
        ))
        switcher = DesktopSwitcher()
        switcher.synthesizer = synthesizer
        switcher.speed = { [unowned self] in speed }
        switcher.row = { [unowned self] in row }
        switcher.frameDuration = { 1.0 / 60 }
        switcher.clock = { [unowned self] in now }
        switcher.schedule = { [unowned self] delay, work in waiting.append((now + delay, work)) }
        switcher.log = { [unowned self] in lines.append($0) }
    }

    override func tearDown() {
        switcher = nil
        synthesizer = nil
        waiting = []
        super.tearDown()
    }

    /// Runs what is due until `time` has passed, in order.
    private func run(for time: TimeInterval) {
        let end = now + time
        while let next = waiting.enumerated().filter({ $0.element.at <= end }).min(by: { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }) {
            waiting.remove(at: next.offset)
            now = max(now, next.element.at)
            next.element.work()
        }
        now = end
    }

    private var updates: [Double] {
        return sent.compactMap { if case .update(let progress) = $0 { return progress } else { return nil } }
    }

    // MARK: The slide

    /// One press: one swipe, from nothing to exactly one desktop (1.5 with three of them),
    /// always forward, ended there with no speed, in the time of the setting.
    func testAPressSlidesOneWholeDesktopInTheChosenTime() {
        for (chosen, time) in [(DesktopSwitchSpeed.fast, 0.3), (.faster, 0.15)] {
            sent = []
            speed = chosen
            row = DesktopRow(display: "A", count: 3, current: 1)
            now += 10
            XCTAssertTrue(switcher.takes(towardNext: true))
            XCTAssertEqual(sent, [], "nothing is sent inside the caller: it is the event tap's callback")
            run(for: time - 1.0 / 60 - 0.002)
            XCTAssertEqual(sent.first, .begin(.horizontal))
            XCTAssertFalse(sent.contains(.end(0)), "\(chosen): not before its time")
            XCTAssertGreaterThan(updates.count, Int(time * 60) - 3, "a frame per refresh")
            run(for: 0.03)
            XCTAssertEqual(sent.last, .end(0), "\(chosen)")
            XCTAssertEqual(updates.last, 1.5)
            XCTAssertEqual(updates, updates.sorted())
            XCTAssertGreaterThan(updates.first ?? 0, 0)
            XCTAssertEqual(sent.filter { $0 == .end(0) }.count, 1)
            run(for: 5)
            XCTAssertEqual(sent.last, .end(0), "nothing after the end")
            XCTAssertEqual(waiting.count, 0)
        }
    }

    func testToTheLeftIsTheSameTheOtherWay() {
        row = DesktopRow(display: "A", count: 5, current: 4)
        XCTAssertTrue(switcher.takes(towardNext: false))
        run(for: 1)
        XCTAssertEqual(updates.last, -1.25)
        XCTAssertEqual(updates, updates.sorted(by: >))
        XCTAssertEqual(sent.last, .end(0))
    }

    /// Instant: no frame between. It begins a little way in (a swipe that begins at the whole
    /// is slid by the Dock in its own time) and is over in the same turn.
    func testInstantIsOneTurnOfTheQueue() {
        speed = .instant
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(sent, [.begin(.horizontal), .update(0.01), .update(1.5), .end(0)])
        XCTAssertEqual(waiting.count, 0)
    }

    /// A main queue that was busy for longer than the slide ends it at the next look.
    func testALateFrameEndsTheSlide() {
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.02)
        now += 2
        run(for: 0)
        XCTAssertEqual(updates.last, 1.5)
        XCTAssertEqual(sent.last, .end(0))
    }

    // MARK: Whose it is

    /// Left to macOS, no swipe here, no row, or a swipe of someone else's: not taken, the
    /// shortcut is pressed as ever.
    func testWhatIsNotTaken() {
        speed = .macOS
        XCTAssertFalse(switcher.takes(towardNext: true))
        speed = .fast
        isAvailable = false
        XCTAssertFalse(switcher.takes(towardNext: true))
        isAvailable = true
        row = nil
        XCTAssertFalse(switcher.takes(towardNext: true))
        row = DesktopRow(display: "A", count: 3, current: 1)
        synthesizer.begin(axis: .horizontal)
        XCTAssertFalse(switcher.takes(towardNext: true), "the hand's or the thumb wheel's")
        run(for: 1)
        XCTAssertEqual(sent, [.begin(.horizontal)])
    }

    /// At the first and the last desktop the Dock would let the swipe spring back and take
    /// no click for most of a second; macOS's own shortcut does nothing there.
    func testNothingIsSentWhereThereIsNoDesktopThatWay() {
        for (current, towardNext) in [(2, true), (0, false)] {
            row = DesktopRow(display: "A", count: 3, current: current)
            XCTAssertTrue(switcher.takes(towardNext: towardNext), "no shortcut either")
            run(for: 1)
        }
        row = DesktopRow(display: "A", count: 1, current: 0)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 1)
        XCTAssertEqual(sent, [])
        XCTAssertEqual(lines.first, "Desktops: none further on, nothing sent (3 of 3)")
    }

    // MARK: Pressed again

    /// A press during a slide: the slide is put at its end and the next one begins, counted
    /// from there although the window server still names the old desktop.
    func testAPressDuringASlideEndsItAndGoesOn() {
        row = DesktopRow(display: "A", count: 4, current: 0)
        let whole = DockSwipeGeometry.progressPerSpace(spaceCount: 4)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.05)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(sent.filter { $0 == .begin(.horizontal) }.count, 2)
        let ends = sent.firstIndex(of: .end(0))
        XCTAssertEqual(ends.map { sent[$0 - 1] }, .update(whole))
        XCTAssertEqual(ends.map { sent[$0 + 1] }, .begin(.horizontal))
        run(for: 1)
        XCTAssertEqual(sent.filter { $0 == .end(0) }.count, 2)
        XCTAssertFalse(sent.contains(.cancel))
        XCTAssertEqual(lines, ["Desktops: 1 to 2 of 4 in 0.15 s", "Desktops: 2 to 3 of 4 in 0.15 s"])
    }

    /// Quick presses stop at the last desktop, and there and back is counted right, before
    /// the window server has named any of them.
    func testQuickPressesAreCountedFromWhereTheLastOneEnded() {
        speed = .instant
        row = DesktopRow(display: "A", count: 3, current: 0)
        for _ in 0..<3 { XCTAssertTrue(switcher.takes(towardNext: true)) }
        run(for: 0)
        XCTAssertEqual(sent.filter { $0 == .end(0) }.count, 2, "the third has nowhere to go")
        XCTAssertTrue(switcher.takes(towardNext: false))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: 3 to 2 of 3 in 0.00 s")
        // The window server is a step behind: a desktop that was left on the way.
        row = DesktopRow(display: "A", count: 3, current: 0)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: 2 to 3 of 3 in 0.00 s")
    }

    /// After that moment the window server is believed whatever it says (the user moved, the
    /// swipe did not take), and so is another display's row at any time.
    func testAfterAMomentTheWindowServerIsBelieved() {
        speed = .instant
        row = DesktopRow(display: "A", count: 3, current: 0)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.05)
        row = DesktopRow(display: "B", count: 3, current: 0)
        XCTAssertTrue(switcher.takes(towardNext: false))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: none further on, nothing sent (1 of 3)")
        row = DesktopRow(display: "A", count: 3, current: 0)
        run(for: DesktopSwitcher.arrivalWindow)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: 1 to 2 of 3 in 0.00 s")
    }

    // MARK: Taken back, taken over

    /// Scrollio stops, or a gesture begins its swipe: the slide sends nothing more.
    func testASlideThatWasTakenSendsNothingMore() {
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.05)
        synthesizer.cancel()
        let count = sent.count
        run(for: 1)
        XCTAssertEqual(sent.count, count)

        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.05)
        synthesizer.begin(axis: .vertical)
        let taken = sent.count
        run(for: 1)
        XCTAssertEqual(sent.count, taken)
        XCTAssertEqual(synthesizer.runningAxis, .vertical)
        // (And a swipe that begins between the press and its turn keeps the Dock.)
        synthesizer.end(velocity: 0)
        XCTAssertTrue(switcher.takes(towardNext: true))
        synthesizer.begin(axis: .horizontal)
        let kept = sent.count
        run(for: 1)
        XCTAssertEqual(sent.count, kept)
    }

    /// The end of a slide is a swipe of Scrollio's own to whoever hears of the desktop's change.
    func testItsEndIsToldAsEverySwipesIs() {
        var told = 0
        synthesizer.desktopsSwipeDidEnd = { told += 1 }
        speed = .instant
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(told, 1)
    }

    // MARK: The row

    func testTheRowIsReadFromTheWindowServersList() {
        let displays: [[String: Any]] = [
            ["Display Identifier": "AAAA", "Current Space": ["ManagedSpaceID": 7],
             "Spaces": [["ManagedSpaceID": 1], ["ManagedSpaceID": 9], ["ManagedSpaceID": 7]]],
            ["Display Identifier": "BBBB", "Current Space": ["ManagedSpaceID": 4], "Spaces": [["ManagedSpaceID": 4]]],
        ]
        XCTAssertEqual(DockSwipeGeometry.desktopRow(inManagedDisplaySpaces: displays, displayIdentifier: "AAAA"),
                       DesktopRow(display: "AAAA", count: 3, current: 2))
        XCTAssertEqual(DockSwipeGeometry.desktopRow(inManagedDisplaySpaces: displays, displayIdentifier: "BBBB"),
                       DesktopRow(display: "BBBB", count: 1, current: 0))
        XCTAssertNil(DockSwipeGeometry.desktopRow(inManagedDisplaySpaces: displays, displayIdentifier: "CCCC"))
        // "Displays have separate Spaces" off: one entry for every display.
        let shared: [[String: Any]] = [["Display Identifier": "Main", "Current Space": ["ManagedSpaceID": 2],
                                        "Spaces": [["ManagedSpaceID": 1], ["ManagedSpaceID": 2]]]]
        XCTAssertEqual(DockSwipeGeometry.desktopRow(inManagedDisplaySpaces: shared, displayIdentifier: "AAAA"),
                       DesktopRow(display: "Main", count: 2, current: 1))
        // The current one is not in the list, or not named.
        XCTAssertNil(DockSwipeGeometry.desktopRow(
            inManagedDisplaySpaces: [["Display Identifier": "Main", "Current Space": ["ManagedSpaceID": 3], "Spaces": [["ManagedSpaceID": 1]]]],
            displayIdentifier: "Main"
        ))
        XCTAssertNil(DockSwipeGeometry.desktopRow(
            inManagedDisplaySpaces: [["Display Identifier": "Main", "Spaces": [["ManagedSpaceID": 1]]]], displayIdentifier: "Main"
        ))
    }

    // MARK: The actions

    /// The two actions ask the switcher first; taken, no key is pressed and a shortcut that is
    /// switched off in System Settings is no matter. Not taken, everything is as it was.
    func testTheTwoActionsAskBeforeTheShortcutIsPressed() {
        defer { SystemShortcut.setTestingSystemShortcutState(nil) }
        SystemShortcut.setTestingSystemShortcutState(SystemShortcut.SystemShortcutState(switchedOff: ["moveSpaceLeft"]))
        let executor = ShortcutExecutor()
        var keys: [CGKeyCode] = [], notices: [String] = [], asked: [Bool] = []
        executor.setTestingKeyboardShortcutObserver { code, _, _ in keys.append(code) }
        executor.switchedOffNotice = { notices.append($0) }
        XCTAssertFalse(executor.switchDesktop(true), "inert under XCTest")

        executor.switchDesktop = { asked.append($0); return true }
        executor.execute(named: "moveSpaceLeft")
        executor.execute(named: "moveSpaceRight")
        XCTAssertEqual(asked, [false, true])
        XCTAssertEqual(keys, [])
        XCTAssertEqual(notices, [])
        executor.execute(named: "copy")
        XCTAssertEqual(asked.count, 2, "no other action asks")

        keys = []
        executor.switchDesktop = { _ in false }
        executor.execute(named: "moveSpaceRight")
        XCTAssertFalse(keys.isEmpty)
        executor.execute(named: "moveSpaceLeft")
        XCTAssertEqual(notices, ["Desktop on the Left"])
    }
}

// MARK: - The setting

final class DesktopSwitchSpeedTests: XCTestCase {

    private var saved = (gesture: MouseGestureSettings.default, speed: DesktopSwitchSpeed.defaultValue)

    override func setUp() {
        super.setUp()
        saved = (Options.shared.gesture, Options.shared.desktopSwitchSpeed)
    }

    override func tearDown() {
        Options.shared.gesture = saved.gesture
        Options.shared.desktopSwitchSpeed = saved.speed
        super.tearDown()
    }

    /// The name and the numbers a store and a settings file hold: frozen.
    func testTheStoredFormIsFrozen() {
        XCTAssertEqual(OptionItem.Desktops.SwitchSpeed, "desktopSwitchSpeed")
        XCTAssertEqual(DesktopSwitchSpeed.allCases.map(\.rawValue), [0, 1, 2, 3])
        XCTAssertEqual([DesktopSwitchSpeed.macOS, .fast, .faster, .instant].map(\.rawValue), [0, 1, 2, 3])
        XCTAssertEqual(DesktopSwitchSpeed.defaultValue, .macOS, "a new installation leaves it to macOS")
        XCTAssertEqual(DesktopSwitchSpeed.allCases.map(\.duration), [nil, 0.3, 0.15, 0])
        XCTAssertEqual(DesktopSwitchSpeed.range, 0...3)
        let read: [(Double?, DesktopSwitchSpeed)] = [
            (nil, .macOS), (.nan, .macOS), (.infinity, .macOS), (-4, .macOS), (0, .macOS), (1.4, .fast), (2, .faster), (3, .instant), (99, .instant),
        ]
        for (number, speed) in read { XCTAssertEqual(DesktopSwitchSpeed(stored: number), speed, "\(number as Any)") }
    }

    func testTheSettingIsStoredAndReadBack() {
        let store = TestDefaults.makeStore(for: self)
        let options = Options()
        options.defaults = store.defaults
        options.readOptions()
        XCTAssertEqual(options.desktopSwitchSpeed, .macOS)
        options.desktopSwitchSpeed = .instant
        options.saveOptions()
        XCTAssertEqual(store.defaults.integer(forKey: "desktopSwitchSpeed"), 3)
        let again = Options()
        again.defaults = store.defaults
        again.readOptions()
        XCTAssertEqual(again.desktopSwitchSpeed, .instant)
        store.defaults.set("fast", forKey: "desktopSwitchSpeed")
        again.readOptions()
        XCTAssertEqual(again.desktopSwitchSpeed, .macOS, "something that is no number")
    }

    /// A settings file holds it; an import brings it to one of the speeds, the sheet says
    /// which, and a file without it leaves it as it is.
    func testASettingsFileHoldsIt() throws {
        let key = try XCTUnwrap(SettingsFile.exportedKeys.first { $0.name == "desktopSwitchSpeed" })
        XCTAssertEqual(key.group, .desktops)
        XCTAssertEqual(SettingsFile.range(ofScrollNumber: "desktopSwitchSpeed"), 0...3)
        func read(_ settings: String) throws -> SettingsFile.Contents {
            return try SettingsFile.read(Data(#"{"format":"scrollio-settings","formatVersion":1,"settings":{\#(settings)}}"#.utf8)).get()
        }
        let contents = try read(#""desktopSwitchSpeed":2"#)
        XCTAssertEqual(contents.groups, [.desktops])
        XCTAssertEqual(contents.correctedValues, 0)
        XCTAssertEqual(SettingsFileText.items(of: contents).map(\.text), ["Switching speed of desktops: Faster"])
        let odd = try read(#""desktopSwitchSpeed":7.2"#)
        XCTAssertEqual(odd.scrollNumbers["desktopSwitchSpeed"], 3)
        XCTAssertEqual(odd.correctedValues, 1)
        XCTAssertThrowsError(try read(#""desktopSwitchSpeed":"fast""#), "no number: the file is damaged, as for every number")

        let store = TestDefaults.makeStore(for: self)
        let target = Options()
        target.defaults = store.defaults
        target.readOptions()
        XCTAssertTrue(SettingsFile.apply(contents, to: target))
        XCTAssertEqual(target.desktopSwitchSpeed, .faster)
        XCTAssertTrue(SettingsFile.apply(try read(#""speed":3"#), to: target))
        XCTAssertEqual(target.desktopSwitchSpeed, .faster)
    }

    // MARK: Gestures › Desktops

    private func makePane(isInteractiveAvailable: Bool = true) -> GesturesPreferencesViewController {
        let pane = GesturesPreferencesViewController(
            isInteractiveAvailable: { isInteractiveAvailable }, followAvailability: { .live }
        )
        pane.deviceSource = MouseGestureDeviceSource(support: { .none }, refresh: {})
        pane.bindingSummary = { MouseGestureBindingSummary(hasGestureButton: false, hasLogitechGestureButton: false) }
        _ = pane.view
        return pane
    }

    /// The pop-up shows and sets the speed. Its box does not fold while no button runs
    /// gestures: it is for every button. It is not there where no swipe can be sent.
    func testThePaneSetsTheSpeed() {
        Options.shared.desktopSwitchSpeed = .macOS
        let pane = makePane()
        XCTAssertFalse(pane.desktopsSection.isHidden)
        XCTAssertFalse(pane.behaviourSection.showsBody, "no button runs gestures: that one waits, folded")
        XCTAssertEqual(pane.desktopSpeedRow.title, "Switching speed")
        XCTAssertEqual(pane.desktopSpeedPopUp.itemTitles, ["Left to macOS", "Fast", "Faster", "Instant"])
        XCTAssertEqual(pane.desktopSpeedPopUp.selectedTag(), 0)

        pane.desktopSpeedPopUp.selectItem(withTag: 2)
        XCTAssertTrue(pane.desktopSpeedPopUp.sendAction(pane.desktopSpeedPopUp.action, to: pane.desktopSpeedPopUp.target))
        XCTAssertEqual(Options.shared.desktopSwitchSpeed, .faster)
        XCTAssertTrue(pane.resetToDefaultsButton.isEnabled)

        Options.shared.desktopSwitchSpeed = .fast
        pane.reload()
        XCTAssertEqual(pane.desktopSpeedPopUp.selectedTag(), 1, "a change elsewhere (an import) shows")

        XCTAssertTrue(makePane(isInteractiveAvailable: false).desktopsSection.isHidden)
    }

    /// "Reset to Defaults" of the pane takes the speed too, and its Undo gives it back.
    func testTheResetOfThePaneTakesTheSpeedToo() {
        Options.shared.gesture = .default
        Options.shared.desktopSwitchSpeed = .instant
        let pane = makePane()
        let undo = UndoManager()
        undo.groupsByEvent = false
        pane.paneUndoManager = undo
        undo.beginUndoGrouping()
        pane.resetToDefaults.click(nil)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.desktopSwitchSpeed, .macOS)
        XCTAssertEqual(pane.desktopSpeedPopUp.selectedTag(), 0)
        undo.undo()
        XCTAssertEqual(Options.shared.desktopSwitchSpeed, .instant)
        XCTAssertEqual(Options.shared.gesture, .default)
        pane.resetToDefaults.endUndoOffer()
    }
}
