//
//  ScrollPoster.swift
//  Mos
//
//  Created by Caldis on 2020/12/3.
//  Copyright © 2020 Caldis. All rights reserved.
//

import Cocoa
import os

/// One wheel event for ScrollPoster, as ScrollCore resolved it.
struct ScrollPosterInput {
    /// Signed distance to add per axis (px): max(step, |point delta|) × speed × dash.
    var y: Double
    var x: Double
    /// One notch, step × speed × dash (px): the lead cap never goes below two of them.
    var notch: Double
    /// Duration as the per-frame interpolation factor at 60 Hz.
    var duration: Double
    /// The speed of a wheel in its high-resolution mode (px/s), for the lead cap; nil: an
    /// ordinary wheel, whose speed is measured from its last events (`ScrollLeadLimiter`).
    var wheelSpeed: Double? = nil
    /// How far such a wheel turned, in clicks of an ordinary one (for the log). 0: not such a wheel.
    var fineClicks = 0.0

    /// Whether the poster can work with it. A stored Step or Speed that is not a finite
    /// number (a hand-edited preference: a Step of 1e308 times Speed is infinite) gives a
    /// distance no frame can move toward: nothing was posted, the scroll never ended and the
    /// display link ran on. Such an event is let through unsmoothed instead.
    var isUsable: Bool {
        return y.isFinite && x.isFinite && notch.isFinite && duration.isFinite
    }
}

/// One scroll event as ScrollPoster sends it.
struct ScrollOutgoingFrame: Equatable {
    /// Pixel deltas.
    var y: Double
    var x: Double
    /// Phase field values; nil leaves the phase fields of the copied wheel event alone.
    var scrollPhase: Double? = nil
    var momentumPhase: Double? = nil
    /// Event timestamp (`ScrollEventClock.uptimeNanoseconds`); nil keeps the copied wheel event's.
    /// Given on every frame of "Trackpad-style scrolling": apps take the speed of a gesture
    /// from the time between its events (`TrackpadGesture.advanceClock`).
    var timestamp: UInt64? = nil
    /// A frame of "Trackpad-style scrolling": it carries phases (0 and 0 in a gesture's plain
    /// part, `TrackpadGesture.isPlain`) and is written as a trackpad's event, with a time, line
    /// deltas and a scroll count of its own. (The one frame with a phase that is not: the
    /// "ended" Chrome gets at a stop with the switch off, written as it always was.)
    var isTrackpadStyle = false
    /// The frame's own line deltas (whole lines: a tenth of the pixels, the fraction carried
    /// on to the next frame). Written on a trackpad-style frame only.
    var lineY: Int64 = 0
    var lineX: Int64 = 0

    /// Whether the frame opens or closes a gesture for the app: "began", "ended", "momentum
    /// began", "momentum ended", "may begin" (before a touch that follows soon, and after a
    /// forced end) and "cancelled" (`TrackpadGesture.close`). Never a frame without phases.
    var opensOrClosesGesture: Bool {
        return scrollPhase == 1.0 || scrollPhase == 4.0 || scrollPhase == 128.0 || scrollPhase == 8.0
            || momentumPhase == 1.0 || momentumPhase == 3.0
    }

    /// Pixels in a line, as macOS counts them for a scroll event.
    static let pixelsPerLine = 10.0

    /// A whole number of lines as the integer the line delta field takes. A number no
    /// `Int64` holds (a hand-edited Step of 1e25 gives frames that large: `isUsable` only
    /// asks for a finite number) is written as the largest one of its sign: `Int64(_:)`
    /// trapped on it.
    static func wholeLines(_ lines: Double) -> Int64 {
        guard lines.isFinite else { return 0 }
        return Int64(exactly: lines.rounded(.towardZero)) ?? (lines < 0 ? Int64.min : Int64.max)
    }

    /// Without phases only the point delta is written: the line delta, the fixed-point delta,
    /// the scroll count and the timestamp stay those of the copied wheel event, as they
    /// always did. CoreGraphics drops the fraction of a point delta, so the frames of a glide
    /// come here in whole pixels (ScrollPixelCarry keeps the fraction for the next).
    ///
    /// A trackpad-style frame is a trackpad's event to the app, and what it copied was a
    /// wheel's:
    /// - the scroll count (field 100) is set to 0. AppKit multiplies the delta of a precise
    ///   event by 1 + count / 100 from a count of 3 (its "third fast flick" acceleration), and
    ///   every frame carried whatever the wheel event did;
    /// - the line delta and the fixed-point delta are the frame's own (a tenth of its
    ///   pixels). Every frame of a wheel event carried that event's whole line delta: 26
    ///   frames of one click each said "one line". The line delta is written first: writing
    ///   it rewrites the other two fields;
    /// - never a touch phase and a momentum phase together: Chromium asserts on such an event.
    func write(to event: CGEvent) {
        if isTrackpadStyle {
            event.setIntegerValueField(.scrollWheelEventScrollCount, value: 0)
            event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: lineY)
            event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: lineX)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: y / Self.pixelsPerLine)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: x / Self.pixelsPerLine)
        }
        if let scrollPhase = scrollPhase, let momentumPhase = momentumPhase {
            event.setDoubleValueField(.scrollWheelEventScrollPhase, value: scrollPhase)
            event.setDoubleValueField(.scrollWheelEventMomentumPhase, value: momentumPhase)
        }
        if let timestamp = timestamp {
            event.timestamp = timestamp
        }
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: y)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: x)
        // 是否连续滚动: 始终为 1.0
        event.setDoubleValueField(.scrollWheelEventIsContinuous, value: 1.0)
    }
}

/// The display link found the motion finished and asks the main thread to end the session.
struct ScrollStopRequest: Equatable {
    /// The wheel input the request was made after (`ScrollPoster.inputSequence`).
    let inputSequence: UInt64
}

/// Smooth scrolling. Each wheel event adds its distance to a target (`buffer`); on every
/// display frame the position (`current`) moves a share of the remaining way, set by
/// Duration and the real frame interval, ScrollFilter rounds off the start, and the frame is
/// posted when it is larger than the dead zone. With "Trackpad-style scrolling" the wheel's
/// distance goes out as the gestures of a trackpad instead (`TrackpadGesture`).
class ScrollPoster {

    // 单例
    static let shared = ScrollPoster()
    /// The shared poster uses the shared phase machine and dispatch context; tests pass their own.
    init(phases: ScrollPhase = .shared, dispatchContext: ScrollDispatchContext = .shared) {
        self.phases = phases
        self.dispatchContext = dispatchContext
    }

    // 阶段状态机
    private let phases: ScrollPhase
    // 插值器
    private let filter = ScrollFilter()
    // 发送器
    private var poster: ScrollDisplayLink?
    /// Makes a display link. Tests stand in for a display here.
    var makeDisplayLink: () -> (link: ScrollDisplayLink?, result: CVReturn) = {
        ScrollCVDisplayLink.make(output: ScrollPoster.displayLinkOutput)
    }
    /// Whether an event goes to an app where a wheel has to stay a wheel
    /// (`ScrollUtils.wheelOnlyBundleIdentifiers`): it gets no gestures. Asked only with
    /// "Trackpad-style scrolling" on. Tests answer here: no running app is looked up.
    var isLeftAWheel: (CGEvent) -> Bool = {
        ScrollUtils.shared.isLeftAWheel($0)
    }
    /// Whether an event goes to Chrome, for the "ended" Chrome gets at a stop with the switch
    /// off (`stop`). Tests answer here: no running app is looked up.
    var isEventTargetingChrome: (CGEvent) -> Bool = {
        ScrollUtils.shared.isEventTargetingChrome($0)
    }
    /// Whether macOS lets Scrollio post events (the Post Event right). Without it the system
    /// drops every frame Scrollio posts without an error, while the Accessibility access may
    /// still show as allowed. Read with
    /// `CGPreflightPostEventAccess`, which never asks the user (`CGRequestPostEventAccess`
    /// would, and is never called). Under XCTest the default says yes without asking; a test
    /// says what it needs here.
    var postEventAccess: () -> Bool = {
        AppRuntime.isRunningXCTest ? true : CGPreflightPostEventAccess()
    }
    /// What `postEventAccess` said the last time it was read (`checkPostEventAccess`); true
    /// before that. Without the right nothing is smoothed (`smooth`), and the menu bar and
    /// General say so (`StatusMenu.StartProblem.cannotPostEvents`). Main thread.
    private(set) var canPostEvents = true
    /// Posted (object: the poster) when `canPostEvents` changed.
    static let postEventAccessDidChangeNotification = Notification.Name("ScrollioPostEventAccessDidChange")
    /// Seconds on a clock that is never set back or forward (the wall clock was used here:
    /// set back by a time sync, it refused every new display link and kept a touch open for
    /// as long as it was set back). Both threads read the same clock.
    static func monotonicNow() -> CFTimeInterval {
        return Double(ScrollEventClock.uptimeNanoseconds()) / 1_000_000_000
    }
    // 滚动数据
    private var current = (y: 0.0, x: 0.0)  // 当前滚动距离
    private var delta = (y: 0.0, x: 0.0)  // 滚动方向记录: the last wheel event's, 0 on an axis it did not turn
    /// The direction each axis was turned in last, whichever event turned it (0: not in this
    /// scroll). An event that turns only the other axis leaves it (`applyInputLocked`).
    private var heading = (y: 0.0, x: 0.0)
    private var buffer = (y: 0.0, x: 0.0)  // 滚动缓冲距离
    // 滚动配置
    /// Whether the frames of the scroll that runs are turned sideways ("Scroll sideways" was
    /// held when it began), or of the next one while none runs. Under stateLock.
    private var shifting = false
    private var duration = Options.shared.scroll.durationTransition
    // 本次滚动的统计, 结束时写入系统日志 (ScrollSystemLog)
    private var sessionLog = ScrollSystemLog.Session()
    // 领先量限制 (buffer - current), 滚轮停下后滑行尽快结束
    private var leadLimiterY = ScrollLeadLimiter()
    private var leadLimiterX = ScrollLeadLimiter()
    // 每帧只发整数像素, 小数部分留给下一帧 (见 ScrollPixelCarry)
    private var pixelCarry = ScrollPixelCarry()
    // 上一帧的显示时间 (mach host time), 用于按真实帧间隔换算插值系数; 0 表示新会话
    private var lastFrameHostTime: UInt64 = 0
    // 输入节奏追踪
    private var lastManualEventTime: CFTimeInterval = 0.0
    private var manualInputEnded = true
    private var momentumActive = false
    private var momentumEndScheduledTime: CFTimeInterval? = nil
    private var trackingEndScheduledTime: CFTimeInterval? = nil
    // A wheel in its high-resolution mode turned in this scroll (`noteFineTurnLocked`). In every
    // scroll of an ordinary wheel these stay as they are here, and nothing asks for more.
    private var lastFineTurnTime: CFTimeInterval?
    /// Until then a frame under the dead zone keeps its distance: it waits for the next ones to
    /// make a whole pixel (`ScrollPixelCarry`).
    private var slowFramesKeptUntil: CFTimeInterval = -.infinity
    /// Until then the next part of a click may follow, and the scroll stays open for it.
    private var fineWheelRestsAt: CFTimeInterval = -.infinity
    // 阈值: 鼠标滚轮事件间隔低于 continuationThreshold 视为持续跟随
    //      介于 continuationThreshold 与 separationThreshold 之间模拟惯性衔接
    private let manualContinuationThreshold: CFTimeInterval = 0.18
    private let manualSeparationThreshold: CFTimeInterval = 0.45
    private let trackingEndAdvance: CFTimeInterval = 0.04
    private let momentumEndDelay: CFTimeInterval = 0.13
    // "Trackpad-style scrolling": the scroll goes out as a trackpad would have made it, with
    // the same events for every app (`TrackpadGesture`). Of the state above only the log and
    // the frame's time are used for it: Duration, the filter and the phase machine belong to
    // the scroll without gestures.
    /// The gestures of the scroll that runs. It outlives the scroll: its times never go back.
    private var gesture = TrackpadGesture()
    /// Where the pointer was at the last wheel event, and at the "began" of the gesture that is
    /// open (global points). An app keeps a gesture on the scroller that got its "began", so
    /// that one is closed when the wheel goes on over another pane (`leaveGesturePlaceLocked`).
    private var inputPlace: CGPoint?
    private var gesturePlace: CGPoint?
    /// A hand that turns the wheel moves the pointer by a few points at most: up to this far
    /// from where a gesture began the wheel goes on with it (points).
    static let gesturePointerSlack: CGFloat = 30
    /// Whether the wheel event's hardware record is taken off a trackpad-style frame: the
    /// self-test passed (`ScrollHardwareRecord.comesOff`; its first call runs the self-test).
    /// Asked only for a wheel event that would go out as a gesture (`configSnapshot`), so never
    /// with the switch off. Tests answer here. Main thread.
    var hardwareRecordComesOff: () -> Bool = { ScrollHardwareRecord.comesOff }
    // Ending a session from the display link (see `displayLinkFrameLocked`)
    /// Counts wheel inputs; a stop the display link asked for is dropped when it is stale.
    private var inputSequence: UInt64 = 0
    /// Input sequence of the stop request already handed to the main thread; nil = none yet.
    private var requestedStopSequence: UInt64?
    /// Counts the frames handed to the post queue (`post`), so that `stop` knows whether
    /// it queued a closing frame. Guarded by stateLock.
    private var queuedFrames: UInt64 = 0
    /// Whether the scroll that runs carries trackpad phases; nil while none runs. Main thread
    /// only and read without the lock: set when a wheel event is taken (`smooth`), cleared by
    /// `stop`. A wheel event compares its own form with it. (It used to compare under
    /// stateLock: two more lock rounds for every wheel event, with the switch off as well.)
    private var runningScrollHasPhases: Bool?
    /// Whether the scroll that runs is a sideways one that for that reason carries no phases
    /// (`ConfigSnapshot.sideways`). Main thread, as `runningScrollHasPhases`.
    private var runningScrollIsSideways = false
    /// The "scroll sideways" key is held. Main thread, read without the lock when a wheel
    /// event's form is decided (`updateShifting`).
    private var sidewaysKeyIsDown = false
    /// The key went down or up in a scroll that keeps its direction (`updateShifting`): the
    /// next event of the main wheel ends that scroll. Main thread.
    private var nextTurnGoesAnotherWay = false
    /// When the line about closing frames that still waited was last written. Main thread.
    private var lastClosingFramesStillWaitLine: CFTimeInterval = -.infinity
    // 状态锁和投递上下文
    private var stateLock = os_unfair_lock_s()
    private let dispatchContext: ScrollDispatchContext
    // 滚动配置快照: 主线程在 update 时捕获, CVDisplayLink 线程只读, 避免热路径跨线程读 Options/ScrollCore
    private struct ConfigSnapshot {
        /// "Trackpad-style scrolling": the scroll goes out as the gestures of a trackpad.
        var simTrackpadEnabled: Bool
        /// The switch is on, but this app gets no gestures (`isLeftAWheel`), or none can be
        /// sent on this macOS (`hardwareRecordComesOff`); `simTrackpadEnabled` is false then.
        var withheld = false
        /// The switch is on, but this scroll is mainly sideways and carries no phases
        /// (`isMainlySideways`); `simTrackpadEnabled` is false then.
        var sideways = false
        var deadZone: Double
    }
    private var config = ConfigSnapshot(simTrackpadEnabled: false, deadZone: 1.0)
#if DEBUG
    /// Tests: receives every frame instead of posting it.
    var frameRecorderForTests: ((ScrollOutgoingFrame) -> Void)?
    /// Tests: with `frameRecorderForTests`, also receives the process each frame would be
    /// posted to (0: none is known).
    var targetRecorderForTests: ((ScrollOutgoingFrame, pid_t) -> Void)?
    /// Tests: the clock a wheel event's time is read from in `smooth(event:input:)`
    /// (`monotonicNow` otherwise), so that a run through the real path can have its wheel
    /// events and display frames on one simulated clock.
    var inputClockForTests: (() -> CFTimeInterval)?
    /// Tests: the lines about the display link's health written to the `app` log, oldest first.
    var healthLinesForTests: [String] = []
    /// The cumulative drop counters of the dispatch context, as `stop` logs them.
    struct DropCounts: Equatable {
        var byGeneration: UInt64 = 0
        var byTTL: UInt64 = 0
        var snapshotFailures: UInt64 = 0

