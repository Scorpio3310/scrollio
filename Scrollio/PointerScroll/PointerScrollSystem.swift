//
//  PointerScrollSystem.swift
//  Scrollio
//
//  What Drag to Scroll and Auto Scroll do out of the process: the scroll events they post,
//  the screen's frames, the tap that takes the clicks that end Auto Scroll, and the mark at
//  its anchor. Under XCTest none of it runs (`PointerScrollEnvironment.system`).
//

import Cocoa

extension PointerScrollEnvironment {

    /// The app's. Under XCTest: no event is posted, no frame asked for, no tap made, no mark
    /// shown, and the pointer is not told (its lock has an inert driver there too).
    static var system: PointerScrollEnvironment {
        let inert = AppRuntime.isRunningXCTest
        return PointerScrollEnvironment(
            now: { CACurrentMediaTime() },
            pointerLocation: { inert ? nil : CGEvent(source: nil)?.location },
            post: inert ? { _, _ in } : { frame, target in PointerScrollEvents.post(frame, to: target) },
            startFrames: inert ? { _, _ in nil } : { place, step in PointerScrollDisplayLinkFrames(at: place, step: step) },
            holdPointer: {
                MouseGesturePointerLock.shared.lock(for: .pointerScroll)
                return MouseGesturePointerLock.shared.anchor
            },
            releasePointer: { MouseGesturePointerLock.shared.unlock(for: .pointerScroll) },
            refreshMotionTap: { MouseInteractionSessionController.shared.refreshMotionTapState() },
            motionTapRuns: { MouseInteractionSessionController.shared.isMotionTapRunning },
            refreshKeyTap: { ButtonCore.shared.keyTap.refresh() },
            stopWheelGlide: {
                if ScrollPoster.shared.isGliding {
                    ScrollPoster.shared.stop(reason: .pointerScroll)
                }
            },
            showMark: inert ? { _ in } : { anchor in AutoScrollMark.shared.show(at: anchor) },
            clickTap: inert ? { _ in } : { on in AutoScrollClickTap.shared.set(on) },
            workspaceCenter: NSWorkspace.shared.notificationCenter,
            // The line of a use is made and written on the main queue's next turn, not
            // inside the tap callback that ended the use.
            log: { line in DispatchQueue.main.async { ScrollSystemLog.notePointerScroll(line()) } }
        )
    }
}

// MARK: - The scroll events

enum PointerScrollEvents {

    /// Posts one frame as a scroll event of its own, to the window server like the mouse's
    /// own: pixel deltas, continuous, no phase, no modifier keys (a trigger with ⌥ does not
    /// make the page zoom), marked as Scrollio's smooth frame so the scroll tap lets it
    /// through as it is. `heldPointer` gives it that place (the view there, in whatever app);
    /// `underPointer` gives it none, so it goes to the view under the pointer and leaves the
    /// pointer where it is (`PointerScrollTarget`).
    static func post(_ frame: PointerScrollFrame, to target: PointerScrollTarget) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0
        ) else { return }
        frame.write(to: event)
        if let place = target.place {
            event.location = place
        }
        event.flags = []
        ScrollUtils.shared.markSyntheticSmoothEvent(event)
        event.post(tap: .cghidEventTap)
    }
}

// MARK: - The frames

/// The frames of the screen at a place (a display link on the main run loop, in the common
/// modes, so it also runs while a menu is open); without a screen, a timer at 60 Hz.
final class PointerScrollDisplayLinkFrames: NSObject, PointerScrollFrames {

    private var link: CADisplayLink?
    private var timer: Timer?
    private let step: () -> Void

