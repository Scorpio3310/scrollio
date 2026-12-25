//
//  MouseEventGate.swift
//  Scrollio
//  The event taps' question "is this event from a mouse that is left to macOS?" (Mouse ›
//  Mice). Asked by the scroll tap for every wheel event, by the screen zoom's tap for every
//  zoom event and by the button taps for every press, so it is one read of an integer field
//  and, only while some mouse is left to macOS, one look into a small set: no allocation, no
//  lock, no log.
//
//  The set holds the sender ids of the connected mice that are left to macOS
//  (`ConnectedMice.senders`); `MiceCenter` replaces it on the main thread when mice come
//  and go or a choice changes. The taps run on the main thread too, so nothing else
//  touches it.
//

import CoreGraphics

enum MouseEventGate {

    /// The CGEvent field that carries the registry entry id of the HID event service the
    /// event came from: field 87, which the headers do not name (see `ConnectedMice`).
    /// 0 in an event a program posted.
    static let senderField = CGEventField(rawValue: 87)!

    /// The senders of the mice left to macOS. Main thread only.
    private(set) static var leftOutSenders: Set<UInt64> = []

    /// Main thread only (`MiceCenter`, and tests).
    static func setLeftOutSenders(_ senders: Set<UInt64>) {
        leftOutSenders = senders
    }

    /// Whether the event came from a mouse that is left to macOS. False for an event a
    /// program posted, and right away while no mouse is left to macOS.
    @inline(__always)
    static func isLeftToMacOS(_ event: CGEvent) -> Bool {
        if leftOutSenders.isEmpty { return false }
        let sender = UInt64(bitPattern: event.getIntegerValueField(senderField))
        return sender != 0 && leftOutSenders.contains(sender)
    }
}

/// The buttons whose press a tap let through because its mouse is left to macOS, so that
/// tap lets the release of that press through too, without matching it: matched by its
/// button number alone, it would let go of what another mouse holds with the same button
/// (two mice with a middle button: one holds Drag to Scroll, the other is left to macOS
/// and clicks). A press taken before the mouse was left to macOS is not here, and its
/// release lets go of it as before. One per tap (the buttons tap, the scroll keys tap): a
/// bit per button number (0 to 63), no allocation; main thread, as the taps.
struct MouseGatePassedPresses {

    private var buttons: UInt64 = 0

    /// The press of `button` went on to macOS untouched.
    mutating func notePassed(_ button: Int64) {
        guard (0..<64).contains(button) else { return }
        buttons |= 1 << UInt64(button)
    }

    /// Whether this release of `button`, from a mouse left to macOS, is that of a press let
    /// through: then it goes on untouched as well, once.
    mutating func takeRelease(_ button: Int64) -> Bool {
        guard (0..<64).contains(button) else { return false }
        let bit: UInt64 = 1 << UInt64(button)
        guard buttons & bit != 0 else { return false }
        buttons &= ~bit
        return true
    }
}