        /// The counters only grow: once one was above 0, every stop logged a line. A line is
        /// written when they changed since the last one.
        func isLogDue(lastLogged: DropCounts) -> Bool {
            return self != DropCounts() && self != lastLogged
        }
    }
    /// What the last diagnostics line said (main thread, in `stop`).
    private var lastLoggedDrops = DropCounts()
#endif
    // CVDisplayLink 恢复机制
    private var keeper: Timer?
    static let keeperInterval: TimeInterval = 5.0
    private var lastCallbackTime: CFTimeInterval = 0.0
    private var lastRecreateAttempt: CFTimeInterval = 0.0
    private let recreateCooldown: CFTimeInterval = 3.0
    /// Tries to make a display link that failed since the last one that worked. The log gets
    /// the first failure and the first success after it, not a line per try: with the display
    /// off a try fails every time, and the keeper tried every 5 s (720 error lines an hour).
    private var failedDisplayLinkTries = 0
    /// While no link can be made, the keeper tries again after this long, twice as long after
    /// every failure up to `missingLinkBackoffLimit`. A display that wakes and the next wheel
    /// event try at once.
    private var missingLinkBackoff: TimeInterval = ScrollPoster.keeperInterval
    private var missingLinkRetryAt: CFTimeInterval = 0.0
    static let missingLinkBackoffLimit: TimeInterval = 60.0
    private var screensDidWakeObserver: NSObjectProtocol?
    /// `com.apple.accessibility.api`, which macOS posts when the Accessibility list changes
    /// (Scrollio removed and added again, switched off or on). Added at the first read of
    /// the right to post events and kept: what it does waits for the cores
    /// (`accessibilityListDidChange`).
    private(set) var accessibilityListObserver: NSObjectProtocol?
    /// When the poster last had something to do: a wheel input, a posted frame, or the start
    /// of the display link. Guarded by stateLock. The keeper stops a link that runs on long
    /// after it (`idleLinkLimit`): the app idles at 0 % CPU whatever state it got into.
    private var lastActivityTime: CFTimeInterval = 0.0
    /// No scroll leaves the link running this long with nothing posted and no wheel event:
    /// a scroll ends a quarter of a second after its last frame.
    static let idleLinkLimit: TimeInterval = 5.0
    /// When the first wheel event taken since the last frame was taken (`inputClock`); nil
    /// once a frame came, and after a stop. Guarded by stateLock (a frame clears it on the
    /// link's thread). See `linkSendsFrames`.
    private var awaitingFrameSince: CFTimeInterval?
    /// The link in place runs and sends no frames: wheel events are not taken until a frame
    /// comes (`linkSendsFrames`, `frameCameLocked`). Guarded by stateLock.
    private var linkIsSilent = false
    /// A link that sent no frame this long after a wheel event was taken is silent, at first.
    static let silentLinkLimit: CFTimeInterval = 0.1
    /// How long a taken wheel event waits for a frame before the link counts as silent:
    /// `silentLinkLimit`, or twice the longest late first frame seen (`silenceEnded`).
    /// Main thread.
    private(set) var silenceLimit: CFTimeInterval = ScrollPoster.silentLinkLimit
    /// A first frame that came at most this long after its link's start was late, not missing.
    static let lateFirstFrameLimit: CFTimeInterval = 0.5
    /// When the link in place was last started (`inputClock`). Main thread.
    private var linkStartedAt: CFTimeInterval = 0
    /// When the last wheel event reached `linkSendsFrames` (`inputClock`). Main thread.
    private var lastWheelEventAt: CFTimeInterval = -.infinity
    /// When a silent link was last replaced, and when a silence last ended (`inputClock`):
    /// see `maySilentLinkBeReplaced`. Main thread.
    private var lastSilentReplacement: CFTimeInterval = -.infinity
    private var lastSilenceEnd: CFTimeInterval = -.infinity
    /// When the line about a silent link was last written (`inputClock`). Main thread.
    private var lastSilentLinkLine: CFTimeInterval = -.infinity
    static let silentLinkLineInterval: CFTimeInterval = 10
    /// The link a silence's end left running is stopped once no wheel event came this long.
    static let silenceEndQuiet: CFTimeInterval = 0.25
    /// Links made for a silence that sent no frame, in a row (`replaceSilentLink`); a frame
    /// sets it back to 0 (`frameCameLocked`). Guarded by stateLock.
    private var silentReplacements = 0
    /// After this many smoothing counts as off (`displaySendsFrames`): about 6 to 9 s of a
    /// turning wheel, every new link silent too (Mos #1040: "restarting fixes it").
    static let silentReplacementsForProblem = 3
    /// `displaySendsFrames` is false: the next frame sets it back. Guarded by stateLock.
    private var noFramesShownLocked = false
    /// false: `silentReplacementsForProblem` links in a row sent no frame. The menu bar and
    /// General say "Smooth scrolling has stopped: reopen Scrollio" (`StatusMenu.StartProblem
    /// .noDisplayFrames`) until a frame comes. Main thread.
    private(set) var displaySendsFrames = true
    /// Posted (object: the poster) on the main thread when `displaySendsFrames` changed.
    static let displayFramesDidChangeNotification = Notification.Name("ScrollioDisplayFramesDidChange")
    // CVDisplayLink 刷新率自纠 (issue #958):
    // 显示器唤醒/重连时会先短暂报告过渡刷新率 (如先 60Hz 再升 144Hz), 若重建正好落在这个窗口,
    // 就会把 link 绑到偏低的刷新率, 使平滑滚动只按低帧率绘制 (卡顿), 而现有恢复机制识别不了.
    // 对策: 每次建立 link 后延迟复查若干次, 发现 link 标称率明显低于显示器实际率就重建追平.
    private var rateVerifyTimer: Timer?
    private var rateVerifyAttemptsLeft = 0
    private var isVerifying = false
    private let rateVerifyDelays: [TimeInterval] = [2.0, 4.0, 8.0]
    private let rateVerifyRatio = 0.7
    // 主线程访问, 无需锁
    var isAvailable: Bool { return poster != nil }
    /// Why `smooth(event:input:)` did not take the last wheel event it let through, for the
    /// scroll log's line about such events (`ScrollCore`). Main thread.
    private(set) var notTakenReason = ScrollSystemLog.PassthroughReason.noDisplayLink
    /// Whether a scroll runs: from its first wheel event until its stop.
    var isGliding: Bool {
        os_unfair_lock_lock(&stateLock)
        defer { os_unfair_lock_unlock(&stateLock) }
        return !sessionLog.isEmpty
    }
}

