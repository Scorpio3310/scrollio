//
//  ScrollPreviewMotion.swift
//  Mos
//  The maths behind the demo at the top of the Scrolling tab (ScrollPreviewView): where
//  the little page is at any moment after a script of wheel clicks, and the loop the demo
//  plays. Pure values, no views and no clock.
//
//  The page is moved by the scroll engine's own functions (the Duration factor, its
//  frame-rate conversion, the filter and its weight), frame by frame as ScrollPoster does,
//  so the demo cannot drift from what the wheel really does.
//

import Foundation
import CoreGraphics

/// Where the demo page is after a script of wheel clicks.
struct ScrollPreviewMotion {

    /// One click of the wheel.
    struct Click: Equatable {
        /// Seconds from the start of the script.
        var time: TimeInterval
        /// +1: rolled towards the hand (down the page, unless reversed); −1: away from it.
        var turn: Double
    }

    /// Real pixels one click scrolls at speed 1 (the engine's step).
    static let pixelsPerClick = 33.6
    /// What the "scroll faster" key multiplies a click by.
    static let fasterFactor = 5.0
    /// Demo points per real pixel.
    static let pointsPerPixel = 0.07
    /// How far the demo page can scroll, in points: it is this much longer than its window.
    static let travel = 104.0
    /// The Speed slider (scroll.speed).
    static let speedRange = 1.0...10.0
    /// The share of `travel` a burst with the "faster" key covers at the top speed.
    static let fastestBurstShare = 0.96
    /// The slider scale of `Scene.duration`.
    static let durationRange = 0.0...5.0
    /// Step of the simulation. The engine's factors are defined per 60 Hz frame and
    /// converted to the real frame interval; the same conversion is used here.
    static let frameInterval = 1.0 / 120.0
    /// The motion counts as finished when less than this is left to go (points; an eighth
    /// of a point is a quarter of a pixel on a Retina display).
    static let restDistance = 0.125
    /// No script runs longer than this after its last click (guards against a factor of 0).
    static let longestTail: TimeInterval = 12
    /// And none has more frames than this.
    static let longestScript = 5_000

    let scene: ScrollPreviewView.Scene
    let clicks: [Click]
    /// Offsets along the scrolling axis, 0...`travel`.
    let start: Double
    let end: Double
    /// When the page has arrived (seconds from the start of the script).
    let settleTime: TimeInterval

    /// Eased motion: the offset after every simulated frame; `samples[i]` is at i × frameInterval.
    private let samples: [Double]
    /// Jumping motion: the offset from each click on.
    private let jumps: [(time: TimeInterval, offset: Double)]

