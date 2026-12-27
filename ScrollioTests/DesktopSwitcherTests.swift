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
    /// The shortcuts pressed (true: to the right), and whether they are switched on.
    private var shortcuts: [Bool] = []
    private var isShortcutOn = true
    private var refresh = 1.0 / 60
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
        synthesizer.clock = { [unowned self] in now }
        switcher = DesktopSwitcher()
        switcher.synthesizer = synthesizer
        switcher.speed = { [unowned self] in speed }
        switcher.row = { [unowned self] in row }
        switcher.frameDuration = { [unowned self] in refresh }
        switcher.isShortcutOn = { [unowned self] _ in isShortcutOn }
        switcher.pressShortcut = { [unowned self] in shortcuts.append($0) }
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

    /// 120 Hz: the same time, twice the frames.
    func testAFasterDisplayGetsMoreFramesInTheSameTime() {
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.2)
        let frames = updates.count
        XCTAssertEqual(sent.last, .end(0))
        sent = []
        refresh = 1.0 / 120
        row = DesktopRow(display: "A", count: 3, current: 1)
        now += 10
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.15 - 1.0 / 120 - 0.002)
        XCTAssertFalse(sent.contains(.end(0)), "not before its time")
        run(for: 0.02)
        XCTAssertEqual(sent.last, .end(0))
        XCTAssertEqual(updates.last, 1.5)
        XCTAssertEqual(updates.count, 2 * frames, accuracy: 2)
        // (A display that says something odd does not make a loop of it.)
        sent = []
        refresh = 0
        now += 10
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.2)
        XCTAssertEqual(sent.last, .end(0))
        XCTAssertLessThan(updates.count, 40)
    }

    // MARK: Whose it is

    /// Left to macOS, or no swipe can be sent here: not taken, the shortcut is pressed as ever.
    func testWhatIsNotTaken() {
        speed = .macOS
        XCTAssertFalse(switcher.takes(towardNext: true))
        speed = .fast
        isAvailable = false
        XCTAssertFalse(switcher.takes(towardNext: true))
        run(for: 1)
        XCTAssertEqual(sent, [])
        XCTAssertEqual(shortcuts, [], "whoever asked presses it")
    }

    /// The window server is not asked inside the caller, which is the event tap's callback.
    func testTheRowIsReadOnTheNextTurn() {
        var reads = 0
        switcher.row = { reads += 1; return DesktopRow(display: "A", count: 3, current: 1) }
        XCTAssertTrue(switcher.takes(towardNext: true))
        XCTAssertEqual(reads, 0)
        run(for: 0)
        XCTAssertEqual(reads, 1)
    }

    /// Taken, and then no slide can be made: no press is lost, the shortcut goes out. A swipe
    /// of the hand's or the wheel's runs (it began before the press or after it), or macOS
    /// does not say which desktops there are.
    func testAPressThatCannotSlideGoesOutAsTheShortcut() {
        row = nil
        XCTAssertTrue(switcher.takes(towardNext: false))
        run(for: 1)
        XCTAssertEqual(shortcuts, [false])
        row = DesktopRow(display: "A", count: 3, current: 1)
        now += 10
        XCTAssertTrue(switcher.takes(towardNext: true))
        synthesizer.begin(axis: .horizontal)
        run(for: 1)
        XCTAssertEqual(shortcuts, [false, true])
        XCTAssertEqual(sent, [.begin(.horizontal)], "the hand's swipe is left alone")
        XCTAssertEqual(lines, [
            "Desktops: the shortcut was pressed (macOS does not say which desktops there are)",
            "Desktops: the shortcut was pressed (another swipe runs)",
        ])
    }

    /// At the first and the last desktop the Dock would let the swipe spring back and take no
    /// click for most of a second. The shortcut goes out: macOS does nothing with it there,
    /// and counts right when the window server is still a step behind. Switched off, nothing.
    func testAtTheEndOfTheRowTheShortcutGoesOutAndNoSwipe() {
        for (current, count, towardNext) in [(2, 3, true), (0, 3, false), (0, 1, true)] {
            row = DesktopRow(display: "A", count: count, current: current)
            shortcuts = []
            isShortcutOn = true
            now += 10
            XCTAssertTrue(switcher.takes(towardNext: towardNext))
            run(for: 1)
            XCTAssertEqual(shortcuts, [towardNext])
            isShortcutOn = false
            now += 10
            XCTAssertTrue(switcher.takes(towardNext: towardNext))
            run(for: 1)
            XCTAssertEqual(shortcuts, [towardNext], "switched off: nothing is sent")
        }
        XCTAssertEqual(sent, [])
        XCTAssertEqual(lines.prefix(2), [
            "Desktops: the shortcut was pressed (none further on, 3 of 3)", "Desktops: nothing sent (none further on, 3 of 3)",
        ])
    }

    // MARK: While another switch is still drawn

    /// A hand (or the wheel) let its swipe go: the Dock draws the rest for half a second and the
    /// window server names the old desktop. Regression: the press counted from there, at the
    /// end of the row it was lost. The shortcut goes out until macOS tells the change.
    func testAPressRightAfterAHandLetGoGoesOutAsTheShortcut() {
        for wait in [0.0, 0.1, 0.3] {
            for current in 0..<3 {
                sent = []
                shortcuts = []
                now += 10
                row = DesktopRow(display: "A", count: 3, current: current)
                synthesizer.begin(axis: .horizontal)
                synthesizer.end(velocity: 0)
                sent = []
                run(for: wait)
                XCTAssertTrue(switcher.takes(towardNext: true))
                run(for: 0.2)
                XCTAssertEqual(shortcuts, [true], "\(wait) s, from \(current)")
                XCTAssertEqual(sent, [])
                // The change is told: slides again.
                switcher.desktopDidChange()
                row = DesktopRow(display: "A", count: 3, current: 1)
                XCTAssertTrue(switcher.takes(towardNext: false))
                run(for: 0.2)
                XCTAssertEqual(shortcuts, [true])
                XCTAssertEqual(sent.last, .end(0))
            }
        }
        XCTAssertEqual(lines.first, "Desktops: the shortcut was pressed (another switch is still going on)")
    }

    /// A swipe that went back brings no change: after a second it is over. A shortcut that was
    /// pressed here counts as such a switch too, so quick presses stay in one line behind it.
    func testASwitchThatTellsNoChangeIsOverAfterASecond() {
        synthesizer.begin(axis: .horizontal)
        synthesizer.cancel()
        sent = []
        run(for: 0.5)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.7)
        XCTAssertEqual(shortcuts, [true])
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(shortcuts, [true, true], "a second after the shortcut, not after the swipe")
        run(for: DesktopSwitcher.settlingWindow)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.2)
        XCTAssertEqual(shortcuts.count, 2)
        XCTAssertEqual(sent.last, .end(0))
    }

    /// With the shortcut switched off the press slides on top of what is still drawn: one
    /// desktop more, as the Dock counts it.
    func testWithTheShortcutOffAPressSlidesOnTop() {
        isShortcutOn = false
        synthesizer.begin(axis: .horizontal)
        synthesizer.end(velocity: 0)
        sent = []
        run(for: 0.1)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.2)
        XCTAssertEqual(shortcuts, [])
        XCTAssertEqual(sent.last, .end(0))
        XCTAssertEqual(updates.last, 1.5)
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
        XCTAssertEqual(shortcuts, [], "where the slide ended is known: no shortcut either")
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
        XCTAssertEqual(lines.last, "Desktops: the shortcut was pressed (none further on, 1 of 3)")
        switcher.desktopDidChange()
        row = DesktopRow(display: "A", count: 3, current: 0)
        run(for: DesktopSwitcher.arrivalWindow)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: 1 to 2 of 3 in 0.00 s")
    }

    /// One press too many at the end of the row, and back at once: the way back is a slide of
    /// the chosen speed. (The press at the end used to count as a switch that was still going
    /// on, and for a second every press went out as macOS's slow shortcut.)
    func testTheWayBackFromTheEndOfTheRowIsASlideAtOnce() {
        speed = .instant
        row = DesktopRow(display: "A", count: 3, current: 2)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: the shortcut was pressed (none further on, 3 of 3)")
        run(for: 0.2)
        XCTAssertTrue(switcher.takes(towardNext: false))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: 3 to 2 of 3 in 0.00 s")
    }

    // MARK: Put at its end by others

    /// Whatever would take a swipe back (a stop, the screens, the sleep of the displays) or
    /// over (a hand or the wheel that begins its own) puts a slide at its end, at once, with
    /// no speed: the Dock has nothing to draw back, also when nothing runs after it (quit).
    func testASlideIsNeverTakenBackHalfWay() {
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.05)
        XCTAssertFalse(synthesizer.isHeld)
        synthesizer.cancel()
        XCTAssertEqual(sent.suffix(2), [.update(1.5), .end(0)])
        XCTAssertFalse(sent.contains(.cancel))
        let count = sent.count
        run(for: 1)
        XCTAssertEqual(sent.count, count, "and nothing more")

        sent = []
        row = DesktopRow(display: "A", count: 3, current: 1)
        XCTAssertTrue(switcher.takes(towardNext: false))
        run(for: 0.05)
        synthesizer.begin(axis: .horizontal)
        XCTAssertEqual(sent.suffix(3), [.update(-1.5), .end(0), .begin(.horizontal)], "the hand goes on from the next desktop")
        XCTAssertTrue(synthesizer.isHeld)
        let taken = sent.count
        run(for: 1)
        XCTAssertEqual(sent.count, taken)
        // A hand's swipe still goes back.
        synthesizer.cancel()
        XCTAssertEqual(sent.last, .cancel)
    }

    /// A slide that was put at its end so has arrived: the next press counts from there.
    func testAPressAfterAStopCountsFromTheEndOfTheSlide() {
        row = DesktopRow(display: "A", count: 4, current: 0)
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0.05)
        synthesizer.cancel()
        XCTAssertTrue(switcher.takes(towardNext: true))
        run(for: 0)
        XCTAssertEqual(lines.last, "Desktops: 2 to 3 of 4 in 0.15 s")
        XCTAssertEqual(shortcuts, [])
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

