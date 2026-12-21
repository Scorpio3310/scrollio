//
//  ReverseSidewaysTests.swift
//  ScrollioTests
//
//  "Reverse sideways scrolling too", the switch under "Reverse wheel direction" in
//  Scrolling and in an app's Own Settings: the model (`reversesSideways`, and
//  `reversesWheel`, which leaves it as it is), what the scroll tap does with it (a wheel
//  that tilts, the thumb wheel, the wheel while "Scroll sideways" is held), the pane's row
//  and its preview, and that the store, a settings file and the Welcome Guide's switch
//  keep it. Nothing is posted and nothing is shown on screen.
//

import XCTest
@testable import Scrollio_Debug

// MARK: - The model

final class ReverseSidewaysSettingsTests: XCTestCase {

    private func scroll(reverse: Bool, vertical: Bool, horizontal: Bool) -> OPTIONS_SCROLL_DEFAULT {
        let scroll = OPTIONS_SCROLL_DEFAULT()
        scroll.reverse = reverse
        scroll.reverseVertical = vertical
        scroll.reverseHorizontal = horizontal
        return scroll
    }

    /// On for everyone at first, as both axes always were: nothing changes for anyone who
    /// does not touch the new switch.
    func testEveryoneStartsWithTheSidewaysAxisReversedAsBefore() {
        XCTAssertTrue(OPTIONS_SCROLL_DEFAULT().reversesSideways)
        XCTAssertTrue(OPTIONS_SCROLL_DEFAULT.installationDefaults().reversesSideways)
        let classic = OPTIONS_SCROLL_DEFAULT(reverse: false)
        XCTAssertFalse(classic.reversesWheel, "a Mac without Natural scrolling: the main switch off")
        XCTAssertTrue(classic.reversesSideways, "on, for when the main switch comes on")
    }

    /// Off: the wheel is reversed up and down only, and the main switch stays on.
    func testSidewaysOff_leavesTheMainSwitchOnAndTheVerticalAxisReversed() {
        let scroll = OPTIONS_SCROLL_DEFAULT()
        scroll.reversesSideways = false
        XCTAssertTrue(scroll.reverse)
        XCTAssertTrue(scroll.reverseVertical)
        XCTAssertFalse(scroll.reverseHorizontal)
        XCTAssertTrue(scroll.reversesWheel)
        XCTAssertFalse(scroll.reversesSideways)

        scroll.reversesSideways = true
        XCTAssertTrue(scroll.reverse && scroll.reverseVertical && scroll.reverseHorizontal)
    }

    /// The main switch off and on again: the sideways axis comes back as it was set (before,
    /// on turned every flag on).
    func testTheMainSwitchOffAndOnAgain_keepsTheSidewaysSwitchAsItWasSet() {
        let scroll = OPTIONS_SCROLL_DEFAULT()
        scroll.reversesSideways = false
        scroll.reversesWheel = false
        XCTAssertFalse(scroll.reverse)
        XCTAssertFalse(scroll.reversesSideways, "kept while the main switch is off")
        XCTAssertTrue(scroll.reverseVertical, "off only clears the main flag")

        scroll.reversesWheel = true
        XCTAssertTrue(scroll.reverse)
        XCTAssertTrue(scroll.reverseVertical)
        XCTAssertFalse(scroll.reverseHorizontal, "back as it was set")

        scroll.reversesSideways = true
        scroll.reversesWheel = false
        scroll.reversesWheel = true
        XCTAssertTrue(scroll.reverseHorizontal, "and on stays on")
    }

    /// Settings of older builds with neither axis on (their per-axis switches): the main
    /// switch shows off, and on turns both axes on, as it always did.
    func testNeitherAxisOn_bothComeOnWithTheMainSwitch() {
        for reverse in [false, true] {
            let scroll = scroll(reverse: reverse, vertical: false, horizontal: false)
            XCTAssertFalse(scroll.reversesWheel, "reverse \(reverse)")
            scroll.reversesWheel = true
            XCTAssertTrue(scroll.reverse && scroll.reverseVertical && scroll.reverseHorizontal, "reverse \(reverse)")
        }
        // Only the vertical axis on: that is the sideways switch off.
        let vertical = scroll(reverse: false, vertical: true, horizontal: false)
        vertical.reversesWheel = true
        XCTAssertTrue(vertical.reverse && vertical.reverseVertical)
        XCTAssertFalse(vertical.reverseHorizontal)
    }