    /// - Parameter start: offset along the scrolling axis before the first click. nil: the
    ///   end of the page that leaves room for the first click (see `restingStart`).
    init(scene: ScrollPreviewView.Scene, clicks: [Click], start: Double? = nil) {
        let clicks = clicks.sorted { $0.time < $1.time }
        let distance = Self.clickDistance(for: scene)
        let origin = Self.clamped(start ?? Self.restingStart(for: scene, firstTurn: clicks.first?.turn ?? 1))
        self.scene = scene
        self.clicks = clicks
        self.start = origin

        guard Self.isEased(scene) else {
            var offset = origin
            var jumps: [(time: TimeInterval, offset: Double)] = []
            for click in clicks {
                offset = Self.clamped(offset + click.turn * distance * Self.pointsPerPixel)
                jumps.append((click.time, offset))
            }
            self.jumps = jumps
            self.samples = []
            self.end = offset
            self.settleTime = clicks.last?.time ?? 0
            return
        }

        if Self.isTrackpadStyle(scene) {
            // As the wheel's distance goes out with "Trackpad-style scrolling": the gesture's
            // own steps, on a clock that starts at 1 s (0 is "no time yet" to it).
            var gesture = TrackpadGesture()
            var offset = origin
            var samples = [origin]
            var next = 0
            var isOver = true
            while next < clicks.count || !isOver, samples.count < Self.longestScript {
                let time = 1 + Double(samples.count) * Self.frameInterval
                while next < clicks.count, 1 + clicks[next].time <= time {
                    gesture.input(y: clicks[next].turn * distance, x: 0, notch: abs(distance), at: time)
                    next += 1
                    isOver = false
                }
                if !isOver {
                    isOver = gesture.frame(interval: Self.frameInterval, now: time) { offset += $0.y * Self.pointsPerPixel }
                }
                samples.append(Self.clamped(offset))
            }
            self.samples = samples
            self.jumps = []
            self.end = Self.clamped(offset)
            self.settleTime = Double(samples.count - 1) * Self.frameInterval
            return
        }

        // One frame of ScrollPoster.advanceMotionLocked, without the parts that depend on
        // how fast the wheel turns: the target takes the clicks, the position goes a
        // fraction of the way there, and the filter rounds the start of that step off.
        let interval = Self.frameInterval
        let duration = Self.transition(forDuration: scene.duration)
        let transition = ScrollMotion.transition(duration, frameInterval: interval)
        let weight = ScrollMotion.transition(ScrollMotion.filterWeight(forTransition: duration), frameInterval: interval)
        let filter = ScrollFilter()
        let lastClick = clicks.last?.time ?? 0

        var target = 0.0        // real pixels asked for by the wheel
        var position = 0.0      // real pixels the smoothing has reached
        var delivered = 0.0     // real pixels handed to the page
        var offset = origin
        var samples = [origin]
        var next = 0
        while true {
            let time = Double(samples.count) * interval
            while next < clicks.count, clicks[next].time <= time {
                target += clicks[next].turn * distance
                next += 1
            }
            let frame = (target - position) * transition
            position += frame
            let output = filter.fill(with: (y: frame, x: 0), weight: weight).y
            delivered += output
            // The page stops at its ends, as a real one does.
            offset = Self.clamped(offset + output * Self.pointsPerPixel)
            samples.append(offset)
            let remaining = abs(target - delivered) * Self.pointsPerPixel
            if next == clicks.count && remaining < Self.restDistance { break }
            if time > lastClick + Self.longestTail { break }
        }
        self.samples = samples
        self.jumps = []
        self.end = Self.clamped(offset + (target - delivered) * Self.pointsPerPixel)
        self.settleTime = Double(samples.count - 1) * interval
    }

    /// The page offset `time` seconds after the start of the script. Only the scrolling
    /// axis moves: x for `.sideways`, y otherwise.
    func offset(at time: TimeInterval) -> CGPoint {
        return Self.point(along: scene, value(at: time))
    }

    /// The offset along the scrolling axis.
    func value(at time: TimeInterval) -> Double {
        guard time.isFinite, time > 0 else { return start }
        guard time < settleTime else { return end }
        if samples.isEmpty {
            return jumps.last { $0.time <= time }?.offset ?? start
        }
        let frames = time / Self.frameInterval
        let index = Int(frames)
        guard index + 1 < samples.count else { return end }
        let fraction = frames - Double(index)
        return samples[index] + (samples[index + 1] - samples[index]) * fraction
    }

    // MARK: - The scene

    /// Smoothing is on and not held off by the pause key: the page glides. Otherwise it jumps.
    static func isEased(_ scene: ScrollPreviewView.Scene) -> Bool {
        return scene.smoothing && scene.emphasis != .paused
    }

    /// The page moves as a trackpad would move it: "Trackpad-style scrolling" is on, and the
    /// scroll is not a sideways one (`ScrollPoster.isMainlySideways`).
    static func isTrackpadStyle(_ scene: ScrollPreviewView.Scene) -> Bool {
        return isEased(scene) && scene.trackpadStyle && scene.emphasis != .sideways
    }

    /// Real pixels (signed) one click with turn +1 moves the page: 33.6 × the speed as the
    /// demo shows it (`shownSpeed`), five times that while the "faster" key is held, a fifth
    /// of it while the "slower" key is, the other way when reversed. The keys only work on
    /// smoothed scrolling (unsmoothed events pass through the engine untouched).
    /// None while the Zoom key is held: the page grows where it is (`ScrollPreviewLoop.zoom`).
    static func clickDistance(for scene: ScrollPreviewView.Scene) -> Double {
        if scene.emphasis == .zoom { return 0 }
        var distance = pixelsPerClick * shownSpeed(scene.speed)
        if scene.emphasis == .faster && isEased(scene) {
            distance *= fasterFactor
        } else if scene.emphasis == .slower && isEased(scene) {
            distance /= fasterFactor
        }
        return scene.reversed ? -distance : distance
    }

