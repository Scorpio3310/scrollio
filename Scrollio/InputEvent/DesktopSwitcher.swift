//
//  DesktopSwitcher.swift
//  Scrollio
//
//  "Switching speed" (Gestures › Desktops): how fast "Desktop on the Left" and "Desktop on
//  the Right" bring the next desktop, whoever runs them: a button, a key, a gesture, the
//  Shortcut Ring, the thumb wheel's steps.
//
//  macOS slides from one desktop to the next in about 0.55 s on a display of 60 Hz, and has
//  no setting for it. For nearly all of that time a click reaches no window: not the old
//  desktop's any more, not the new one's yet (measured on macOS 26.6 and 27.3 in virtual
//  machines, 2026-12-27: the new desktop is the current one, and takes the first click, 0.54
//  to 0.58 s after the keys; on a made-up second display of 120 Hz on 27.3 it was 0.94 to
//  0.96 s). "Left to macOS", the default, is that: the action presses the user's shortcut
//  for it, as ever, and nothing in this file runs.
//
//  With a speed chosen no shortcut is pressed. Scrollio sends the swipe a trackpad would
//  send (`DockSwipeSynthesizer`, as "Follow the hand" and the thumb wheel's "Follow the
//  wheel" do), all of it by itself: from nothing to one whole desktop in the chosen time,
//  and lets go there. The Dock has nothing left to animate then, and the new desktop takes
//  clicks some 20 ms later. The time is Scrollio's, by the clock, so it does not depend on
//  how often the display draws (0.17 s for "Faster" at 60 and at 120 Hz). With "Reduce
//  motion" the Dock fades from one desktop to the other over the same swipe.
//
//  What was measured for it, and is not obvious:
//  - The swipe ends at a whole desktop with a velocity of nothing. With any speed left there
//    the Dock overshoots and swings back, which takes longer than its own slide (0.6 to 1.3 s).
//  - What a whole desktop is depends on how many there are (`DockSwipeGeometry.progressPerSpace`).
//  - The value of the first event ("began") is where the swipe starts, not a step of it: a
//    swipe that begins and ends at a whole desktop, with nothing between, is slid by the Dock
//    in its own time (macOS 26). So "Instant" begins a little way in and moves on to the
//    whole before it ends.
//  - At the first and the last desktop the Dock lets such a swipe spring back, and takes no
//    click for 0.65 to 0.8 s. macOS's own shortcut does nothing there. So no swipe is sent
//    where there is no desktop that way.
//  - A swipe that ends like this can be followed at once by the next one: a press during a
//    slide puts the slide at its end and begins the next.
//
//  The window server names the new desktop some 20 to 40 ms after the end, so the row as it
//  will be is remembered for that long (`arrival`): a quick second press counts from there.
//
//  Another switch may still be drawn when a press comes, and the window server names the old
//  desktop until it is over. Of its own swipes Scrollio knows (a hand or the wheel let go, or
//  the shortcut was pressed here): until macOS tells the change, or for `settlingWindow`
//  where none comes, the press goes out as the shortcut, which macOS puts behind the switch
//  that runs. Of macOS's own slides (a shortcut pressed by hand, a trackpad, a click in the
//  Dock) nothing tells: `SLSManagedDisplayIsAnimating` was never true during one (asked every
//  0.5 ms, 27.3). The slide then begins on top of it, and that is counted right by the Dock:
//  one desktop more each time (27.3: 36 of 36 slides begun 100 and 300 ms after ⌃→ or after a
//  hand let go at 60 %). Only on the way to the first or the last desktop it costs a short swing
//  (0.1 to 0.3 s).
//
//  The shortcut is also the way while a hand or the wheel drives a swipe, where the row
//  cannot be read, and at the end of the row as the window server names it: it may be a step
//  behind, and at the real end macOS does nothing with the shortcut. (Nothing is sent there
//  right after a slide, whose end is known, and with the shortcut switched off in System
//  Settings.)
//
//  A slide is never taken back half-way (`DockSwipeSynthesizer.begin(axis:completion:)`):
//  what would cancel a swipe (Scrollio stops, quits or pauses, an event tap starts over, the
//  screens change, the displays sleep) and a hand or the wheel that begins its own put it at
//  its end, at once and with no speed. A swipe that is never ended (Scrollio was killed in
//  the middle) leaves the display between two desktops, and no window gets a click, until
//  the next switch, however it is made; that one goes on from there.
//
//  Main thread. Nothing is sent, and the window server is not asked, inside the caller: a
//  button's action runs in the event tap's callback (`InputProcessor` posts after its
//  callback for the same reason).
//