    /// Settings of older builds with only the sideways axis reversed: the main switch says
    /// on. A change of the sideways switch then makes it mean the wheel's up and down too,
    /// instead of going off under the hand that changed the switch below it.
    func testTheSidewaysSwitchOverOlderOneAxisSettings_keepsTheMainSwitchOn() {
        let off = scroll(reverse: true, vertical: false, horizontal: true)
        XCTAssertTrue(off.reversesWheel)
        XCTAssertTrue(off.reversesSideways)
        off.reversesSideways = false
        XCTAssertTrue(off.reverseVertical)
        XCTAssertFalse(off.reverseHorizontal)
        XCTAssertTrue(off.reversesWheel, "still on")

        let on = scroll(reverse: true, vertical: false, horizontal: true)
        on.reversesSideways = true
        XCTAssertTrue(on.reverse && on.reverseVertical && on.reverseHorizontal)
    }

    /// While the main flag is off (the row is dimmed then) a change is the sideways flag's only.
    func testWhileTheMainFlagIsOff_theSwitchChangesOnlyItsOwnFlag() {
        let scroll = scroll(reverse: false, vertical: false, horizontal: true)
        scroll.reversesSideways = false
        XCTAssertFalse(scroll.reverse)
        XCTAssertFalse(scroll.reverseVertical)
        XCTAssertFalse(scroll.reverseHorizontal)
    }

    /// What the engine reads for an app with its own settings, and for one that follows
    /// Scrolling.
    func testAnAppsRules_followItsOwnSidewaysSwitchOrScrollings() {
        let saved = Options.shared.scroll
        defer { Options.shared.scroll = saved }
        Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
        let app = Application(path: "/Applications/ReverseSidewaysTest.app")
        app.inherit = false
        app.scroll.reversesSideways = false
        XCTAssertTrue(app.isReverseVertical())
        XCTAssertFalse(app.isReverseHorizontal())

        app.inherit = true
        XCTAssertTrue(app.isReverseHorizontal(), "Scrolling's: on")
        Options.shared.scroll.reversesSideways = false
        XCTAssertFalse(app.isReverseHorizontal())
        XCTAssertTrue(app.isReverseVertical())
    }

    /// "Scrolling in Safari": the sideways switch off is Own Settings, also with smoothing
    /// off (the wheel is still reversed up and down); Left to macOS and back keeps it.
    func testLeftToMacOSAndBack_keepsTheAppsSidewaysSwitch() {
        let app = Application(path: "/Applications/ReverseSidewaysTest.app")
        app.inherit = false
        app.scroll.smooth = false
        app.scroll.reversesSideways = false
        XCTAssertEqual(app.scrollingChoice, .ownSettings)

        let scrolling = OPTIONS_SCROLL_DEFAULT()
        app.choose(.leftToMacOS, from: .ownSettings, scrolling: scrolling, thumbWheel: .default)
        XCTAssertEqual(app.scrollingChoice, .leftToMacOS)
        XCTAssertFalse(app.isReverseVertical())
        XCTAssertFalse(app.isReverseHorizontal())

        app.choose(.ownSettings, from: .leftToMacOS, scrolling: scrolling, thumbWheel: .default)
        XCTAssertEqual(app.scrollingChoice, .ownSettings)
        XCTAssertTrue(app.isReverseVertical(), "the direction as Scrolling has it")
        XCTAssertFalse(app.isReverseHorizontal(), "the app's own sideways switch, kept")
    }

    /// The defaults have it on: a container with it off differs from them (so Reset to
    /// Defaults is offered and turns it back on), and "Copy from Scrolling" copies it.
    func testItIsAScrollValueLikeTheOthers() {
        let off = OPTIONS_SCROLL_DEFAULT.installationDefaults()
        off.reversesSideways = false
        XCTAssertNotEqual(off, OPTIONS_SCROLL_DEFAULT.installationDefaults())

        let copy = Application.scrollingCopy(of: off, thumbWheel: .default)
        XCTAssertFalse(copy.reverseHorizontal)
        XCTAssertEqual(copy, off)
    }
}