    /// The speed the demo moves its page at, for a Speed of the slider. The page is only
    /// `travel` long, and a burst with the "faster" key has to fit into it at the top speed
    /// while a burst at speed 1 still moves visibly: the demo shows the speed on a
    /// square-root scale. Three clicks then move the page 6 pt at speed 1, 16 pt at the
    /// default 6.3 and 20 pt at speed 10, and five times as far with the key (32, 79 and
    /// 100 pt): "faster" is always five times "normal", and a higher speed always farther.
    static func shownSpeed(_ speed: Double) -> Double {
        let clamped = speed.isFinite ? min(speedRange.upperBound, max(0, speed)) : 0
        return topShownSpeed * (clamped / speedRange.upperBound).squareRoot()
    }

    /// The shown speed of the top of the slider: a burst with the key covers
    /// `fastestBurstShare` of the page.
    static var topShownSpeed: Double {
        let burst = fasterFactor * Double(ScrollPreviewLoop.clicksPerBurst) * pixelsPerClick * pointsPerPixel
        return travel * fastestBurstShare / burst
    }

    /// The engine's per-frame factor for a Duration on the slider scale.
    static func transition(forDuration duration: Double) -> Double {
        let clamped = duration.isFinite
            ? min(durationRange.upperBound, max(durationRange.lowerBound, duration))
            : durationRange.lowerBound
        return OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: clamped)
    }

    /// The end of the page from which a first click with `firstTurn` has room to move:
    /// the top (or left edge) when it scrolls forward, the far end when it scrolls back.
    static func restingStart(for scene: ScrollPreviewView.Scene, firstTurn: Double) -> Double {
        return firstTurn * clickDistance(for: scene) < 0 ? travel : 0
    }

    static func clamped(_ offset: Double) -> Double {
        guard offset.isFinite else { return 0 }
        return min(travel, max(0, offset))
    }

    static func point(along scene: ScrollPreviewView.Scene, _ value: Double) -> CGPoint {
        return scene.emphasis == .sideways ? CGPoint(x: value, y: 0) : CGPoint(x: 0, y: value)
    }
}

/// The demo loop: a short burst of clicks, a rest once the page has arrived, the same burst
/// back, a rest, and again. Everything the picture shows at a moment of the loop.
struct ScrollPreviewLoop {

    static let clicksPerBurst = 3
    static let clickInterval: TimeInterval = 0.15
    /// From the start of a leg to its first click (the key goes down in this time).
    static let leadIn: TimeInterval = 0.4
    /// The rest after the page has arrived.
    static let rest: TimeInterval = 1.0
    /// How long the wheel takes to turn one click.
    static let tickDuration: TimeInterval = 0.13
    /// How long the flash of a click lasts.
    static let pulseDuration: TimeInterval = 0.32
    /// The key: pressed this long before the first click, let go this long after the last,
    /// and how long it takes to go down or up.
    static let keyLead: TimeInterval = 0.28
    static let keyHold: TimeInterval = 0.3
    static let keyTravel: TimeInterval = 0.1

    /// What the picture shows at one moment.
    struct Frame: Equatable {
        /// How far the page is scrolled, 0...`ScrollPreviewMotion.travel` on each axis.
        var offset: CGPoint
        /// Clicks the wheel has turned since the loop began (signed, fractional while it turns).
        var wheelTurn: Double
        /// 1 at the moment of a click, falling to 0.
        var pulse: Double
        /// 0: the key is up, 1: pressed.
        var keyDepth: Double
        /// The page stands still (it can then sit on whole pixels).
        var isAtRest: Bool
        /// How large the page shows: 1, but for the Zoom key.
        var zoom = 1.0
    }

    let scene: ScrollPreviewView.Scene
    /// Away from the start of the page, and back to it.
    let out: ScrollPreviewMotion
    let back: ScrollPreviewMotion
    let outLength: TimeInterval
    let length: TimeInterval
    /// The page's size after every simulated frame of the burst out; empty but for the Zoom key.
    private let zoomSamples: [Double]

    init(scene: ScrollPreviewView.Scene) {
        self.scene = scene
        // The Zoom key's burst out is turned away from the hand: it zooms in.
        let firstTurn = scene.emphasis == .zoom ? -1.0 : 1.0
        out = ScrollPreviewMotion(scene: scene, clicks: Self.burst(turn: firstTurn))
        back = ScrollPreviewMotion(scene: scene, clicks: Self.burst(turn: -firstTurn), start: out.end)
        zoomSamples = scene.emphasis == .zoom ? Self.zoomSamples(of: out.clicks) : []
        outLength = Self.legLength(out)
        length = outLength + Self.legLength(back)
    }

