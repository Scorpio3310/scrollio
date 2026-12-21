import XCTest
@testable import Scrollio_Debug

/// ScrollCore.enable() when an event tap cannot be created: the core must roll back to
/// "not active". It used to stay active without taps, so every later enable() returned
/// early and scrolling stayed unhandled until the app was restarted.
///
/// The taps come from an injected factory that throws, so no event tap is created here.
final class ScrollCoreEnableTests: XCTestCase {

    private var factoryCalls: [CGEventTapOptions] = []

    override func setUp() {
        super.setUp()
        factoryCalls = []
    }

    private func makeCore(failing error: Interceptor.InterceptorError) -> ScrollCore {
        let core = ScrollCore()
        core.makeInterceptor = { [unowned self] _, _, options in
            self.factoryCalls.append(options)
            throw error
        }
        return core
    }

    func testEnableRollsBackWhenTheTapCannotBeCreated() {
        let core = makeCore(failing: .eventTapCreationFailed)

        core.enable()

        XCTAssertFalse(core.isActive, "a core without taps must not report itself as active")
        XCTAssertNil(core.scrollEventInterceptor)
        XCTAssertNil(core.hotkeyEventInterceptor)
        XCTAssertNil(core.mouseEventInterceptor)
        XCTAssertEqual(factoryCalls, [.defaultTap], "the first failure ends the attempt")
    }

    func testEnableRollsBackWhenTheTapCannotBeStarted() {
        let core = makeCore(failing: .eventTapEnableFailed)

        core.enable()

        XCTAssertFalse(core.isActive)
        XCTAssertNil(core.scrollEventInterceptor)
    }

    /// The point of the rollback: the next enable() tries again instead of returning early.
    func testEnableCanBeRetriedAfterAFailure() {
        let core = makeCore(failing: .eventTapCreationFailed)

        core.enable()
        core.enable()

        XCTAssertEqual(factoryCalls.count, 2)
        XCTAssertFalse(core.isActive)
    }

    /// disable() after a failed enable() has nothing left to undo and must stay harmless.
    func testDisableAfterAFailedEnableIsANoOp() {
        let core = makeCore(failing: .eventTapCreationFailed)

        core.enable()
        core.disable()

        XCTAssertFalse(core.isActive)
        XCTAssertEqual(factoryCalls.count, 1)
    }

    // MARK: - The app in front

    /// C2: while the core runs it is told about the app in front, at once and whenever
    /// another one comes to the front, so that app's kind is known before its first scroll;
    /// after `disable()` no more.
    func testTheCoreIsToldAboutTheAppInFrontWhileItWatches() {
        let core = ScrollCore()
        let center = NotificationCenter()
        var told: [pid_t?] = []
        core.applicationCameToFront = { told.append($0?.processIdentifier) }
        let me = NSRunningApplication.current

        core.watchFrontApplication(center: center, frontmost: me)
        XCTAssertEqual(told, [me.processIdentifier], "the app in front now")

        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                    userInfo: [NSWorkspace.applicationUserInfoKey: me])
        XCTAssertEqual(told, [me.processIdentifier, me.processIdentifier])