// MARK: - Beside the gestures, the wheel and a stop

/// The slide and the others that use the one swipe the Dock follows, through the app's own
/// `InputProcessor` and synthesizer (its driver is a fake).
final class DesktopSlideAmongOthersTests: XCTestCase {

    private enum Sent: Equatable {
        case begin(DockSwipeAxis), update(Double), end(Double), cancel
    }

    private var sent: [Sent] = []
    private var now: TimeInterval = 500
    private var waiting: [() -> Void] = []
    private var switcher: DesktopSwitcher!
    private var savedClock: () -> TimeInterval = { 0 }
    private var synthesizer: DockSwipeSynthesizer { return .shared }

    override func setUp() {
        super.setUp()
        synthesizer.setTestingDriver(DockSwipeDriver(
            isAvailable: { true },
            begin: { [weak self] in self?.sent.append(.begin($0)) },
            update: { [weak self] in self?.sent.append(.update($0)) },
            end: { [weak self] in self?.sent.append(.end($0)) },
            cancel: { [weak self] in self?.sent.append(.cancel) }
        ))
        savedClock = synthesizer.clock
        synthesizer.clock = { [weak self] in self?.now ?? 0 }
        switcher = DesktopSwitcher()
        switcher.speed = { .fast }
        switcher.row = { DesktopRow(display: "A", count: 3, current: 0) }
        switcher.frameDuration = { 1.0 / 60 }
        switcher.isShortcutOn = { _ in true }
        switcher.pressShortcut = { _ in XCTFail("no shortcut here") }
        switcher.clock = { [weak self] in self?.now ?? 0 }
        switcher.schedule = { [weak self] _, work in self?.waiting.append(work) }
        switcher.log = { _ in }
        sent = []
    }