    init(at place: CGPoint, step: @escaping () -> Void) {
        self.step = step
        super.init()
        let cocoa = CGPoint(x: place.x, y: (NSScreen.screens.first?.frame.height ?? 0) - place.y)
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(cocoa, $0.frame, false) }) ?? NSScreen.screens.first {
            let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        } else {
            timer = CommonModesTimer.scheduled(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                self?.step()
            }
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        step()
    }

    func stop() {
        link?.invalidate()
        link = nil
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - The clicks that end Auto Scroll

/// An active tap on the left and right buttons, made when Auto Scroll begins and let go
/// once it ended and the release of the click that ended it came. The extra buttons reach
/// `InputProcessor` through ButtonCore's tap; these two never do (ButtonCore leaves them
/// alone), and the click that ends Auto Scroll must go nowhere.
final class AutoScrollClickTap {

    static let shared = AutoScrollClickTap()

    static let eventMask: CGEventMask =
        CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
        | CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
        | CGEventMask(1 << CGEventType.leftMouseDragged.rawValue)
        | CGEventMask(1 << CGEventType.rightMouseDown.rawValue)
        | CGEventMask(1 << CGEventType.rightMouseUp.rawValue)
        | CGEventMask(1 << CGEventType.rightMouseDragged.rawValue)

    private static let callback: CGEventTapCallBack = { _, type, event, _ in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            EventTapDisableLog.note(.autoScrollClicks, type)
            if type == .tapDisabledByTimeout {
                // Without the tap a click would reach the app: Auto Scroll ends now.
                PointerScrollController.existing?.endAutoScroll(.stopped)
            }
            return Unmanaged.passUnretained(event)
        }
        // Scrollio's own clicks (a button's action, a click sent again) go on.
        if event.getIntegerValueField(.eventSourceUserData) == ScrollioEventMarker.syntheticCustom {
            return Unmanaged.passUnretained(event)
        }
        guard let controller = PointerScrollController.existing, controller.takesClick(type) else {
            return Unmanaged.passUnretained(event)
        }
        return nil
    }

    private var interceptor: Interceptor?

    func set(_ on: Bool) {
        if on {
            guard interceptor == nil else { return }
            // Interceptor writes the line when it cannot make the tap; Auto Scroll then
            // goes on without it (a click ends it in the app it lands in).
            interceptor = try? Interceptor(
                event: Self.eventMask,
                handleBy: Self.callback,
                listenOn: .cgSessionEventTap,
                placeAt: .headInsertEventTap,
                for: .defaultTap
            )
            interceptor?.shouldRestart = {
                PointerScrollController.existing?.needsClickTap ?? false
            }
        } else if let tap = interceptor {
            // Off at once, let go on the next turn of the main queue: this may run inside
            // the tap's own callback.
            interceptor = nil
            tap.pause()
            DispatchQueue.main.async {
                withExtendedLifetime(tap) {}
            }
        }
    }
}

// MARK: - The mark

/// The small mark at Auto Scroll's anchor: a round panel that never becomes key, takes no
/// clicks and no scroll (they go to the window under it), on every Space and over a
/// full-screen app, as the Shortcut Ring's.
final class AutoScrollMark {

    static let shared = AutoScrollMark()

    static let diameter: CGFloat = 28

    private var panel: NSPanel?
    private var generation = 0

    /// Shows the mark at the anchor, or hides it (nil), on the main queue's next turn: this
    /// is called from inside event tap callbacks (the press that starts Auto Scroll, the
    /// click or key that ends it), where making and ordering a panel can wait on the run
    /// loop the callback runs in (`Toast`, the Shortcut Ring do the same). Only the latest
    /// call counts: a show undone before its turn shows nothing.
    func show(at anchor: CGPoint?) {
        generation &+= 1
        let mine = generation
        DispatchQueue.main.async { [self] in
            guard mine == generation else { return }
            place(at: anchor)
        }
    }

    private func place(at anchor: CGPoint?) {
        guard let anchor else {
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? Self.makePanel()
        self.panel = panel
        let height = NSScreen.screens.first?.frame.height ?? 0
        let size = Self.diameter
        panel.setFrame(
            NSRect(x: anchor.x - size / 2, y: height - anchor.y - size / 2, width: size, height: size),
            display: true
        )
        panel.orderFrontRegardless()
    }

    private static func makePanel() -> NSPanel {
        let panel = AutoScrollMarkPanel(
            contentRect: NSRect(x: 0, y: 0, width: diameter, height: diameter),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.contentView = AutoScrollMarkView(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        return panel
    }
}

private final class AutoScrollMarkPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A disc with a dot in the middle and a small arrow on each side.
private final class AutoScrollMarkView: NSView {

    override func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds.insetBy(dx: 1, dy: 1)
        let disc = NSBezierPath(ovalIn: bounds)
        NSColor.windowBackgroundColor.withAlphaComponent(0.92).setFill()
        disc.fill()
        NSColor.secondaryLabelColor.setStroke()
        disc.lineWidth = 1
        disc.stroke()

        let centre = NSPoint(x: bounds.midX, y: bounds.midY)
        NSColor.labelColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: centre.x - 2, y: centre.y - 2, width: 4, height: 4)).fill()

        let reach = bounds.width / 2 - 3
        let half: CGFloat = 3
        let depth: CGFloat = 4
        for (dx, dy) in [(0.0, 1.0), (0.0, -1.0), (1.0, 0.0), (-1.0, 0.0)] {
            let tip = NSPoint(x: centre.x + dx * reach, y: centre.y + dy * reach)
            let base = NSPoint(x: tip.x - dx * depth, y: tip.y - dy * depth)
            let arrow = NSBezierPath()
            arrow.move(to: tip)
            arrow.line(to: NSPoint(x: base.x - dy * half, y: base.y - dx * half))
            arrow.line(to: NSPoint(x: base.x + dy * half, y: base.y + dx * half))
            arrow.close()
            arrow.fill()
        }
    }
}