        // Watching again does not tell twice per app.
        core.watchFrontApplication(center: center, frontmost: nil)
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                    userInfo: [NSWorkspace.applicationUserInfoKey: me])
        XCTAssertEqual(told.count, 4)

        core.stopWatchingFrontApplication(center: center)
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                    userInfo: [NSWorkspace.applicationUserInfoKey: me])
        XCTAssertEqual(told.count, 4, "not after the core stopped")
    }

    /// What the core does for an app that came to the front: it hands the app and whether
    /// "Trackpad-style scrolling" is on for it to ScrollUtils, which asks for the app's kind
    /// only while it is on.
    func testPreparingTrackpadStyleHandsOverTheAppAndItsSetting() {
        final class Recorder: ScrollUtils {
            var calls: [(identifier: String?, url: URL?, isOn: Bool)] = []
            override func applicationCameToFront(bundleIdentifier: String?, bundleURL: URL?, trackpadStyleOn: Bool) {
                calls.append((bundleIdentifier, bundleURL, trackpadStyleOn))
            }
        }
        let saved = Options.shared.scroll.smoothSimTrackpad
        defer { Options.shared.scroll.smoothSimTrackpad = saved }
        let utils = Recorder()
        let me = NSRunningApplication.current

        ScrollCore.prepareTrackpadStyle(for: nil, utils: utils)
        XCTAssertTrue(utils.calls.isEmpty, "no app, nothing to ask")

        Options.shared.scroll.smoothSimTrackpad = false
        ScrollCore.prepareTrackpadStyle(for: me, utils: utils)
        Options.shared.scroll.smoothSimTrackpad = true
        ScrollCore.prepareTrackpadStyle(for: me, utils: utils)

        XCTAssertEqual(utils.calls.map(\.isOn), [false, true])
        XCTAssertEqual(utils.calls.map(\.identifier), [me.bundleIdentifier, me.bundleIdentifier])
        XCTAssertEqual(utils.calls.map(\.url), [me.bundleURL, me.bundleURL])
    }

    // MARK: - Scroll keys held while the core stops

    /// Sleep, Pause or lost Accessibility access while a scroll key was held: without the
    /// taps its release is never seen, and fast scrolling stayed on (or smoothing paused,
    /// or Shift-to-horizontal on) until that key was pressed again.
    func testDisableForgetsTheScrollKeysThatWereHeld() {
        let saved = (Options.shared.scroll.dash, Options.shared.scroll.toggle, Options.shared.scroll.block)
        Options.shared.scroll.dash = ScrollHotkey(type: .mouse, code: 50)
        Options.shared.scroll.toggle = ScrollHotkey(type: .mouse, code: 60)
        Options.shared.scroll.block = ScrollHotkey(type: .mouse, code: 70)
        defer {
            Options.shared.scroll.dash = saved.0
            Options.shared.scroll.toggle = saved.1
            Options.shared.scroll.block = saved.2
        }
        let core = ScrollCore()
        defer { core.toggleScroll = false }
        XCTAssertTrue(core.handleScrollHotkey(code: 50, isDown: true))
        XCTAssertTrue(core.handleScrollHotkey(code: 60, isDown: true))
        XCTAssertTrue(core.handleScrollHotkey(code: 70, isDown: true))
        XCTAssertTrue(core.dashScroll)
        XCTAssertEqual(core.dashAmplification, 5.0)
        XCTAssertTrue(core.toggleScroll)
        XCTAssertTrue(core.blockSmooth)

        core.isActive = true   // as after enable(); no event tap is created here
        core.disable()

        XCTAssertFalse(core.dashScroll)
        XCTAssertEqual(core.dashAmplification, 1.0)
        XCTAssertFalse(core.toggleScroll)
        XCTAssertFalse(core.blockSmooth)
        XCTAssertFalse(core.dashKeyHeld)
        XCTAssertFalse(core.toggleKeyHeld)
        XCTAssertFalse(core.blockKeyHeld)
        // The releases that come after the wake find nothing held.
        XCTAssertFalse(core.handleScrollHotkey(code: 50, isDown: false))
        XCTAssertFalse(core.handleScrollHotkey(code: 60, isDown: false))
        XCTAssertFalse(core.handleScrollHotkey(code: 70, isDown: false))
    }

    /// The same for keyboard scroll keys, which the hotkey tap tracks.
    func testDisableForgetsAHeldKeyboardScrollKey() {
        let core = ScrollCore()
        defer { core.toggleScroll = false }
        core.dashKeyHeld = true
        core.dashScroll = true
        core.dashAmplification = 5.0
        core.blockKeyHeld = true
        core.blockSmooth = true
        core.toggleKeyHeld = true
        core.toggleScroll = true

        core.isActive = true
        core.disable()

        XCTAssertFalse(core.dashScroll)
        XCTAssertEqual(core.dashAmplification, 1.0)
        XCTAssertFalse(core.blockSmooth)
        XCTAssertFalse(core.toggleScroll)
    }

    /// A Scrollio scroll action held through a button binding is counted apart: ButtonCore
    /// releases it when it stops (InputProcessor.clearActiveBindings), not ScrollCore.
    func testDisableLeavesAHeldScrollActionToButtonCore() {
        let core = ScrollCore()
        core.handleScrollAction(role: .dash, isDown: true)
        core.isActive = true
        core.disable()
        XCTAssertTrue(core.dashScroll)

        core.handleScrollAction(role: .dash, isDown: false)
        XCTAssertFalse(core.dashScroll)
        XCTAssertEqual(core.dashAmplification, 1.0)
    }

    // MARK: - With taps that are no taps (FakeEventTapSystem) and a display that is none

    /// The shared poster with a stand-in for the display, for a test that starts a core;
    /// call the result to put everything back.
    private func standInForTheDisplay() -> (display: FakeDisplay, restore: () -> Void) {
        let poster = ScrollPoster.shared
        let savedFactory = poster.makeDisplayLink
        poster.stop()
        poster.dropDisplayLinkForTests()
        poster.clearRecreateCooldownForTests()
        let display = FakeDisplay(for: poster)
        return (display, {
            poster.stop()
            poster.stopKeeper()
            poster.dropDisplayLinkForTests()
            poster.makeDisplayLink = savedFactory
            poster.clearRecreateCooldownForTests()
        })
    }

    /// enable() makes the three taps and the display link; disable() switches every tap off
    /// and lets go of it. (A disable() that left the taps running went unnoticed: an active
    /// tap nobody services freezes the wheel.)
    func testEnableStartsTheThreeTapsAndDisableSwitchesThemOff() {
        let (display, restore) = standInForTheDisplay()
        defer { restore() }
        var systems: [FakeEventTapSystem] = []
        var made: [(interceptor: Interceptor, options: CGEventTapOptions)] = []
        let core = ScrollCore()
        core.makeInterceptor = { mask, callback, options in
            let system = FakeEventTapSystem()
            systems.append(system)
            let interceptor = try system.makeInterceptor(mask: mask, callback: callback, options: options)
            made.append((interceptor, options))
            return interceptor
        }

        core.enable()

        XCTAssertTrue(core.isActive)
        XCTAssertEqual(made.map(\.options), [.defaultTap, .listenOnly, .listenOnly])
        XCTAssertEqual(made.map { $0.interceptor.kind }, [.scroll, .scrollKeys, .leftClick])
        XCTAssertTrue(made.allSatisfy { $0.interceptor.isRunning() })
        XCTAssertTrue(core.scrollEventInterceptor === made.first?.interceptor)
        XCTAssertEqual(display.made.count, 1, "the display link is made")
        XCTAssertEqual(display.made.first?.isRunning, false, "and waits for the first wheel event")

        core.disable()

        XCTAssertFalse(core.isActive)
        XCTAssertTrue(made.allSatisfy { !$0.interceptor.isRunning() }, "every tap is switched off")
        XCTAssertEqual(systems.map(\.switches), [[true, false], [true, false], [true, false]])
        XCTAssertNil(core.scrollEventInterceptor)
        XCTAssertNil(core.hotkeyEventInterceptor)
        XCTAssertNil(core.mouseEventInterceptor)
    }

    /// A display link taken for silent before a pause or a sleep (no frame ended it): after
    /// the resume or the wake the first wheel event is smoothed with the link enable() made.
    /// It went on raw, and that link was thrown away for another before it could send a frame.
    func testASilentLinkBeforeDisableIsForgottenByEnable() throws {
        let (display, restore) = standInForTheDisplay()
        let poster = ScrollPoster.shared
        var clock = 1_000.0
        poster.inputClockForTests = { clock }
        defer {
            poster.inputClockForTests = nil
            restore()
        }
        var systems: [FakeEventTapSystem] = []
        let core = ScrollCore()
        core.makeInterceptor = { mask, callback, options in
            let system = FakeEventTapSystem()
            systems.append(system)
            return try system.makeInterceptor(mask: mask, callback: callback, options: options)
        }
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        let input = ScrollPosterInput(y: 40, x: 0, notch: 40, duration: OPTIONS_SCROLL_DEFAULT().durationTransition)
        core.enable()
        XCTAssertTrue(poster.smooth(event: event, input: input))
        clock += 0.2
        XCTAssertFalse(poster.smooth(event: event, input: input), "silent")
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2)

        core.disable()
        // Time passes while paused: no cooldown holds anything back.
        poster.clearRecreateCooldownForTests()
        core.enable()
        let made = display.made.count
        clock += 60

        XCTAssertTrue(poster.smooth(event: event, input: input), "the first event is smoothed")
        XCTAssertEqual(display.made.count, made, "with the link enable() made")
        core.disable()
        XCTAssertEqual(systems.count, 6, "three taps per start")
    }

    /// The second or third tap cannot be started (the access went in between): the taps
    /// already made are switched off again, none is left running behind a core that is off.
    func testATapThatFailsLater_leavesNoEarlierTapRunning() {
        let (_, restore) = standInForTheDisplay()
        defer { restore() }
        var systems: [FakeEventTapSystem] = []
        let core = ScrollCore()
        core.makeInterceptor = { mask, callback, options in
            let system = FakeEventTapSystem()
            system.isTrusted = systems.count < 2   // the third finds the access gone
            systems.append(system)
            return try system.makeInterceptor(mask: mask, callback: callback, options: options)
        }

        core.enable()

        XCTAssertFalse(core.isActive)
        XCTAssertEqual(systems.count, 3)
        XCTAssertEqual(systems.map(\.isOn), [false, false, false])
        XCTAssertNil(core.scrollEventInterceptor)
    }

    /// macOS turned the scroll tap off after a timeout: the tap's own callback restarts it
    /// (it goes on again `Interceptor.restartDelay` later), instead of leaving the wheel raw
    /// until the keeper's next look. Without this the wheel stayed unsmoothed for up to 5 s.
    func testATimeoutOfTheScrollTapRestartsIt() throws {
        let (_, restore) = standInForTheDisplay()
        defer { restore() }
        let saved = ScrollCore.shared.scrollEventInterceptor
        defer { ScrollCore.shared.scrollEventInterceptor = saved }
        let system = FakeEventTapSystem()
        let tap = try system.makeInterceptor(options: .defaultTap)
        var cleanedUp = 0
        tap.onRestart = { cleanedUp += 1 }
        ScrollCore.shared.scrollEventInterceptor = tap
        defer { tap.stop() }
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))

        system.turnOffAsMacOSDoes()
        let result = ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .tapDisabledByTimeout, event, nil)

        XCTAssertTrue(result?.takeUnretainedValue() === event)
        XCTAssertEqual(cleanedUp, 1, "the restart ends the scroll session through the tap's owner")
        XCTAssertFalse(tap.isRunning(), "off until the restart's timer fires")
        let deadline = Date().addingTimeInterval(3)
        while !tap.isRunning() && Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        XCTAssertTrue(tap.isRunning(), "on again")

        // Switched off by the user's input (secure input and the like): no restart from here.
        let switchesBefore = system.switches.count
        _ = ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .tapDisabledByUserInput, event, nil)
        XCTAssertEqual(system.switches.count, switchesBefore)
        XCTAssertEqual(cleanedUp, 1)
    }

    /// The two listen-only taps, the hold keys' and the left click's, restart after a timeout
    /// as the scroll tap does. Their callbacks took the notice for an event: nothing was
    /// restarted until the keeper's next look (up to 5 s), a hold key let go meanwhile
    /// stayed held (its release was never seen), and the left click tap's notice stopped the
    /// scroll as a click does.
    func testATimeoutOfTheHoldKeyTapOrTheLeftClickTapRestartsIt() throws {
        let (_, restore) = standInForTheDisplay()
        defer { restore() }
        let core = ScrollCore.shared
        XCTAssertFalse(core.isActive, "the tests' app starts no core")
        let saved = (core.makeInterceptor, Options.shared.scroll.dash, core.application, core.currentApplication)
        var systems: [FakeEventTapSystem] = []
        core.makeInterceptor = { mask, callback, options in
            let system = FakeEventTapSystem()
            systems.append(system)
            return try system.makeInterceptor(mask: mask, callback: callback, options: options)
        }
        core.settingsWereReplaced()   // nothing held
        let keyD: UInt16 = 2
        Options.shared.scroll.dash = ScrollHotkey(type: .keyboard, code: keyD)
        defer {
            core.disable()
            core.settingsWereReplaced()
            core.makeInterceptor = saved.0
            Options.shared.scroll.dash = saved.1
            core.application = saved.2
            core.currentApplication = saved.3
        }
        core.enable()
        XCTAssertEqual(systems.count, 3)
        let proxy = CGEventTapProxy(bitPattern: 1)!
        let press = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyD), keyDown: true))
        let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        let input = ScrollPosterInput(y: 40, x: 0, notch: 40, duration: OPTIONS_SCROLL_DEFAULT().durationTransition)
        func isOnAgain(_ system: FakeEventTapSystem) -> Bool {
            let deadline = Date().addingTimeInterval(3)
            while !system.isOn && Date() < deadline {
                _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
            }
            return system.isOn
        }

        _ = core.hotkeyEventCallBack(proxy, .keyDown, press, nil)
        XCTAssertTrue(core.dashScroll)
        systems[1].turnOffAsMacOSDoes()
        XCTAssertNil(core.hotkeyEventCallBack(proxy, .tapDisabledByTimeout, press, nil))
        XCTAssertFalse(core.dashScroll, "its release may come while the tap is off")
        XCTAssertEqual(core.dashAmplification, 1.0)
        XCTAssertTrue(isOnAgain(systems[1]))
        _ = core.hotkeyEventCallBack(proxy, .keyDown, press, nil)
        XCTAssertTrue(core.dashScroll, "pressed again: held again")

        XCTAssertTrue(ScrollPoster.shared.smooth(event: wheel, input: input))
        systems[2].turnOffAsMacOSDoes()
        XCTAssertNil(core.mouseLeftEventCallBack(proxy, .tapDisabledByTimeout, wheel, nil))
        XCTAssertTrue(ScrollPoster.shared.isGliding, "no click: the scroll goes on")
        XCTAssertTrue(isOnAgain(systems[2]))

        // Switched off on purpose (Pause, sleep): not restarted from here.
        let switches = systems.map(\.switches.count)
        _ = core.hotkeyEventCallBack(proxy, .tapDisabledByUserInput, press, nil)
        _ = core.mouseLeftEventCallBack(proxy, .tapDisabledByUserInput, wheel, nil)
        XCTAssertEqual(systems.map(\.switches.count), switches)
        XCTAssertFalse(core.dashScroll)
    }

    // MARK: - Scrollio's own events

    /// The scroll tap also sees the frames Scrollio posts itself; they carry a mark. Such
    /// an event passes as it is and is not smoothed a second time. With the mark ignored
    /// every posted frame would feed the smoothing again, and only a test of the Welcome
    /// Guide noticed.
    func testAnEventScrollioPostedItselfPassesTheScrollTapAndIsNotSmoothedAgain() throws {
        var inputs = 0
        ScrollCore.posterInputObserverForTests = { _ in inputs += 1 }
        defer { ScrollCore.posterInputObserverForTests = nil }
        let proxy = CGEventTapProxy(bitPattern: 1)!
        func wheelEvent() throws -> CGEvent {
            return try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 3, wheel2: 0, wheel3: 0))
        }

        // The control: the same event without the mark is taken for smoothing.
        _ = ScrollCore.shared.scrollEventCallBack(proxy, .scrollWheel, try wheelEvent(), nil)
        try XCTSkipIf(inputs == 0, "smoothing is off for the app in front, so there is nothing to tell apart")
        XCTAssertEqual(inputs, 1)

        let own = try wheelEvent()
        ScrollUtils.shared.markSyntheticSmoothEvent(own)
        XCTAssertTrue(ScrollUtils.shared.isSyntheticSmoothEvent(own))
        let result = ScrollCore.shared.scrollEventCallBack(proxy, .scrollWheel, own, nil)

        XCTAssertEqual(inputs, 1, "not smoothed again")
        XCTAssertTrue(result?.takeUnretainedValue() === own, "it passes")
        XCTAssertEqual(own.getIntegerValueField(.scrollWheelEventDeltaAxis1), 3, "unchanged")
    }
}