// MARK: - 滚动数据更新控制
extension ScrollPoster {
    /// Whether a wheel event scrolls mainly sideways: the thumb wheel, Shift (macOS and some
    /// drivers then send the main wheel's turns as sideways events), Scrollio's own "scroll
    /// sideways" key (`sidewaysKey`: the frames of a vertical event are turned sideways when
    /// they are posted, `shift(with:)`), a tilt.
    ///
    /// Such a scroll carries no phases, in any app: a sideways scroll with a touch phase is
    /// a swipe to the app. Chrome and Firefox take it for a Magic Mouse's and go back or
    /// forward a page when the page cannot scroll sideways (Chrome from 160 at 200 pt of
    /// touch; Firefox when "began" is sideways), iTerm2 switches tabs, and AppKit asks the
    /// responders above a scroll view whether one wants the gesture as a swipe. A frame
    /// without phases cannot start any of that and scrolls as far. What it costs: no bounce
    /// at the sideways end of a list.
    ///
    /// `running`: whether the scroll that runs is a sideways one (nil: none runs). An event
    /// with both deltas keeps the running scroll's kind unless the other axis leads two to
    /// one. A device whose events carry both (a trackball, a wheel that tilts while it
    /// turns) wobbles about the diagonal, and decided anew at every event each flip ended
    /// the scroll with its remaining distance (measured: 316 of 2,410 px arrived). An event
    /// with one delta, which is every event of an ordinary wheel, is judged the same
    /// whatever runs.
    static func isMainlySideways(y: Double, x: Double, sidewaysKey: Bool, running: Bool? = nil) -> Bool {
        if sidewaysKey && y != 0.0 && x == 0.0 {
            return true
        }
        switch running {
        case .some(true): return abs(x) * 2 > abs(y)
        case .some(false): return abs(x) > abs(y) * 2
        case .none: return abs(x) > abs(y)
        }
    }

    /// Whether "Trackpad-style scrolling" is on anywhere: in the Scrolling pane, or in the
    /// own settings of some app in the Apps pane. At launch this decides whether the
    /// hardware record's self-test runs then (`ScrollHardwareRecord`): for a user who has it
    /// off everywhere, nothing of it runs.
    static func trackpadStyleIsOnSomewhere(global: OPTIONS_SCROLL_DEFAULT, applications: [Application]) -> Bool {
        return global.smoothSimTrackpad || applications.contains { !$0.inherit && $0.scroll.smoothSimTrackpad }
    }

    /// Whether "Trackpad-style scrolling" is on for an app: its own setting when it keeps its
    /// own (`application` is its entry in the Apps pane, nil when it has none), else the
    /// Scrolling pane's.
    static func trackpadStyleIsOn(application: Application?, global: OPTIONS_SCROLL_DEFAULT) -> Bool {
        if let application = application, !application.inherit {
            return application.scroll.smoothSimTrackpad
        }
        return global.smoothSimTrackpad
    }

    /// One wheel event to smooth. Main thread (the scroll tap's callback).
    ///
    /// "Can this event be smoothed now?" is asked before anything of it is stored:
    /// - its distance is no finite number (`ScrollPosterInput.isUsable`), or no display link
    ///   runs and none can be started (the display is off; the link's display is gone):
    ///   nothing here is touched, and the caller lets the event through. The poster used to be
    ///   fed first. Without a link the scroll then counted as open, a "began" had gone out
    ///   that never got its "ended", and the distance waited in the buffer for a link while
    ///   the event went through as well; with a link that could not be started the event was
    ///   swallowed and nothing was posted.
    /// - it goes to another app than the scroll that runs: that scroll is ended first
    ///   (`endScroll(unlessFor:)`).
    /// - "Scroll sideways" went down or up since the scroll that runs began, and this event
    ///   turns with the key: that scroll is ended first (`updateShifting`).
    /// - its scroll goes out as gestures and the scroll that runs does not, or the other
    ///   way round (the switch, the app's own setting or "Reset to Defaults" changed in
    ///   mid-scroll; or the wheel turned from up-down to sideways or back, and a sideways
    ///   scroll carries no phases): that scroll is ended first, in the form it was sent in
    ///   (`endScroll(unlessPhasesStay:)`).
    /// - a link runs but sends no frames (`linkSendsFrames`): not taken, until a frame comes.
    /// - macOS does not let Scrollio post events (`canPostEvents`): not taken, nothing touched.
    /// - Returns: whether the event was taken. false: the caller lets it through.
    func smooth(event: CGEvent, input: ScrollPosterInput) -> Bool {
        guard input.isUsable else { return false }
        notTakenReason = .noDisplayLink
        guard canPostEvents else {
            // Every frame would be dropped by the system: the event goes on as it came.
            notTakenReason = .noPostEventAccess
            return false
        }
        let target = pid_t(event.getIntegerValueField(.eventTargetUnixProcessID))
        endScroll(unlessFor: target)
        if nextTurnGoesAnotherWay && input.y != 0.0 {
            stop(reason: .axisChanged)
        }
        // The form of this event's scroll is read once the event is known to be taken, as it
        // always was. Only while a scroll runs it is read here, before: that scroll has to be
        // ended first when the two differ in whether they carry phases, and that has to
        // happen before the display link is started and the event is stored.
        var formReadBefore: ConfigSnapshot?
        if let runsWithPhases = runningScrollHasPhases {
            let form = configSnapshot(for: event, input: input)
            formReadBefore = form
            if form.simTrackpadEnabled != runsWithPhases {
                endScroll(unlessPhasesStay: form.simTrackpadEnabled,
                          reason: form.sideways != runningScrollIsSideways ? .axisChanged : .settingChanged)
            }
        }
        guard tryStart() else { return false }
        guard linkSendsFrames(at: event.location) else {
            notTakenReason = .silentDisplayLink
            return false
        }
        // 捕获本次手势的配置快照 (主线程读 Options/ScrollCore, CVDisplayLink 线程只读)
        let snapshot = formReadBefore ?? configSnapshot(for: event, input: input)
        if snapshot.simTrackpadEnabled {
            // A gesture that goes on elsewhere is closed at its own place, with copies of the
            // event stored until now, and nothing may fall between that and the storing of
            // this event: one stretch under the lock.
            os_unfair_lock_lock(&stateLock)
            leaveGesturePlaceLocked(unlessAt: event.location)
            guard dispatchContext.capture(event: event) else {
                os_unfair_lock_unlock(&stateLock)
                return false
            }
            inputPlace = event.location
        } else {
            guard dispatchContext.capture(event: event) else { return false }
            os_unfair_lock_lock(&stateLock)
        }
        config = snapshot
        let now = inputClock()
        handleInputLocked(input, at: now)
        if awaitingFrameSince == nil {
            awaitingFrameSince = now
        }
        runningScrollHasPhases = snapshot.simTrackpadEnabled
        runningScrollIsSideways = snapshot.sideways
        os_unfair_lock_unlock(&stateLock)
        return true
    }

    /// The wheel goes on more than `gesturePointerSlack` from where the open gesture began, in
    /// the same process (another pane, another window; for another process the scroll was ended
    /// already): that gesture is closed at its own place, and the motion goes on here
    /// (`TrackpadGesture.leavePlace`). Caller holds stateLock.
    private func leaveGesturePlaceLocked(unlessAt place: CGPoint) {
        guard gesture.isOpen, let began = gesturePlace,
              hypot(place.x - began.x, place.y - began.y) > Self.gesturePointerSlack else { return }
        gesture.leavePlace { postGesture($0) }
    }

    /// The clock of a wheel event's time. Main thread.
    private func inputClock() -> CFTimeInterval {
#if DEBUG
        return inputClockForTests?() ?? Self.monotonicNow()
#else
        return Self.monotonicNow()
#endif
    }

