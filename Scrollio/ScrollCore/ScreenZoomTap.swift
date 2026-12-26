//
//  ScreenZoomTap.swift
//  Scrollio
//  The zoom macOS makes while a key is held and the wheel turned (System Settings ›
//  Accessibility › Zoom): "Reverse screen zoom" (Scrolling › Advanced) turns it round, and a
//  wheel in its high-resolution mode (Mouse › Scroll wheel) zooms by its clicks.
//
//  While that key is held macOS sends the wheel as an event of its own kind (`NX_ZOOM`), and
//  no scroll event at all: the scroll tap never sees it, and "Reverse wheel direction" does
//  nothing to the zoom. macOS decides which key it is and when it zooms, so nothing here asks
//  for a key. Only a tap at the HID place changes the zoom; at the two session places the
//  event can be changed as well, and the zoom stays as it was (measured on macOS 26.6 and
//  27.3). So this is a small tap of its own, there only while the cores run and either the
//  switch is on or a connected wheel is in the mode: for everybody else nothing is made.
//
//  macOS knows nothing of the mode and zooms by a click, or more, for each count of such a
//  wheel. Its events are put together to whole clicks here (`FineWheelReader`): what is under
//  a click is dropped, and a dropped event zooms nothing.
//
//  Two traps in the event:
//  - The fixed-point delta of this kind of event is read and written as an integer. Its
//    Double accessors give and take the raw number here (786432 for 12), and written back that
//    way it ends at the limit of its type. `ScrollEvent.reverseY` and `writeWholeClicks` do
//    exactly that, rightly so for a scroll event, and cannot be used here.
//  - At the HID place its timestamp is in ticks of the mach clock, not in the nanoseconds it
//    has at the session places. When it comes is taken from the clock instead.
//

import Cocoa

/// Main thread only, as every event tap: the cores, the Scrolling pane and an import call it.
final class ScreenZoomTap {

    static let shared = ScreenZoomTap()

    /// `NX_ZOOM` of IOLLEvent.h, "scroll wheel zoom". `CGEventType` has no name for it.
    static let eventType: UInt32 = 28
    static let eventMask = CGEventMask(1) << CGEventMask(eventType)

    /// Whether there is something to do: the user turned the switch on, or a connected wheel is
    /// in its high-resolution mode. (A mouse that sleeps in the mode is no reason: the tap comes
    /// back with it, as soon as macOS lists it again.) Tests give their own.
    var isWanted: () -> Bool = { Options.shared.reversesScreenZoom || MouseEventGate.fineWheels.areConnected }
    /// Makes the tap, started. Under XCTest one that listens to nothing.
    var makeTap: () throws -> PointerMotionTap = AppRuntime.isRunningXCTest
        ? { InertPointerMotionTap() }
        : { try ScreenZoomTap.makeSystemTap() }

    /// The tap while there is one: it is wanted and the cores run.
    private(set) var tap: PointerMotionTap?
    private var coresRun = false
    /// Puts the counts of a wheel in its high-resolution mode together. One of its own: a turn
    /// that began as scrolling is no part of a zoom.
    private var fineWheel = FineWheelReader()
    /// When an event comes (s). Tests give their own.
    var clock: () -> TimeInterval = { Double(ScrollEventClock.uptimeNanoseconds()) / 1_000_000_000 }

    /// The cores started (`ScrollCore.enable`).
    func start() {
        coresRun = true
        refresh()
    }

    /// The cores stop: an active tap never stays behind (`ScrollCore.disable`).
    func stop() {
        coresRun = false
        refresh()
    }

    /// Makes the tap when it is wanted, lets it go when it is not. Without a change nothing
    /// happens. A tap that cannot be made leaves everything else as it is: `Interceptor`
    /// writes the line, and the next start or change of the scroll settings tries again.
    func refresh() {
        assertMainThread()
        if coresRun && isWanted() {
            guard tap == nil else { return }
            tap = try? makeTap()
        } else if let running = tap {
            // Off at once, let go on the next turn of the main queue: when a restart after a
            // timeout finds the Accessibility access gone, this runs inside the tap's callback.
            tap = nil
            fineWheel.reset()
            running.stop()
            DispatchQueue.main.async {
                withExtendedLifetime(running) {}
            }
        }
    }