import Cocoa

// MARK: - The setting

/// "Switching speed". Stored as its number (`OptionItem.Desktops.SwitchSpeed`): never
/// renumber one.
enum DesktopSwitchSpeed: Int, CaseIterable, Equatable {
    /// "Left to macOS": the shortcut is pressed and macOS slides the desktops its own way.
    case macOS = 0
    case fast = 1
    case faster = 2
    /// No slide.
    case instant = 3

    static let defaultValue = DesktopSwitchSpeed.macOS

    /// How long the slide takes (s); nil: it is not Scrollio's.
    var duration: TimeInterval? {
        switch self {
        case .macOS: return nil
        case .fast: return 0.3
        case .faster: return 0.15
        case .instant: return 0
        }
    }

    /// The numbers a store or a settings file may hold.
    static let range: ClosedRange<Double> = 0...3

    /// A stored or imported number as the speed it means. Any other number (a speed of a
    /// later version, perhaps) and what is no number is the default: a speed nobody chose
    /// must not come of it.
    init(stored value: Double?) {
        self = value.flatMap(Int.init(exactly:)).flatMap(DesktopSwitchSpeed.init(rawValue:)) ?? Self.defaultValue
    }

    var titleKey: String {
        switch self {
        case .macOS: return "gestures-desktops-speed-macos"
        case .fast: return "gestures-desktops-speed-fast"
        case .faster: return "gestures-desktops-speed-faster"
        case .instant: return "gestures-desktops-speed-instant"
        }
    }

    var localizedName: String {
        return NSLocalizedString(titleKey, comment: "")
    }
}

// MARK: - The row of desktops

/// The desktops (full-screen apps among them) of one display, left to right, and which of
/// them is the current one.
struct DesktopRow: Equatable {
    var display: String
    var count: Int
    /// From 0.
    var current: Int
}

// MARK: - The switcher

final class DesktopSwitcher {
    static let shared = DesktopSwitcher()

    // The seams: tests replace them.
    var speed: () -> DesktopSwitchSpeed = { Options.shared.desktopSwitchSpeed }
    /// The swipe the Dock follows, shared with the gesture holds and the thumb wheel.
    var synthesizer: DockSwipeSynthesizer = .shared
    /// The desktops of the display under the pointer, whose desktop a swipe moves; nil when
    /// macOS does not say.
    var row: () -> DesktopRow? = { DockSwipeGeometry.desktopRowUnderPointer() }
    /// One refresh of that display (s).
    var frameDuration: () -> TimeInterval = { DockSwipeGeometry.frameDurationUnderPointer() }
    var isShortcutOn: (_ towardNext: Bool) -> Bool = {
        !SystemShortcut.isSwitchedOffInSystemSettings(DesktopSwitcher.action(towardNext: $0).identifier)
    }
    /// Presses the user's shortcut for the action, as with "Left to macOS".
    var pressShortcut: (_ towardNext: Bool) -> Void = {
        ShortcutExecutor.shared.pressDesktopShortcut(DesktopSwitcher.action(towardNext: $0))
    }
    var clock: () -> TimeInterval = { InteractiveGestureEnvironment.system.now() }
    /// Runs work on the main queue after a delay, never inside the caller.
    var schedule: (TimeInterval, @escaping () -> Void) -> Void = { InteractiveGestureEnvironment.system.schedule($0, $1) }
    var log: (String) -> Void = { AppSystemLog.note($0) }

    /// How far in a swipe begins that has no slide.
    static let firstMovement = 0.01
    /// How long the desktop a slide ended at is taken for the current one while the window
    /// server still names one that was left (it names the new one some 20 to 40 ms after
    /// the end; after this long, whatever it says is so).
    static let arrivalWindow: TimeInterval = 0.4
    /// How long a switch that Scrollio began in another way counts as still being drawn when
    /// macOS tells of no change (a swipe that went back).
    static let settlingWindow: TimeInterval = 1

