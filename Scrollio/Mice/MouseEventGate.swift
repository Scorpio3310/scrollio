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
//  The scroll tap and the screen zoom's tap ask a second question the same way: "is this
//  event from a wheel in its high-resolution mode?" (`fineMultiplier`;
//  Scrollio/ScrollCore/FineWheel.swift). While no mouse is in it, which is so for everybody
//  who has not switched it on, that is one comparison.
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

    // MARK: - Wheels in their high-resolution mode

    /// Which events come from a wheel in its high-resolution mode, and how many counts make
    /// one click of it.
    struct FineWheels: Equatable {
        /// The counts in one click by the sender, for each connected mouse in the mode.
        var senders: [UInt64: Double] = [:]
        /// The counts in one click of a mouse that went away in the mode (it sleeps, or it is
        /// out of reach). When it comes back, macOS gives it a sender nobody has seen yet, and
        /// its wheel turns before Scrollio has read which mouse that is.
        var away: Double?
        /// The senders of every pointing device of the last read (a trackpad's too): none of
        /// these is the mouse that comes back.
        var known: Set<UInt64> = []
#if DEBUG
        /// The debug build's preference `fineWheelForEveryMouse`: every device counts as a
        /// wheel in the mode, with this many counts to a click. For a VM, whose mouse sends 30
        /// counts a notch. (Not an event a program posted.)
        var every: Double?
#endif

        var isEmpty: Bool { return !areConnected && away == nil }

        /// Whether such a wheel is there now, not only expected back.
        var areConnected: Bool {
#if DEBUG
            if every != nil { return true }
#endif
            return !senders.isEmpty
        }
    }

    /// Main thread only.
    private(set) static var fineWheels = FineWheels()
    /// `!fineWheels.isEmpty`, kept: the scroll tap asks it for every wheel event.
    private(set) static var hasFineWheels = false

    /// Main thread only (`MiceCenter`, and tests).
    static func setFineWheels(_ wheels: FineWheels) {
        fineWheels = wheels
        hasFineWheels = !wheels.isEmpty
    }

    /// The counts in one click when the event comes from a wheel in its high-resolution mode;
    /// nil for every other event.
    @inline(__always)
    static func fineMultiplier(_ event: CGEvent) -> Double? {
        return hasFineWheels ? multiplier(of: event) : nil
    }

    private static func multiplier(of event: CGEvent) -> Double? {
        let sender = UInt64(bitPattern: event.getIntegerValueField(senderField))
        // Never an event with a phase: that is a trackpad's, or the "ended" of a trackpad's
        // glide that macOS sends with the wheel's delta in it, right before the wheel's own
        // event (`ScrollHandover.carriesTheWheelsDelta`): its counts would count twice.
        guard sender != 0,
              event.getIntegerValueField(.scrollWheelEventScrollPhase) == 0,
              event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else { return nil }
        if let multiplier = fineWheels.senders[sender] { return multiplier }
#if DEBUG
        if let every = fineWheels.every { return every }
#endif
        guard let away = fineWheels.away, !fineWheels.known.contains(sender),
              event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return nil }
        return away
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
