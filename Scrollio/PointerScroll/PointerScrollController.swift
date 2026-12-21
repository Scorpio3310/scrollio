//
//  PointerScrollController.swift
//  Scrollio
//
//  Drag to Scroll and Auto Scroll, two actions for a button or a key: the mouse itself
//  scrolls the view under the pointer.
//
//  - Drag to Scroll (held): the pointer stays where it is (`MouseGesturePointerLock`, owner
//    `.pointerScroll`) and the hand's movement scrolls the view under it, both ways, the
//    page following the hand. Let go during a quick move, the page glides on and slows down
//    (`PointerScrollGlide`); let go still, it stops at once. A hold whose hand did not move
//    is a click: the button's own click is sent at the release, as for the scroll keys
//    (`InputProcessor`'s tap replay).
//  - Auto Scroll (a click): the press sets an anchor where the pointer is and shows a small
//    mark there; the pointer's distance from it is the speed, in its direction
//    (`AutoScrollSpeed`). Any click, Esc, its button or key again, another app coming to the
//    front or a turn of the wheel ends it, and the click that ends it goes nowhere. Held
//    and moved out of the dead zone, it ends at the release (`AutoScrollSession`).
//
//  The movement comes from the pointer-movement tap (`MouseInteractionSessionController`,
//  which runs while `readsPointer`), through `InputProcessor.handlePointerMovement`. The
//  frames are the screen's (a display link) and post scroll events of their own: whole
//  pixels and lines, continuous, without phases, marked as Scrollio's smooth frames so the
//  scroll tap lets them through untouched (not smoothed again, not reversed): a drag's at
//  the place where the pointer is held, Auto Scroll's under the pointer, with no place of
//  their own (`PointerScrollTarget`).
//  Not through `ScrollPoster`: it sends copies of a wheel event to the app that event went
//  to, follows a target with a lag, and closes phases per app; here there is no wheel
//  event, the page must follow the hand without a lag, and nothing needs a phase.
//
//  They are actions of a button, not of the wheel: they work in every app, also one whose
//  scrolling is left to macOS, with smoothing off and while "Change scrolling only in these
//  apps" leaves the app alone. The wheel keeps its way: a wheel turned during a drag scrolls
//  as always; one turned during a glide or Auto Scroll ends them (as a finger on a trackpad
//  stops its glide), and a drag stops a glide of the wheel when it starts.
//
//  Main thread only, as the event taps' callbacks and the display link. What the controller
//  holds is let go when it ends and when the cores stop (`stop`, from
//  `InputProcessor.clearActiveBindings`).
//

import Cocoa

/// Calls back once per frame of the screen until it is stopped.
protocol PointerScrollFrames: AnyObject {
    func stop()
}

/// What the controller reaches out of itself with. `system` is the app's; under XCTest it
/// posts nothing, shows nothing, makes no event tap and asks for no frames, whatever a test
/// forgets to replace.
struct PointerScrollEnvironment {
    /// Seconds, monotonic.
    var now: () -> TimeInterval
    /// Where the pointer is (event coordinates); nil when it cannot be told.
    var pointerLocation: () -> CGPoint?
    /// Posts one frame where it goes.
    var post: (PointerScrollFrame, PointerScrollTarget) -> Void
    /// Asks for `step` once per frame of the screen at a place.
    var startFrames: (CGPoint, @escaping () -> Void) -> PointerScrollFrames?
    /// Keeps the pointer still where it is, or asks again; the place it is kept at.
    var holdPointer: () -> CGPoint?
    /// Lets the pointer go.
    var releasePointer: () -> Void
    /// The pointer-movement tap follows `readsPointer`.
    var refreshMotionTap: () -> Void
    /// Whether the pointer-movement tap runs.
    var motionTapRuns: () -> Bool
    /// The keys tap follows `InputProcessor.needsKeyEvents` (Esc ends Auto Scroll).
    var refreshKeyTap: () -> Void
    /// Stops the wheel's own glide, if one runs.
    var stopWheelGlide: () -> Void
    /// Shows Auto Scroll's mark at the anchor (event coordinates), or hides it (nil).
    var showMark: (CGPoint?) -> Void
    /// Makes (true) or lets go (false) the tap that takes the left and right clicks that end
    /// Auto Scroll.
    var clickTap: (Bool) -> Void
    /// Where "another app came to the front" is heard.
    var workspaceCenter: NotificationCenter
    /// The one line of a use in the `scroll` log, made when it is written (not inside the
    /// tap callback that ended the use).
    var log: (@escaping () -> String) -> Void
}