    /// Ends the scroll that runs when the next wheel event goes to another process, before
    /// anything of that event is stored (the event to copy, its target, the app's settings).
    /// The closing frames ("ended", "momentum ended") then go to the app that got the scroll,
    /// in that scroll's form; the new event begins a scroll of its own. They used to go to
    /// the new event's app, and so did the rest of the glide: the first app kept a touch or
    /// a glide open (with trackpad-style events), and the second got a "momentum ended" or
    /// "changed" frames for a touch it never saw begin. As a left click ends a scroll.
    private func endScroll(unlessFor target: pid_t) {
        guard let running = dispatchContext.targetPID, running != target, isGliding else { return }
        stop(reason: .anotherApp)
    }
    /// Ends the scroll that runs when the next wheel event's scroll carries trackpad phases
    /// and the running one does not, or the other way round: "Trackpad-style scrolling", the
    /// app's own setting or "Reset to Defaults" was changed in mid-scroll (from the keyboard;
    /// a click ends the scroll anyway). The running scroll is closed in the form it was sent
    /// in, and the wheel event begins a scroll of its own. It used to be taken over into the
    /// new form: the frames went on without phases, so did the closing ones, and an app that
    /// had got "began" (or "momentum began") never got its "ended".
    /// Main thread; no lock (`runningScrollHasPhases`).
    private func endScroll(unlessPhasesStay phases: Bool, reason: ScrollSystemLog.EndReason = .settingChanged) {
        guard let running = runningScrollHasPhases, running != phases else { return }
        stop(reason: reason)
    }
    /// 处理一次滚轮输入: 缓冲与阶段 (调用方须持有 stateLock)
    private func handleInputLocked(_ input: ScrollPosterInput, at now: CFTimeInterval) {
        if sessionLog.isEmpty {
            sessionLog.startedAt = now
        }
        sessionLog.inputs += 1
        sessionLog.transition = input.duration
        sessionLog.inputDistance += abs(input.y) + abs(input.x)
        sessionLog.fineClicks += input.fineClicks
        sessionLog.lastInputAt = now
        sessionLog.trackpadStyle = config.simTrackpadEnabled
        sessionLog.trackpadStyleWithheld = config.withheld
        sessionLog.trackpadStyleSideways = config.sideways
        lastActivityTime = now
        inputSequence &+= 1
        if config.simTrackpadEnabled {
            gesture.input(y: input.y, x: input.x, notch: input.notch, at: now)
            return
        }
        if input.fineClicks > 0 { noteFineTurnLocked(input, at: now) }
        let separatedByTime = lastManualEventTime <= 0.0 || now - lastManualEventTime >= manualSeparationThreshold
        applyInputLocked(input, at: now)
        let phase = phases.phase
        let separatedPhase = (phase == .Idle || phase == .MomentumEnd || phase == .TrackingEnd)
        let separated = manualInputEnded || separatedByTime || separatedPhase
        perform(phases.onManualInputDetected(isSeparated: separated), emitTargetImmediately: false)
        lastManualEventTime = now
        manualInputEnded = false
        momentumActive = false
        momentumEndScheduledTime = nil
        trackingEndScheduledTime = nil
    }
    /// A wheel in its high-resolution mode turned by a part of a click. Caller holds stateLock.
    ///
    /// Such a part by itself is slower than the dead zone, and the position moved on while its
    /// frames were dropped: of a slow turn little went out, or nothing (15 parts of a click,
    /// 120 ms apart: 0 px of 34 at Speed 1). While the wheel turns, those frames count.
    ///
    /// When it has stopped, the last pixels of the glide are left out as ever: after the gap
    /// that ends a run of the wheel (`ScrollLeadLimiter.tailGap`), or half as long again as the
    /// parts were apart, whichever is later. And the scroll stays open until the wheel counts as
    /// at rest: ended between two parts, each of them was a scroll of its own that lost its
    /// last pixels.
    private func noteFineTurnLocked(_ input: ScrollPosterInput, at now: CFTimeInterval) {
        let gap = min(lastFineTurnTime.map { now - $0 } ?? 0, FineWheel.restAfter)
        let tailGap = ScrollLeadLimiter.tailGap(timeConstant: ScrollMotion.timeConstant(forTransition: input.duration))
        slowFramesKeptUntil = now + max(tailGap, 1.5 * gap)
        fineWheelRestsAt = now + FineWheel.restAfter
        lastFineTurnTime = now
    }
    /// 更新滚动配置与缓冲 (调用方须持有 stateLock)
    private func applyInputLocked(_ input: ScrollPosterInput, at now: CFTimeInterval) {
        duration = input.duration
        let timeConstant = ScrollMotion.timeConstant(forTransition: input.duration)
        // 同向累加, 反向则重新开始
        // Each axis by itself: one this event does not turn goes on with what it has to go. It
        // used to count as turned back, so a tick of the thumb wheel (or a tilt) dropped the
        // rest of the page's glide, and the next click began anew: ten clicks with a tick
        // every 100 ms went a third of their way.
        // 限制领先量: 滚轮减速或停下时, 不再继续释放之前积累的距离
        if input.y != 0.0 {
            if input.y*heading.y > 0 {
                buffer.y += input.y
            } else {
                buffer.y = input.y
                current.y = 0.0
                leadLimiterY.reset()
            }
            heading.y = input.y
            let measured = leadLimiterY.register(distance: input.y, at: now, timeConstant: timeConstant)
            let inputSpeed = input.wheelSpeed ?? measured
            let cap = ScrollLeadLimiter.cap(notch: input.notch, distance: input.y, inputSpeed: inputSpeed, timeConstant: timeConstant)
            buffer.y = ScrollLeadLimiter.limit(buffer: buffer.y, current: current.y, cap: cap)
        }
        if input.x != 0.0 {
            if input.x*heading.x > 0 {
                buffer.x += input.x
            } else {
                buffer.x = input.x
                current.x = 0.0
                leadLimiterX.reset()
            }
            heading.x = input.x
            let inputSpeed = leadLimiterX.register(distance: input.x, at: now, timeConstant: timeConstant)
            let cap = ScrollLeadLimiter.cap(notch: input.notch, distance: input.x, inputSpeed: inputSpeed, timeConstant: timeConstant)
            buffer.x = ScrollLeadLimiter.limit(buffer: buffer.x, current: current.x, cap: cap)
        }
        delta = (y: input.y, x: input.x)
    }
    /// The "scroll sideways" key went down or up. Main thread.
    ///
    /// A scroll that runs keeps its direction to its end: the glide after a turn with the key
    /// held goes on sideways when the key is let go. (Its frames took the key's new state at
    /// once: let go right after the last click, the rest of the way went up or down.) The
    /// next event of the main wheel ends what is left of it and goes the new way. A scroll
    /// that only the sideways wheel turned has nothing the key turns, and goes on.
    func updateShifting(enable: Bool) {
        if enable != sidewaysKeyIsDown && runningScrollHasPhases == true {
            // The frames of the scroll that runs would turn sideways (or back) with their
            // phases on: a sideways gesture is a swipe to the app (`isMainlySideways`). The
            // scroll is ended, as when the wheel itself turns sideways. Never with the
            // switch off, and never for a scroll without phases.
            stop(reason: .axisChanged)
        }
        sidewaysKeyIsDown = enable
        os_unfair_lock_lock(&stateLock)
        nextTurnGoesAnotherWay = runningScrollHasPhases != nil && heading.y != 0.0 && enable != shifting
        if !nextTurnGoesAnotherWay {
            shifting = enable
        }
        os_unfair_lock_unlock(&stateLock)
    }
    /// A frame's sideways distance under this (px) is none: what the filter still holds of a
    /// sideways scroll that is over halves with every few frames and never reaches 0.
    static let sidewaysRest = 0.001
    /// A frame's distance, turned sideways in a scroll with "Scroll sideways" held (`shifting`).
    /// Caller holds stateLock.
    func shift(with nextValue: ( y: Double, x: Double )) -> (y: Double, x: Double) {
        // 如果按下 Shift, 则始终将滚动转为横向
        if shifting {
            // 判断哪个轴有值, 有值则赋给 X
            // 某些鼠标 (MXMaster/MXAnywhere), 按下 Shift 后会显式转换方向为横向, 此处针对这类转换进行归一化处理
            // Both axes move: from two wheels (the last event turned one of them only), all of
            // it goes sideways; from a device whose events carry both, it stays as it is.
            // (The rule asked for an X of exactly 0: right after the thumb wheel the main wheel
            // went up and down with the key held, for the trace the filter still had of X.)
            let turnsOneAxis = (delta.y == 0.0) != (delta.x == 0.0)
            if nextValue.y != 0.0 && (turnsOneAxis || nextValue.x.magnitude < Self.sidewaysRest) {
                return (y: 0.0, x: nextValue.x + nextValue.y)
            } else {
                return (y: nextValue.y, x: nextValue.x)
            }
        } else {
            return (y: nextValue.y, x: nextValue.x)
        }
    }
#if DEBUG
    func captureConfigSnapshotForTests() {
        os_unfair_lock_lock(&stateLock)
        captureConfigSnapshotLocked()
        os_unfair_lock_unlock(&stateLock)
    }
    var configSnapshotForTests: (simTrackpadEnabled: Bool, deadZone: Double) {
        os_unfair_lock_lock(&stateLock)
        defer { os_unfair_lock_unlock(&stateLock) }
        return (config.simTrackpadEnabled, config.deadZone)
    }

    func recordSkippedSyntheticEvent() {
        dispatchContext.recordSkippedSyntheticEvent()
    }

    func diagnosticsSnapshot() -> (postedFrames: UInt64, droppedFramesByGeneration: UInt64, droppedFramesByTTL: UInt64, skippedSyntheticEvents: UInt64, updateSnapshotFailures: UInt64) {
        dispatchContext.diagnosticsSnapshot()
    }

    /// Applies an input to the buffer without capturing the event or touching the scroll phase.
    func applyInputForTests(_ input: ScrollPosterInput, at time: CFTimeInterval) {
        os_unfair_lock_lock(&stateLock)
        applyInputLocked(input, at: time)
        lastManualEventTime = time
        os_unfair_lock_unlock(&stateLock)
    }
    /// Advances the motion by one frame without posting; returns the frame's output.
    func advanceForTests(frameInterval: Double) -> (y: Double, x: Double) {
        os_unfair_lock_lock(&stateLock)
        defer { os_unfair_lock_unlock(&stateLock) }
        return advanceMotionLocked(frameInterval: frameInterval)
    }
    var motionStateForTests: (current: (y: Double, x: Double), buffer: (y: Double, x: Double), duration: Double) {
        os_unfair_lock_lock(&stateLock)
        defer { os_unfair_lock_unlock(&stateLock) }
        return (current, buffer, duration)
    }
    /// What the system log line of the current scroll would say so far.
    var sessionLogForTests: ScrollSystemLog.Session {
        os_unfair_lock_lock(&stateLock)
        defer { os_unfair_lock_unlock(&stateLock) }
        return sessionLog
    }
    /// Sets the config snapshot directly (an event would read it from Options). Nothing is
    /// ended: for the form of a scroll before it begins. In mid-scroll a wheel event's form
    /// arrives as `changeFormForTests` takes it up.
    func setConfigForTests(simTrackpadEnabled: Bool, deadZone: Double = 1.0) {
        os_unfair_lock_lock(&stateLock)
        config = ConfigSnapshot(simTrackpadEnabled: simTrackpadEnabled, deadZone: deadZone)
        os_unfair_lock_unlock(&stateLock)
    }
    /// The form the next wheel event arrives in, taken up as `smooth(event:input:)` does it: a
    /// scroll that runs with phases is ended first when the new form has none, and the other
    /// way round.
    func changeFormForTests(simTrackpadEnabled: Bool, deadZone: Double = 1.0) {
        endScroll(unlessPhasesStay: simTrackpadEnabled)
        setConfigForTests(simTrackpadEnabled: simTrackpadEnabled, deadZone: deadZone)
    }
    /// One wheel event through the whole input path (buffer, lead cap, phases, session log),
    /// without an event to copy. Frames go to `frameRecorderForTests`.
    /// `targetPID`: the process the event goes to, as `smooth(event:input:)` handles it: a
    /// scroll that runs for another process is ended first.
    func inputForTests(_ input: ScrollPosterInput, at time: CFTimeInterval, place: CGPoint? = nil, targetPID: pid_t? = nil) {
        if let targetPID = targetPID {
            endScroll(unlessFor: targetPID)
            dispatchContext.setTargetForTests(targetPID)
        }
        os_unfair_lock_lock(&stateLock)
        if config.simTrackpadEnabled, let place = place {
            leaveGesturePlaceLocked(unlessAt: place)
            inputPlace = place
        }
        handleInputLocked(input, at: time)
        let phases = config.simTrackpadEnabled
        os_unfair_lock_unlock(&stateLock)
        runningScrollHasPhases = phases
    }
    /// One display frame at `now`, exactly as the display link runs it but without the hop
    /// to the main thread: returns the stop request the frame makes, if any. (The keeper
    /// sees the frame's time, as from the link: a keeper's look on the same clock finds the
    /// link stuck only when no frame came for over 2 s.)
    func displayLinkFrameForTests(frameInterval: Double, now: CFTimeInterval) -> ScrollStopRequest? {
        os_unfair_lock_lock(&stateLock)
        lastCallbackTime = now
        let silenceEnded = frameCameLocked()
        let request = displayLinkFrameLocked(frameInterval: frameInterval, now: now)
        os_unfair_lock_unlock(&stateLock)
        if silenceEnded {
            scheduleSilenceEnd()
        }
        return request
    }
    /// The display link this poster owns (nil before `create()`).
    var displayLinkForTests: ScrollDisplayLink? { return poster }
    var isDisplayLinkRunningForTests: Bool {
        return poster?.isRunning ?? false
    }
    /// Lets the next `recreateDisplayLink` and a silent link's replacement through at once,
    /// and forgets what the silent-link rule saw (its line, the late first frames).
    func clearRecreateCooldownForTests() {
        lastRecreateAttempt = 0
        lastSilentReplacement = -.infinity
        lastSilenceEnd = -.infinity
        lastSilentLinkLine = -.infinity
        silenceLimit = Self.silentLinkLimit
        os_unfair_lock_lock(&stateLock)
        silentReplacements = 0
        noFramesShownLocked = false
        os_unfair_lock_unlock(&stateLock)
        displaySendsFrames = true
    }
    /// Stops and forgets the display link, as if none had been made yet.
    func dropDisplayLinkForTests() {
        poster?.stop()
        poster = nil
    }
    /// One look of the keeper, now or at `now` (`monotonicNow`'s clock).
    func healthCheckForTests(now: CFTimeInterval? = nil) {
        healthCheck(now: now ?? Self.monotonicNow())
    }
    /// The whole display link callback at `now`, including the hop to the main thread.
    func displayLinkCallbackForTests(frameInterval: Double, now: CFTimeInterval) {
        os_unfair_lock_lock(&stateLock)
        lastCallbackTime = now
        let silenceEnded = frameCameLocked()
        let request = displayLinkFrameLocked(frameInterval: frameInterval, now: now)
        os_unfair_lock_unlock(&stateLock)
        if let request = request {
            scheduleStop(request)
        }
        if silenceEnded {
            scheduleSilenceEnd()
        }
    }
#endif