    /// The switch was clicked, reset or imported: all of them tell the observers of the scroll
    /// settings. Once, at launch.
    func followSettings(of options: Options = .shared) {
        options.observe([.scroll]) { [weak self] _ in
            self?.refresh()
        }
    }

    /// The app's tap. Tests pass a system of their own, and so see what is asked of macOS
    /// without a real tap.
    static func makeSystemTap(system: EventTapSystem = .live) throws -> PointerMotionTap {
        let interceptor = try Interceptor(
            event: eventMask,
            handleBy: callback,
            listenOn: .cghidEventTap,
            placeAt: .tailAppendEventTap,
            for: .defaultTap,
            system: system
        )
        interceptor.shouldRestart = { ScreenZoomTap.shared.tap != nil }
        return interceptor
    }

    private static let callback: CGEventTapCallBack = { _, type, event, _ in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            EventTapDisableLog.note(.screenZoom, type)
            if type == .tapDisabledByTimeout {
                (ScreenZoomTap.shared.tap as? Interceptor)?.restartUnlessThrottled()
            }
        } else if type.rawValue == ScreenZoomTap.eventType {
            guard ScreenZoomTap.shared.goesOn(event) else { return nil }
        }
        return Unmanaged.passUnretained(event)
    }

    // MARK: - The event

    /// Makes of a zoom event what macOS is to zoom by. false: it is dropped, because a wheel in
    /// its high-resolution mode completed no click with it. No allocation, no log.
    func goesOn(_ event: CGEvent) -> Bool {
        guard !MouseEventGate.isLeftToMacOS(event) else { return true }
        if let multiplier = MouseEventGate.fineMultiplier(event) {
            // ("Scrolling speed" as the scroll tap has it: it is never read for an event.)
            fineWheel.scaling = ScrollCore.shared.fineWheel.scaling
            switch fineWheel.read(event, multiplier: multiplier, at: clock()) {
            case .notTheWheel:
                break
            case .held:
                return false
            case .turned(let turn, let acrossAxis2):
                guard let clicks = turn.wholeClicks else { return false }
                Self.write(clicks, to: event, acrossAxis2: acrossAxis2)
            }
        }
        if Options.shared.reversesScreenZoom {
            Self.reverse(event)
        }
        return true
    }

    /// The deltas of whole clicks, as macOS writes those of an ordinary wheel into this kind of
    /// event. The line delta first: writing it writes the other two as well.
    private static func write(_ clicks: (lines: Int64, points: Double, fixedPoint: Double), to event: CGEvent, acrossAxis2: Bool) {
        let points = Int64(clicks.points), fixedPoint = Int64((clicks.fixedPoint * 65536).rounded())
        if acrossAxis2 {
            event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: clicks.lines)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: points)
            event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis2, value: fixedPoint)
        } else {
            event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: clicks.lines)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: points)
            event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1, value: fixedPoint)
        }
    }

    /// Turns a zoom event round, unless it comes from a mouse left to macOS (Mouse › Mice) or
    /// has the form of a trackpad's or a Magic Mouse's. The zoom follows the line delta; the
    /// other two say the same distance and turn with it. No allocation, no log.
    static func reverse(_ event: CGEvent) {
        guard !MouseEventGate.isLeftToMacOS(event), !hasTrackpadForm(event) else { return }
        // All three are read first: writing the line delta writes the other two as well.
        let line = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let point = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let fixedPoint = event.getIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -line)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: -point)
        event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -fixedPoint)
    }

    /// By the fields alone. `ScrollEvent.isTrackpad(with:)` also looks for the process of
    /// Logitech Options, whose events are posted: macOS makes no zoom of a posted event.
    /// (What a real trackpad and a Magic Mouse send while the key is held was not measured:
    /// this takes it to have a phase, as every scroll event of theirs has.)
    private static func hasTrackpadForm(_ event: CGEvent) -> Bool {
        return ScrollEvent.isTrackpad(
            scrollPhase: event.getDoubleValueField(.scrollWheelEventScrollPhase),
            momentumPhase: event.getDoubleValueField(.scrollWheelEventMomentumPhase),
            scrollCount: event.getDoubleValueField(.scrollWheelEventScrollCount),
            isContinuous: event.getDoubleValueField(.scrollWheelEventIsContinuous)
        )
    }
}