/// Where the frames of a use go. A scroll event posted with a place, to the HID or to the
/// session tap, also moves the pointer to that place (seen on macOS 26), and one posted
/// straight to an app (`postToPid`) is not taken by AppKit unless it came from a real
/// event (as the wheel's frames do, `ScrollDispatchContext`).
enum PointerScrollTarget: Equatable {
    /// At the place where the pointer is kept (Drag to Scroll): the view there, and the
    /// pointer, held there, stays.
    case heldPointer(CGPoint)
    /// Under the pointer, wherever it is (Auto Scroll): the event has no place of its own, so
    /// the pointer is free to go. With the anchor as its place, the pointer was put back on
    /// the anchor at every frame, and Auto Scroll hardly moved.
    case underPointer

    /// The place the frame is posted at; nil for `underPointer`.
    var place: CGPoint? {
        switch self {
        case .heldPointer(let place): return place
        case .underPointer: return nil
        }
    }
}

final class PointerScrollController {

    // MARK: The one controller

    /// The controller, once one of the two actions was first used. Nil for everyone else:
    /// the event paths that ask "is a use on?" cost a comparison with nil.
    private(set) static var existing: PointerScrollController?

    /// The controller, made now if there is none yet.
    static var shared: PointerScrollController {
        if let existing { return existing }
        let controller = PointerScrollController(environment: .system)
        existing = controller
        return controller
    }

    /// A use is on (a drag, its glide, Auto Scroll, or a click that ended Auto Scroll whose
    /// release is still to come). Read by the scroll tap for each event with a delta.
    static var isActive: Bool {
        return existing?.isActive ?? false
    }

    #if DEBUG
    /// Makes `shared` this controller, or none (nil).
    static func setTestingShared(_ controller: PointerScrollController?) {
        existing?.stop()
        existing = controller
    }
    #endif

    var environment: PointerScrollEnvironment

    init(environment: PointerScrollEnvironment) {
        self.environment = environment
    }

    // MARK: State

    private struct DragUse {
        var tracker: PointerDragTracker
        /// Where the pointer is kept, and where the frames go.
        let anchor: CGPoint
        var frames = 0
        var posted = 0.0
        /// The glide after the release; nil while the button is held.
        var glide: PointerScrollGlide?
        /// When the button was let go.
        var releasedAt: TimeInterval?
        /// The time of the last frame of the glide.
        var lastStep: TimeInterval
        /// The last time the pointer lock was asked again.
        var lastLockRenewal: TimeInterval
    }

    private struct AutoUse {
        var frames = 0
        var posted = 0.0
        var fastest = 0.0
        var lastStep: TimeInterval
    }

    private var drag: DragUse?
    private var auto = AutoScrollSession()
    private var autoUse: AutoUse?
    private var carry = PointerScrollFrameCarry()
    private var frames: PointerScrollFrames?
    /// The left (0) and right (1) buttons whose press ended Auto Scroll: their release goes
    /// nowhere either.
    private var swallowedButtons: Set<Int> = []
    private var clickTapIsOn = false
    private var frontAppObserver: NSObjectProtocol?

    var isActive: Bool {
        return drag != nil || auto.isOn || !swallowedButtons.isEmpty
    }

    /// The pointer-movement tap is needed: a drag is held, or Auto Scroll is on.
    var readsPointer: Bool {
        return (drag != nil && drag?.glide == nil) || auto.isOn
    }

    var isDragging: Bool {
        return drag != nil && drag?.glide == nil
    }

    var isGliding: Bool {
        return drag?.glide != nil
    }

    var isAutoScrollOn: Bool {
        return auto.isOn
    }