    private func resetUnlocked() {
        // 重置数值
        dispatchContext.clearContext()
        current = ( y: 0.0, x: 0.0 )
        delta = ( y: 0.0, x: 0.0 )
        heading = ( y: 0.0, x: 0.0 )
        buffer = ( y: 0.0, x: 0.0 )
        leadLimiterY.reset()
        leadLimiterX.reset()
        pixelCarry.reset()
        lastFrameHostTime = 0
        // No event of this scroll waits for a frame any more. (A silent link stays silent
        // until a frame comes: `linkSendsFrames`.)
        awaitingFrameSince = nil
        // 重置插值器
        filter.reset()
        phases.reset()
        manualInputEnded = true
        momentumActive = false
        lastManualEventTime = 0.0
        momentumEndScheduledTime = nil
        trackingEndScheduledTime = nil
        lastFineTurnTime = nil
        slowFramesKeptUntil = -.infinity
        fineWheelRestsAt = -.infinity
        gesture.reset()
        inputPlace = nil
        gesturePlace = nil
    }
}

// MARK: - 插值数据发送控制
extension ScrollPoster {
    /// The display link's output callback (the link's own thread): one frame of the shared poster.
    static let displayLinkOutput: CVDisplayLinkOutputCallback = { (_, _, inOutputTime, _, _, _) -> CVReturn in
        ScrollPoster.shared.processing(outputTime: inOutputTime.pointee)
        return kCVReturnSuccess
    }

    // 初始化 CVDisplayLink
    /// Makes a display link and puts it in the place of the one in use. The new one is made
    /// first; the old one is stopped and replaced only when that worked. It used to be
    /// released first: a try that fell into a moment without an active display (the display
    /// asleep, an external one switched off with the lid closed) threw away a link that
    /// worked and left none.
    /// - Returns: whether a new link is in place.
    @discardableResult
    func create() -> Bool {
        // 创建新的 CVDisplayLink, 检查返回值
        let made = makeDisplayLink()
        guard made.result == kCVReturnSuccess, let newPoster = made.link else {
            if failedDisplayLinkTries == 0 {
                logHealth(problem: Self.displayLinkFailureLine(result: made.result, keepsTheLinkInUse: poster != nil))
            }
            failedDisplayLinkTries += 1
            return false
        }
        if failedDisplayLinkTries > 0 {
            logHealth(note: Self.displayLinkRecoveryLine(failedTries: failedDisplayLinkTries))
            failedDisplayLinkTries = 0
        }
        // 清理旧的 CVDisplayLink
        if let old = poster, old.isRunning {
            old.stop()
        }
        poster = newPoster
        // 建立成功后安排刷新率复查; 复查内部触发的重建 (isVerifying) 不重置复查序列
        if !isVerifying { scheduleRateVerify() }
        return true
    }
    /// The one line for a display link that cannot be made, however many tries fail after it.
    static func displayLinkFailureLine(result: CVReturn, keepsTheLinkInUse: Bool) -> String {
        let consequence = keepsTheLinkInUse
            ? "the link in use stays"
            : "wheel events go through unsmoothed until one can be made"
        return "ScrollPoster: no display link can be made (CVReturn \(result); -6661 while no display is on): \(consequence). "
            + "Trying again when a display wakes, with the next wheel event and from the keeper; the next line is written when it worked"
    }
    static func displayLinkRecoveryLine(failedTries: Int) -> String {
        return "ScrollPoster: a display link could be made again, after \(failedTries) failed \(failedTries == 1 ? "try" : "tries")"
    }
    private func logHealth(problem line: String) {
#if DEBUG
        healthLinesForTests.append(line)
#endif
        AppSystemLog.problem(line)
    }
    private func logHealth(note line: String) {
#if DEBUG
        healthLinesForTests.append(line)
#endif
        AppSystemLog.note(line)
    }
    // 启动事件发送器
    /// Makes sure a display link runs, for a wheel event that waits to be smoothed.
    /// - Returns: whether one runs now. false: there is none and none can be made (or not
    ///   yet again: one try per `recreateCooldown`), or the one there cannot be started and
    ///   could not be replaced.
    @discardableResult
    func tryStart() -> Bool {
        guard let validPoster = poster else {
            recreateDisplayLink(scrollWaiting: true)
            return poster?.isRunning ?? false
        }
        if validPoster.isRunning {
            return true
        }
        validPoster.followDisplayUnderPointer()
        if validPoster.start() == kCVReturnSuccess {
            // 给 keeper 一个宽限期, 防止误判新启动的 poster 为僵尸
            noteDisplayLinkStarted()
            return true
        }
        // It cannot be started (the display it follows is gone): a new one, when the cooldown allows.
        recreateDisplayLink(scrollWaiting: true)
        return poster?.isRunning ?? false
    }
    /// A link was started: the keeper counts from now (no frame yet, nothing posted yet), and
    /// so does the wait for its first frame (`linkSendsFrames`: from the next event taken).
    private func noteDisplayLinkStarted() {
        let now = Self.monotonicNow()
        linkStartedAt = inputClock()
        os_unfair_lock_lock(&stateLock)
        lastCallbackTime = now
        lastActivityTime = now
        awaitingFrameSince = nil
        os_unfair_lock_unlock(&stateLock)
    }

    /// Whether the display link that runs sends its frames, asked for a wheel event that
    /// `tryStart` found a running link for. Main thread.
    ///
    /// A link can run and send nothing (Mos #1025, #1040: after a macOS update; a display
    /// that went away under it). Every wheel event was taken and nothing was posted until the
    /// keeper replaced the link: after more than 2 s without a frame, at its next look, up to
    /// 7 s in all, and again when the new link was silent too. Now a link is silent when an
    /// event was taken and no frame came for `silenceLimit` since. Then the scroll that
    /// waits for frames is ended (its distance would arrive late, all at once), and this
    /// event and the following ones are not taken: the tap lets them go on raw, in the
    /// user's direction. The link is replaced and started, so that its first frame can tell
    /// (`replaceSilentLinkSoon`: from the main queue, once the event went on; at most once
    /// per `recreateCooldown`, and not within that time after a silence ended). One line
    /// goes to the log, at most one per `silentLinkLineInterval`. The first frame that comes
    /// ends it (`frameCameLocked`, `silenceEnded`): the next event is smoothed again. Between
    /// replacements the link follows the display of each event (`location`), as a link that
    /// is started does: on a display that works its frames come at once.
    /// - Returns: false: the event is not taken.
    private func linkSendsFrames(at location: CGPoint) -> Bool {
        let now = inputClock()
        lastWheelEventAt = now
        os_unfair_lock_lock(&stateLock)
        if linkIsSilent {
            // A wheel event: the keeper does not stop the link as idle while the wheel turns.
            lastActivityTime = Self.monotonicNow()
            os_unfair_lock_unlock(&stateLock)
            if maySilentLinkBeReplaced(at: now) {
                replaceSilentLinkSoon(at: now)
            } else {
                poster?.followDisplay(at: location)
            }
            return false
        }
        guard let since = awaitingFrameSince, now - since >= silenceLimit else {
            os_unfair_lock_unlock(&stateLock)
            return true
        }
        linkIsSilent = true
        lastActivityTime = Self.monotonicNow()
        os_unfair_lock_unlock(&stateLock)
        if now - lastSilentLinkLine >= Self.silentLinkLineInterval {
            lastSilentLinkLine = now
            logHealth(problem: Self.silentLinkLine(after: silenceLimit))
        }
        // At once: its closing frames go out before this event goes on raw.
        stop(reason: .silentLink)
        if maySilentLinkBeReplaced(at: now) {
            replaceSilentLinkSoon(at: now)
        }
        return false
    }

    /// The line for a link that runs and sends no frames.
    static func silentLinkLine(after limit: CFTimeInterval) -> String {
        return "ScrollPoster: the display link runs but sent no frame \(Int((limit * 1000).rounded())) ms "
            + "after a wheel event was taken: wheel events go through unsmoothed until a frame comes; "
            + "the link is replaced (at most every 3 s; this line at most every 10 s)"
    }

    /// A silent link is replaced at most once per `recreateCooldown`, and not within that
    /// time after a silence ended: that link sent frames a moment ago (it is started again by
    /// the next event's `tryStart`). Main thread.
    private func maySilentLinkBeReplaced(at now: CFTimeInterval) -> Bool {
        return now - lastSilentReplacement >= recreateCooldown && now - lastSilenceEnd >= recreateCooldown
    }

    /// A new link in the place of a silent one, made and started from the main queue: making
    /// one asks the window server and starts a thread, and the scroll tap's callback, which
    /// holds every wheel event of the system meanwhile, does not wait for that. The cooldown
    /// counts from now. Its own cooldown, not `lastRecreateAttempt`'s: the screen change's new
    /// link a second after a display change (AppDelegate) is not refused by it.
    private func replaceSilentLinkSoon(at now: CFTimeInterval) {
        lastSilentReplacement = now
        DispatchQueue.main.async { [weak self] in
            self?.replaceSilentLink()
        }
    }

    /// Only while the silence lasts: a frame, or a stop or start of the cores
    /// (`forgetSilence`), may have ended it meanwhile. When none can be made the one in
    /// place stays (`create`), and the next wheel event's `tryStart` starts it again.
    private func replaceSilentLink() {
        os_unfair_lock_lock(&stateLock)
        let silent = linkIsSilent
        os_unfair_lock_unlock(&stateLock)
        guard silent, create(), let link = poster else { return }
        link.followDisplayUnderPointer()
        guard link.start() == kCVReturnSuccess else { return }
        noteDisplayLinkStarted()
        // One more link without a frame, unless a frame ended the silence meanwhile.
        os_unfair_lock_lock(&stateLock)
        if linkIsSilent {
            silentReplacements += 1
        }
        let noFrames = silentReplacements >= Self.silentReplacementsForProblem && !noFramesShownLocked
        if noFrames {
            noFramesShownLocked = true
        }
        os_unfair_lock_unlock(&stateLock)
        if noFrames {
            setDisplaySendsFrames(false)
        }
    }

    /// Says when display links stopped or started sending frames: one line in the `app` log
    /// and `displayFramesDidChangeNotification`. Main thread.
    private func setDisplaySendsFrames(_ sends: Bool) {
        guard sends != displaySendsFrames else { return }
        displaySendsFrames = sends
        if sends {
            logHealth(note: Self.displayFramesBackLine)
        } else {
            logHealth(problem: Self.noDisplayFramesLine)
        }
        NotificationCenter.default.post(name: Self.displayFramesDidChangeNotification, object: self)
    }
    static let noDisplayFramesLine = "ScrollPoster: \(silentReplacementsForProblem) display links in a row sent no "
        + "frame: smooth scrolling is off until one does (the menu bar and General say so; quitting and reopening "
        + "Scrollio is the way out)"
    static let displayFramesBackLine = "ScrollPoster: a display link sends frames again: smooth scrolling is back"

    /// A frame came: no wheel event waits for one, and a silent link sends frames again.
    /// Caller holds stateLock (the link's thread).
    /// - Returns: whether this ended a silence.
    func frameCameLocked() -> Bool {
        awaitingFrameSince = nil
        guard linkIsSilent || noFramesShownLocked else { return false }
        linkIsSilent = false
        silentReplacements = 0
        noFramesShownLocked = false
        return true
    }

    /// A silence ended with a frame. From the link's thread; the rest on the main thread
    /// (`silenceEnded`).
    func scheduleSilenceEnd() {
        DispatchQueue.main.async { [weak self] in
            self?.silenceEnded()
        }
    }