// MARK: - The scroll tap

/// Through the scroll tap's callback, as `ThumbWheelScrollTapTests` does: what reaches the
/// poster (its seam) or goes on raw. The main switch on and the sideways one off: the wheel
/// up and down is reversed, everything that scrolls sideways is not.
final class ReverseSidewaysScrollTapTests: XCTestCase {

    private var rig: ThumbWheelEngineTests.Rig!
    private var savedEngine: ThumbWheelEngine!
    private var savedScroll: OPTIONS_SCROLL_DEFAULT!
    private var savedThumbWheel = ThumbWheelSettings.default
    private var savedAllowlist = false
    private var savedApplications: EnhanceArray<Application>!
    private var inputs: [ScrollPosterInput] = []

    override func setUp() {
        super.setUp()
        savedApplications = Options.shared.application.applications
        savedEngine = ScrollCore.shared.thumbWheelEngine
        savedScroll = Options.shared.scroll
        savedThumbWheel = Options.shared.thumbWheel
        savedAllowlist = Options.shared.application.allowlist
        rig = ThumbWheelEngineTests.Rig()
        ScrollCore.shared.thumbWheelEngine = rig.engine
        ScrollCore.shared.handover = ScrollHandover()
        ScrollCore.posterInputObserverForTests = { [unowned self] input in self.inputs.append(input) }
        inputs = []
        Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
        Options.shared.thumbWheel = .default
        Options.shared.application.allowlist = false
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [], matchKey: "path")
        ScrollCore.shared.toggleScroll = false
        ScrollCore.shared.blockSmooth = false
        ScrollUtils.shared.treatAsRemoteForTests(sourcePID: nil)
    }

    override func tearDown() {
        ScrollCore.posterInputObserverForTests = nil
        ScrollCore.shared.thumbWheelEngine = savedEngine
        ScrollCore.shared.handover = ScrollHandover()
        ScrollCore.shared.toggleScroll = false
        ScrollCore.shared.blockSmooth = false
        ScrollCore.shared.isActive = false
        ScrollUtils.shared.treatAsRemoteForTests(sourcePID: nil)
        Options.shared.application.applications = savedApplications
        Options.shared.thumbWheel = savedThumbWheel
        Options.shared.scroll = savedScroll
        Options.shared.application.allowlist = savedAllowlist
        ScrollSystemLog.resetPassthroughForTests()
        super.tearDown()
    }

    // MARK: Helpers

    /// A wheel event as a mouse sends it, aimed at no app (target pid 1) unless asked.
    private func wheelEvent(lines1: Int64 = 0, lines2: Int64 = 0, flags: CGEventFlags = [], targetPID: Int64 = 1) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: lines1)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(lines1))
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: Double(lines1 * 10))
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: lines2)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: Double(lines2))
        // (A point delta a little off the lines', so that the three fields differ.)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: lines2 == 0 ? 0 : Double(lines2 * 10 - 3))
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
        event.setIntegerValueField(.eventTargetUnixProcessID, value: targetPID)
        event.flags = flags
        return event
    }

    @discardableResult
    private func tap(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        return ScrollCore.shared.scrollEventCallBack(CGEventTapProxy(bitPattern: 1)!, .scrollWheel, event, nil)
    }

    private func xFields(_ event: CGEvent) -> [Double] {
        return [
            Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis2)),
            event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2),
            event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2),
        ]
    }

    private func yFields(_ event: CGEvent) -> [Double] {
        return [
            Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1)),
            event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
            event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1),
        ]
    }

    /// The main switch on, the sideways one as given (the pane's own setters).
    private func direction(sideways: Bool, in scroll: OPTIONS_SCROLL_DEFAULT = Options.shared.scroll) {
        scroll.reversesWheel = true
        scroll.reversesSideways = sideways
    }

    /// The sign of what the poster got for one event, on the axis it smooths.
    private func posterSign(_ event: CGEvent, vertical: Bool) throws -> Double {
        inputs = []
        tap(event)
        let input = try XCTUnwrap(inputs.last)
        XCTAssertEqual(inputs.count, 1)
        return (vertical ? input.y : input.x).sign == .minus ? -1 : 1
    }

    // MARK: Raw events (smoothing off)

    func testSidewaysOff_aWheelThatTiltsGoesAsMacOSTurnsIt_theWheelUpAndDownIsReversed() throws {
        Options.shared.scroll.smooth = false
        direction(sideways: false)

        let tilt = try wheelEvent(lines2: -2)
        let tiltBefore = xFields(tilt)
        XCTAssertTrue(tap(tilt)?.takeUnretainedValue() === tilt)
        XCTAssertEqual(xFields(tilt), tiltBefore, "not reversed")

        let wheel = try wheelEvent(lines1: -2)
        let wheelBefore = yFields(wheel)
        tap(wheel)
        XCTAssertEqual(yFields(wheel), wheelBefore.map { -$0 }, "reversed")

        Options.shared.scroll.reversesSideways = true
        let again = try wheelEvent(lines2: -2)
        tap(again)
        XCTAssertEqual(xFields(again), tiltBefore.map { -$0 }, "on: reversed, as before")
    }

    /// The wheel with Shift while ⇧ is "Scroll sideways": macOS turns the event sideways,
    /// so it takes the sideways switch.
    func testSidewaysOff_theWheelWithShiftHeldAsScrollSideways_goesAsMacOSTurnsIt() throws {
        Options.shared.scroll.smooth = false
        direction(sideways: false)
        ScrollCore.shared.toggleScroll = true

        let shifted = try wheelEvent(lines1: -2, flags: .maskShift)
        let before = yFields(shifted)
        tap(shifted)
        XCTAssertEqual(yFields(shifted), before, "the sideways switch: off")

        Options.shared.scroll.reversesSideways = true
        let reversed = try wheelEvent(lines1: -2, flags: .maskShift)
        tap(reversed)
        XCTAssertEqual(yFields(reversed), before.map { -$0 }, "on: reversed")
    }

    /// The thumb wheel's own "Reverse direction" of Scroll Sideways turns the sideways
    /// wheel around once more: with the sideways switch off it is the only turn, with it on
    /// the two cancel.
    func testTheThumbWheelsReverseDirection_turnsAroundOnTopOfTheSidewaysSwitch() throws {
        Options.shared.scroll.smooth = false
        Options.shared.thumbWheel.swapsDirection = true
        direction(sideways: false)
        let off = try wheelEvent(lines2: -2)
        let before = xFields(off)
        tap(off)
        XCTAssertEqual(xFields(off), before.map { -$0 }, "once, by the thumb wheel's own switch")

        Options.shared.scroll.reversesSideways = true
        let on = try wheelEvent(lines2: -2)
        tap(on)
        XCTAssertEqual(xFields(on), before, "twice: as macOS turns it")
    }

    // MARK: Smoothed events

    func testSmoothed_theSidewaysSwitchTurnsTheSidewaysScrollOnly() throws {
        Options.shared.scroll.reverse = false
        let tiltAsMacOS = try posterSign(try wheelEvent(lines2: -2), vertical: false)
        let wheelAsMacOS = try posterSign(try wheelEvent(lines1: -2), vertical: true)

        direction(sideways: false)
        XCTAssertEqual(try posterSign(try wheelEvent(lines2: -2), vertical: false), tiltAsMacOS, "sideways: as macOS turns it")
        XCTAssertEqual(try posterSign(try wheelEvent(lines1: -2), vertical: true), -wheelAsMacOS, "up and down: reversed")

        Options.shared.scroll.reversesSideways = true
        XCTAssertEqual(try posterSign(try wheelEvent(lines2: -2), vertical: false), -tiltAsMacOS, "sideways: reversed")
        XCTAssertEqual(try posterSign(try wheelEvent(lines1: -2), vertical: true), -wheelAsMacOS)
    }

    /// While "Scroll sideways" holds (on ⇧ or another key), the wheel's turns go to the
    /// poster to be scrolled sideways: by the sideways switch, not the vertical one.
    func testSmoothed_theWheelWhileScrollSidewaysIsHeld_takesTheSidewaysSwitch() throws {
        Options.shared.scroll.reverse = false
        let asMacOS = try posterSign(try wheelEvent(lines1: -2), vertical: true)

        direction(sideways: false)
        ScrollCore.shared.toggleScroll = true
        for flags: CGEventFlags in [[], .maskShift] {
            XCTAssertEqual(try posterSign(try wheelEvent(lines1: -2, flags: flags), vertical: true), asMacOS, "\(flags)")
        }
        Options.shared.scroll.reversesSideways = true
        for flags: CGEventFlags in [[], .maskShift] {
            XCTAssertEqual(try posterSign(try wheelEvent(lines1: -2, flags: flags), vertical: true), -asMacOS, "\(flags)")
        }
        // Let go: the vertical switch again.
        ScrollCore.shared.toggleScroll = false
        Options.shared.scroll.reversesSideways = false
        XCTAssertEqual(try posterSign(try wheelEvent(lines1: -2), vertical: true), -asMacOS)
    }

    // MARK: An app's own

    /// An app's own sideways switch, through the callback (the event aimed at this very
    /// app), against Scrolling's for an event over no app.
    func testAnAppsOwnSidewaysSwitch_governsTheEventsOverIt() throws {
        let path = try XCTUnwrap(NSRunningApplication.current.bundleURL?.path)
        let app = Application(path: path)
        app.inherit = false
        app.scroll.smooth = false
        direction(sideways: false, in: app.scroll)
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [app], matchKey: "path")
        Options.shared.scroll.smooth = false
        direction(sideways: true)
        let ownPID = Int64(ProcessInfo.processInfo.processIdentifier)

        let overTheApp = try wheelEvent(lines2: -2, targetPID: ownPID)
        let before = xFields(overTheApp)
        tap(overTheApp)
        XCTAssertTrue(ScrollCore.shared.application === app, "the app's own rule is used")
        XCTAssertEqual(xFields(overTheApp), before, "the app's sideways switch: off")
        let upAndDown = try wheelEvent(lines1: -2, targetPID: ownPID)
        let upAndDownBefore = yFields(upAndDown)
        tap(upAndDown)
        XCTAssertEqual(yFields(upAndDown), upAndDownBefore.map { -$0 }, "its wheel: reversed")

        let elsewhere = try wheelEvent(lines2: -2)
        tap(elsewhere)
        XCTAssertEqual(xFields(elsewhere), before.map { -$0 }, "Scrolling's: on")
    }
}

