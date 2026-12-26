//
//  ScrollCore.swift
//  Mos
//  滚动事件截取与插值计算核心类
//  Created by Caldis on 2017/1/14.
//  Copyright © 2017年 Caldis. All rights reserved.
//

import Cocoa

class ScrollCore: ScrollActionPort {

    // 单例
    static let shared = ScrollCore()
    init() {}
    
    // 执行状态
    var isActive = false
    // 热键数据
    var dashScroll = false
    /// "Scroll slower" is held (its key, or its action on a button).
    var slowScroll = false
    /// What a scroll's distance is multiplied by: 5 with "Scroll faster" held, a fifth with
    /// "Scroll slower", 1 with neither or both (`amplification(faster:slower:)`). Worked
    /// out when a key goes down or up, never per wheel event.
    var dashAmplification = 1.0
    var toggleScroll = false {
        didSet { ScrollPoster.shared.updateShifting(enable: toggleScroll) }
    }
    var blockSmooth = false
    /// "Zoom" is held (its key, or its action on a button): the main wheel pinches.
    var zoomScroll = false
    /// When the last wheel event of a turn that zoomed came (`takesForZoom`); nil: no such
    /// turn, or it is over. Main thread.
    private var zoomTurnAt: CFTimeInterval?
    /// The clock of `zoomTurnAt`. A test sets its own.
    var zoomClock: () -> CFTimeInterval = { ScrollPoster.monotonicNow() }
    /// The presses of mice left to macOS that the scroll keys tap let through.
    var gatePassedPresses = MouseGatePassedPresses()
    // 热键的按下状态跟踪
    // Which of the five is held: by a key or button that is down (`judgeHoldKeys`), or by a
    // Logitech button (`handleScrollHotkey`).
    var dashKeyHeld = false
    var slowKeyHeld = false
    var toggleKeyHeld = false
    var zoomKeyHeld = false
    var blockKeyHeld = false
    /// The keys and buttons of "While you hold a key" that are down, the Scrolling pane's and
    /// those of every app with its own, as the hold-key tap saw their presses. One that the
    /// app scrolled in last does not use is kept as well: the app the wheel turns over next
    /// may (`judgeHoldKeys`). A change forgets the flags at which the keys were found down
    /// (`keysFoundDown`). Main thread.
    private var pressedHoldKeys: [PressedHoldKey] = [] {
        didSet {
            pressedModifiers = pressedHoldKeys.reduce(0) { $0 | $1.modifier.rawValue }
            keysFoundDown = nil
        }
    }
    /// The flags of the modifier keys among them that the wheel watches.
    private var pressedModifiers: UInt64 = 0
    private var dashActionCount = 0
    private var slowActionCount = 0
    private var toggleActionCount = 0
    private var zoomActionCount = 0
    private var blockActionCount = 0
    /// Who moves the page when the trackpad and the wheel overlap. Main thread (scroll tap).
    var handover = ScrollHandover()
    /// The sideways wheel's functions and its log line. Main thread (scroll tap, main queue).
    var thumbWheelEngine = ThumbWheelEngine()
    /// Puts the counts of a wheel in its high-resolution mode together (`FineWheel`). Main
    /// thread. Untouched while no mouse is in the mode.
    var fineWheel = FineWheelReader()
#if DEBUG
    /// Tests: receives what a smoothed wheel event would give the poster, instead of the
    /// poster (nothing glides, nothing is posted).
    static var posterInputObserverForTests: ((ScrollPosterInput) -> Void)?
#endif
    // 例外应用数据
    var application: Application?
    /// The app whose settings said what the keys that are down hold (`judgeHoldKeys`).
    var currentApplication: Application? // 用于区分按下热键及抬起时的作用目标
    // 拦截层
    var scrollEventInterceptor: Interceptor?
    var hotkeyEventInterceptor: Interceptor?
    var mouseEventInterceptor: Interceptor?
    /// Creates one of the three event taps. Tests replace it to make a tap fail.
    var makeInterceptor: (CGEventMask, @escaping CGEventTapCallBack, CGEventTapOptions) throws -> Interceptor = { mask, callback, options in
        try Interceptor(
            event: mask,
            handleBy: callback,
            listenOn: .cgAnnotatedSessionEventTap,
            placeAt: .tailAppendEventTap,
            for: options
        )
    }
    // 拦截掩码
    let scrollEventMask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
    let hotkeyEventMask: CGEventMask = {
        let flagsChanged = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        let keyDown = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let keyUp = CGEventMask(1 << CGEventType.keyUp.rawValue)
        let otherMouseDown = CGEventMask(1 << CGEventType.otherMouseDown.rawValue)
        let otherMouseUp = CGEventMask(1 << CGEventType.otherMouseUp.rawValue)
        return flagsChanged | keyDown | keyUp | otherMouseDown | otherMouseUp
    }()
    let mouseLeftEventMask = CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
    