    /// A silence ended with a frame. Main thread.
    /// - A first frame that came late but came (within `lateFirstFrameLimit` of its link's
    ///   start) shows how long a start takes here (a 24-30 Hz display, a loaded Mac): a taken
    ///   event waits twice that from now on (`silenceLimit`). It waited 0.1 s, and every
    ///   scroll's cold start was taken for a silence again: cut, raw, a new link.
    /// - The link was started for that frame: when no scroll has begun since and the wheel is
    ///   still (`silenceEndQuiet`), it is stopped again (the next wheel event starts it), as a
    ///   scroll's stop would leave it. While the wheel turns it runs on, and the next event is
    ///   smoothed with it; a stop there made that event start it cold, to wait once more.
    private func silenceEnded() {
        setDisplaySendsFrames(true)
        let now = inputClock()
        lastSilenceEnd = now
        let wait = now - linkStartedAt
        if wait > 0, wait < Self.lateFirstFrameLimit {
            silenceLimit = max(silenceLimit, 2 * wait)
        }
        stopLinkStartedForAFrame(lookAgain: true)
    }

    /// Stops the link a silence's end left running when nothing scrolls and the wheel is
    /// still; while the wheel was turned a moment ago, one more look when it would be still.
    /// Main thread.
    private func stopLinkStartedForAFrame(lookAgain: Bool) {
        os_unfair_lock_lock(&stateLock)
        let unused = sessionLog.isEmpty && !linkIsSilent
        os_unfair_lock_unlock(&stateLock)
        guard unused, let link = poster else { return }
        let still = inputClock() - lastWheelEventAt
        if still >= Self.silenceEndQuiet {
            link.stop()
        } else if lookAgain {
            DispatchQueue.main.asyncAfter(deadline: .now() + (Self.silenceEndQuiet - still)) { [weak self, weak link] in
                // Not a link made since (a screen change, another silence): only this one.
                guard let self, let link, self.poster === link else { return }
                self.stopLinkStartedForAFrame(lookAgain: false)
            }
        }
    }
    // 停止事件发送器
    /// Ends the scroll that runs, if one does, and stops the display link. Main thread.
    /// - Parameter reason: why, for the scroll's line in the log.
    func stop(reason: ScrollSystemLog.EndReason = .stopped) {
        runningScrollHasPhases = nil
        runningScrollIsSideways = false
        // 停止循环, 然后准备发送最后一次事件
        let wasRunning = poster?.isRunning ?? false
        poster?.stop()
        os_unfair_lock_lock(&stateLock)
        // 失效旧会话异步帧，收尾帧使用新代次
        // Only when there is something to end. Every stop used to move the generation: a
        // second stop in the same turn of the run loop (the tap's restart and then its
        // "disabled" event, the keeper and then `disable()`, a stop the display link asked
        // for after a left click) moved it again and could drop the closing frame the first
        // had just queued: a "began" without its "ended".
        if !sessionLog.isEmpty || wasRunning {
            dispatchContext.advanceGeneration()
        }

        // 判断是否启用触控板模拟 (读 update 时主线程捕获的快照, 避免跨线程读)
        let enableSimTrackpad = config.simTrackpadEnabled
        // 发送结束事件
        let queuedBefore = queuedFrames
        if enableSimTrackpad {
            // What the app has of the gesture is closed, and an app that would glide on by
            // itself is stopped. (A scroll that glided out has nothing open.) A gesture's plain
            // part gets the "ended" of the branch below, in Chrome only.
            let endsPlainPart = gesture.isPlain
                && dispatchContext.preparePostingSnapshot().map { isEventTargetingChrome($0.event) } == true
            gesture.close(stops: true, endsPlainPart: endsPlainPart, now: inputClock()) { postGesture($0) }
        } else {
            // Chrome only, from Mos ("only [4, 0] lets Chrome recover"): after frames without
            // phases Chrome stays in its scroll until an "ended" arrives, so one is posted at
            // every stop although the switch is off. Kept exactly as it was: it is part of
            // what Chrome gets at the default settings, and whether Chrome still needs it (or
            // the other Chromium apps want it too) can only be seen on screen.
            if let snapshot = dispatchContext.preparePostingSnapshot(),
               isEventTargetingChrome(snapshot.event),
               let phaseValues = phaseValues(for: .TrackingEnd) {
                _ = post(
                    (y: 0.0, x: 0.0),
                    phaseOverride: phaseValues,
                    using: snapshot
                )
            }
        }
        // With trackpad-style phases only. Without them nothing an app waits for is queued
        // here (Chrome's "ended" above goes out as it always did), and a stop waits for nothing.
        let closingFrameQueued = enableSimTrackpad && queuedFrames != queuedBefore
        manualInputEnded = true
        momentumActive = false
        let finished = sessionLog
        sessionLog = ScrollSystemLog.Session()
        // 重置参数 (不递增 generation, 保留本次收尾帧有效性)
        resetUnlocked()
        // The next scroll goes the way the "scroll sideways" key says now.
        shifting = sidewaysKeyIsDown
        nextTurnGoesAnotherWay = false
        os_unfair_lock_unlock(&stateLock)
        // A frame that closes the gesture can also wait from before this stop: the last one of
        // a glide is queued by the display link's thread (it is kept, see `enqueue`).
        if closingFrameQueued || (enableSimTrackpad && dispatchContext.hasWaitingGestureFrames) {
            // The closing frames ("ended", "momentum ended") are out before this returns,
            // unless a post takes longer than the wait's deadline (50 ms).
            // They are posted from the post queue, and what ended the scroll is often an
            // event on its own way to the same app: a finger that begins to scroll on the
            // trackpad (the tap's callback lets that "began" through right after this), a
            // click. Nothing ordered the two: when the trackpad's "began" arrived first, the
            // app got "began, ended" and the finger's scroll had no gesture left. At quit the
            // process could be gone before the frame was posted. The wait is short, and it
            // has a deadline: see `ScrollDispatchContext.waitForQueuedFrames`.
            if !dispatchContext.waitForQueuedFrames() {
                noteClosingFramesStillWait()
            }
        }
        if !finished.isEmpty {
            ScrollSystemLog.note(finished, ended: reason)
        }
#if DEBUG
        let diag = diagnosticsSnapshot()
        let drops = DropCounts(byGeneration: diag.droppedFramesByGeneration, byTTL: diag.droppedFramesByTTL,
                               snapshotFailures: diag.updateSnapshotFailures)
        if drops.isLogDue(lastLogged: lastLoggedDrops) {
            lastLoggedDrops = drops
            NSLog("[ScrollPoster] diag: posted=%llu dropGen=%llu dropTTL=%llu skipSynth=%llu snapFail=%llu",
                  diag.postedFrames, diag.droppedFramesByGeneration, diag.droppedFramesByTTL,
                  diag.skippedSyntheticEvents, diag.updateSnapshotFailures)
        }
#endif
    }
    /// The line for the `app` log when a stop's wait for its closing frames ran out.
    static let closingFramesStillWaitLine = "ScrollPoster: the frames that close a scroll's gesture were still waiting to be posted when the stop's wait for them ran out; the stop went on, and they are posted in their order when the queue reaches them"
    /// At most one such line in this many seconds.
    static let closingFramesStillWaitInterval: CFTimeInterval = 10
    /// A stop waited its whole deadline for the post queue. One line, not one per stop: while
    /// a post hangs, every stop finds the same. Main thread.
    private func noteClosingFramesStillWait() {
        let now = Self.monotonicNow()
        guard now - lastClosingFramesStillWaitLine >= Self.closingFramesStillWaitInterval else { return }
        lastClosingFramesStillWaitLine = now
        logHealth(problem: Self.closingFramesStillWaitLine)
    }
    /// Carries out a stop the display link asked for. Main thread only.
    ///
    /// A request is stale when a wheel input arrived after it was made: that input belongs to
    /// the motion now, the display link is still running, and a later frame asks again once
    /// the motion has really ended. Wheel inputs only arrive on the main thread, so none can
    /// slip in between this check and the reset in `stop`. It is stale too when the
    /// scroll was ended meanwhile (a left click, a finger on the trackpad, the tap's
    /// restart): there is nothing left to stop.
    /// - Returns: false when the request was stale and nothing was done.
    @discardableResult
    func performRequestedStop(_ request: ScrollStopRequest) -> Bool {
        assertMainThread()
        os_unfair_lock_lock(&stateLock)
        let isCurrent = request.inputSequence == inputSequence && !sessionLog.isEmpty
        os_unfair_lock_unlock(&stateLock)
        guard isCurrent else { return false }
        stop(reason: .glidedOut)
        return true
    }
    /// Replaces the display link (at most once per `recreateCooldown`).
    ///
    /// The new link runs only when the one it replaces was running (a glide goes on) or a
    /// wheel event waits for it (`scrollWaiting`, from `tryStart`). An idle link stays idle:
    /// started from the screen-change observer (which also runs while paused or asleep) or
    /// from the keeper, nothing stopped it before the next scroll ended, so it fired 60 to
    /// 120 times a second for nothing, and that scroll's `tryStart` found it running and
    /// skipped `followDisplayUnderPointer`.
    /// - Returns: false when the cooldown refused the recreation.
    @discardableResult
    func recreateDisplayLink(scrollWaiting: Bool = false) -> Bool {
        let now = Self.monotonicNow()
        guard now - lastRecreateAttempt >= recreateCooldown else { return false }
        let previousAttempt = lastRecreateAttempt
        lastRecreateAttempt = now
        let replacedWasRunning = poster?.isRunning ?? false
        guard create() else {
            // None could be made and nothing was replaced. Only a wheel event's failed try
            // holds the cooldown (one try per cooldown, however many events come); after the
            // keeper's or a screen change's the next wheel event may try at once. It used to
            // be refused for 3 s and went through unsmoothed.
            if !scrollWaiting {
                lastRecreateAttempt = previousAttempt
            }
            return true
        }
        if Self.startsRecreatedDisplayLink(replacedWasRunning: replacedWasRunning, scrollWaiting: scrollWaiting),
           let validPoster = poster {
            // A new link is tied to the main display: tie it to the display the pointer is on
            // before it runs, as tryStart does (a glide on a second display stuttered otherwise).
            validPoster.followDisplayUnderPointer()
            let result = validPoster.start()
            if result == kCVReturnSuccess {
                noteDisplayLinkStarted()
            } else {
                logHealth(problem: "ScrollPoster: CVDisplayLink start failed after recreate (\(result))")
            }
        }
        return true
    }
    /// Whether `recreateDisplayLink` starts the link it made (see there).
    static func startsRecreatedDisplayLink(replacedWasRunning: Bool, scrollWaiting: Bool) -> Bool {
        return replacedWasRunning || scrollWaiting
    }
    // 守护定时器 (与 Interceptor 的 keeper 模式一致)
    /// Starts the keeper. The cores start it at each start (launch, wake, resume, the access
    /// back), so the right to post events is read here as well (`checkPostEventAccess`).
    func startKeeper() {
        checkPostEventAccess()
        forgetSilence()
        keeper?.invalidate()
        keeper = CommonModesTimer.scheduled(withTimeInterval: Self.keeperInterval, repeats: true) { [weak self] _ in
            self?.healthCheck(now: ScrollPoster.monotonicNow())
        }
        if screensDidWakeObserver == nil {
            screensDidWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                self?.screensDidWake()
            }
        }
    }
    func stopKeeper() {
        forgetSilence()
        keeper?.invalidate()
        keeper = nil
        if let observer = screensDidWakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            screensDidWakeObserver = nil
        }
        rateVerifyTimer?.invalidate()
        rateVerifyTimer = nil
        rateVerifyAttemptsLeft = 0
    }
    /// The cores stop or start (launch, Pause and resume, sleep and wake: `startKeeper`,
    /// `stopKeeper`): a silence from before does not go on (a link taken for silent that no
    /// frame ended: the wheel was let go, the keeper stopped it as idle). It did, and the
    /// first wheel event after a resume or a wake went on raw and threw away the link the
    /// start had made, for another. Main thread.
    private func forgetSilence() {
        os_unfair_lock_lock(&stateLock)
        linkIsSilent = false
        awaitingFrameSince = nil
        // ("No display frames", once said, stays until a frame comes.)
        silentReplacements = 0
        os_unfair_lock_unlock(&stateLock)
    }
    /// A display is on again: the link that could not be made while none was on is made now
    /// (not started: the next wheel event's `tryStart` starts it). A link in use stays; a
    /// screen change replaces it (AppDelegate).
    func screensDidWake() {
        guard poster == nil else { return }
        missingLinkBackoff = Self.keeperInterval
        missingLinkRetryAt = 0
        recreateDisplayLink()
    }
    /// Reads the right to post events (`postEventAccess`) and says so when it changed: one
    /// line in the `app` log and `postEventAccessDidChangeNotification` (the menu bar icon
    /// and General read `canPostEvents`). Read when the keeper starts (the cores start:
    /// launch, wake, resume), at each of its looks while the cores run, so that a right
    /// taken away while Scrollio runs is seen and one given back brings smoothing back by
    /// itself, and when the Accessibility list changes (`accessibilityListDidChange`).
    /// Whether a frame's posted events have an effect cannot be told cheaply: `postToPid`
    /// says nothing, and Scrollio's frames do not pass its own tap.
    ///
    /// Each read asks macOS (about 13 ms in a probe; longer at login or a wake), too long
    /// for the main thread, which serves the event taps: it runs on
    /// `postEventAccessQueue`, and its answer comes back on the main thread, in the order
    /// of the reads. Main thread; never from a tap's callback.
    func checkPostEventAccess() {
        watchAccessibilityList()
        let read = postEventAccess
        Self.postEventAccessQueue.async { [weak self] in
            let can = read()
            DispatchQueue.main.async {
                self?.applyPostEventAccess(can)
            }
        }
    }
    /// Where the right is read, one read after another.
    static let postEventAccessQueue = DispatchQueue(label: "com.nikklemenc.Scrollio.postEventAccess", qos: .utility)
    /// Listens to `com.apple.accessibility.api` (`accessibilityListObserver`) from the
    /// first read on.
    private func watchAccessibilityList() {
        guard accessibilityListObserver == nil else { return }
        accessibilityListObserver = DistributedNotificationCenter.default().addObserver(
            forName: AppDelegate.accessibilityListChangedNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.accessibilityListDidChange()
        }
    }
    /// The Accessibility list changed: the right is read again a moment later (macOS
    /// answers with a short delay, as for the access itself), while the cores run (the
    /// keeper runs). Stopped, their next start reads it. Main thread.
    func accessibilityListDidChange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + AppDelegate.accessibilityCheckDelay) { [weak self] in
            guard let self, self.keeper != nil else { return }
            self.checkPostEventAccess()
        }
    }
    /// What a read of the right found, on the main thread.
    private func applyPostEventAccess(_ can: Bool) {
        guard can != canPostEvents else { return }
        canPostEvents = can
        if can {
            logHealth(note: Self.postEventAccessBackLine)
        } else {
            logHealth(problem: Self.postEventAccessMissingLine)
            if isGliding {
                stop()
            }
        }
        NotificationCenter.default.post(name: Self.postEventAccessDidChangeNotification, object: self)
    }
    static let postEventAccessMissingLine = "ScrollPoster: macOS does not let Scrollio post events "
        + "(CGPreflightPostEventAccess is false): wheel events go through unsmoothed until it does "
        + "(System Settings › Privacy & Security › Accessibility)"
    static let postEventAccessBackLine = "ScrollPoster: macOS lets Scrollio post events again: smoothing again"

    /// The keeper's look, every `keeperInterval`. `now`: `monotonicNow()`.
    private func healthCheck(now: CFTimeInterval) {
        // At every look, also with the right there: one taken away while Scrollio runs
        // left every event taken and every frame dropped until the next wake or resume.
        checkPostEventAccess()
        os_unfair_lock_lock(&stateLock)
        let lastCallback = lastCallbackTime
        let lastActivity = lastActivityTime
        let scrollIsOpen = !sessionLog.isEmpty
        let silent = linkIsSilent
        os_unfair_lock_unlock(&stateLock)
        guard let validPoster = poster else {
            // No link could be made (the display is off): try again, less and less often.
            // Made, not started: the next wheel event's tryStart starts it.
            guard now >= missingLinkRetryAt else { return }
            recreateDisplayLink()
            if poster == nil {
                missingLinkRetryAt = now + missingLinkBackoff
                missingLinkBackoff = min(missingLinkBackoff * 2, Self.missingLinkBackoffLimit)
            } else {
                missingLinkBackoff = Self.keeperInterval
                missingLinkRetryAt = 0
            }
            return
        }
        guard validPoster.isRunning else {
            // A scroll that is open while its link does not run (a replaced link that could
            // not be started) gets no frame and never ends by itself.
            if scrollIsOpen {
                logHealth(problem: "ScrollPoster: the keeper found a scroll open while its display link does not run, ending the scroll")
                stop(reason: .keeper)
            }
            return
        }
        // The safety net: a link that runs on with nothing to do. Whatever state kept it
        // running (a scroll that could not end, a link that sends no frames), the app idles
        // at 0 % CPU again. Asked first: a stuck link nobody scrolls with is stopped, not
        // replaced by a running one every 5 s.
        if now - lastActivity > Self.idleLinkLimit {
            // (A link known to be silent had its line: `linkSendsFrames`.)
            if !silent {
                logHealth(problem: String(
                    format: "ScrollPoster: the keeper stopped a display link that ran for %.0f s with nothing posted and no wheel event",
                    now - lastActivity
                ))
            }
            stop(reason: .keeper)
            return
        }
        // A link known to be silent is replaced by the wheel events (`linkSendsFrames`).
        guard !silent else { return }
        // lastTime > 0 避免首次回调前误判
        if lastCallback > 0 && now - lastCallback > 2.0 {
            logHealth(problem: "ScrollPoster: the keeper found the display link stuck (no frame for over 2 s while running), recreating it")
            // A scroll that waits for this link's frames (a flick with no wheel event after
            // it to tell) is ended first: the new link glided its distance out 2 to 5 s after
            // the hand moved, all at once. (The new link then waits for the next wheel event.)
            if scrollIsOpen {
                stop(reason: .silentLink)
            }
            recreateDisplayLink()
        }
    }

    // MARK: 刷新率自纠 (见属性处说明)
    // 建立 link 后调用: 重置复查序列并安排第一次复查
    private func scheduleRateVerify() {
        rateVerifyAttemptsLeft = rateVerifyDelays.count
        armNextRateVerify()
    }
    private func armNextRateVerify() {
        rateVerifyTimer?.invalidate()
        guard rateVerifyAttemptsLeft > 0 else { rateVerifyTimer = nil; return }
        let delay = rateVerifyDelays[rateVerifyDelays.count - rateVerifyAttemptsLeft]
        rateVerifyTimer = CommonModesTimer.scheduled(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.verifyRateAndFixIfNeeded()
        }
    }
    // 复查: link 标称率明显低于显示器实际率 -> 重建追平 (幂等, 不受 recreateCooldown 限制)
    private func verifyRateAndFixIfNeeded() {
        rateVerifyAttemptsLeft -= 1
        guard let current = poster else { rateVerifyTimer = nil; return }
        let nominal = current.nominalHz
        // The link follows the display under the pointer (see followDisplayUnderPointer), so it
        // is compared with that display's rate; a slower display is then not "too slow".
        let followed = current.followedDisplayHz
        let maxHz = followed > 1 ? followed : maxActiveDisplayHz()
        guard nominal > 1, maxHz > 1, nominal < maxHz * rateVerifyRatio else {
            // 已追平显示器刷新率, 结束复查
            rateVerifyTimer = nil
            rateVerifyAttemptsLeft = 0
            return
        }
        AppSystemLog.note(String(format: "ScrollPoster: display link rate %.0f Hz below the display's %.0f Hz, recreating it", nominal, maxHz))
        // 保持原运行状态: 若正在滚动 (running) 则重建后重新启动
        let wasRunning = current.isRunning
        isVerifying = true
        let replaced = create()
        isVerifying = false
        // (When none could be made, the link in use stays, running if it ran.)
        if replaced, wasRunning, let refreshed = poster {
            refreshed.followDisplayUnderPointer()
            if refreshed.start() == kCVReturnSuccess {
                noteDisplayLinkStarted()
            }
        }
        // 自纠说明显示器仍在过渡: 清除冷却, 让后续 screenChange 能及时用最终配置重建
        lastRecreateAttempt = 0
        // 这次重建可能仍落在过渡态, 继续后续复查直到追平或用尽次数
        armNextRateVerify()
    }
}