// MARK: - The pane

final class ReverseSidewaysPaneTests: XCTestCase {

    private typealias ID = PreferencesScrollingViewController.Identifier

    private var originalScroll: OPTIONS_SCROLL_DEFAULT!
    private var originalThumbWheel = ThumbWheelSettings.default
    private var originalNaturalScrolling: (() -> Bool)!
    private var uiDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        originalNaturalScrolling = Options.naturalScrollingIsOn
        originalScroll = Options.shared.scroll
        originalThumbWheel = Options.shared.thumbWheel
        Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
        Options.shared.thumbWheel = .default
        uiDefaults = TestDefaults.make(for: self)
    }

    override func tearDown() {
        Options.naturalScrollingIsOn = originalNaturalScrolling
        Options.shared.scroll = originalScroll
        Options.shared.thumbWheel = originalThumbWheel
        originalScroll = nil
        uiDefaults = nil
        super.tearDown()
    }

    private func makeController(target: Application? = nil) -> PreferencesScrollingViewController {
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesScrollingViewController.self))
        let controller = storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.scrolling) as! PreferencesScrollingViewController
        controller.uiStateDefaults = uiDefaults
        controller.currentTargetApplication = target
        _ = controller.view
        return controller
    }

    private func set(_ toggle: NSSwitch, _ on: Bool, file: StaticString = #filePath, line: UInt = #line) {
        toggle.state = on ? .on : .off
        XCTAssertTrue(toggle.sendAction(toggle.action, to: toggle.target), file: file, line: line)
    }

    /// Where a view sits in the pane by its alignment rectangle.
    private func frame(of view: NSView, in controller: PreferencesScrollingViewController) -> NSRect {
        return controller.view.convert(view.alignmentRect(forFrame: view.frame), from: view.superview)
    }

    /// Every scroll value but the direction's flags, as stored.
    private func storedWithoutTheDirection(_ scroll: OPTIONS_SCROLL_DEFAULT) throws -> NSDictionary {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let all = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(scroll)) as? [String: Any])
        return all.filter { !$0.key.hasPrefix("reverse") } as NSDictionary
    }

    func testTheRowStandsUnderTheDirectionSetInAndSaysWhatItDoes() {
        let controller = makeController()
        let row: PreferencesSwitchRow = controller.reverseSidewaysRow
        XCTAssertEqual(row.title, "Reverse sideways scrolling too")
        XCTAssertEqual(row.explanation, "Also a wheel that tilts, the thumb wheel while it scrolls sideways, and the wheel while you hold Scroll sideways.")
        XCTAssertEqual(controller.reverseSidewaysSwitch.identifier, ID.reverseSideways)
        XCTAssertEqual(controller.reverseSidewaysSwitch.accessibilityLabel(), "Reverse sideways scrolling too", "VoiceOver names the switch")
        XCTAssertTrue(controller.reverseSidewaysSwitch === row.toggle)

        let rows = controller.sections[0].box.rows
        XCTAssertEqual(rows.count, 5)
        XCTAssertTrue(rows.last === row, "the last row of the first box")
        XCTAssertTrue(rows[rows.count - 2] === controller.reverseRow, "right under Reverse wheel direction")

        controller.view.layoutSubtreeIfNeeded()
        XCTAssertFalse(row.isHiddenOrHasHiddenAncestor)
        let indent = frame(of: row.titleLabel, in: controller).minX - frame(of: controller.reverseRow.titleLabel, in: controller).minX
        XCTAssertEqual(indent, PreferencesGroupedForm.dependentRowIndent, accuracy: 0.5, "set in: it depends on the switch above")
        XCTAssertEqual(
            frame(of: row.toggle, in: controller).maxX, frame(of: controller.reverseSwitch, in: controller).maxX,
            accuracy: 0.5, "the two switches in one column"
        )
        XCTAssertFalse(controller.view.hasAmbiguousLayout)
        XCTAssertEqual(controller.view.frame.size, controller.view.fittingSize)
    }

    func testTheSwitchShowsAndWritesTheSidewaysFlagOnly() throws {
        let scroll = Options.shared.scroll
        let controller = makeController()
        XCTAssertEqual(controller.reverseSidewaysSwitch.state, .on, "the default")
        XCTAssertTrue(controller.reverseSidewaysRow.isEnabled)
        let others = try storedWithoutTheDirection(scroll)

        set(controller.reverseSidewaysSwitch, false)
        XCTAssertFalse(scroll.reverseHorizontal)
        XCTAssertTrue(scroll.reverse && scroll.reverseVertical)
        XCTAssertEqual(controller.reverseSwitch.state, .on, "the main switch stays on")
        XCTAssertEqual(controller.reverseSidewaysSwitch.state, .off)
        XCTAssertTrue(controller.hasSettingsToReset, "it differs from the defaults")
        XCTAssertEqual(try storedWithoutTheDirection(scroll), others, "nothing but the direction changed")

        set(controller.reverseSidewaysSwitch, true)
        XCTAssertTrue(scroll.reverseHorizontal)
        XCTAssertFalse(controller.hasSettingsToReset)
    }

    /// Dimmed while the main switch is off (its value kept, and shown), on again with it.
    func testDimmedWhileTheDirectionIsOff_andAsItWasWhenItComesBack() {
        let scroll = Options.shared.scroll
        let controller = makeController()
        set(controller.reverseSidewaysSwitch, false)

        set(controller.reverseSwitch, false)
        XCTAssertFalse(scroll.reverse)
        XCTAssertFalse(controller.reverseSidewaysRow.isEnabled)
        XCTAssertEqual(controller.reverseSidewaysSwitch.state, .off, "its own value, dimmed")
        XCTAssertFalse(controller.reverseSidewaysRow.isHiddenOrHasHiddenAncestor, "it stays in its place")

        set(controller.reverseSwitch, true)
        XCTAssertTrue(controller.reverseSidewaysRow.isEnabled)
        XCTAssertEqual(controller.reverseSidewaysSwitch.state, .off, "as it was set")
        XCTAssertFalse(scroll.reverseHorizontal)
        XCTAssertTrue(scroll.reverse && scroll.reverseVertical)

        // A change elsewhere (the Welcome Guide, an import) shows when the pane syncs.
        scroll.reverseHorizontal = true
        controller.syncViewWithOptions()
        XCTAssertEqual(controller.reverseSidewaysSwitch.state, .on)
    }

    /// Reset to Defaults turns it back on; on a Mac without Natural scrolling too (the main
    /// switch off there: the row dimmed, and on).
    func testResetToDefaultsTurnsItBackOn() {
        for natural in [true, false] {
            Options.naturalScrollingIsOn = { natural }
            Options.shared.scroll = OPTIONS_SCROLL_DEFAULT.installationDefaults()
            let controller = makeController()
            if !natural {
                XCTAssertFalse(controller.reverseSidewaysRow.isEnabled)
                set(controller.reverseSwitch, true)
            }
            set(controller.reverseSidewaysSwitch, false)
            XCTAssertTrue(controller.resetToDefaultsButton.isEnabled, "natural \(natural)")
            XCTAssertTrue(controller.resetToDefaultsButton.sendAction(controller.resetToDefaultsButton.action, to: controller.resetToDefaultsButton.target))
            XCTAssertTrue(Options.shared.scroll.reverseHorizontal, "natural \(natural)")
            XCTAssertEqual(controller.reverseSidewaysSwitch.state, .on)
            XCTAssertEqual(controller.reverseSidewaysRow.isEnabled, natural)
        }
    }

    /// On an app's page with Own Settings the switch is the app's own; with Same as
    /// Scrolling (the settings out of sight) it shows Scrolling's and takes no click.
    func testAnAppsOwnSettings_haveASwitchOfTheirOwn() {
        let app = Application(path: "/Applications/ReverseSidewaysTest.app")
        app.inherit = false
        var changes: [Bool] = []
        let controller = makeController(target: app)
        controller.onApplicationScrollChange = { changes.append($0) }
        XCTAssertTrue(controller.reverseSidewaysRow.isEnabled)

        set(controller.reverseSidewaysSwitch, false)
        XCTAssertFalse(app.scroll.reverseHorizontal)
        XCTAssertTrue(app.scroll.reverse && app.scroll.reverseVertical)
        XCTAssertTrue(Options.shared.scroll.reverseHorizontal, "Scrolling's own stays on")
        XCTAssertEqual(changes, [true], "the page hears of a change by hand")
        XCTAssertEqual(app.scrollingChoice, .ownSettings)

        let following = Application(path: "/Applications/ReverseSidewaysFollowing.app")
        following.inherit = true
        following.scroll.reverseHorizontal = false
        Options.shared.scroll.reverseHorizontal = true
        let page = makeController(target: following)
        XCTAssertFalse(page.reverseSidewaysRow.isEnabled)
        XCTAssertEqual(page.reverseSidewaysSwitch.state, .on, "Scrolling's value")
    }

    /// The preview moves the page as the wheel moves it: sideways, while "Scroll sideways"
    /// is pointed at, by the sideways switch.
    func testThePreviewOfScrollSideways_followsTheSidewaysSwitch() {
        Options.naturalScrollingIsOn = { false }
        let controller = makeController()
        set(controller.reverseSidewaysSwitch, false)
        XCTAssertTrue(controller.previewView.scene.reversed, "the wheel: reversed against this Mac's classic direction")

        controller.keyRowHoverChanged(.sideways, inside: true)
        XCTAssertEqual(controller.previewView.scene.emphasis, .sideways)
        XCTAssertFalse(controller.previewView.scene.reversed, "sideways: as macOS turns it")

        set(controller.reverseSidewaysSwitch, true)
        XCTAssertTrue(controller.previewView.scene.reversed, "sideways: reversed")

        controller.keyRowHoverChanged(.sideways, inside: false)
        set(controller.reverseSidewaysSwitch, false)
        XCTAssertTrue(controller.previewView.scene.reversed, "the wheel again")
    }
}