    static func burst(turn: Double) -> [ScrollPreviewMotion.Click] {
        return (0..<clicksPerBurst).map {
            ScrollPreviewMotion.Click(time: leadIn + Double($0) * clickInterval, turn: turn)
        }
    }

    static var lastClickTime: TimeInterval {
        return leadIn + Double(clicksPerBurst - 1) * clickInterval
    }

    private static func legLength(_ motion: ScrollPreviewMotion) -> TimeInterval {
        return max(motion.settleTime, lastClickTime + keyHold + keyTravel) + rest
    }

    /// Whether the scene shows a key beside the mouse.
    static func showsKey(_ scene: ScrollPreviewView.Scene) -> Bool {
        return scene.emphasis != .wheel
    }

    /// The picture `time` seconds into the loop; times beyond its length wrap around.
    func frame(at time: TimeInterval) -> Frame {
        var time = time.isFinite && length > 0 ? time.truncatingRemainder(dividingBy: length) : 0
        if time < 0 { time += length }
        let onWayBack = time >= outLength
        let motion = onWayBack ? back : out
        let local = onWayBack ? time - outLength : time

        var turn = onWayBack ? -(back.clicks.first?.turn ?? 0) * Double(Self.clicksPerBurst) : 0
        var pulse = 0.0
        for click in motion.clicks where local >= click.time {
            let since = local - click.time
            turn += click.turn * Self.easeOut(since / Self.tickDuration)
            pulse = max(pulse, 1 - min(1, since / Self.pulseDuration))
        }

        var keyDepth = 0.0
        if Self.showsKey(scene) {
            let down = Self.smoothstep((local - (Self.leadIn - Self.keyLead)) / Self.keyTravel)
            let up = Self.smoothstep((local - (Self.lastClickTime + Self.keyHold)) / Self.keyTravel)
            keyDepth = down - up
        }

        let firstClick = motion.clicks.first?.time ?? 0
        return Frame(
            offset: motion.offset(at: local),
            wheelTurn: turn,
            pulse: pulse,
            keyDepth: keyDepth,
            isAtRest: local < firstClick || local >= motion.settleTime,
            zoom: zoom(at: local, onWayBack: onWayBack)
        )
    }

    /// The engine's own easing (`PinchZoomMotion`) for a burst of clicks that zoom in.
    private static func zoomSamples(of clicks: [ScrollPreviewMotion.Click]) -> [Double] {
        let interval = ScrollPreviewMotion.frameInterval
        var motion = PinchZoomMotion()
        var samples = [1.0]
        var next = 0
        while next < clicks.count || !motion.isAtRest {
            while next < clicks.count, clicks[next].time <= Double(samples.count) * interval {
                motion.turn(clicks: -clicks[next].turn)
                next += 1
            }
            samples.append((samples.last ?? 1) * (1 + motion.frame(interval: interval)))
        }
        return samples
    }

    /// The burst back undoes the burst out, click for click: the same samples, divided out.
    private func zoom(at local: TimeInterval, onWayBack: Bool) -> Double {
        guard let last = zoomSamples.last else { return 1 }
        let index = min(zoomSamples.count - 1, max(0, Int(local / ScrollPreviewMotion.frameInterval)))
        return onWayBack ? last / zoomSamples[index] : zoomSamples[index]
    }

    /// The picture without motion (Reduce Motion): the page half-way, the key held.
    var stillFrame: Frame {
        return Frame(
            offset: ScrollPreviewMotion.point(along: scene, ScrollPreviewMotion.travel / 2),
            wheelTurn: 0,
            pulse: 0,
            keyDepth: Self.showsKey(scene) ? 1 : 0,
            isAtRest: true,
            zoom: zoomSamples.last ?? 1
        )
    }

    private static func easeOut(_ progress: Double) -> Double {
        let p = min(1, max(0, progress))
        return 1 - (1 - p) * (1 - p) * (1 - p)
    }

    private static func smoothstep(_ progress: Double) -> Double {
        let p = min(1, max(0, progress))
        return p * p * (3 - 2 * p)
    }
}