    override func tearDown() {
        waiting = []
        switcher = nil
        InputProcessor.shared.clearActiveBindings()
        synthesizer.clearTestingDriver()
        synthesizer.clock = savedClock
        super.tearDown()
    }

    private func turn() {
        let due = waiting
        waiting = []
        due.forEach { $0() }
    }

    /// A slide a few frames on.
    private func slideHalfWay() {
        sent = []
        XCTAssertTrue(switcher.takes(towardNext: true))
        for _ in 0..<4 {
            turn()
            now += 1.0 / 60
        }
        XCTAssertTrue(synthesizer.isActive)
        XCTAssertFalse(sent.contains(.end(0)))
    }

    /// Quit, Pause, sleep, another user and an event tap that starts over all come through
    /// `clearActiveBindings`; the displays' sleep and the screens through
    /// `surroundingsChanged`. All of it synchronously: the main queue may never run again.
    func testAStopPutsTheSlideAtItsEndAtOnce() {
        let stops: [(String, () -> Void)] = [
            ("Scrollio stops", { InputProcessor.shared.clearActiveBindings() }),
            ("the displays sleep", { InputProcessor.shared.surroundingsChanged(.displaysWentToSleep) }),
        ]
        for (name, stop) in stops {
            slideHalfWay()
            stop()
            XCTAssertEqual(sent.suffix(2), [.update(1.5), .end(0)], name)
            XCTAssertFalse(sent.contains(.cancel), name)
            XCTAssertFalse(synthesizer.isActive, name)
            let count = sent.count
            turn()
            turn()
            XCTAssertEqual(sent.count, count, name)
            now += 10
        }
        // A slide is no motion towards a view: a change of the desktop leaves it alone.
        slideHalfWay()
        InputProcessor.shared.surroundingsChanged(.activeSpaceChanged)
        XCTAssertTrue(synthesizer.isActive)
    }