    /// Esc must reach `InputProcessor` (the keys tap runs).
    var needsKeys: Bool {
        return auto.isOn
    }

    /// For the tests: the state of Auto Scroll.
    var autoScrollSession: AutoScrollSession {
        return auto
    }

    // MARK: The actions

    /// The press (true) or the release of a button or key bound to Drag to Scroll or Auto
    /// Scroll (`ShortcutExecutor`). There is one drag for all of them: `InputProcessor` hands
    /// on only the release of the button or key that holds it (`dragScrollTrigger`).
    func handle(_ kind: PointerScrollKind, isDown: Bool) {
        assertMainThread()
        switch (kind, isDown) {
        case (.drag, true):
            beginDrag()
        case (.drag, false):
            releaseDrag()
        case (.auto, true):
            if auto.isOn {
                // A key bound to it, pressed again (a mouse press ends it before it gets
                // this far: `InputProcessor`).
                endAutoScroll(.sameTrigger)
            } else {
                beginAutoScroll()
            }
        case (.auto, false):
            if let ending = auto.release() {
                finishAutoScroll(ending)
            }
        }
    }

    /// The hand moved by `delta` (points, the physical movement while the pointer is kept
    /// still) and the pointer is at `location`. Called for each motion event while
    /// `readsPointer`: nothing is allocated, nothing is posted (the frames do).
    /// - Returns: true once per drag, when the hand moved far enough for the hold not to be
    ///   a click.
    @discardableResult
    func pointerMoved(by delta: CGPoint, to location: CGPoint) -> Bool {
        // In place, through `drag?`: a copy of the use held across the write would copy the
        // tracker's samples (an allocation per event).
        if let wasDrag = drag?.tracker.isDrag, drag?.glide == nil {
            drag?.tracker.move(dx: Double(delta.x), dy: Double(delta.y), at: environment.now())
            return !wasDrag && drag?.tracker.isDrag == true
        }
        if auto.isOn {
            auto.pointerMoved(to: location)
        }
        return false
    }

    /// The hand had moved by `travel` (points) before the drag that has just begun: its press
    /// waited until it was known what it is (`InputProcessor.handOver`).
    func dragStarted(after travel: CGPoint) {
        guard isDragging else { return }
        drag?.tracker.startAfter(dx: Double(travel.x), dy: Double(travel.y))
    }

    /// A turn of the wheel or a finger on the trackpad (the scroll tap, an event with a
    /// delta): a glide and Auto Scroll end. A held drag goes on.
    func scrolled() {
        if isGliding {
            endDrag(.wheel)
        }
        if auto.isOn {
            endAutoScroll(.wheel)
        }
    }

    /// A left click (ScrollCore's left-click tap): a drag ends, held or gliding, as a glide
    /// does at a turn of the wheel. A held drag too: if the release of its button was lost
    /// (a Logitech button has no watchdog), a click is the way out of a pointer that stays
    /// still. Auto Scroll ends too: its own click tap takes the clicks that end it before
    /// this tap sees them, so a click seen here is one that tap did not take (it could not
    /// be made).
    func leftClicked() {
        if drag != nil {
            endDrag(.click)
        }
        if auto.isOn {
            endAutoScroll(.click)
        }
    }

    /// Another button was pressed (`InputProcessor`): a drag ends, held or gliding (see
    /// `leftClicked`); the press goes on.
    func otherButtonPressed() {
        if drag != nil {
            endDrag(.press)
        }
    }

    /// Ends Auto Scroll, if it is on.
    func endAutoScroll(_ ending: AutoScrollSession.Ending) {
        guard auto.end() else { return }
        finishAutoScroll(ending)
    }

    /// Scrollio stops (the cores stop, an event tap started over): everything ends at once,
    /// without a glide, and what was held is let go.
    func stop() {
        if drag != nil {
            endDrag(.stopped)
        }
        endAutoScroll(.stopped)
        if !swallowedButtons.isEmpty {
            swallowedButtons.removeAll()
            updateClickTap()
        }
        stopFramesIfIdle()
    }

    // MARK: The clicks that end Auto Scroll

