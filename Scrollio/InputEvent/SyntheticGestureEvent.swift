//
//  SyntheticGestureEvent.swift
//  Scrollio
//
//  The gesture events of a trackpad that Scrollio makes itself: a CGEvent of type 29 whose
//  field 110 says which gesture it is. Seen on macOS 26.6 and 27.3: apps take these from the
//  CGEvent's fields on both (the dock swipe, type 30, needs an IOHIDEvent on macOS 27:
//  DockSwipeSynthesizer.swift). Only builds events; who sends one posts it through its own
//  seam. Constants as in the public sources of LinearMouse (MIT) and Mac Mouse Fix.
//

import Cocoa

enum SyntheticGestureEvent {
    /// `NSEvent.EventType.gesture`. None of Scrollio's event taps listens to it.
    static let eventType: UInt32 = 29

    /// Field 110: the kind of gesture (IOHIDEventType).
    enum Kind: Int64 {
        /// Two fingers that spread or close (`kIOHIDEventTypeZoom`): AppKit makes a
        /// `.magnify` event of it.
        case zoom = 8
        /// The double-tap with two fingers (`kIOHIDEventTypeZoomToggle`): AppKit makes a
        /// `.smartMagnify` event of it.
        case zoomToggle = 22
    }

    /// Field 132 of a pinch. A `changed` without a `began` before it reaches no view.
    enum Phase: Int64 {
        case began = 1
        case changed = 2
        case ended = 4
        case cancelled = 8
    }

    static let kindField: UInt32 = 110
    static let magnificationField: UInt32 = 113
    static let phaseField: UInt32 = 132

    /// An event of `kind` at `location` (event coordinates; nil: where the pointer is),
    /// without modifier keys (those held belong to what triggered it) and marked as Scrollio's own.
    static func make(_ kind: Kind, at location: CGPoint? = nil) -> CGEvent? {
        guard let event = CGEvent(source: nil) else { return nil }
        // Type and field are private numbers, no cases of the Swift enums.
        event.type = unsafeBitCast(eventType, to: CGEventType.self)
        event.setIntegerValueField(field(kindField), value: kind.rawValue)
        event.flags = []
        if let location { event.location = location }
        event.setIntegerValueField(.eventSourceUserData, value: ScrollioEventMarker.syntheticCustom)
        return event
    }

    /// Smart Zoom: the app zooms in on what is at `location`, and out again the next time.
    static func smartZoom(at location: CGPoint? = nil) -> CGEvent? {
        return make(.zoomToggle, at: location)
    }

    /// One event of a pinch. `magnification` is this event's own change, as
    /// `NSEvent.magnification`: the app multiplies its scale by 1 + it.
    static func pinch(_ phase: Phase, magnification: Double = 0, at location: CGPoint? = nil) -> CGEvent? {
        guard let event = make(.zoom, at: location) else { return nil }
        event.setIntegerValueField(field(phaseField), value: phase.rawValue)
        event.setDoubleValueField(field(magnificationField), value: magnification)
        return event
    }

    static func field(_ rawValue: UInt32) -> CGEventField {
        return unsafeBitCast(rawValue, to: CGEventField.self)
    }
}