    /// An action that was run and not carried out yet.
    private struct Press {
        let towardNext: Bool
        let duration: TimeInterval
    }

    private struct Slide {
        /// The synthesizer's number of the swipe.
        let swipe: Int
        let startedAt: TimeInterval
        let duration: TimeInterval
        let frame: TimeInterval
        /// The progress of one whole desktop, with the direction's sign.
        let whole: Double
        let row: DesktopRow
        let target: Int
        /// The desktops it leaves: its own start, and where a slide right before it came from.
        let left: Set<Int>
    }
    private var slide: Slide?
    /// The number of the last swipe that was a slide.
    private var lastSlide: Int?

    /// Where the last slide ended, while the window server may still name a desktop it left.
    private struct Arrival {
        let slide: Slide
        let at: TimeInterval
    }
    private var arrival: Arrival?
    /// When the shortcut was last pressed for an action here, and when macOS last said that
    /// the desktop in use changed.
    private var shortcutAt = -TimeInterval.infinity
    private var desktopChangedAt = -TimeInterval.infinity

    private let desktopChanges: NotificationCenter?
    private var changeObserver: NSObjectProtocol?

    /// - desktopChanges: where macOS tells a change of the desktop in use; none under XCTest
    ///   (tests call `desktopDidChange` themselves).
    init(desktopChanges: NotificationCenter? = ThumbWheelFollower.systemSpaceChanges) {
        self.desktopChanges = desktopChanges
        changeObserver = desktopChanges?.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.desktopDidChange()
        }
    }

    deinit {
        if let changeObserver { desktopChanges?.removeObserver(changeObserver) }
    }

    /// True for "Desktop on the Right", false for "Desktop on the Left", by the action's
    /// stored name; nil for every other action.
    static func direction(of identifier: String) -> Bool? {
        switch identifier {
        case SystemShortcut.moveSpaceRight.identifier: return true
        case SystemShortcut.moveSpaceLeft.identifier: return false
        default: return nil
        }
    }

    static func action(towardNext: Bool) -> SystemShortcut.Shortcut {
        return towardNext ? SystemShortcut.moveSpaceRight : SystemShortcut.moveSpaceLeft
    }

    /// The action was run. True: it is carried out here, from the next turn of the main queue
    /// on. False: press the shortcut, as ever.
    func takes(towardNext: Bool) -> Bool {
        guard let duration = speed().duration, synthesizer.isAvailable else { return false }
        let press = Press(towardNext: towardNext, duration: duration)
        schedule(0) { [weak self] in self?.carryOut(press) }
        return true
    }

    /// macOS changed the desktop in use: a switch that was being drawn is over.
    func desktopDidChange() {
        desktopChangedAt = clock()
    }

    // MARK: - A press

    private func carryOut(_ press: Press) {
        if isSliding { finish() }
        noteSlideEndedBySomeoneElse()
        guard !synthesizer.isActive else {
            leaveToMacOS(press, because: "another swipe runs")
            return
        }
        guard let row = row() else {
            leaveToMacOS(press, because: "macOS does not say which desktops there are")
            return
        }
        // (Between the end of a slide and the window server's word nothing else runs.)
        let arrived = lastArrival(in: row)
        if arrived == nil, isSettling, isShortcutOn(press.towardNext) {
            leaveToMacOS(press, because: "another switch is still going on")
            return
        }
        let current = arrived?.target ?? row.current
        let target = current + (press.towardNext ? 1 : -1)
        guard (0..<row.count).contains(target) else {
            let place = "none further on, \(current + 1) of \(row.count)"
            // The window server may be a step behind (a slide of macOS's own): macOS counts right.
            // Where a slide of this file has just ended is known.
            // (Not a switch that has to settle: mostly there is none, and the way back at once
            // after one press too many has to be as quick as every other.)
            if arrived == nil, isShortcutOn(press.towardNext) {
                log("Desktops: the shortcut was pressed (\(place))")
                pressShortcut(press.towardNext)
            } else {
                log("Desktops: nothing sent (\(place))")
            }
            return
        }
        begin(
            press, from: DesktopRow(display: row.display, count: row.count, current: current), to: target,
            leaving: (arrived?.left ?? []).union([current]).subtracting([target])
        )
    }

    /// A switch that Scrollio began, but not as a slide, is still being drawn: a hand or the
    /// wheel let a swipe go (or it was taken back), or the shortcut was pressed here, and
    /// macOS has not told a change since.
    private var isSettling: Bool {
        var began = shortcutAt
        if let last = synthesizer.lastDesktopsSwipe, last.number != lastSlide { began = max(began, last.at) }
        return clock() - began < Self.settlingWindow && desktopChangedAt < began
    }

    /// The press goes out as the shortcut (or, where that is switched off, as the note that
    /// says so).
    private func leaveToMacOS(_ press: Press, because reason: String) {
        log("Desktops: the shortcut was pressed (\(reason))")
        shortcutAt = clock()
        pressShortcut(press.towardNext)
    }

    // MARK: - The slide

    /// The swipe that runs is a slide of this file.
    private var isSliding: Bool {
        guard let slide else { return false }
        return synthesizer.isRunning(slide.swipe)
    }

    private func begin(_ press: Press, from row: DesktopRow, to target: Int, leaving left: Set<Int>) {
        let direction: Double = press.towardNext ? 1 : -1
        let whole = direction * DockSwipeGeometry.progressPerSpace(spaceCount: row.count)
        synthesizer.begin(axis: .horizontal, completion: whole)
        lastSlide = synthesizer.swipeNumber
        slide = Slide(
            swipe: synthesizer.swipeNumber, startedAt: clock(), duration: press.duration,
            frame: max(frameDuration(), 1.0 / 240), whole: whole, row: row, target: target, left: left
        )
        log("Desktops: \(row.current + 1) to \(target + 1) of \(row.count) in \(String(format: "%.2f", press.duration)) s")
        guard press.duration > 0 else {
            synthesizer.update(progress: direction * Self.firstMovement)
            finish()
            return
        }
        draw()
    }

    /// One frame: where the slide is at the end of the refresh that begins now, and its end
    /// when that is the whole way.
    private func draw() {
        guard let slide, isSliding else {
            noteSlideEndedBySomeoneElse()
            return
        }
        let share = min(1, (clock() - slide.startedAt + slide.frame) / slide.duration)
        guard share < 1 else {
            finish()
            return
        }
        synthesizer.update(progress: slide.whole * Self.eased(share))
        schedule(slide.frame) { [weak self] in
            guard let self, self.slide?.swipe == slide.swipe else { return }
            self.draw()
        }
    }

    /// Quick at first, slower towards the end, as macOS slides.
    static func eased(_ share: Double) -> Double {
        let rest = 1 - min(max(share, 0), 1)
        return 1 - rest * rest
    }

    /// Puts the slide at the whole desktop and lets go there.
    private func finish() {
        guard let slide else { return }
        synthesizer.update(progress: slide.whole)
        synthesizer.end(velocity: 0)
        self.slide = nil
        arrival = Arrival(slide: slide, at: clock())
    }

    /// Someone else put the slide at its end (a stop, or a swipe of a hand or the wheel that
    /// began): it arrived all the same.
    private func noteSlideEndedBySomeoneElse() {
        guard let slide, !isSliding else { return }
        self.slide = nil
        guard let last = synthesizer.lastDesktopsSwipe, last.number == slide.swipe else { return }
        arrival = Arrival(slide: slide, at: last.at)
    }

    /// The last slide, while the window server still names a desktop it left: `row` will be as
    /// the slide has it. Nil once it is a step further, after `arrivalWindow`, and when
    /// Scrollio began another switch since.
    private func lastArrival(in row: DesktopRow) -> Slide? {
        guard let arrival, arrival.slide.row.display == row.display, arrival.slide.row.count == row.count,
              arrival.slide.left.contains(row.current), arrival.at > shortcutAt,
              synthesizer.lastDesktopsSwipe?.number == arrival.slide.swipe else { return nil }
        return (0..<Self.arrivalWindow).contains(clock() - arrival.at) ? arrival.slide : nil
    }
}
