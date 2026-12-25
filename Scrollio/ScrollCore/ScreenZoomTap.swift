//
//  ScreenZoomTap.swift
//  Scrollio
//  "Reverse screen zoom" (Scrolling › Advanced): turns round the zoom macOS makes while a key
//  is held and the wheel turned (System Settings › Accessibility › Zoom).
//
//  While that key is held macOS sends the wheel as an event of its own kind (`NX_ZOOM`), and
//  no scroll event at all: the scroll tap never sees it, and "Reverse wheel direction" does
//  nothing to the zoom. macOS decides which key it is and when it zooms, so nothing here asks
//  for a key. Only a tap at the HID place changes the zoom; at the two session places the
//  event can be changed as well, and the zoom stays as it was (measured on macOS 26.6 and
//  27.3). So this is a small tap of its own, there only while the switch is on and the cores
//  run: with the switch off nothing is made.
//
//  The trap in the event: the fixed-point delta of this kind of event is read and written as
//  an integer. Its Double accessors give and take the raw number here (786432 for 12), and
//  written back that way it ends at the limit of its type. `ScrollEvent.reverseY` does
//  exactly that, rightly so for a scroll event, and cannot be used here.
//

import Cocoa

/// Main thread only, as every event tap: the cores, the Scrolling pane and an import call it.
final class ScreenZoomTap {

    static let shared = ScreenZoomTap()

    /// `NX_ZOOM` of IOLLEvent.h, "scroll wheel zoom". `CGEventType` has no name for it.
    static let eventType: UInt32 = 28
    static let eventMask = CGEventMask(1) << CGEventMask(eventType)

    /// Whether the user turned the switch on. Tests give their own.
    var isWanted: () -> Bool = { Options.shared.reversesScreenZoom }
    /// Makes the tap, started. Under XCTest one that listens to nothing.
    var makeTap: () throws -> PointerMotionTap = AppRuntime.isRunningXCTest
        ? { InertPointerMotionTap() }
        : { try ScreenZoomTap.makeSystemTap() }

    /// The tap while there is one: the switch is on and the cores run.
    private(set) var tap: PointerMotionTap?
    private var coresRun = false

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
            ScreenZoomTap.reverse(event)
        }
        return Unmanaged.passUnretained(event)
    }

    // MARK: - The event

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