// MARK: - Stored, in a file, and the Welcome Guide

final class ReverseSidewaysStoredTests: XCTestCase {

    private func makeOptions() -> (Options, UserDefaults) {
        let defaults = TestDefaults.make(for: self)
        let options = Options()
        options.defaults = defaults
        return (options, defaults)
    }

    /// Stored under the key it always had ("reverseHorizontal"), and read back. Nothing new
    /// is stored: 1.1.4 reads the same three flags, reverses the wheel up and down only, and
    /// shows "Reverse wheel direction" on; its switch turned off and on there turns the
    /// sideways axis on again.
    func testTheSidewaysSwitchIsTheHorizontalFlagItAlwaysWas() throws {
        let (options, defaults) = makeOptions()
        options.scroll.reversesSideways = false
        options.saveOptions()
        XCTAssertEqual(defaults.object(forKey: "reverse") as? Bool, true)
        XCTAssertEqual(defaults.object(forKey: "reverseVertical") as? Bool, true)
        XCTAssertEqual(defaults.object(forKey: "reverseHorizontal") as? Bool, false)

        let read = Options()
        read.defaults = defaults
        read.readOptions()
        XCTAssertTrue(read.scroll.reversesWheel)
        XCTAssertFalse(read.scroll.reversesSideways)
    }

