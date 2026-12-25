//
//  PinchZoom.swift
//  Scrollio
//
//  The Zoom key of "While you hold a key": while it is held the main wheel pinches, as two
//  fingers on a trackpad do, instead of scrolling (`ScrollCore.takesForZoom`).
//
//  What macOS does with such a pinch, seen on macOS 26.6 and 27.3:
//  - It zooms around the pointer, and only in the app in front: AppKit leaves a pinch in an
//    app behind it alone, however it is sent.
//  - It stays with the app it began in until its `ended`, wherever the pointer goes. So a
//    wheel that goes on over another app ends it first (`turned`).
//  - Safari draws the page sharp, and commits its scale, at `ended`; Preview keeps a picture
//    or a PDF at its actual size for the rest of a pinch that reaches it. So a pinch ends
//    when the wheel rests (`PinchZoomMotion`), not when the key is let go.
//  - Safari zooms out 1.6 times as fast as in (26.6: six clicks in, about four back). That
//    is its own way with a pinch, and is left to it.
//
//  The motion is a sum of logarithms (`PinchZoomMotion`): in what is posted, as many clicks
//  back undo as many clicks forth. A pinch in progress must be ended by someone: its frames
//  end it, a click, the wheel without the key, a finger on the trackpad, and the cores' stop.
//
//  Main thread only: the scroll tap's callback adds to it, the screen's frames post.
//

import CoreGraphics
import Foundation
import QuartzCore

/// Every number of the Zoom key.
enum PinchZoomTuning {
    /// What one click adds, as a logarithm: six clicks double the size.
    static let perClick = log(2.0) / 6
    /// The share of what waits that goes out per 60 Hz frame (`ScrollMotion.transition` for
    /// other rates): one click is spread over about a quarter of a second.
    static let easePerFrame = 0.25
    /// No more than this waits (a factor of 1.35). It is the ceiling of the speed too: a
    /// wheel that spins freely doubles the size about every 0.15 s, no faster, and the zoom
    /// stands still a third of a second after the wheel.
    static let mostWaiting = 0.3
    /// Less than this left (a thousandth of the size) goes out at once, and the pinch ends.
    static let restDistance = 0.001
    /// An event of a continuous wheel (a driver's) counts by its points: this many make a click.
    static let pointsPerClick = 30.0
    /// After the key is let go the wheel scrolls again once it has rested this long (s): the
    /// rest of a flick, or of a wheel that spins freely, does not run the page away.
    static let turnRest: TimeInterval = 0.1
    /// Frames that stay away this long (s) come no more (the screen is gone).
    static let framesLost: TimeInterval = 0.5
}

/// What the wheel asked for and what has gone out of it. Pure.
struct PinchZoomMotion: Equatable {

    /// What is still to go out, as a logarithm: positive zooms in.
    private(set) var waiting = 0.0

    var isAtRest: Bool { return waiting == 0 }

    mutating func turn(clicks: Double) {
        guard clicks.isFinite else { return }
        let most = PinchZoomTuning.mostWaiting
        waiting = min(most, max(-most, waiting + clicks * PinchZoomTuning.perClick))
    }

    /// One frame of `interval` seconds.
    /// - Returns: its magnification, as an app takes it: its scale × (1 + this).
    mutating func frame(interval: Double) -> Double {
        var step = waiting * ScrollMotion.transition(PinchZoomTuning.easePerFrame, frameInterval: interval)
        if (waiting - step).magnitude < PinchZoomTuning.restDistance { step = waiting }
        waiting -= step
        return exp(step) - 1
    }
}

/// One wheel event as clicks of zoom.
enum PinchZoomWheel {

    /// Whether macOS turned the event's deltas round for Natural scrolling (field 137, what
    /// `NSEvent.isDirectionInvertedFromDevice` reads).
    static let invertedField = CGEventField(rawValue: 137)!

    /// How many clicks the event is worth: positive for a wheel turned away from the user,
    /// which zooms in, whatever Natural scrolling and "Reverse wheel direction" say. One for
    /// a slow click, up to two for a fast one, as the thumb wheel's functions count
    /// (`ThumbWheelStepper.units`). With ⇧ held macOS sends the main wheel's turn sideways:
    /// then that delta counts. The event as it arrived, before any reverse.
    /// - Parameter fine: the turn in clicks where it is known more exactly than the event
    ///   says it (a wheel that reports parts of a click), signed as the event's deltas are:
    ///   it counts as it is, a fast one for no more. Nil: the event's own.
    static func clicks(of event: CGEvent, fine: Double? = nil) -> Double {
        let clicks = fine ?? wholeClicks(of: event)
        return event.getIntegerValueField(invertedField) != 0 ? -clicks : clicks
    }

    private static func wholeClicks(of event: CGEvent) -> Double {
        let vertical = clicks(of: event, line: .scrollWheelEventDeltaAxis1,
                              fixed: .scrollWheelEventFixedPtDeltaAxis1, point: .scrollWheelEventPointDeltaAxis1)
        if vertical != 0 { return vertical }
        return clicks(of: event, line: .scrollWheelEventDeltaAxis2,
                      fixed: .scrollWheelEventFixedPtDeltaAxis2, point: .scrollWheelEventPointDeltaAxis2)
    }