// MARK: - 数据处理及发送
private extension ScrollPoster {
    func perform(_ plan: ScrollPhase.TransitionPlan, emitTargetImmediately: Bool) {
        for item in plan.queue {
            emitPhase(item)
        }
        if let target = plan.target {
            if emitTargetImmediately {
                emitPhase(target)
            } else {
                phases.apply(phase: target.0, autoAdvance: target.1)
            }
        }
    }

    /// Moves the phase machine on, as if a frame had gone out. None does: a frame of this path
    /// carries no phases, so one without distance would say nothing to an app, and as the
    /// first of a scroll it does harm. Where one scroll view lies in another (Finder's
    /// columns: each goes up and down in a view that goes sideways), macOS chooses the view
    /// that scrolls by the first event, and one that names no direction left the sideways
    /// scroll with a view that cannot do it (issue 25, seen on macOS 27.3). A mouse sends no
    /// such event either.
    func emitPhase(_ item: (Phase, Phase?)) {
        phases.apply(phase: item.0, autoAdvance: item.1)
        phases.didDeliverFrame()
    }

    // 处理滚动事件 (CVDisplayLink 线程)
    func processing(outputTime: CVTimeStamp) {
        os_unfair_lock_lock(&stateLock)
        let now = Self.monotonicNow()
        lastCallbackTime = now
        let silenceEnded = frameCameLocked()
        let request = displayLinkFrameLocked(frameInterval: frameIntervalLocked(outputTime), now: now)
        os_unfair_lock_unlock(&stateLock)
        if let request = request {
            scheduleStop(request)
        }
        if silenceEnded {
            scheduleSilenceEnd()
        }
    }

    /// One display frame. When the motion has ended it returns a request to end the session
    /// instead of ending it: the display link thread never calls `stop` itself.
    /// Caller holds stateLock.
    ///
    /// `stop` belongs to the main thread, where the wheel inputs arrive:
    /// - it reads `poster`, which the main thread replaces when it recreates the display link;
    /// - it asks ScrollUtils whether the target is Chrome, which updates a cache that the
    ///   scroll tap callback uses without a lock;
    /// - it resets the state. Called from here it had to give up stateLock first, and a wheel
    ///   tick that arrived in that gap was wiped by the reset although its event had already
    ///   been swallowed.
    ///
    /// At most one request is made per wheel input, however many frames run before the main
    /// thread has carried it out.
    func displayLinkFrameLocked(frameInterval: Double, now: CFTimeInterval) -> ScrollStopRequest? {
        guard processFrameLocked(frameInterval: frameInterval, now: now) else { return nil }
        guard requestedStopSequence != inputSequence else { return nil }
        requestedStopSequence = inputSequence
        return ScrollStopRequest(inputSequence: inputSequence)
    }