    /// The wheel that follows takes no notice of a slide but to put it at its end: its roll is
    /// not swallowed. A hand's swipe it still waits for.
    func testTheWheelGoesOnFromTheEndOfTheSlide() {
        let follower = ThumbWheelFollower(spaceChanges: nil)
        var work: [() -> Void] = []
        follower.schedule = { delay, block in if delay <= 0 { work.append(block) } }
        follower.clock = { [weak self] in self?.now ?? 0 }
        follower.screen = { InteractiveGestureScreen(width: 1440, spaceCount: 3, frameDuration: 1.0 / 60) }
        slideHalfWay()
        XCTAssertEqual(follower.add(1, at: now, seenAt: now), .yes(newStroke: true))
        XCTAssertEqual(follower.state, .following)
        XCTAssertFalse(sent.contains(.end(0)), "nothing is sent inside the wheel's callback")
        let due = work
        work = []
        due.forEach { $0() }
        let end = sent.firstIndex(of: .end(0))
        XCTAssertEqual(end.map { sent[$0 - 1] }, .update(1.5))
        XCTAssertEqual(end.map { sent[$0 + 1] }, .begin(.horizontal))
        XCTAssertTrue(synthesizer.isHeld)
        follower.cancel()

        synthesizer.begin(axis: .horizontal)
        XCTAssertEqual(follower.add(1, at: now + 5, seenAt: now + 5), .yes(newStroke: true))
        XCTAssertEqual(follower.state, .waiting, "a hand's")
        follower.cancel()
    }

    /// What the log says of them.
    func testTheLogNamesTheSlide() {
        XCTAssertEqual(DockFollowHold.Reason.desktopSwitching.logText, "the desktop was being switched")
        XCTAssertEqual(DockFollowedMotion.desktopsSlideFinishedLine(.displaysSlept),
                       "Desktops: the slide was put at its end (the displays went to sleep)")
    }

    /// The shortcut a press is left to is the user's own, or the note when it is switched off.
    func testTheShortcutIsTheUsersOwn() {
        defer { SystemShortcut.setTestingSystemShortcutState(nil) }
        let executor = ShortcutExecutor()
        var keys: [CGKeyCode] = [], notices: [String] = []
        executor.setTestingKeyboardShortcutObserver { code, _, _ in keys.append(code) }
        executor.switchedOffNotice = { notices.append($0) }
        SystemShortcut.setTestingSystemShortcutState(SystemShortcut.SystemShortcutState(resolved: ["moveSpaceLeft": (code: 0, modifiers: 0x40000)]))
        executor.pressDesktopShortcut(DesktopSwitcher.action(towardNext: false))
        XCTAssertEqual(Set(keys), [0])
        executor.pressDesktopShortcut(DesktopSwitcher.action(towardNext: true))
        XCTAssertEqual(Set(keys), [0, 124])
        keys = []
        SystemShortcut.setTestingSystemShortcutState(SystemShortcut.SystemShortcutState(switchedOff: ["moveSpaceRight"]))
        executor.pressDesktopShortcut(DesktopSwitcher.action(towardNext: true))
        XCTAssertEqual(keys, [])
        XCTAssertEqual(notices, ["Desktop on the Right"])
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
            (nil, .macOS), (.nan, .macOS), (.infinity, .macOS), (-4, .macOS), (0, .macOS), (1.4, .macOS), (1, .fast), (2, .faster), (3, .instant), (4, .macOS), (99, .macOS), (1e300, .macOS),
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
        // A number that is none of them (a later version's, a typo): the default, not Instant.
        for odd in ["4", "7.2", "1.5", "-1"] {
            let contents = try read(#""desktopSwitchSpeed":"# + odd)
            XCTAssertEqual(contents.scrollNumbers["desktopSwitchSpeed"], 0, odd)
            XCTAssertEqual(contents.correctedValues, 1, odd)
            XCTAssertEqual(SettingsFileText.items(of: contents).map(\.text), ["Switching speed of desktops: Left to macOS"])
        }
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