    // MARK: - 滚动事件处理
    let scrollEventCallBack: CGEventTapCallBack = { (proxy, type, event, refcon) in
        _ = refcon
        // Tap 被系统禁用或重启边界时，强制清理 poster 上下文并失效历史异步帧
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            EventTapDisableLog.note(.scroll, type)
            // After a timeout the tap is restarted from here: it goes on again half a second
            // later (`Interceptor.restart`), not at the keeper's next look up to 5 s later.
            // Until it is on the wheel goes by raw (and the other way round with "reverse"
            // on). The restart ends the scroll session itself (onRestart), so it is not ended
            // here as well.
            let restarted = type == .tapDisabledByTimeout
                && (ScrollCore.shared.scrollEventInterceptor?.restartUnlessThrottled() ?? false)
            if !restarted {
                ScrollPoster.shared.stop(reason: .tapRestarted)
            }
            return Unmanaged.passUnretained(event)
        }
        if type != .scrollWheel {
            return Unmanaged.passUnretained(event)
        }
        // 跳过 Mos 自己合成的平滑事件，避免重复进入平滑管线
        if ScrollUtils.shared.isSyntheticSmoothEvent(event) {
#if DEBUG
            ScrollPoster.shared.recordSkippedSyntheticEvent()
#endif
            return Unmanaged.passUnretained(event)
        }
        // A mouse left to macOS (Mouse › Mice): its wheel scrolls the way macOS does, not
        // smoothed, not reversed, and no scroll action takes it. A turn of it still ends a
        // glide of Drag to Scroll and Auto Scroll, as every wheel's does (below).
        if MouseEventGate.isLeftToMacOS(event) {
            ScrollSystemLog.notePassthrough(.mouseLeftToMacOS)
            if PointerScrollController.isActive,
               event.getDoubleValueField(.scrollWheelEventMomentumPhase) == 0,
               event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) != 0
                || event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2) != 0 {
                PointerScrollController.shared.scrolled()
            }
            return Unmanaged.passUnretained(event)
        }
        // A wheel in its high-resolution mode ("High-resolution wheel" in Mouse): the deltas of
        // its events take every count for a whole click, so the counts are read instead. One
        // comparison while no mouse is in the mode.
        var fineTurn: FineWheelTurn?
        var fineTurnIsAcrossAxis2 = false
        if let multiplier = MouseEventGate.fineMultiplier(event) {
            switch ScrollCore.shared.fineWheel.read(event, multiplier: multiplier) {
            case .notTheWheel:
                break
            case .held:
                // A count of a wheel at rest, or against its turn: the page does not move, no
                // glide ends and no held key counts as used. What another wheel of the mouse
                // turned in the same event goes on without it.
                let rest = ScrollEvent(with: event)
                guard rest.Y.usableValue != 0.0 && rest.X.usableValue != 0.0 else { return nil }
                ScrollEvent.clearY(rest)
            case .turned(let turn, let acrossAxis2):
                fineTurn = turn
                fineTurnIsAcrossAxis2 = acrossAxis2
            }
        }
        // 滚动事件
        let scrollEvent = ScrollEvent(with: event)
        if let fineTurn = fineTurn {
            // In clicks, a part of one as a rule; made a distance where the axis is smoothed.
            if fineTurnIsAcrossAxis2 {
                scrollEvent.X.valid = true
                scrollEvent.X.usableValue = fineTurn.clicks
            } else {
                scrollEvent.Y.valid = true
                scrollEvent.Y.usableValue = fineTurn.clicks
            }
        }
        var hasVerticalDelta = scrollEvent.Y.valid && scrollEvent.Y.usableValue != 0.0
        let hasHorizontalDelta = scrollEvent.X.valid && scrollEvent.X.usableValue != 0.0
        if hasVerticalDelta || hasHorizontalDelta {
            // 只有真实滚动才会取消 tap replay, 同时触发丢失 mouseUp 的轻量兜底释放。
            InputProcessor.shared.markScrollActionSessionsUsedForScroll()
            InputProcessor.shared.releaseScrollActionMouseSessionsIfPhysicalButtonsAreUp()
            // A turn of the wheel, or a finger on the trackpad (not a trackpad's own glide),
            // ends a glide of Drag to Scroll and Auto Scroll. One comparison with nil while
            // neither was ever used.
            if PointerScrollController.isActive,
               event.getDoubleValueField(.scrollWheelEventMomentumPhase) == 0 {
                PointerScrollController.shared.scrolled()
            }
        }
        // 不处理触控板
        // 无法区分黑苹果, 因为黑苹果的触控板驱动直接模拟鼠标输入
        // 无法区分 Magic Mouse, 因为其滚动特征与内置的 Trackpad 一致
        // (A turn read from its counts is a mouse's: the event's sender said so.)
        if fineTurn == nil, scrollEvent.isTrackpad() {
            // Trackpad and wheel together (ScrollHandover): a finger that begins to scroll
            // stops the wheel's glide; the rest of a trackpad glide the wheel took over is dropped.
            let scrollPhase = event.getDoubleValueField(.scrollWheelEventScrollPhase)
            if ScrollHandover.fingerTakesOver(scrollPhase: scrollPhase) {
                PinchZoomController.existing?.end(.fingerOnTrackpad)
            }
            if ScrollCore.stopWheelGlide(forTrackpadScrollPhase: scrollPhase) {
                ScrollSystemLog.noteFingerTookOverWheelGlide()
            }
            switch ScrollCore.shared.handover.trackpadEvent(
                scrollPhase: scrollPhase,
                momentumPhase: event.getDoubleValueField(.scrollWheelEventMomentumPhase),
                hasDelta: hasVerticalDelta || hasHorizontalDelta
            ) {
            case .swallow:
                return nil
            case .letThroughEndingTakeover(let dropped):
                ScrollSystemLog.noteWheelTookOverGlide(droppedMomentumEvents: dropped)
            case .letThrough:
                break
            }
            if ScrollHandover.carriesTheWheelsDelta(
                momentumPhase: event.getDoubleValueField(.scrollWheelEventMomentumPhase),
                isContinuous: event.getDoubleValueField(.scrollWheelEventIsContinuous),
                hasDelta: hasVerticalDelta || hasHorizontalDelta
            ) {
                // The glide's "ended" that comes with a wheel event: the app gets it to close
                // the glide, without the wheel's delta (that arrives with the wheel event).
                ScrollEvent.clearY(scrollEvent)
                ScrollEvent.clearX(scrollEvent)
                return Unmanaged.passUnretained(event)
            }
            if hasVerticalDelta || hasHorizontalDelta { ScrollSystemLog.notePassthrough(.trackpad) }
            return Unmanaged.passUnretained(event)
        }
        // 当事件来自远程桌面，且其发送的事件 isContinuous=1.0，此时跳过本地平滑
        let remoteSmoothed = ScrollUtils.shared.isRemoteSmoothedEvent(event)
        // The sideways wheel (the thumb wheel of an MX Master, or a wheel that tilts) has its
        // own settings. The tap's run loop source is on the main run loop (in the common modes,
        // so this also runs while a menu is open): Options are read here, on the main thread,
        // as everywhere in this callback; one copy of a small struct, nothing allocated.
        var thumbWheel = Options.shared.thumbWheel
        let sideways = ScrollCore.isSidewaysWheelEvent(
            hasVerticalDelta: hasVerticalDelta,
            hasHorizontalDelta: hasHorizontalDelta,
            remoteSmoothed: remoteSmoothed,
            shiftDown: event.flags.contains(.maskShift) || fineTurnIsAcrossAxis2
        )
        // Its X deltas as they arrived, before any direction rule, and its own time (for the
        // stepper and the log).
        let thumbWheelEvent = sideways
            ? ThumbWheelEvent(
                axis: scrollEvent.X,
                isContinuous: event.getDoubleValueField(.scrollWheelEventIsContinuous) != 0,
                timestamp: event.timestamp
            )
            : nil
        // The function, the speeds, the reverses and the follow switch are its turn's: what the app in front at the
        // turn's first event has of its own, else the general ones (`thumbWheel.speed` is
        // then the speed of the function the turn runs); kept until the wheel
        // rests (a comparison per event, a look at the list per turn:
        // `ThumbWheelEngine.settings(for:general:)`).
        if let thumbWheelEvent = thumbWheelEvent {
            thumbWheel = ScrollCore.shared.thumbWheelEngine.settings(for: thumbWheelEvent, general: thumbWheel)
        }
        // A turn that runs a function (zoom, tabs, ...) is swallowed further down: it is not
        // smoothed and never reaches an app, whatever "Smooth scrolling", an app's rule, the
        // allowlist or Launchpad say.
        let runsThumbWheelFunction = sideways && thumbWheel.function != .scroll
        // A wheel event takes over a trackpad glide that still runs, whether it is smoothed or
        // not: let through raw, it would still move the page against the glide. A turn of the
        // thumb wheel that runs a function moves no page: the glide goes on.
        if (hasVerticalDelta || hasHorizontalDelta) && !runsThumbWheelFunction {
            ScrollCore.shared.handover.wheelEvent()
        }
        if remoteSmoothed {
            ScrollSystemLog.notePassthrough(.remoteSmoothed)
            return Unmanaged.passUnretained(event)
        }
        // A hold key whose modifier this event does not carry, and whose key the keyboard
        // says is up, is up: its release was lost. Before the keys are read below.
        ScrollCore.shared.releaseModifierHoldKeys(notCarriedBy: event)
        // 当鼠标输入, 根据需要执行翻转方向/平滑滚动
        // 获取事件目标
        let targetRunningApplication = ScrollUtils.shared.getRunningApplication(from: event)
        // 获取列表中应用程序的列外设置信息
        ScrollCore.shared.application = ScrollUtils.shared.getTargetApplication(from: targetRunningApplication)
        // A key that is down holds what it does in this app: its own keys, or the Scrolling
        // pane's. Two comparisons while a key is down, one while none is.
        if !ScrollCore.shared.pressedHoldKeys.isEmpty,
           ScrollCore.shared.application !== ScrollCore.shared.currentApplication {
            ScrollCore.shared.judgeHoldKeys()
        }
        // The Zoom key: the main wheel pinches instead of scrolling, whatever smoothing, the
        // reverse and the other keys say. The thumb wheel keeps its own function. Two
        // comparisons per wheel event while nothing zooms. (A wheel in its high-resolution mode
        // zooms by parts of a click: its deltas take every count for a whole one.)
        if ScrollCore.shared.zoomScroll || ScrollCore.shared.zoomTurnAt != nil,
           !sideways, hasVerticalDelta || hasHorizontalDelta,
           ScrollCore.shared.takesForZoom(event, fineClicks: fineTurn?.clicks) {
            return nil
        }
        // 平滑/翻转
        var enableSmooth = false,
            enableSmoothVertical = false,
            enableSmoothHorizontal = false,
            enableReverseVertical = false,
            enableReverseHorizontal = false
        var step = Options.shared.scroll.step,
            speed = Options.shared.scroll.speed,
            duration = Options.shared.scroll.durationTransition
        if let targetApplication = ScrollCore.shared.application {
            enableSmooth = targetApplication.isSmooth(ScrollCore.shared.blockSmooth)
            enableSmoothVertical = targetApplication.isSmoothVertical(ScrollCore.shared.blockSmooth)
            enableSmoothHorizontal = targetApplication.isSmoothHorizontal(ScrollCore.shared.blockSmooth)
            enableReverseVertical = targetApplication.isReverseVertical()
            enableReverseHorizontal = targetApplication.isReverseHorizontal()
            step = targetApplication.getStep()
            speed = targetApplication.getSpeed()
            duration = targetApplication.getDuration()
        } else if !Options.shared.application.allowlist {
            enableSmooth = Options.shared.scroll.smooth && !ScrollCore.shared.blockSmooth
            enableSmoothVertical = enableSmooth && Options.shared.scroll.smoothVertical
            enableSmoothHorizontal = enableSmooth && Options.shared.scroll.smoothHorizontal
            let allowReverse = Options.shared.scroll.reverse
            enableReverseVertical = allowReverse && Options.shared.scroll.reverseVertical
            enableReverseHorizontal = allowReverse && Options.shared.scroll.reverseHorizontal
        }
        // Launchpad 激活则强制屏蔽平滑
        if ScrollUtils.shared.getLaunchpadActivity(withRunningApplication: targetRunningApplication) {
            enableSmooth = false
            enableSmoothVertical = false
            enableSmoothHorizontal = false
        }
        // Parts of a click are for the smoothed page only. Everything else is tuned to whole
        // clicks and gets them, put together from the counts, as an ordinary wheel sends them:
        // Trackpad-style scrolling, Shift and the wheel, and what is not smoothed.
        if let turn = fineTurn, !ScrollCore.staysFine(
            acrossAxis2: fineTurnIsAcrossAxis2,
            smoothed: enableSmooth
                && (ScrollCore.shared.toggleScroll && !hasHorizontalDelta ? enableSmoothHorizontal : enableSmoothVertical),
            trackpadStyle: ScrollHardwareRecord.isTriedHere
                && ScrollPoster.trackpadStyleIsOn(application: ScrollCore.shared.application, global: Options.shared.scroll)
        ) {
            if !ScrollEvent.writeWholeClicks(turn, to: scrollEvent, acrossAxis2: fineTurnIsAcrossAxis2) {
                // No click is complete. (Another wheel's delta in the same event goes on.)
                guard !fineTurnIsAcrossAxis2, hasHorizontalDelta else { return nil }
                ScrollEvent.clearY(scrollEvent)
                hasVerticalDelta = false
            }
            fineTurn = nil
        }
        let willShiftVerticalToHorizontal = ScrollCore.shared.toggleScroll && hasVerticalDelta && !hasHorizontalDelta
        let verticalReversePreference = willShiftVerticalToHorizontal ? enableReverseHorizontal : enableReverseVertical
        // The event itself, when it goes on unsmoothed (smoothing off, a silent display link),
        // stays vertical unless it carries Shift: `reversesRawVertical`. With "Scroll
        // sideways" on another key it took the horizontal rule, against the user's setting.
        let rawVerticalReverse = ScrollCore.reversesRawVertical(
            shiftsToSideways: willShiftVerticalToHorizontal, carriesShift: event.flags.contains(.maskShift),
            reverseVertical: enableReverseVertical, reverseHorizontal: enableReverseHorizontal
        )
        if hasVerticalDelta && rawVerticalReverse {
            ScrollEvent.reverseY(scrollEvent)
        }
        if hasVerticalDelta && rawVerticalReverse != verticalReversePreference {
            // The distance the poster smooths: by the rule of the axis it scrolls on.
            scrollEvent.Y.usableValue = -scrollEvent.Y.usableValue
        }
        // While the sideways wheel scrolls, its "Reverse direction" turns it around once more,
        // after "Reverse wheel direction" with "Reverse sideways scrolling too" (global or the
        // app's: the horizontal flag): X is turned around once or not at all. (Two
        // `reverseX` would not undo each other: each writes the negated original.)
        let flipsHorizontal = ScrollCore.flipsHorizontal(
            reverseRule: enableReverseHorizontal,
            swapsSideways: sideways && thumbWheel.swapsDirection
        )
        if hasHorizontalDelta && flipsHorizontal {
            ScrollEvent.reverseX(scrollEvent)
        }
        if let thumbWheelEvent = thumbWheelEvent {
            // A function's direction is the turn itself, turned around only by the function's
            // own "Reverse direction": "Reverse wheel direction" (global or the app's) and the
            // allowlist depend on the app under the pointer, and the volume or the desktop
            // must not.
            ScrollCore.shared.thumbWheelEngine.handle(
                thumbWheelEvent, settings: thumbWheel,
                flipped: runsThumbWheelFunction ? thumbWheel.swapsDirection : flipsHorizontal
            )
            if runsThumbWheelFunction {
                // Swallowed: the steps run on the main queue. No glide starts or changes, and
                // the hand-over above left a trackpad glide alone.
                return nil
            }
        }

        let verticalPreference = willShiftVerticalToHorizontal ? enableSmoothHorizontal : enableSmoothVertical
        var shouldSmoothVertical = hasVerticalDelta && verticalPreference
        var shouldSmoothHorizontal = hasHorizontalDelta && enableSmoothHorizontal

        if !enableSmooth {
            shouldSmoothVertical = false
            shouldSmoothHorizontal = false
        }

        var smoothedY = 0.0
        var smoothedX = 0.0

        if shouldSmoothVertical {
            if let turn = fineTurn {
                // The same distance a click, shared out over its counts.
                scrollEvent.Y.usableValue *= turn.distancePerClick(step: step)
            } else if scrollEvent.Y.usableValue.magnitude < step {
                ScrollEvent.normalizeY(scrollEvent, step)
            }
            smoothedY = scrollEvent.Y.usableValue
        }
        if shouldSmoothHorizontal {
            if scrollEvent.X.usableValue.magnitude < step {
                ScrollEvent.normalizeX(scrollEvent, step)
            }
            smoothedX = scrollEvent.X.usableValue
        }

        let needVerticalPassthrough = hasVerticalDelta && !shouldSmoothVertical
        let needHorizontalPassthrough = hasHorizontalDelta && !shouldSmoothHorizontal
        let needsPassthrough = needVerticalPassthrough || needHorizontalPassthrough
        let shouldSmoothAny = (smoothedY != 0.0) || (smoothedX != 0.0)

        // Whether the poster took the event: it then posts the smoothed axes itself. When it
        // could not (`notTaken` says why), the event goes on as it came, with those axes.
        var taken = false
        var notTaken = ScrollSystemLog.PassthroughReason.noDisplayLink
        if shouldSmoothAny {
            // 每个事件的距离: max(step, |point delta|) × 速度 × 冲刺倍率; 一格为 step × 速度 × 冲刺倍率
            // The sideways wheel scrolls at its own speed on top (1 at the default: the same).
            let input = ScrollCore.posterInput(
                smoothedY: smoothedY, smoothedX: smoothedX, step: step, speed: speed,
                dash: ScrollCore.shared.dashAmplification,
                sidewaysSpeed: sideways ? thumbWheel.speed : 1.0,
                duration: duration, fine: fineTurn
            )
            if !input.isUsable {
                notTaken = .unusableSettings
            } else {
#if DEBUG
                if let observe = ScrollCore.posterInputObserverForTests {
                    observe(input)
                    taken = true
                } else {
                    taken = ScrollPoster.shared.smooth(event: event, input: input)
                }
#else
                taken = ScrollPoster.shared.smooth(event: event, input: input)
#endif
                if !taken {
                    notTaken = ScrollPoster.shared.notTakenReason
                }
            }
        }
        if let turn = fineTurn, shouldSmoothVertical, !taken {
            // The event goes on by itself after all: with whole clicks, never with the deltas
            // it came with. (Its own direction, as for every event that goes on.)
            if !ScrollEvent.writeWholeClicks(turn, to: scrollEvent, acrossAxis2: false, reversed: rawVerticalReverse) {
                guard hasHorizontalDelta else { return nil }
                ScrollEvent.clearY(scrollEvent)
            }
        }

        if needsPassthrough {
            // Reached whenever an axis with a delta is not smoothed: smoothing off for the
            // whole event, or on but not for that axis. The detail is only built for a line
            // that is written (at most one per reason every few seconds).
            ScrollSystemLog.notePassthrough(ScrollCore.passthroughReason(smoothingEnabled: enableSmooth)) {
                ScrollCore.passthroughDetail(
                    smoothingEnabled: enableSmooth,
                    smoothedVertical: shouldSmoothVertical,
                    smoothedHorizontal: shouldSmoothHorizontal,
                    appRule: ScrollCore.shared.application != nil
                )
            }
            // An axis the poster took leaves the event; one it could not take stays in it
            // (cleared all the same, its distance was lost).
            if shouldSmoothVertical && taken {
                ScrollEvent.clearY(scrollEvent)
            }
            if shouldSmoothHorizontal && taken {
                ScrollEvent.clearX(scrollEvent)
            }
            if shouldSmoothAny && !taken {
                ScrollSystemLog.notePassthrough(notTaken)
            }
            return Unmanaged.passUnretained(event)
        }

        if shouldSmoothAny {
            if taken {
                return nil
            } else {
                ScrollSystemLog.notePassthrough(notTaken)
                return Unmanaged.passUnretained(event)
            }
        } else {
            // No delta on either axis: nothing to smooth and nothing to report.
            return Unmanaged.passUnretained(event)
        }
    }

    // MARK: - The sideways wheel (pure)

    /// Whether a wheel event is a sideways wheel event, the only kind the thumb wheel's
    /// settings (`Options.thumbWheel`) apply to: it moves sideways only (a horizontal delta, no
    /// vertical one), it was not smoothed by a remote desktop client, and Shift is not held
    /// (with Shift, macOS and some drivers, Logitech's among them, send the main wheel's turns
    /// as sideways-only events). An event with both deltas is not one. Scrollio's own "scroll
    /// sideways" key needs no rule: the main wheel's events are still vertical at the tap.
    /// Trackpad events and Scrollio's own are let through before this is asked.
    static func isSidewaysWheelEvent(hasVerticalDelta: Bool, hasHorizontalDelta: Bool, remoteSmoothed: Bool, shiftDown: Bool) -> Bool {
        return hasHorizontalDelta && !hasVerticalDelta && !remoteSmoothed && !shiftDown
    }

    /// Whether the turn of a wheel in its high-resolution mode moves the page by parts of a
    /// click: only where the page is smoothed without gestures. The gestures of "Trackpad-style
    /// scrolling" are made from the time between clicks; an event that goes on by itself, and
    /// the sideways events macOS makes of the main wheel while Shift is held, are an app's or
    /// the thumb wheel's to read, in whole clicks.
    static func staysFine(acrossAxis2: Bool, smoothed: Bool, trackpadStyle: Bool) -> Bool {
        return smoothed && !acrossAxis2 && !trackpadStyle
    }

    /// Whether X of a scrolling event is turned around: by "Reverse wheel direction" with
    /// "Reverse sideways scrolling too" (global or the app's: `reverseRule` is the main flag
    /// and the horizontal one), or by the thumb wheel's "Reverse direction" of Scroll
    /// Sideways for a sideways event; both together cancel out. (A function's direction uses
    /// its own "Reverse direction" only.)
    static func flipsHorizontal(reverseRule: Bool, swapsSideways: Bool) -> Bool {
        return reverseRule != swapsSideways
    }

    /// Whether the vertical delta the event itself carries (what goes on when the poster
    /// does not take it) is turned around. While "Scroll sideways" holds, only the poster
    /// turns the wheel sideways; macOS does it for an event that carries Shift. So the
    /// event takes the horizontal rule with Shift, and the vertical rule otherwise.
    static func reversesRawVertical(shiftsToSideways: Bool, carriesShift: Bool, reverseVertical: Bool, reverseHorizontal: Bool) -> Bool {
        return shiftsToSideways && carriesShift ? reverseHorizontal : reverseVertical
    }

    /// What the poster gets for one smoothed wheel event: each axis's distance (max(Step,
    /// |delta|), done before) × Speed × dash, and for a sideways event × the thumb wheel's own
    /// speed as well; the notch the same way. With `sidewaysSpeed` 1 it is exactly what it was
    /// before the thumb wheel had a speed (× 1 changes no Double).
    /// `fine`: the turn of a wheel in its high-resolution mode that `smoothedY` is part of. Its
    /// speed goes along: the poster cannot measure it from the last three events, which are a
    /// fifth of a click together.
    static func posterInput(smoothedY: Double, smoothedX: Double, step: Double, speed: Double, dash: Double, sidewaysSpeed: Double, duration: Double, fine: FineWheelTurn? = nil) -> ScrollPosterInput {
        let gain = speed * dash * sidewaysSpeed
        var input = ScrollPosterInput(y: smoothedY * gain, x: smoothedX * gain, notch: step * gain, duration: duration)
        if let fine = fine {
            input.wheelSpeed = abs(fine.pace * fine.distancePerClick(step: step) * gain)
            input.fineClicks = fine.clicks.magnitude
        }
        return input
    }

    /// Why an event with an unsmoothed axis is let through.
    static func passthroughReason(smoothingEnabled: Bool) -> ScrollSystemLog.PassthroughReason {
        return smoothingEnabled ? .axisNotSmoothed : .smoothingOff
    }

    /// The settings behind a passthrough, for the log line only.
    static func passthroughDetail(smoothingEnabled: Bool, smoothedVertical: Bool, smoothedHorizontal: Bool, appRule: Bool) -> String {
        guard smoothingEnabled else {
            return "smooth \(Options.shared.scroll.smooth), paused by key \(ScrollCore.shared.blockSmooth), app rule \(appRule), allowlist \(Options.shared.application.allowlist)"
        }
        return "vertical smoothed \(smoothedVertical), horizontal smoothed \(smoothedHorizontal), Shift to horizontal \(ScrollCore.shared.toggleScroll)"
    }
    
    // MARK: - HID++ 滚动热键处理

    /// 跟踪当前由哪个 HID++ 按键码激活了热键状态
    /// key-up 时按 code 清除, 不依赖当前 app 的热键配置, 避免跨应用释放时状态卡死
    private var hidDashHeldCode: UInt16?
    private var hidSlowHeldCode: UInt16?
    private var hidToggleHeldCode: UInt16?
    private var hidZoomHeldCode: UInt16?
    private var hidBlockHeldCode: UInt16?

    /// A Logitech button whose press `handleScrollHotkey` took as a key of While you hold a
    /// key, and that is still down. Main thread.
    func holdsScrollKey(code: UInt16) -> Bool {
        return hidDashHeldCode == code || hidSlowHeldCode == code || hidToggleHeldCode == code
            || hidZoomHeldCode == code || hidBlockHeldCode == code
    }

    func handleScrollAction(role: ScrollRole, isDown: Bool) {
        assertMainThread()
        switch role {
        case .dash:
            dashActionCount = updatedActionCount(dashActionCount, isDown: isDown)
            refreshDashState()
        case .slow:
            slowActionCount = updatedActionCount(slowActionCount, isDown: isDown)
            refreshDashState()
        case .toggle:
            toggleActionCount = updatedActionCount(toggleActionCount, isDown: isDown)
            refreshToggleState()
        case .zoom:
            zoomActionCount = updatedActionCount(zoomActionCount, isDown: isDown)
            refreshZoomState()
        case .block:
            blockActionCount = updatedActionCount(blockActionCount, isDown: isDown)
            refreshBlockState()
        }
    }

    private func updatedActionCount(_ count: Int, isDown: Bool) -> Int {
        if isDown {
            return count + 1
        }
        return max(0, count - 1)
    }

    /// "Scroll faster" and "Scroll slower" share one factor: both are settled here.
    private func refreshDashState() {
        dashScroll = dashKeyHeld || dashActionCount > 0
        slowScroll = slowKeyHeld || slowActionCount > 0
        dashAmplification = ScrollCore.amplification(faster: dashScroll, slower: slowScroll)
    }

    /// The factor of a scroll's distance (and so of its least distance, one "Smallest step"):
    /// 5 while "Scroll faster" is held, a fifth while "Scroll slower" is, and the plain 1
    /// with neither or with both, which cancel.
    static func amplification(faster: Bool, slower: Bool) -> Double {
        if faster == slower { return 1.0 }
        return faster ? 5.0 : 0.2
    }

    private func refreshToggleState() {
        toggleScroll = toggleKeyHeld || toggleActionCount > 0
    }

    private func refreshZoomState() {
        zoomScroll = zoomKeyHeld || zoomActionCount > 0
    }

    private func refreshBlockState() {
        blockSmooth = blockKeyHeld || blockActionCount > 0
    }

    // MARK: - The Zoom key

    /// A turn of the main wheel while "Zoom" is held, or the rest of one: true when the
    /// event goes nowhere. It becomes a pinch (`PinchZoomController`) where Scrollio changes
    /// the scrolling (`zoomActs`). Once the key is up the turn it took still belongs to the
    /// zoom until the wheel has rested for `PinchZoomTuning.turnRest`, and does nothing: the
    /// rest of a flick, or of a wheel that spins freely, would run the page away. Then the
    /// wheel scrolls, and a pinch that still settles ends first.
    /// `fineClicks`: the event's turn where it is known more exactly than the event says it
    /// (`PinchZoomWheel.clicks`).
    /// Main thread (the scroll tap's callback); posts nothing but such an end.
    func takesForZoom(_ event: CGEvent, fineClicks: Double? = nil) -> Bool {
        let now = zoomClock()
        guard zoomScroll, Self.zoomActs(in: application, onlyListedApps: Options.shared.application.allowlist) else {
            if let last = zoomTurnAt, now - last < PinchZoomTuning.turnRest {
                zoomTurnAt = now
                return true
            }
            zoomTurnAt = nil
            PinchZoomController.existing?.end(.wheelScrolls)
            return false
        }
        zoomTurnAt = now
        PinchZoomController.shared.turned(
            clicks: PinchZoomWheel.clicks(of: event, fine: fineClicks),
            process: event.getIntegerValueField(.eventTargetUnixProcessID), at: event.location
        )
        return true
    }

    /// Whether the Zoom key acts in the app under the pointer: also while the wheel is not
    /// smoothed, but not where the scrolling is left to macOS (Left to macOS on the app's
    /// page, or an app that is not listed under "Change scrolling only in these apps").
    static func zoomActs(in application: Application?, onlyListedApps: Bool) -> Bool {
        guard let application else { return !onlyListedApps }
        return application.scrollingChoice != .leftToMacOS
    }

    // MARK: - Hold keys that are down

    /// A key or button of "While you hold a key" that is down, as its press was seen.
    struct PressedHoldKey {
        let key: ScrollHotkey
        /// Its flag (⌥, ⇧, ⌘ or ⌃) when it is a modifier key pressed on a keyboard: the wheel
        /// watches it (`releaseModifierHoldKeys`). Empty for a button, a plain key, a press
        /// another program posted, and fn (whether macOS puts fn into a wheel event's flags
        /// is not known here: if not, the wheel would let fn go at every turn).
        let modifier: CGEventFlags
        /// When it went down (`ScrollPoster.monotonicNow()`), for the log line.
        let since: CFTimeInterval

        init(_ key: ScrollHotkey, pressedOnAKeyboard: Bool) {
            self.key = key
            let mask = pressedOnAKeyboard && key.isModifierKey ? key.modifierMask : []
            modifier = mask == .maskSecondaryFn ? [] : mask
            since = ScrollPoster.monotonicNow()
        }
    }

    /// A key or button went down or up, as the hold-key tap saw it. Main thread.
    /// A press counts when some setting has the key; whose setting it is, is asked when the
    /// wheel turns (`judgeHoldKeys`), so no window and no app is looked up at a keystroke. A
    /// release lets go of what its own press made, whichever app was scrolled in since.
    private func holdKeyChanged(_ key: ScrollHotkey, isDown: Bool, posted: Bool) {
        let index = pressedHoldKeys.firstIndex { $0.key == key }
        if isDown {
            guard Self.isHoldKeyOfASetting(key) else { return }
            let pressed = PressedHoldKey(key, pressedOnAKeyboard: !posted)
            if let index = index {
                // (A key that repeats, or whose release was lost.)
                pressedHoldKeys[index] = pressed
            } else {
                pressedHoldKeys.append(pressed)
            }
        } else if let index = index {
            pressedHoldKeys.remove(at: index)
        } else if !ScrollUtils.shared.optionsHaveHoldKey(key, application: application) {
            return
        }
        judgeHoldKeys()
    }

    /// Whether the Scrolling pane or an app with its own settings has this hold key.
    private static func isHoldKeyOfASetting(_ key: ScrollHotkey) -> Bool {
        if Options.shared.scroll.hasHoldKey(key) { return true }
        let applications = Options.shared.application.applications
        for index in 0..<applications.count {
            if let application = applications.get(by: index), !application.inherit, application.scroll.hasHoldKey(key) {
                return true
            }
        }
        return false
    }

    /// Settles which of the five the keys that are down hold, by the settings of the app
    /// scrolled in last (`application`): when a key goes down or up, and when the wheel turns
    /// over an app with other settings than the last time. The keys were matched at their
    /// press only, against the app scrolled in before: an app's own key did nothing at the
    /// first hold after another app was scrolled, and that app's key worked in this one. What
    /// a Logitech button holds stays held until its own release.
    private func judgeHoldKeys() {
        currentApplication = application
        let utils = ScrollUtils.shared
        dashKeyHeld = (dashKeyHeld && hidDashHeldCode != nil) || isDown(utils.optionsDashKey(application: application))
        slowKeyHeld = (slowKeyHeld && hidSlowHeldCode != nil) || isDown(utils.optionsSlowKey(application: application))
        toggleKeyHeld = (toggleKeyHeld && hidToggleHeldCode != nil) || isDown(utils.optionsToggleKey(application: application))
        zoomKeyHeld = (zoomKeyHeld && hidZoomHeldCode != nil) || isDown(utils.optionsZoomKey(application: application))
        blockKeyHeld = (blockKeyHeld && hidBlockHeldCode != nil) || isDown(utils.optionsBlockKey(application: application))
        refreshDashState()
        refreshToggleState()
        refreshZoomState()
        refreshBlockState()
    }

    private func isDown(_ key: ScrollHotkey?) -> Bool {
        guard let key = key else { return false }
        return pressedHoldKeys.contains { $0.key == key }
    }

    /// The hold-key tap was off: a release may have gone by unseen, so every key and button
    /// whose press it saw counts as up. One still down holds again when it is pressed again.
    /// (A Logitech button's release comes over HID++, not through the tap.)
    private func releasePressedHoldKeys() {
        guard !pressedHoldKeys.isEmpty else { return }
        pressedHoldKeys.removeAll()
        judgeHoldKeys()
    }

    // MARK: - Hold keys whose release was lost

    /// Whether a modifier key is down after its own flagsChanged. A key event from a keyboard
    /// carries a bit for each side of each modifier (IOLLEvent.h, NX_DEVICEL…/R…KEYMASK):
    /// letting go of the right ⌥ while the left one is down leaves ⌥ set, and only the right
    /// one's bit says it is up. An event with neither side's bit (a posted one may have none)
    /// is judged by the modifier alone, as before.
    static func isModifierKeyDown(_ hotkey: ScrollHotkey, flags: CGEventFlags) -> Bool {
        let sides = modifierSideBits(hotkey.code)
        if flags.rawValue & sides.both != 0 {
            return flags.rawValue & sides.own != 0
        }
        return flags.contains(hotkey.modifierMask)
    }

    /// The side bit of a modifier key, and those of both its sides; none for fn and others.
    static func modifierSideBits(_ code: UInt16) -> (own: UInt64, both: UInt64) {
        switch code {
        case KeyCode.controlL: return (0x0001, 0x2001)
        case KeyCode.controlR: return (0x2000, 0x2001)
        case KeyCode.shiftL: return (0x0002, 0x0006)
        case KeyCode.shiftR: return (0x0004, 0x0006)
        case KeyCode.commandL: return (0x0008, 0x0018)
        case KeyCode.commandR: return (0x0010, 0x0018)
        case KeyCode.optionL: return (0x0020, 0x0060)
        case KeyCode.optionR: return (0x0040, 0x0060)
        default: return (0, 0)
        }
    }

    /// Whether a key is down on the keyboards, as macOS keeps their state (`.hidSystemState`,
    /// per key, so per side). Asked only when a hardware wheel event comes without a held
    /// key's modifier, before that key is let go. Under XCTest nothing is asked and every key
    /// is up; a test sets its own.
    var isKeyDown: (UInt16) -> Bool = AppRuntime.isRunningXCTest
        ? { _ in false }
        : { CGEventSource.keyState(.hidSystemState, key: CGKeyCode($0)) }

    /// How long a "still down" answer holds for the same flags (`keysFoundDown`).
    static let keysFoundDownFor: UInt64 = 1_000_000_000
    /// The flags of the last wheel event without the modifier of a held key whose key was
    /// still down, and its time (`CGEvent.timestamp`, nanoseconds): more events with these
    /// flags within `keysFoundDownFor` ask nothing (a spin sends dozens a second). Forgotten
    /// when a hold changes. Main thread.
    private var keysFoundDown: (flags: UInt64, at: UInt64)?

    /// A hold key that is a modifier key (⌥, ⇧, ⌘, ⌃) pressed on a keyboard is up as soon as
    /// a wheel event from the hardware comes without its modifier and the keyboard says its
    /// key is up. Its release is a flagsChanged event of its own, and that one can be lost:
    /// another program swallowed it (a window switcher) or secure keyboard entry hid it. The
    /// key then stayed held (five times the distance, smoothing paused, sideways) until it
    /// was pressed again. Each wheel event from the hardware carries the modifiers down at
    /// that moment. The key itself is asked too (`isKeyDown`, by its code, so by its side),
    /// since a modifier can be missing from the wheel's flags while its key is down (a
    /// shortcut Scrollio or another program posted, a tap ahead of Scrollio's that took it
    /// off). Not watched, as in 1.1.0: a wheel event a driver or another program posted
    /// (source pid not 0: Logi Options+, SteerMouse, USB Overdrive) carries the flags it was
    /// given and lets no key go; a key another program pressed, buttons, plain keys and fn
    /// wait for their own release.
    /// Main thread (the scroll tap), before the keys are read: one comparison per wheel event
    /// while the wheel carries the held modifiers; the keyboard is asked at most once a
    /// second per flags value (`keysFoundDown`); nothing allocated unless a key is let go.
    func releaseModifierHoldKeys(notCarriedBy event: CGEvent) {
        let held = pressedModifiers
        guard held != 0 else { return }
        let flags = event.flags.rawValue
        guard flags & held != held,
              event.getIntegerValueField(.eventSourceUnixProcessID) == 0 else { return }
        let at = event.timestamp
        if let found = keysFoundDown, found.flags == flags, at &- found.at < ScrollCore.keysFoundDownFor {
            return
        }
        var letGo = false
        for index in pressedHoldKeys.indices.reversed() where isUp(pressedHoldKeys[index], flags: flags) {
            noteLostRelease(of: pressedHoldKeys.remove(at: index))
            letGo = true
        }
        if letGo { judgeHoldKeys() }
        // A key still held without its modifier in these flags was found down.
        if flags & pressedModifiers != pressedModifiers {
            keysFoundDown = (flags, at)
        }
    }

    /// Whether a key is up at a wheel event with these flags: they lack its modifier and the
    /// keyboard says it is up.
    private func isUp(_ pressed: PressedHoldKey, flags: UInt64) -> Bool {
        let modifier = pressed.modifier.rawValue
        return modifier != 0 && flags & modifier != modifier && !isKeyDown(pressed.key.code)
    }

    /// One line for each of the five the key held (none for a key that held nothing in the
    /// app scrolled in last).
    private func noteLostRelease(of pressed: PressedHoldKey) {
        let utils = ScrollUtils.shared
        let held = ScrollPoster.monotonicNow() - pressed.since
        func note(_ name: String, _ isHeld: Bool, _ key: ScrollHotkey?) {
            guard isHeld, key == pressed.key else { return }
            AppSystemLog.note(ScrollCore.lostReleaseLine(of: name, heldFor: held))
        }
        note("Scroll faster", dashKeyHeld, utils.optionsDashKey(application: currentApplication))
        note("Scroll slower", slowKeyHeld, utils.optionsSlowKey(application: currentApplication))
        note("Scroll sideways", toggleKeyHeld, utils.optionsToggleKey(application: currentApplication))
        note("Zoom", zoomKeyHeld, utils.optionsZoomKey(application: currentApplication))
        note("Pause smoothing", blockKeyHeld, utils.optionsBlockKey(application: currentApplication))
    }

    /// The line for a hold key let go at a wheel event: which one, that it was pressed on a
    /// keyboard (a key another program pressed is never let go here) and how long it was
    /// held. No app names.
    static func lostReleaseLine(of key: String, heldFor seconds: CFTimeInterval) -> String {
        let held = String(format: "%.1f", max(0, seconds))
        return "ScrollCore: let go of the \"\(key)\" key (pressed on a keyboard, held \(held) s) at a wheel event "
            + "without its modifier while the keyboard says it is up: its release was not seen"
    }

    /// 处理来自 Logitech HID++ 的按键事件, 匹配 dash/toggle/block 滚动热键
    @discardableResult
    func handleScrollHotkey(code: UInt16, isDown: Bool) -> Bool {
        assertMainThread()
        // Key-up: 按跟踪的 code 清除状态 (不依赖当前 app 配置, 防止焦点切换导致状态卡死)
        if !isDown {
            var matched = false
            if hidDashHeldCode == code {
                dashKeyHeld = false
                hidDashHeldCode = nil
                refreshDashState()
                matched = true
            }
            if hidSlowHeldCode == code {
                slowKeyHeld = false
                hidSlowHeldCode = nil
                refreshDashState()
                matched = true
            }
            if hidToggleHeldCode == code {
                toggleKeyHeld = false
                hidToggleHeldCode = nil
                refreshToggleState()
                matched = true
            }
            if hidZoomHeldCode == code {
                zoomKeyHeld = false
                hidZoomHeldCode = nil
                refreshZoomState()
                matched = true
            }
            if hidBlockHeldCode == code {
                blockKeyHeld = false
                hidBlockHeldCode = nil
                refreshBlockState()
                matched = true
            }
            return matched
        }

        // Key-down: 刷新前台应用上下文 (HID++ 事件不经过滚动事件路径, application 可能陈旧)
        application = ScrollUtils.shared.getTargetApplication(from: NSWorkspace.shared.frontmostApplication)

        let dashHotkey = ScrollUtils.shared.optionsDashKey(application: application)
        let slowHotkey = ScrollUtils.shared.optionsSlowKey(application: application)
        let toggleHotkey = ScrollUtils.shared.optionsToggleKey(application: application)
        let zoomHotkey = ScrollUtils.shared.optionsZoomKey(application: application)
        let blockHotkey = ScrollUtils.shared.optionsBlockKey(application: application)

        var matched = false

        if let h = dashHotkey, h.type == .mouse, h.code == code {
            dashKeyHeld = true
            hidDashHeldCode = code
            refreshDashState()
            matched = true
        }
        if let h = slowHotkey, h.type == .mouse, h.code == code {
            slowKeyHeld = true
            hidSlowHeldCode = code
            refreshDashState()
            matched = true
        }
        if let h = toggleHotkey, h.type == .mouse, h.code == code {
            toggleKeyHeld = true
            hidToggleHeldCode = code
            refreshToggleState()
            matched = true
        }
        if let h = zoomHotkey, h.type == .mouse, h.code == code {
            zoomKeyHeld = true
            hidZoomHeldCode = code
            refreshZoomState()
            matched = true
        }
        if let h = blockHotkey, h.type == .mouse, h.code == code {
            blockKeyHeld = true
            hidBlockHeldCode = code
            refreshBlockState()
            matched = true
        }

        return matched
    }

    // MARK: - 热键事件处理 (CGEventTap)
    let hotkeyEventCallBack: CGEventTapCallBack = { (proxy, type, event, refcon) in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            EventTapDisableLog.note(.scrollKeys, type)
            // As the scroll tap: restarted from here after a timeout, not at the keeper's
            // next look. A release that falls into the time it is off is never seen: the
            // restart lets the keys go (`onRestart`), and so does a tap that stays off.
            let restarted = type == .tapDisabledByTimeout
                && (ScrollCore.shared.hotkeyEventInterceptor?.restartUnlessThrottled() ?? false)
            if !restarted {
                ScrollCore.shared.releasePressedHoldKeys()
            }
            return nil
        }
        // 跳过 Mos 合成事件, 避免 executeCustom 的 flagsChanged 误触发 dash/toggle/block
        if event.getIntegerValueField(.eventSourceUserData) == ScrollioEventMarker.syntheticCustom {
            return nil  // listenOnly tap 返回值无影响
        }
        // A press of a mouse left to macOS (Mouse › Mice) holds no scroll key, and its
        // release lets go of none (another mouse may hold one with the same button). The
        // release of a press taken before the mouse was left to macOS lets go below.
        if type == .otherMouseDown, MouseEventGate.isLeftToMacOS(event) {
            ScrollCore.shared.gatePassedPresses.notePassed(event.getIntegerValueField(.mouseEventButtonNumber))
            return nil
        }
        if type == .otherMouseUp, MouseEventGate.isLeftToMacOS(event),
           ScrollCore.shared.gatePassedPresses.takeRelease(event.getIntegerValueField(.mouseEventButtonNumber)) {
            return nil
        }
        if type == .keyDown || type == .flagsChanged || type == .otherMouseDown,
           ScrollCore.shared.shouldDeferToScrollActionButtonBinding(event) {
            // Mos Scroll 动作由 ButtonCore/InputProcessor 接管。若同一触发器也被旧滚动
            // 热键配置使用, listenOnly tap 不能再创建第二份 held 状态。
            return nil
        }

        let keyCode = event.keyCode
        let mouseButton = ScrollCore.mouseButtonNumber(fromField: event.getIntegerValueField(.mouseEventButtonNumber))

        // 判断事件类型
        let isMouseEvent = (type == .otherMouseDown || type == .otherMouseUp)
        let isFlagsChanged = (type == .flagsChanged)
        // A press another program posted (source pid not 0) holds the key as in 1.1.0, but the
        // wheel does not watch it: the hardware's wheel events need not carry that modifier
        // (`releaseModifierHoldKeys`).
        let posted = event.getIntegerValueField(.eventSourceUnixProcessID) != 0

        // 检测热键并更新状态
        let key = isMouseEvent ? ScrollHotkey(type: .mouse, code: mouseButton) : ScrollHotkey(type: .keyboard, code: keyCode)
        // 修饰键：通过 flagsChanged 事件检测; 普通按键或鼠标按键: 按下/抬起事件
        guard key.isModifierKey == isFlagsChanged else { return nil }
        let isDown = isFlagsChanged
            ? ScrollCore.isModifierKeyDown(key, flags: event.flags)
            : (type == .keyDown || type == .otherMouseDown)
        ScrollCore.shared.holdKeyChanged(key, isDown: isDown, posted: posted)
        // 不返回原始事件
        return nil
    }

    /// The button number of a mouse event from its `mouseEventButtonNumber` field: 0...255.
    /// CoreGraphics keeps the number in 8 bits and reads it back signed, so 128...255 come
    /// back as -128...-1, and `UInt16(_:)` of a negative number traps: an other-button event
    /// that another program made up with such a number crashed the app, each time. The low
    /// 8 bits are the number that was set (200 reads back as -56).
    static func mouseButtonNumber(fromField value: Int64) -> UInt16 {
        return UInt16(UInt8(truncatingIfNeeded: value))
    }

    /// A scroll key of Buttons on this button or key, whatever kind of press (Click, Double
    /// Click or Hold) it is bound to: InputProcessor holds it.
    private func shouldDeferToScrollActionButtonBinding(_ event: CGEvent) -> Bool {
        let inputEvent = InputEvent(fromCGEvent: event)
        return ButtonUtils.shared.getBestMatchingBinding(
            for: inputEvent,
            kind: nil,
            where: { ShortcutExecutor.isScrollActionIdentifier($0.systemShortcutName) }
        ) != nil
    }
    
    // MARK: - 鼠标事件处理
    let mouseLeftEventCallBack: CGEventTapCallBack = { (proxy, type, event, refcon) in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // No click: the notice that the tap was turned off. After a timeout it is
            // restarted from here, as the other two are.
            EventTapDisableLog.note(.leftClick, type)
            if type == .tapDisabledByTimeout {
                ScrollCore.shared.mouseEventInterceptor?.restartUnlessThrottled()
            }
            return nil
        }
        // 如果点击左键则停止滚动
        ScrollPoster.shared.stop(reason: .leftClick)
        PinchZoomController.existing?.end(.leftClick)
        // And a glide of Drag to Scroll (Auto Scroll's clicks have a tap of their own).
        PointerScrollController.existing?.leftClicked()
        return nil
    }

    /// Wheel to trackpad: a finger that begins to scroll on the trackpad while Scrollio's glide
    /// from the wheel still runs stops that glide at once, as a left click does, so that only
    /// the finger moves the page. Main thread.
    /// - Returns: whether a glide was stopped.
    @discardableResult
    static func stopWheelGlide(forTrackpadScrollPhase scrollPhase: Double, poster: ScrollPoster = .shared) -> Bool {
        guard ScrollHandover.fingerTakesOver(scrollPhase: scrollPhase), poster.isGliding else { return false }
        poster.stop(reason: .fingerOnTrackpad)
        return true
    }
    
    // MARK: - 事件运行管理
    // 启动
    func enable() {
        // Guard
        if isActive { return }
        isActive = true
        // 启动事件拦截层
        do {
            scrollEventInterceptor = try makeInterceptor(scrollEventMask, scrollEventCallBack, .defaultTap)
            scrollEventInterceptor?.onRestart = {
                ScrollPoster.shared.stop(reason: .tapRestarted)
            }
            hotkeyEventInterceptor = try makeInterceptor(hotkeyEventMask, hotkeyEventCallBack, .listenOnly)
            hotkeyEventInterceptor?.onRestart = { [weak self] in
                self?.releasePressedHoldKeys()
            }
            mouseEventInterceptor = try makeInterceptor(mouseLeftEventMask, mouseLeftEventCallBack, .listenOnly)
            // 初始化滚动事件发送器
            ScrollPoster.shared.create()
            ScrollPoster.shared.startKeeper()
            // The tap of "Reverse screen zoom", if that is on.
            ScreenZoomTap.shared.start()
        } catch {
            AppSystemLog.problem("ScrollCore: could not start its event taps: \(error)")
            // Roll back: without its taps the core must not count as active, or every later
            // enable() returns early and scrolling stays unhandled until the app restarts.
            // A tap that was already created is stopped and released here as well.
            // (If the accessibility permission is the reason, the permission-lost handler has
            // already run disable() and this call is a no-op.)
            disable()
        }
    }
    // 停止
    func disable() {
        // Guard
        if !isActive {return}
        isActive = false
        // 停止滚动事件发送器
        ScrollPoster.shared.stop()
        ScrollPoster.shared.stopKeeper()
        // An app that was told of a pinch must be told of its end.
        PinchZoomController.existing?.end(.stopped)
        // 停止截取事件
        scrollEventInterceptor?.stop()
        hotkeyEventInterceptor?.stop()
        mouseEventInterceptor?.stop()
        // 显式释放, 避免旧 tap 残留在对象图中
        scrollEventInterceptor = nil
        hotkeyEventInterceptor = nil
        mouseEventInterceptor = nil
        ScreenZoomTap.shared.stop()
        releaseHeldScrollKeys()
        // Without the tap the end of a glide is not seen: the next start knows of none.
        handover = ScrollHandover()
        // Counts that came meanwhile were not seen: the next turn starts anew.
        fineWheel.reset()
        // Steps of the thumb wheel not yet run are dropped; the next turn starts a new roll.
        thumbWheelEngine.reset()
    }

    /// The settings were replaced as a whole (a settings file was imported). Everything
    /// else here reads the settings at each event; two things are remembered between
    /// events and may no longer be true: the per-app entry of the app scrolled in last
    /// (the list was replaced, that object is gone from it) and the hold keys that are
    /// down (they may be other keys now, whose release would not be seen as theirs). Both
    /// are forgotten, and steps of the thumb wheel not yet run are dropped; the next
    /// wheel event looks the app up again. Not on the event path. Main thread.
    func settingsWereReplaced() {
        assertMainThread()
        application = nil
        releaseHeldScrollKeys()
        thumbWheelEngine.reset()
    }

    /// Forgets every scroll key held down (the keyboard and mouse keys of the Scrolling tab,
    /// and those that arrive over HID++). Without the taps their release is never seen: sleep,
    /// Pause or lost Accessibility access while such a key was down left fast scrolling on,
    /// or smoothing paused, until that key was pressed again. Held Scrollio scroll actions of
    /// button bindings are counted apart and released by ButtonCore.
    private func releaseHeldScrollKeys() {
        pressedHoldKeys.removeAll()
        dashKeyHeld = false
        slowKeyHeld = false
        toggleKeyHeld = false
        zoomKeyHeld = false
        blockKeyHeld = false
        hidDashHeldCode = nil
        hidSlowHeldCode = nil
        hidToggleHeldCode = nil
        hidZoomHeldCode = nil
        hidBlockHeldCode = nil
        currentApplication = nil
        zoomTurnAt = nil
        refreshDashState()
        refreshToggleState()
        refreshZoomState()
        refreshBlockState()
    }
}