    func scheduleStop(_ request: ScrollStopRequest) {
        DispatchQueue.main.async { [weak self] in
            self?.performRequestedStop(request)
        }
    }

    /// 处理一帧, 返回本次滚动是否已结束。调用方须持有 stateLock。
    func processFrameLocked(frameInterval: Double, now: CFTimeInterval) -> Bool {
        if config.simTrackpadEnabled {
            guard !sessionLog.isEmpty else { return false }
            return gesture.frame(interval: frameInterval, now: now) { frame in
                guard postGesture(frame) else { return }
                if frame.scrollPhase == 1.0 {
                    sessionLog.touches += 1
                    gesturePlace = inputPlace
                }
                noteFrameLocked(distance: abs(frame.y) + abs(frame.x), now: now)
            }
        }
        var isOver = false
        // 插值并平滑 (按真实帧间隔)
        let filledValue = advanceMotionLocked(frameInterval: frameInterval)
        // 变换滚动结果，将滤波后的插值映射到当前姿态（考虑灵敏度、方向等因素）
        let shiftedValue = shift(with: filledValue)
        // 计算缓冲值与当前位置的剩余距离，用于判断滚动是否已收敛
        let residualY = buffer.y - current.y
        let residualX = buffer.x - current.x
        let residualMagnitude = max(residualY.magnitude, residualX.magnitude)
        // The dead zone, twice: as a distance left (the scroll has arrived) and as a speed in
        // pixels per 60 Hz frame (a frame is posted): a frame of a faster display carries less
        // distance at the same speed and is judged as the same motion. Both are the stored
        // dead zone up to Smooth's Duration; for a longer one see ScrollMotion.
        let deadZone = ScrollMotion.arrivalDeadZone(config.deadZone, transition: duration)
        let speedDeadZone = ScrollMotion.postingDeadZone(config.deadZone, transition: duration)
        let outputMagnitude = ScrollMotion.outputPerReferenceFrame(
            max(abs(shiftedValue.y), abs(shiftedValue.x)), frameInterval: frameInterval
        )
        // 检测是否已经超过手动输入的持续时间阈值，准备结束手动阶段
        if !manualInputEnded && lastManualEventTime > 0.0 && now - lastManualEventTime > manualContinuationThreshold {
            perform(phases.onManualInputEnded(), emitTargetImmediately: true)
            manualInputEnded = true
            if trackingEndScheduledTime == nil {
                trackingEndScheduledTime = now + trackingEndAdvance
            }
        }
        if manualInputEnded && residualMagnitude > deadZone {
            if !momentumActive {
                perform(phases.onMomentumStart(), emitTargetImmediately: false)
                momentumActive = true
            } else {
                perform(phases.onMomentumOngoing(), emitTargetImmediately: false)
            }
            momentumEndScheduledTime = nil
            trackingEndScheduledTime = nil
        } else if momentumActive && residualMagnitude <= deadZone {
            if momentumEndScheduledTime == nil {
                momentumEndScheduledTime = now + momentumEndDelay
            }
        } else {
            momentumEndScheduledTime = nil
            if momentumActive {
                momentumActive = false
            }
        }
        // 发送滚动结果 - 只有当输出值超过死区阈值时才发送
        if outputMagnitude > speedDeadZone || now <= slowFramesKeptUntil {
            // Whole pixels go out, the fraction waits for the next frame. A frame that comes
            // to no whole pixel yet (faster displays) posts nothing and keeps its distance.
            let pixels = pixelCarry.take(shiftedValue)
            if (pixels.y != 0.0 || pixels.x != 0.0) && post(pixels) {
                noteFrameLocked(distance: abs(pixels.y) + abs(pixels.x), now: now)
            }
        }

        let mayTurnOn = now <= fineWheelRestsAt
        if let scheduled = momentumEndScheduledTime, momentumActive {
            if now >= scheduled && !mayTurnOn {
                momentumEndScheduledTime = nil
                momentumActive = false
                isOver = true
            }
        }
        if !isOver && manualInputEnded && !momentumActive && residualMagnitude <= deadZone {
            let pendingStop = trackingEndScheduledTime != nil && now >= trackingEndScheduledTime!
            let outputSettled = outputMagnitude <= speedDeadZone
            if pendingStop && outputSettled && !mayTurnOn {
                trackingEndScheduledTime = nil
                isOver = true
            }
        } else {
            trackingEndScheduledTime = nil
        }
        return isOver
    }

    /// A frame that moved the page went out. Caller holds stateLock.
    private func noteFrameLocked(distance: Double, now: CFTimeInterval) {
        guard distance > 0 else { return }
        sessionLog.frames += 1
        sessionLog.postedDistance += distance
        sessionLog.largestFrame = max(sessionLog.largestFrame, distance)
        sessionLog.lastFrameAt = now
        lastActivityTime = now
    }

    /// 推进一帧: 插值 current -> buffer 并经滤波得到本帧输出。调用方须持有 stateLock。
    func advanceMotionLocked(frameInterval: Double) -> (y: Double, x: Double) {
        // 按真实帧间隔换算插值系数 (以 60Hz 为参考, 不同刷新率下滚动时长一致)
        let trans = ScrollMotion.transition(duration, frameInterval: frameInterval)
        // 计算插值
        let frame = (
            y: Interpolator.lerp(src: current.y, dest: buffer.y, trans: trans),
            x: Interpolator.lerp(src: current.x, dest: buffer.x, trans: trans)
        )
        // 更新滚动位置
        current = (
            y: current.y + frame.y,
            x: current.x + frame.x
        )
        // 平滑起步 (见 ScrollFilter)。权重随帧间隔与 Duration 而变, 滤波器因此多存或少存的距离
        // 按 trans 的比例补发, 不丢失也不突跳
        let weight = ScrollMotion.transition(ScrollMotion.filterWeight(forTransition: duration), frameInterval: frameInterval)
        return filter.fill(with: frame, weight: weight, catchUp: trans)
    }

    /// 本帧与上一帧显示时间的间隔 (秒); 新会话的第一帧使用显示器标称帧间隔。调用方须持有 stateLock。
    func frameIntervalLocked(_ outputTime: CVTimeStamp) -> Double {
        let hostTime = outputTime.hostTime
        defer { lastFrameHostTime = hostTime }
        if lastFrameHostTime != 0 && hostTime > lastFrameHostTime {
            return Double(hostTime - lastFrameHostTime) * ScrollEventClock.secondsPerTick
        }
        let periodValid = outputTime.flags & CVTimeStampFlags.videoRefreshPeriodValid.rawValue != 0
        if periodValid && outputTime.videoRefreshPeriod > 0 && outputTime.videoTimeScale > 0 {
            return Double(outputTime.videoRefreshPeriod) / Double(outputTime.videoTimeScale)
        }
        return ScrollMotion.referenceFrameInterval
    }

    /// 主线程读取当前 (全局 / 例外应用) 配置存入快照。调用方须持有 stateLock。
    func captureConfigSnapshotLocked() {
        config = configSnapshot(for: nil)
    }

    /// The settings of a scroll: the global ones or the app's own, and whether it goes out as
    /// the gestures of a trackpad. Main thread (Options, ScrollCore, ScrollUtils); needs no lock.
    private func configSnapshot(for event: CGEvent?, input: ScrollPosterInput? = nil) -> ConfigSnapshot {
        let switchOn = Self.trackpadStyleIsOn(application: ScrollCore.shared.application, global: Options.shared.scroll)
        // With the switch on only: a scroll that is mainly sideways carries no phases.
        let sideways = switchOn && (input.map {
            Self.isMainlySideways(y: $0.y, x: $0.x, sidewaysKey: sidewaysKeyIsDown,
                                  running: runningScrollHasPhases == nil ? nil : runningScrollIsSideways)
        } ?? false)
        // Neither is asked with the switch off: nothing of this runs for whom it is off.
        // (Where the wheel event's hardware record does not come off a frame, WebKit would
        // replace the glide it is sent by a short one of its own, in any app's web view.)
        let wanted = switchOn && !sideways
        let gestures = wanted && !(event.map { isLeftAWheel($0) } ?? false) && hardwareRecordComesOff()
        return ConfigSnapshot(
            simTrackpadEnabled: gestures,
            withheld: wanted && !gestures,
            sideways: sideways,
            deadZone: OPTIONS_SCROLL_DEFAULT.usableDeadZone(Options.shared.scroll.deadZone)
        )
    }

    func phaseValues(for phase: Phase) -> (scroll: Double, momentum: Double)? {
        guard let scrollValue = PhaseValueMapping[phase]?[.Scroll],
              let momentumValue = PhaseValueMapping[phase]?[.Momentum] else {
            return nil
        }
        return (scroll: scrollValue, momentum: momentumValue)
    }

    /// 组装并发送一帧。没有可用事件时返回 false (未发送)。
    /// A frame of the scroll without gestures. `phaseOverride`: for the "ended" Chrome gets at
    /// a stop; every other frame leaves the phase fields of the copied wheel event alone.
    @discardableResult
    func post(_ v: (y: Double, x: Double), phaseOverride: (scroll: Double, momentum: Double)? = nil, using preparedSnapshot: ScrollDispatchContext.PostingSnapshot? = nil) -> Bool {
        let frame = ScrollOutgoingFrame(y: v.y, x: v.x, scrollPhase: phaseOverride?.scroll, momentumPhase: phaseOverride?.momentum)
        guard send(frame, using: preparedSnapshot) else { return false }
        phases.didDeliverFrame()
        return true
    }

    /// An event of a gesture (`TrackpadGesture`), whole as it goes out. Caller holds stateLock.
    @discardableResult
    func postGesture(_ frame: ScrollOutgoingFrame) -> Bool {
        return send(frame, using: nil)
    }

    private func send(_ frame: ScrollOutgoingFrame, using preparedSnapshot: ScrollDispatchContext.PostingSnapshot?) -> Bool {
#if DEBUG
        if let recorder = frameRecorderForTests {
            recorder(frame)
            targetRecorderForTests?(frame, dispatchContext.targetPID ?? 0)
            return true
        }
#endif
        guard var snapshot = preparedSnapshot ?? dispatchContext.preparePostingSnapshot() else {
            return false
        }
        frame.write(to: snapshot.event)
        if frame.isTrackpadStyle {
            // The copy still carries the wheel's record: its time and "one notch". WebKit
            // makes a glide of its own from the record on "momentum began" and drops the
            // glide it is sent; nobody else reads it (`ScrollHardwareRecord`).
            ScrollHardwareRecord.remove(from: snapshot.event)
        }
        snapshot.opensOrClosesGesture = frame.opensOrClosesGesture
        ScrollUtils.shared.markSyntheticSmoothEvent(snapshot.event)
        // 通过 CGEventPostToPid 直投目标进程:
        // 不依赖 proxy (消除崩溃), 不经过 tap 链重新路由 (动量不跟随光标)
        // ref: @shichangone MR: https://github.com/Caldis/Mos/pull/523, issue #868
        dispatchContext.enqueue(snapshot)
        queuedFrames &+= 1
        return true
    }
}

// MARK: - 显示器刷新率查询 (刷新率自纠使用)
private extension ScrollPoster {
    /// 当前活跃显示器里最高刷新率 (Hz); 取不到返回 -1
    func maxActiveDisplayHz() -> Double {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return -1 }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return -1 }
        var mx = -1.0
        for id in ids.prefix(Int(count)) {
            if let hz = CGDisplayCopyDisplayMode(id)?.refreshRate, hz > mx { mx = hz }
        }
        return mx
    }
}