    private static func clicks(of event: CGEvent, line: CGEventField, fixed: CGEventField, point: CGEventField) -> Double {
        let points = event.getDoubleValueField(point)
        if event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0, points != 0 {
            return points.isFinite ? points / PinchZoomTuning.pointsPerClick : 0
        }
        let lines = ThumbWheelStepper.lines(
            lineDelta: event.getIntegerValueField(line), fixedDelta: event.getDoubleValueField(fixed), pointDelta: points
        )
        let size = ThumbWheelStepper.units(lines: lines, accelerates: true)
        return lines < 0 ? -size : size
    }
}

/// The pinch the wheel makes.
final class PinchZoomController {

    /// The controller, once the Zoom key was first used. Nil for everyone else.
    private(set) static var existing: PinchZoomController?

    static var shared: PinchZoomController {
        if let existing { return existing }
        let controller = PinchZoomController(environment: .system)
        existing = controller
        return controller
    }

    #if DEBUG
    /// Makes `shared` this controller, or none (nil).
    static func setTestingShared(_ controller: PinchZoomController?) {
        existing?.end(.stopped)
        existing = controller
    }
    #endif

    /// Why a pinch ended, for its line.
    enum Ending: String {
        case rested = "the wheel rested"
        case anotherApp = "the wheel went on in another app"
        case wheelScrolls = "the wheel scrolls again"
        case leftClick = "left click"
        case fingerOnTrackpad = "a finger on the trackpad"
        case framesLost = "the screen sent no frames"
        case stopped = "stopped"
    }

    /// What the controller reaches out of itself with; under XCTest `system` does nothing.
    struct Environment {
        /// Seconds, monotonic.
        var now: () -> TimeInterval
        /// Asks for a call per frame of the screen at a place (event coordinates).
        var startFrames: (CGPoint, @escaping () -> Void) -> PointerScrollFrames?
        var post: (SyntheticGestureEvent.Phase, Double) -> Void
        var stopWheelGlide: () -> Void
        /// The one line of a pinch, made when it is written.
        var log: (@escaping () -> String) -> Void

        static var system: Environment {
            let inert = AppRuntime.isRunningXCTest
            return Environment(
                now: { CACurrentMediaTime() },
                startFrames: inert ? { _, _ in nil } : { PointerScrollDisplayLinkFrames(at: $0, step: $1) },
                // No place: it goes where the pointer is, and leaves the pointer alone.
                post: inert ? { _, _ in } : {
                    SyntheticGestureEvent.pinch($0, magnification: $1)?.post(tap: .cgSessionEventTap)
                },
                stopWheelGlide: {
                    if ScrollPoster.shared.isGliding { ScrollPoster.shared.stop(reason: .zoomKey) }
                },
                log: { line in DispatchQueue.main.async { ScrollSystemLog.noteZoom(line()) } }
            )
        }
    }

    private struct Pinch {
        /// The process whose window the wheel turned over.
        let process: Int64
        let startedAt: TimeInterval
        var lastStep: TimeInterval
        var motion = PinchZoomMotion()
        /// `began` went out: `ended` must follow.
        var isOpen = false
        var events = 0
        var frames = 0
        var scale = 1.0
    }

    private let environment: Environment
    private var pinch: Pinch?
    private var frames: PointerScrollFrames?

    init(environment: Environment) {
        self.environment = environment
    }

    /// The wheel turned by `clicks` over a window of `process`. Called from the scroll tap's
    /// callback: the frames post, and only the end of a pinch that is over goes out here.
    func turned(clicks: Double, process: Int64, at place: CGPoint) {
        guard clicks != 0, clicks.isFinite else { return }
        let now = environment.now()
        if let pinch {
            if pinch.process != process {
                end(.anotherApp)
            } else if now - pinch.lastStep > PinchZoomTuning.framesLost {
                end(.framesLost)
            }
        }
        if pinch == nil {
            environment.stopWheelGlide()
            pinch = Pinch(process: process, startedAt: now, lastStep: now)
            frames = environment.startFrames(place) { [weak self] in self?.step() }
        }
        pinch?.motion.turn(clicks: clicks)
        pinch?.events += 1
    }

    /// One frame of the screen.
    func step() {
        guard var pinch else { return }
        let now = environment.now()
        if !pinch.isOpen {
            pinch.isOpen = true
            environment.post(.began, 0)
        }
        let magnification = pinch.motion.frame(interval: now - pinch.lastStep)
        pinch.lastStep = now
        if magnification != 0 {
            pinch.frames += 1
            pinch.scale *= 1 + magnification
            environment.post(.changed, magnification)
        }
        self.pinch = pinch
        if pinch.motion.isAtRest { end(.rested) }
    }

    /// Ends the pinch at once, if there is one; what still waited is dropped.
    func end(_ ending: Ending) {
        guard let pinch else { return }
        self.pinch = nil
        frames?.stop()
        frames = nil
        if pinch.isOpen { environment.post(.ended, 0) }
        let lasted = environment.now() - pinch.startedAt
        environment.log {
            Self.line(events: pinch.events, frames: pinch.frames, scale: pinch.scale, lasted: lasted, ended: ending)
        }
    }

    static func line(events: Int, frames: Int, scale: Double, lasted: TimeInterval, ended: Ending) -> String {
        return String(
            format: "zoom: %d wheel %@ -> %d frames, x%.2f in %.2f s, ended: %@",
            events, events == 1 ? "event" : "events", frames, scale, max(0, lasted), ended.rawValue
        )
    }
}