    /// Settings stored by 1.1.4 and before (all three flags on, or no flag at all) read as
    /// they did: the sideways axis reversed with the wheel.
    func testOlderStoredSettingsReadAsBefore() {
        let (options, defaults) = makeOptions()
        defaults.set(true, forKey: "reverse")
        defaults.set(true, forKey: "reverseVertical")
        defaults.set(true, forKey: "reverseHorizontal")
        options.readOptions()
        XCTAssertTrue(options.scroll.reversesWheel)
        XCTAssertTrue(options.scroll.reversesSideways)

        let (missing, missingDefaults) = makeOptions()
        missingDefaults.set(true, forKey: "reverse")
        missing.readOptions()
        XCTAssertTrue(missing.scroll.reversesSideways, "a missing flag is on, as before")
    }

    /// An app's own sideways switch is in its stored entry ("reverseHorizontal" inside its
    /// "scroll"), and comes back from it.
    func testAnAppsOwnSwitchIsInItsStoredEntry() throws {
        let app = Application(path: "/Applications/ReverseSidewaysTest.app")
        app.inherit = false
        app.scroll.reversesSideways = false
        let data = try JSONEncoder().encode(app)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let scroll = try XCTUnwrap(object["scroll"] as? [String: Any])
        XCTAssertEqual(scroll["reverseHorizontal"] as? Bool, false)
        XCTAssertEqual(scroll["reverseVertical"] as? Bool, true)

        let decoded = try JSONDecoder().decode(Application.self, from: data)
        XCTAssertFalse(decoded.scroll.reversesSideways)
        XCTAssertFalse(decoded.isReverseHorizontal())
        XCTAssertTrue(decoded.isReverseVertical())
    }

    /// Export… writes it, Import… on another Mac (another store) takes it.
    func testASettingsFileCarriesIt() throws {
        let (options, _) = makeOptions()
        options.readOptions()
        options.scroll.reversesSideways = false
        let data = try SettingsFile.export(from: options, bundleInfo: ["CFBundleShortVersionString": "1.2.3", "CFBundleVersion": "456"]).get()
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains(#""reverseHorizontal": false"#), text)

        let contents = try SettingsFile.read(data).get()
        XCTAssertFalse(SettingsFile.saysNothingOfTheDirection(contents))
        let (other, otherDefaults) = makeOptions()
        other.readOptions()
        XCTAssertTrue(other.scroll.reversesSideways)
        XCTAssertTrue(SettingsFile.apply(contents, to: other))
        XCTAssertFalse(other.scroll.reversesSideways)
        XCTAssertTrue(other.scroll.reversesWheel)
        XCTAssertEqual(otherDefaults.object(forKey: "reverseHorizontal") as? Bool, false)
    }
}
