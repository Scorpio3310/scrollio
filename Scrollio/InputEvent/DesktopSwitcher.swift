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
//    click for 0.65 to 0.8 s. macOS's own shortcut does nothing there. So nothing is sent
//    where there is no desktop that way.
//  - A swipe that ends like this can be followed at once by the next one: a press during a
//    slide puts the slide at its end and begins the next.
//
//  The window server names the new desktop some 20 to 40 ms after the end, so the row as it
//  will be is remembered for that long (`arrival`): a quick second press counts from there.
//
//  One swipe at a time: while someone else's runs (a gesture that follows the hand, the
//  thumb wheel's), the action presses the shortcut, as ever. What takes every swipe back
//  (Scrollio stops, the screens change, the displays sleep) takes this one back too, and a
//  gesture that begins one takes the Dock over: the slide then sends nothing more.
//
//  Main thread. Nothing is sent from inside the caller: a button's action runs in the event
//  tap's callback (`InputProcessor` posts after its callback for the same reason).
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

    /// A stored or imported number as the speed it means: the nearest one; something that is
    /// no number is the default.
    init(stored value: Double?) {
        guard let value, value.isFinite else {
            self = Self.defaultValue
            return
        }
        let number = min(max(value.rounded(), Self.range.lowerBound), Self.range.upperBound)
        self = DesktopSwitchSpeed(rawValue: Int(number)) ?? Self.defaultValue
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
    var frameDuration: () -> TimeInterval = { InteractiveGestureEnvironment.system.screen().frameDuration }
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
    }
    private var slide: Slide?

    /// Where the last slide ended, while the window server may still name a desktop it left.
    private struct Arrival {
        let display: String
        let count: Int
        let target: Int
        var left: Set<Int>
        let at: TimeInterval
    }
    private var arrival: Arrival?

    /// True for "Desktop on the Right", false for "Desktop on the Left", by the action's
    /// stored name; nil for every other action.
    static func direction(of identifier: String) -> Bool? {
        switch identifier {
        case SystemShortcut.moveSpaceRight.identifier: return true
        case SystemShortcut.moveSpaceLeft.identifier: return false
        default: return nil
        }
    }

    /// The action was run. True: the switch is Scrollio's (it begins on the next turn of the
    /// main queue, or there is no desktop that way). False: press the shortcut, as ever.
    func takes(towardNext: Bool) -> Bool {
        guard let duration = speed().duration, synthesizer.isAvailable else { return false }
        guard !synthesizer.isActive || isSliding, let row = row() else { return false }
        schedule(0) { [weak self] in
            self?.move(towardNext: towardNext, in: row, duration: duration)
        }
        return true
    }

    /// The swipe that runs is a slide of this file.
    private var isSliding: Bool {
        guard let slide else { return false }
        return synthesizer.isRunning(slide.swipe)
    }

    private func move(towardNext: Bool, in row: DesktopRow, duration: TimeInterval) {
        if isSliding { finish() }
        slide = nil
        // (Someone else's swipe began since the press: it has the Dock.)
        guard !synthesizer.isActive else { return }

        let current = current(in: row)
        let target = current + (towardNext ? 1 : -1)
        guard (0..<row.count).contains(target) else {
            log("Desktops: none further on, nothing sent (\(current + 1) of \(row.count))")
            return
        }
        synthesizer.begin(axis: .horizontal)
        let direction: Double = towardNext ? 1 : -1
        let slide = Slide(
            swipe: synthesizer.swipeNumber, startedAt: clock(), duration: duration, frame: max(frameDuration(), 1.0 / 240),
            whole: direction * DockSwipeGeometry.progressPerSpace(spaceCount: row.count),
            row: DesktopRow(display: row.display, count: row.count, current: current), target: target
        )
        self.slide = slide
        log("Desktops: \(current + 1) to \(target + 1) of \(row.count) in \(String(format: "%.2f", duration)) s")
        guard duration > 0 else {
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
            // Taken over, or taken back.
            slide = nil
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
        self.slide = nil
        synthesizer.update(progress: slide.whole)
        synthesizer.end(velocity: 0)
        var left: Set<Int> = [slide.row.current]
        if let arrival = currentArrival(in: slide.row) { left.formUnion(arrival.left) }
        left.remove(slide.target)
        arrival = Arrival(
            display: slide.row.display, count: slide.row.count, target: slide.target, left: left, at: clock()
        )
    }

    /// The current desktop of `row`: the one the last slide ended at while the window server
    /// still names one it left.
    private func current(in row: DesktopRow) -> Int {
        guard let arrival = currentArrival(in: row), arrival.left.contains(row.current) else { return row.current }
        return arrival.target
    }

    private func currentArrival(in row: DesktopRow) -> Arrival? {
        guard let arrival, arrival.display == row.display, arrival.count == row.count else { return nil }
        let since = clock() - arrival.at
        return since >= 0 && since < Self.arrivalWindow ? arrival : nil
    }
}