    /// A left or right button went down or up, or dragged (the click tap, only while Auto
    /// Scroll is on or the release of a click that ended it is still to come).
    /// - Returns: true when the event is Auto Scroll's: it goes nowhere.
    func takesClick(_ type: CGEventType) -> Bool {
        let button: Int
        switch type {
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged: button = 0
        case .rightMouseDown, .rightMouseUp, .rightMouseDragged: button = 1
        default: return false
        }
        switch type {
        case .leftMouseDown, .rightMouseDown:
            guard auto.isOn else {
                // A release that never came: this press is a new one, and goes on.
                if swallowedButtons.remove(button) != nil {
                    updateClickTap()
                }
                return false
            }
            swallowedButtons.insert(button)
            endAutoScroll(.click)
            return true
        case .leftMouseUp, .rightMouseUp:
            guard swallowedButtons.remove(button) != nil else { return false }
            updateClickTap()
            return true
        default:
            return swallowedButtons.contains(button)
        }
    }

    /// The click tap is needed: Auto Scroll is on, or a click that ended it is not up yet.
    var needsClickTap: Bool {
        return auto.isOn || !swallowedButtons.isEmpty
    }

    private func updateClickTap() {
        let needed = needsClickTap
        guard needed != clickTapIsOn else { return }
        clickTapIsOn = needed
        environment.clickTap(needed)
    }

    // MARK: Drag to Scroll

    private func beginDrag() {
        if drag != nil {
            // A glide, or a press of a second button bound to it: that use ends here.
            endDrag(.newUse)
        }
        endAutoScroll(.dragToScroll)
        let now = environment.now()
        guard let anchor = environment.holdPointer() ?? environment.pointerLocation() else { return }
        environment.stopWheelGlide()
        carry.reset()
        drag = DragUse(
            tracker: PointerDragTracker(startedAt: now), anchor: anchor,
            lastStep: now, lastLockRenewal: now
        )
        environment.refreshMotionTap()
        // Without the tap nothing would scroll and the pointer would stand still until the
        // button is let go: it stays free instead (as Precise Pointer does).
        guard environment.motionTapRuns() else {
            endDrag(.noMovement)
            return
        }
        startFrames(at: anchor)
    }

    private func releaseDrag() {
        guard var use = drag, use.glide == nil else { return }
        let now = environment.now()
        post(use.tracker.takePending(), for: &use)
        use.releasedAt = now
        environment.releasePointer()
        let glide = PointerScrollGlide(releaseVelocity: use.tracker.releaseVelocity(at: now))
        use.glide = glide
        use.lastStep = now
        drag = use
        environment.refreshMotionTap()
        if glide == nil {
            endDrag(.letGo)
        }
    }

    /// Ends the drag or its glide: the pointer is let go (again: asking twice does no harm),
    /// and the use's line is written.
    private func endDrag(_ ending: PointerScrollLog.DragEnding) {
        guard let use = drag else { return }
        drag = nil
        let now = environment.now()
        if use.releasedAt == nil {
            environment.releasePointer()
        }
        // The values now, the line later (`PointerScrollEnvironment.log`).
        let heldFor = (use.releasedAt ?? now) - use.tracker.startedAt
        let travelled = use.tracker.travelled, posted = use.posted, frames = use.frames, glide = use.glide
        environment.log {
            PointerScrollLog.dragLine(
                heldFor: heldFor, travelled: travelled, posted: posted, frames: frames, glide: glide, ended: ending
            )
        }
        environment.refreshMotionTap()
        stopFramesIfIdle()
    }

    // MARK: Auto Scroll

    private func beginAutoScroll() {
        if drag != nil {
            endDrag(.newUse)
        }
        let now = environment.now()
        guard let anchor = environment.pointerLocation() else { return }
        auto.press(at: anchor, time: now)
        autoUse = AutoUse(lastStep: now)
        carry.reset()
        environment.showMark(anchor)
        watchFrontApp(true)
        updateClickTap()
        environment.refreshMotionTap()
        environment.refreshKeyTap()
        startFrames(at: anchor)
    }

    /// Auto Scroll has ended (`auto` is off): its line, and everything it held is let go.
    private func finishAutoScroll(_ ending: AutoScrollSession.Ending) {
        let use = autoUse ?? AutoUse(lastStep: environment.now())
        autoUse = nil
        let lastedFor = environment.now() - auto.startedAt, latched = auto.wasLatched
        environment.log {
            PointerScrollLog.autoLine(
                lastedFor: lastedFor, latched: latched,
                posted: use.posted, frames: use.frames, fastest: use.fastest, ended: ending
            )
        }
        environment.showMark(nil)
        watchFrontApp(false)
        updateClickTap()
        environment.refreshMotionTap()
        environment.refreshKeyTap()
        stopFramesIfIdle()
    }

    private func watchFrontApp(_ watch: Bool) {
        if watch {
            guard frontAppObserver == nil else { return }
            frontAppObserver = environment.workspaceCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                self?.endAutoScroll(.anotherApp)
            }
        } else if let observer = frontAppObserver {
            environment.workspaceCenter.removeObserver(observer)
            frontAppObserver = nil
        }
    }

    // MARK: The frames

    private func startFrames(at place: CGPoint) {
        guard frames == nil else { return }
        frames = environment.startFrames(place) { [weak self] in
            self?.step()
        }
    }

    private func stopFramesIfIdle() {
        guard drag == nil, !auto.isOn else { return }
        frames?.stop()
        frames = nil
    }

    /// One frame of the screen: what the hand moved since the last one, the glide's next
    /// step, or Auto Scroll's distance for the time since the last one.
    func step() {
        let now = environment.now()
        // The drag is changed in place, through `drag?` (no copy of the tracker's samples
        // per frame).
        if var glide = drag?.glide, let lastStep = drag?.lastStep {
            let movement = glide.advance(by: min(max(now - lastStep, 0), PointerScrollTuning.longestFrame))
            drag?.lastStep = now
            drag?.glide = glide
            // The pointer is free again: no place, or each frame would put it back on the
            // anchor until the glide is over (`PointerScrollTarget`).
            postDragFrame(movement, to: .underPointer)
            if glide.isOver {
                endDrag(.glidedOut)
            }
        } else if let movement = drag?.tracker.takePending(), let anchor = drag?.anchor {
            postDragFrame(movement, to: .heldPointer(anchor))
            if let renewed = drag?.lastLockRenewal, now - renewed >= PointerScrollTuning.lockRenewal {
                drag?.lastLockRenewal = now
                _ = environment.holdPointer()
            }
            if let lastMove = drag.map({ $0.tracker.lastMoveAt ?? $0.tracker.startedAt }),
               now - lastMove >= PointerScrollTuning.longestRest {
                endDrag(.restedTooLong)
            }
        }
        if auto.isOn, var use = autoUse {
            let time = min(max(now - use.lastStep, 0), PointerScrollTuning.longestFrame)
            use.lastStep = now
            let velocity = auto.velocity
            use.fastest = max(use.fastest, (velocity.x * velocity.x + velocity.y * velocity.y).squareRoot())
            if let frame = carry.frame(for: (velocity.x * time, velocity.y * time)) {
                environment.post(frame, .underPointer)
                use.frames += 1
                use.posted += (frame.x * frame.x + frame.y * frame.y).squareRoot()
            }
            autoUse = use
        }
    }

    private func post(_ movement: (x: Double, y: Double), for use: inout DragUse) {
        guard let frame = carry.frame(for: movement) else { return }
        environment.post(frame, .heldPointer(use.anchor))
        use.frames += 1
        use.posted += (frame.x * frame.x + frame.y * frame.y).squareRoot()
    }

    /// `post(_:for:)` for the drag and its glide, in place.
    private func postDragFrame(_ movement: (x: Double, y: Double), to target: PointerScrollTarget) {
        guard drag != nil, let frame = carry.frame(for: movement) else { return }
        environment.post(frame, target)
        drag?.frames += 1
        drag?.posted += (frame.x * frame.x + frame.y * frame.y).squareRoot()
    }
}
