//
//  PreferencesScrollingTests.swift
//  MosTests
//
//  The Scrolling tab: every control reads and writes the right scroll option, Feel and
//  the glide time slider never disagree, the keys always show, "Advanced" opens, closes and
//  is remembered, the
//  preview follows the options, the rows sit in the boxes of the grouped form, and the
//  same view edits one app's own options on that app's page under Apps. Nothing is shown
//  on screen and no key is recorded for real.
//

import XCTest
@testable import Scrollio_Debug

final class PreferencesScrollingTests: XCTestCase {

    private typealias ID = PreferencesScrollingViewController.Identifier

    private var originalScroll: OPTIONS_SCROLL_DEFAULT!
    private var originalThumbWheel = ThumbWheelSettings.default
    private var originalReversesScreenZoom = false
    private var uiDefaults: UserDefaults!
    private var originalNaturalScrolling: (() -> Bool)!

    override func setUp() {
        super.setUp()
        originalNaturalScrolling = Options.naturalScrollingIsOn
        originalScroll = Options.shared.scroll
        originalThumbWheel = Options.shared.thumbWheel
        originalReversesScreenZoom = Options.shared.reversesScreenZoom
        // A fresh container, so the tests never edit the one they restore.
        Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
        Options.shared.thumbWheel = .default
        Options.shared.reversesScreenZoom = false
        uiDefaults = TestDefaults.make(for: self)
    }

    override func tearDown() {
        Options.naturalScrollingIsOn = originalNaturalScrolling
        Options.shared.scroll = originalScroll
        Options.shared.thumbWheel = originalThumbWheel
        Options.shared.reversesScreenZoom = originalReversesScreenZoom
        originalScroll = nil
        uiDefaults = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// What macOS's Natural scrolling answers for the test (under XCTest: on, unless set).
    private func macOSNaturalScrolling(_ on: Bool) {
        Options.naturalScrollingIsOn = { on }
    }

    private var storyboard: NSStoryboard {
        return NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesScrollingViewController.self))
    }

    /// The tab as the window makes it: from its storyboard scene, which is a shell.
    private func makeController(target: Application? = nil, advanced: Bool = false) -> PreferencesScrollingViewController {
        let controller = storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.scrolling) as! PreferencesScrollingViewController
        uiDefaults.set(advanced, forKey: PreferencesScrollingViewController.advancedExpandedDefaultsKey)
        controller.uiStateDefaults = uiDefaults
        controller.currentTargetApplication = target
        _ = controller.view
        return controller
    }

    private func makeApplication(inherit: Bool) -> Application {
        let application = Application(path: "/Applications/ScrollingTabTest.app")
        application.inherit = inherit
        return application
    }

    private func send(_ control: NSControl, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(control.sendAction(control.action, to: control.target), file: file, line: line)
    }

    private func set(_ toggle: NSSwitch, _ on: Bool) {
        toggle.state = on ? .on : .off
        send(toggle)
    }

    private func drag(_ slider: NSSlider, to value: Double) {
        slider.doubleValue = value
        send(slider)
    }

    private func choose(_ feel: ScrollFeel, in controller: PreferencesScrollingViewController) {
        controller.feelControl.selectedSegment = feel.rawValue
        send(controller.feelControl)
    }

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    /// What the Speed slider writes, in the locale the tests run in ("6.3×", "6,3×").
    private func speedText(_ value: Double) -> String {
        return ScrollingSlider.speed.shownText(for: value)
    }

    private func allSubviews(of view: NSView) -> [NSView] {
        return view.subviews.flatMap { [$0] + allSubviews(of: $0) }
    }

    /// Where a view sits in the pane by its alignment rectangle (the root is not flipped).
    private func frame(of view: NSView, in controller: PreferencesScrollingViewController) -> NSRect {
        return controller.view.convert(view.alignmentRect(forFrame: view.frame), from: view.superview)
    }

    // MARK: - Pane

    func testPaneIsTheStoryboardSceneBuiltInCode() {
        let controller = makeController()
        XCTAssertEqual(controller.title, "Scrolling")
        XCTAssertEqual(controller.view.frame.width, PreferencesScrollingViewController.paneWidth)
        XCTAssertEqual(controller.view.frame.size, controller.view.fittingSize)
        XCTAssertTrue(controller.view is NSVisualEffectView, "the background of every pane")
        XCTAssertEqual(controller.previewView.identifier, ID.preview)
        XCTAssertEqual(controller.smoothSwitch.identifier, ID.smooth)
        XCTAssertEqual(controller.feelControl.identifier, ID.feel)
        XCTAssertEqual(controller.scrollSpeedSlider.identifier, ID.speed)
        XCTAssertEqual(controller.reverseSwitch.identifier, ID.reverse)
        XCTAssertEqual(controller.advancedButton.identifier, ID.advanced)
        XCTAssertEqual(controller.glideTimeSlider.identifier, ID.glideTime)
        XCTAssertEqual(controller.smallestStepSlider.identifier, ID.smallestStep)
        XCTAssertEqual(controller.trackpadEventsSwitch.identifier, ID.trackpadEvents)
        XCTAssertEqual(controller.reverseScreenZoomSwitch.identifier, ID.reverseScreenZoom)
        XCTAssertEqual(controller.thumbWheelFunctionPopUp.identifier, ID.thumbWheelFunction)
        XCTAssertEqual(controller.thumbWheelFunctionRow.explanationLabel.identifier, ID.thumbWheelFunctionHint)
        XCTAssertEqual(controller.thumbWheelSpeedSlider.identifier, ID.thumbWheelSpeed)
        XCTAssertEqual(controller.thumbWheelReverseSwitch.identifier, ID.thumbWheelReverse)
        XCTAssertEqual(controller.thumbWheelFollowSwitch.identifier, ID.thumbWheelFollow)
        XCTAssertEqual(controller.thumbWheelNote.identifier, ID.thumbWheelNote)
        XCTAssertEqual(controller.keyBindButtons.map(\.identifier), ScrollHoldKey.allCases.map(ID.key))
        XCTAssertEqual(controller.keyClearButtons.map(\.identifier), ScrollHoldKey.allCases.map(ID.keyClear))
        XCTAssertEqual(controller.resetToDefaultsButton.identifier, ID.reset)
    }

    func testControlsComeInTheAgreedOrder() throws {
        let controller = makeController(advanced: true)
        controller.view.layoutSubtreeIfNeeded()
        var order: [NSView] = [
            controller.previewView, controller.smoothSwitch, controller.feelControl,
            controller.scrollSpeedSlider, controller.reverseSwitch,
        ]
        // The thumb wheel and the line under its box under the main box, then the keys,
        // "Advanced" last.
        order.append(contentsOf: [
            controller.thumbWheelFunctionPopUp, controller.thumbWheelReverseSwitch, controller.thumbWheelSpeedSlider,
            controller.thumbWheelNote,
        ] as [NSView])
        order.append(contentsOf: controller.keyBindButtons)
        order.append(contentsOf: [
            controller.advancedButton, controller.glideTimeSlider, controller.smallestStepSlider,
            controller.trackpadEventsSwitch, controller.reverseScreenZoomSwitch,
        ] as [NSView])
        order.append(controller.resetToDefaultsButton)
        let tops: [CGFloat] = order.map { frame(of: $0, in: controller).maxY }
        XCTAssertEqual(tops, tops.sorted(by: >), "from the top of the pane down")
        XCTAssertEqual(Set(tops).count, tops.count)

        // The preview is the first thing on the tab, as wide as the boxes.
        let margin = PreferencesGroupedForm.margin
        let width = PreferencesScrollingViewController.paneWidth
        let preview = frame(of: controller.previewView, in: controller)
        XCTAssertEqual(controller.view.bounds.maxY - preview.maxY, margin, accuracy: 0.5)
        XCTAssertEqual(preview.minX, margin, accuracy: 0.5)
        XCTAssertEqual(preview.width, width - 2 * margin, accuracy: 0.5)
        XCTAssertEqual(preview.height, ScrollPreviewView.preferredHeight, accuracy: 0.5)

        // "Reset to defaults" is the last thing on the tab, under the boxes at the right edge.
        let reset = frame(of: controller.resetToDefaultsButton, in: controller)
        XCTAssertEqual(reset.maxX, width - margin, accuracy: 1)
        XCTAssertEqual(reset.minY, margin, accuracy: 1)
        let advancedBox = frame(of: controller.advancedSection.box, in: controller)
        XCTAssertEqual(advancedBox.minY - reset.maxY, PreferencesGroupedForm.sectionSpacing, accuracy: 1)
        // "Thumb wheel" under the main box and "While you hold a key" under its line, both
        // titles a section's gap under what is above them; the line close under its box;
        // "Advanced" a box's gap under the keys.
        let basicBox = frame(of: controller.sections[0].box, in: controller)
        let keysBox = frame(of: controller.keysSection.box, in: controller)
        let keysTitle = frame(of: try XCTUnwrap(controller.keysSection.titleLabel), in: controller)
        let thumbWheelTitle = frame(of: try XCTUnwrap(controller.thumbWheelSection.titleLabel), in: controller)
        let thumbWheelBox = frame(of: controller.thumbWheelSection.box, in: controller)
        let note = frame(of: try XCTUnwrap(controller.thumbWheelNote.superview), in: controller)
        XCTAssertEqual(basicBox.minY - thumbWheelTitle.maxY, PreferencesGroupedForm.sectionSpacing, accuracy: 1)
        XCTAssertEqual(thumbWheelTitle.minY - thumbWheelBox.maxY, PreferencesGroupedForm.sectionTitleSpacing, accuracy: 1)
        XCTAssertEqual(thumbWheelBox.minY - note.maxY, PreferencesGroupedForm.noteSpacing, accuracy: 1)
        XCTAssertEqual(note.minY - keysTitle.maxY, PreferencesGroupedForm.sectionSpacing, accuracy: 1)
        XCTAssertEqual(keysTitle.minY - keysBox.maxY, PreferencesGroupedForm.sectionTitleSpacing, accuracy: 1)
        XCTAssertEqual(keysBox.minY - advancedBox.maxY, PreferencesGroupedForm.boxSpacing, accuracy: 1)

        // Closed, it moves up under the box of "Advanced", which stays under the keys.
        send(controller.advancedButton)
        controller.view.setFrameSize(controller.view.fittingSize)
        controller.view.layoutSubtreeIfNeeded()
        let closedReset = frame(of: controller.resetToDefaultsButton, in: controller)
        let closedAdvancedBox = frame(of: controller.advancedSection.box, in: controller)
        XCTAssertEqual(closedAdvancedBox.minY - closedReset.maxY, PreferencesGroupedForm.sectionSpacing, accuracy: 1)
        XCTAssertEqual(closedReset.minY, margin, accuracy: 1)
        let closedKeysBox = frame(of: controller.keysSection.box, in: controller)
        XCTAssertEqual(closedKeysBox.minY - closedAdvancedBox.maxY, PreferencesGroupedForm.boxSpacing, accuracy: 1)
    }

    func testRowsAreGroupedInFourBoxes() {
        let controller = makeController(advanced: true)
        XCTAssertEqual(controller.sections.count, 4)
        let boxes = controller.sections.map(\.box)
        XCTAssertEqual(boxes[0].rows, [
            controller.smoothRow, controller.feelRow, controller.speedRow, controller.reverseRow, controller.reverseSidewaysRow,
        ])
        XCTAssertEqual(boxes[1].rows, [
            controller.thumbWheelFunctionRow, controller.thumbWheelReverseRow, controller.thumbWheelFollowRow, controller.thumbWheelSpeedRow,
        ])
        XCTAssertEqual(boxes[2].rows, controller.keyRows)
        XCTAssertEqual(boxes[3].rows, [
            controller.advancedRow, controller.glideTimeRow, controller.smallestStepRow, controller.trackpadEventsRow,
            controller.reverseScreenZoomRow,
        ])
        XCTAssertEqual(controller.keyRows.count, ScrollHoldKey.allCases.count)

        // The keys' box and the thumb wheel's have a title above them, the small title of
        // System Settings.
        XCTAssertNil(controller.sections[0].titleLabel)
        XCTAssertNil(controller.advancedSection.titleLabel)
        XCTAssertEqual(controller.keysSection.titleLabel?.stringValue, "While you hold a key")
        XCTAssertEqual(controller.thumbWheelSection.titleLabel?.stringValue, "Thumb wheel")
        XCTAssertTrue(controller.sections[1] === controller.thumbWheelSection)
        XCTAssertTrue(controller.sections[2] === controller.keysSection)
        XCTAssertTrue(controller.sections[3] === controller.advancedSection)
        XCTAssertEqual(controller.thumbWheelFunctionRow.title, "Action")
        XCTAssertEqual(controller.thumbWheelSpeedRow.title, "Speed")
        XCTAssertEqual(controller.thumbWheelReverseRow.title, "Reverse direction")
        XCTAssertEqual(controller.thumbWheelFollowRow.title, "Follow the wheel")
        XCTAssertEqual(controller.thumbWheelFunctionPopUp.accessibilityLabel(), "Action")
        XCTAssertEqual(controller.thumbWheelFunctionPopUp.accessibilityHelp(), "Scrolls sideways.")
        XCTAssertEqual(controller.thumbWheelSpeedSlider.accessibilityLabel(), "Speed")
        XCTAssertEqual(controller.thumbWheelReverseSwitch.accessibilityLabel(), "Reverse direction")
        XCTAssertEqual(controller.thumbWheelReverseSwitch.accessibilityHelp(), "Swaps the two directions: the wheel scrolls sideways the other way.")
        XCTAssertEqual(controller.thumbWheelFollowSwitch.accessibilityLabel(), "Follow the wheel")
        XCTAssertEqual(controller.thumbWheelFollowSwitch.controlSize, PreferencesGroupedForm.switchControlSize)
        XCTAssertEqual(controller.thumbWheelSpeedRow.lowEndLabel?.stringValue, "Slow")
        XCTAssertEqual(controller.thumbWheelSpeedRow.highEndLabel?.stringValue, "Fast")
        XCTAssertEqual(controller.thumbWheelReverseSwitch.controlSize, PreferencesGroupedForm.switchControlSize)

        // Each row is one setting, named by its title; its control is named the same.
        XCTAssertEqual(controller.smoothRow.title, "Smooth scrolling")
        XCTAssertEqual(controller.feelRow.title, "Feel")
        XCTAssertEqual(controller.speedRow.title, "Speed")
        XCTAssertEqual(controller.reverseRow.title, "Reverse wheel direction")
        XCTAssertEqual(controller.glideTimeRow.title, "Glide time")
        XCTAssertEqual(controller.smallestStepRow.title, "Smallest step")
        XCTAssertEqual(controller.trackpadEventsRow.title, "Trackpad-style scrolling (Beta)")
        XCTAssertEqual(controller.reverseScreenZoomRow.title, "Reverse screen zoom")
        XCTAssertEqual(controller.keyRows.map(\.title), ["Scroll faster", "Scroll slower", "Scroll sideways", "Zoom", "Pause smoothing"])
        XCTAssertEqual(controller.smoothSwitch.accessibilityLabel(), "Smooth scrolling")
        XCTAssertEqual(controller.reverseSwitch.accessibilityLabel(), "Reverse wheel direction")
        XCTAssertEqual(controller.trackpadEventsSwitch.accessibilityLabel(), "Trackpad-style scrolling (Beta)")
        XCTAssertEqual(controller.reverseScreenZoomSwitch.accessibilityLabel(), "Reverse screen zoom")
        XCTAssertEqual(controller.glideTimeSlider.accessibilityLabel(), "Glide time")
        XCTAssertEqual(controller.smoothSwitch.accessibilityHelp(), text("scrolling-smooth-hint"))
        for (index, button) in controller.keyBindButtons.enumerated() {
            XCTAssertTrue(button.accessibilityTitleUIElement() as? NSTextField === controller.keyRows[index].titleLabel)
            XCTAssertEqual(button.accessibilityHelp(), text(ScrollHoldKey.allCases[index].hintKey))
        }

        // Feel puts its five presets under its text; the others keep the control on the right.
        XCTAssertEqual(controller.feelRow.placement, .below)
        XCTAssertTrue(controller.feelRow.accessory === controller.feelControl)
        XCTAssertTrue(controller.feelRow.explanationLabel === controller.feelHintLabel)
        XCTAssertEqual(controller.speedRow.lowEndLabel?.stringValue, "Slow")
        XCTAssertEqual(controller.speedRow.highEndLabel?.stringValue, "Fast")
        XCTAssertEqual(controller.glideTimeRow.lowEndLabel?.stringValue, "Shorter")
        XCTAssertEqual(controller.glideTimeRow.highEndLabel?.stringValue, "Longer")
        XCTAssertEqual(controller.smallestStepRow.lowEndLabel?.stringValue, "Smaller")
        XCTAssertEqual(controller.smallestStepRow.highEndLabel?.stringValue, "Larger")
    }

    func testTextsOfTheTab() {
        let controller = makeController(advanced: true)
        XCTAssertEqual(controller.advancedButton.title, "Advanced")
        XCTAssertEqual(controller.resetToDefaultsButton.title, "Reset to Defaults")

        let shown = allSubviews(of: controller.view).compactMap { ($0 as? NSTextField)?.stringValue }
        let expected = [
            "Smooth scrolling", "Feel", "Speed", "Slow", "Fast", "Reverse wheel direction",
            "Reverse sideways scrolling too", text("scrolling-reverse-sideways-hint"),
            "Glide time", "Shorter", "Longer", "Smallest step", "Smaller", "Larger",
            "Trackpad-style scrolling (Beta)", "Reverse screen zoom", "While you hold a key",
            "Scroll faster", "Scroll slower", "Scroll sideways", "Zoom", "Pause smoothing",
            text("scrolling-smooth-hint"), text("scrolling-speed-hint"), text("scrolling-reverse-hint"),
            text("scrolling-glide-time-hint"), text("scrolling-step-hint"), text("scrolling-trackpad-events-hint"),
            "For the zoom macOS makes while you hold a key and turn the wheel "
                + "(System Settings › Accessibility › Zoom). Scrolling stays as it is.",
            text("scrolling-key-faster-hint"), text("scrolling-key-slower-hint"),
            text("scrolling-key-sideways-hint"), text("scrolling-key-zoom-hint"), text("scrolling-key-pause-hint"),
            "Thumb wheel", "Action", "Scrolls sideways.", "How far a turn scrolls sideways.",
            "Reverse direction", "Swaps the two directions: the wheel scrolls sideways the other way.",
            "For the sideways wheel: an MX Master's thumb wheel, or a wheel that tilts.",
        ]
        for line in expected {
            XCTAssertTrue(shown.contains(line), "\"\(line)\" is not on the tab")
        }
        // Nothing of the old tabs is left: no label column, no checkboxes.
        let old = [
            "Step", "Duration", "Dash Key", "Toggle Key", "Block Key", "Presets & Fast Scrolling…", "Preset",
            "Mouse wheel", "Direction", "Apps",
        ]
        for line in old {
            XCTAssertFalse(shown.contains(line), "\"\(line)\" is still on the tab")
        }
        XCTAssertFalse(allSubviews(of: controller.view).contains { $0 is NSStepper })
        // The one pop-up is the thumb wheel's.
        XCTAssertEqual(allSubviews(of: controller.view).compactMap { $0 as? NSPopUpButton }, [controller.thumbWheelFunctionPopUp])
        // The checkboxes became switches: the only buttons left are these.
        let buttons = Set(allSubviews(of: controller.view).compactMap { $0 as? NSButton }.map(ObjectIdentifier.init))
        let expectedButtons = [controller.advancedButton!, controller.resetToDefaultsButton!, controller.thumbWheelFunctionPopUp!]
            + controller.keyBindButtons + controller.keyClearButtons
        XCTAssertEqual(buttons, Set(expectedButtons.map(ObjectIdentifier.init)))
        // (One stands in the thumb wheel's box only for Switch Desktops; one is the sideways
        // direction's, one the screen zoom's.)
        XCTAssertEqual(allSubviews(of: controller.view).compactMap { $0 as? NSSwitch }.count, 7)
    }

    // MARK: - Smooth scrolling

    func testSmoothSwitchWritesSmooth() {
        let controller = makeController()
        XCTAssertEqual(controller.smoothSwitch.state, .on, "on by default")

        set(controller.smoothSwitch, false)
        XCTAssertFalse(Options.shared.scroll.smooth)
        set(controller.smoothSwitch, true)
        XCTAssertTrue(Options.shared.scroll.smooth)

        Options.shared.scroll.smooth = false
        controller.syncViewWithOptions()
        XCTAssertEqual(controller.smoothSwitch.state, .off)
    }

    func testWithoutSmoothingOnlyDirectionAndKeysStayEditable() {
        let controller = makeController(advanced: true)
        let smoothOnly: [NSControl] = [
            controller.feelControl, controller.scrollSpeedSlider, controller.glideTimeSlider,
            controller.smallestStepSlider, controller.trackpadEventsSwitch,
        ]
        XCTAssertTrue(smoothOnly.allSatisfy(\.isEnabled))

        set(controller.smoothSwitch, false)

        XCTAssertTrue(smoothOnly.allSatisfy { !$0.isEnabled })
        // The rows dim with them: title, explanation and the words around the slider.
        let dimmed: [PreferencesGroupRow] = [
            controller.feelRow, controller.speedRow, controller.glideTimeRow,
            controller.smallestStepRow, controller.trackpadEventsRow,
        ]
        for row in dimmed {
            XCTAssertFalse(row.isEnabled, row.title)
            XCTAssertEqual(row.titleLabel.textColor, .tertiaryLabelColor, row.title)
            XCTAssertEqual(row.explanationLabel.textColor, .tertiaryLabelColor, row.title)
        }
        XCTAssertEqual(controller.scrollSpeedValueLabel.textColor, .tertiaryLabelColor)
        XCTAssertEqual(controller.speedRow.lowEndLabel?.textColor, .tertiaryLabelColor)
        XCTAssertTrue(controller.smoothRow.isEnabled)
        XCTAssertEqual(controller.reverseRow.titleLabel.textColor, .labelColor)
        XCTAssertTrue(controller.smoothSwitch.isEnabled)
        XCTAssertTrue(controller.reverseSwitch.isEnabled)
        XCTAssertTrue(controller.reverseScreenZoomSwitch.isEnabled, "the screen's zoom has nothing to do with smoothing")
        XCTAssertEqual(controller.reverseScreenZoomRow.titleLabel.textColor, .labelColor)
        XCTAssertTrue(controller.keyBindButtons.allSatisfy(\.isEnabled))
        // Every key that is set can be cleared ("Scroll slower" and "Zoom" have none to clear).
        XCTAssertEqual(controller.keyClearButtons.map(\.isEnabled), [true, false, true, false, true])
        XCTAssertTrue(controller.advancedButton.isEnabled)
        // The thumb wheel stays editable: an app with its own settings may still smooth it.
        XCTAssertTrue(controller.thumbWheelSpeedRow.isEnabled)
        XCTAssertTrue(controller.thumbWheelSpeedSlider.isEnabled)
        XCTAssertEqual(controller.thumbWheelSpeedRow.explanation, "Applies where Smooth scrolling is on.")
        XCTAssertTrue(controller.thumbWheelFunctionPopUp.isEnabled)
        XCTAssertTrue(controller.thumbWheelReverseSwitch.isEnabled)
        // What was chosen still shows.
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.smooth.rawValue)

        set(controller.smoothSwitch, true)
        XCTAssertTrue(smoothOnly.allSatisfy(\.isEnabled))
        XCTAssertTrue(dimmed.allSatisfy(\.isEnabled))
        XCTAssertTrue(controller.thumbWheelSpeedSlider.isEnabled)
        XCTAssertEqual(controller.thumbWheelSpeedRow.explanation, "How far a turn scrolls sideways.")
        XCTAssertEqual(controller.speedRow.titleLabel.textColor, .labelColor)
        XCTAssertEqual(controller.scrollSpeedValueLabel.textColor, .labelColor)
    }

    // MARK: - Feel and glide time

    func testFeelShowsTheFivePresetsWithSmoothSelected() {
        let controller = makeController()
        let feel = controller.feelControl!
        XCTAssertEqual(feel.segmentCount, 5)
        XCTAssertEqual((0..<5).map { feel.label(forSegment: $0) }, ["Direct", "Quick", "Smooth", "Glide", "Float"])
        XCTAssertEqual(feel.selectedSegment, ScrollFeel.smooth.rawValue)
        XCTAssertEqual(controller.feelHintLabel.stringValue, ScrollFeel.smooth.localizedHint)
        XCTAssertEqual(feel.accessibilityLabel(), "Feel")
    }

    func testEveryFeelRoundTrips() {
        let controller = makeController(advanced: true)
        for feel in ScrollFeel.allCases {
            // Picking it writes its Duration and moves the glide time slider.
            choose(feel, in: controller)
            XCTAssertEqual(Options.shared.scroll.duration, feel.duration, "\(feel)")
            XCTAssertEqual(controller.glideTimeSlider.doubleValue, feel.duration, accuracy: 1e-9, "\(feel)")
            XCTAssertEqual(controller.glideTimeValueLabel.stringValue, "", "no number")
            XCTAssertEqual(controller.glideTimeSlider.accessibilityValueDescription(), ScrollingSlider.glideTime.spokenValue(for: feel.duration))
            XCTAssertEqual(controller.feelHintLabel.stringValue, feel.localizedHint, "\(feel)")

            // And a stored Duration of that value selects it again.
            Options.shared.scroll.duration = 1.5
            controller.syncViewWithOptions()
            XCTAssertEqual(controller.feelControl.selectedSegment, -1)
            Options.shared.scroll.duration = feel.duration
            controller.syncViewWithOptions()
            XCTAssertEqual(controller.feelControl.selectedSegment, feel.rawValue, "\(feel)")
        }
    }

    func testFeelOnlyWritesDuration() throws {
        let controller = makeController()
        Options.shared.scroll.speed = 6.5
        let before = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Options.shared.scroll)) as? [String: AnyHashable])

        choose(.float, in: controller)

        var after = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Options.shared.scroll)) as? [String: AnyHashable])
        XCTAssertEqual(after["duration"], 4.6 as AnyHashable)
        after["duration"] = before["duration"]
        XCTAssertEqual(after, before)
    }

    func testGlideTimeOffAPresetLeavesFeelWithNothingSelected() {
        let controller = makeController(advanced: true)
        let slider = controller.glideTimeSlider!
        XCTAssertEqual(slider.minValue, 1)
        XCTAssertEqual(slider.maxValue, 5)
        XCTAssertEqual(slider.doubleValue, 3.69, accuracy: 1e-9)

        drag(slider, to: 3.904)

        XCTAssertEqual(Options.shared.scroll.duration, 3.9, "rounded to the 0.05 grid")
        XCTAssertEqual(controller.feelControl.selectedSegment, -1)
        XCTAssertEqual(controller.feelHintLabel.stringValue, ScrollFeel.customHint)
        XCTAssertEqual(controller.glideTimeValueLabel.stringValue, "")
        XCTAssertEqual(controller.glideTimeSlider.accessibilityValueDescription(), ScrollingSlider.glideTime.spokenValue(for: 3.9))

        // Back on a preset's value the preset is selected again: the two never disagree.
        drag(slider, to: 4.35)
        XCTAssertEqual(Options.shared.scroll.duration, 4.35)
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.glide.rawValue)
        XCTAssertEqual(controller.feelHintLabel.stringValue, ScrollFeel.glide.localizedHint)

        // The ends of the old Duration range.
        drag(slider, to: 0.2)
        XCTAssertEqual(Options.shared.scroll.duration, 1)
        drag(slider, to: 7)
        XCTAssertEqual(Options.shared.scroll.duration, 5)
        XCTAssertEqual(controller.feelControl.selectedSegment, -1)
    }

    func testACustomDurationShowsAsCustomWhenTheTabOpens() {
        Options.shared.scroll.duration = 2.6
        let controller = makeController()
        XCTAssertEqual(controller.feelControl.selectedSegment, -1)
        XCTAssertEqual(controller.feelHintLabel.stringValue, ScrollFeel.customHint)
        XCTAssertEqual(controller.glideTimeSlider.doubleValue, 2.6, accuracy: 1e-9)
    }

    // MARK: - Speed and smallest step

    func testSpeedSliderWritesSpeedOverTheFullRange() {
        let controller = makeController()
        let slider = controller.scrollSpeedSlider!
        XCTAssertEqual(slider.minValue, 1)
        XCTAssertEqual(slider.maxValue, 10, "the old range: the default of 6.5 lies above 5")
        XCTAssertEqual(slider.doubleValue, 6.5, accuracy: 1e-9)
        XCTAssertEqual(controller.scrollSpeedValueLabel.stringValue, speedText(6.5))
        XCTAssertTrue(speedText(6.5).hasSuffix("×"), "a factor")
        XCTAssertEqual(slider.accessibilityValueDescription(), speedText(6.5))
        XCTAssertEqual(slider.accessibilityLabel(), "Speed")
        // A tick at every whole number; the value moves in halves between them.
        XCTAssertEqual(slider.numberOfTickMarks, 10)
        XCTAssertEqual(slider.tickMarkPosition, .below)
        XCTAssertFalse(slider.allowsTickMarkValuesOnly)

        drag(slider, to: 3.14)
        XCTAssertEqual(Options.shared.scroll.speed, 3, "rounded to halves")
        XCTAssertEqual(controller.scrollSpeedValueLabel.stringValue, speedText(3))
        drag(slider, to: 3.3)
        XCTAssertEqual(Options.shared.scroll.speed, 3.5)
        XCTAssertEqual(controller.scrollSpeedValueLabel.stringValue, speedText(3.5))

        drag(slider, to: 10)
        XCTAssertEqual(Options.shared.scroll.speed, 10)
        XCTAssertEqual(controller.scrollSpeedValueLabel.stringValue, speedText(10))
        controller.view.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(
            controller.scrollSpeedValueLabel.fittingSize.width, controller.scrollSpeedValueLabel.frame.width,
            "the longest value fits its column"
        )
        drag(slider, to: 1)
        XCTAssertEqual(Options.shared.scroll.speed, 1)
    }

    func testSmallestStepSliderWritesStep() {
        let controller = makeController(advanced: true)
        let slider = controller.smallestStepSlider!
        XCTAssertEqual(slider.minValue, 0.01)
        XCTAssertEqual(slider.maxValue, 100)
        XCTAssertEqual(slider.doubleValue, 33.6, accuracy: 1e-9)
        XCTAssertEqual(controller.smallestStepValueLabel.stringValue, "", "no number: the ends say which way is which")
        XCTAssertEqual(slider.accessibilityValueDescription(), ScrollingSlider.smallestStep.spokenValue(for: 33.6))
        XCTAssertEqual(slider.accessibilityLabel(), "Smallest step")
        XCTAssertEqual(slider.numberOfTickMarks, 11, "a tick every 10")
        XCTAssertFalse(slider.allowsTickMarkValuesOnly)

        drag(slider, to: 12.34)
        XCTAssertEqual(Options.shared.scroll.step, 12, "whole numbers")
        XCTAssertEqual(slider.accessibilityValueDescription(), ScrollingSlider.smallestStep.spokenValue(for: 12))
        drag(slider, to: 0.3)
        XCTAssertEqual(Options.shared.scroll.step, 0.01, "the far left keeps the range's lowest value")
        XCTAssertEqual(slider.accessibilityValueDescription(), ScrollingSlider.smallestStep.spokenValue(for: 0.01))
        drag(slider, to: 12)
        XCTAssertEqual(Options.shared.scroll.duration, 3.69, "nothing else moves")
        XCTAssertEqual(Options.shared.scroll.speed, 6.5)
    }

    /// Speed shows its factor in the user's locale; Glide time and Smallest step show no
    /// number, and VoiceOver reads how far along each of them the knob is.
    func testOnlySpeedShowsANumberAndItFollowsTheLocale() {
        let english = Locale(identifier: "en_US")
        let slovenian = Locale(identifier: "sl_SI")
        XCTAssertEqual(ScrollingSlider.speed.shownText(for: 6.3, locale: english), "6.3×")
        XCTAssertEqual(ScrollingSlider.speed.shownText(for: 10, locale: english), "10.0×")
        XCTAssertEqual(ScrollingSlider.speed.shownText(for: 1, locale: english), "1.0×")
        XCTAssertEqual(ScrollingSlider.speed.shownText(for: 6.31, locale: english), "6.31×", "a value off the grid is not shown as another")
        XCTAssertEqual(ScrollingSlider.speed.shownText(for: 6.3, locale: slovenian), "6,3×", "a decimal comma")
        XCTAssertEqual(ScrollingSlider.speed.shownText(for: 7.5, locale: Locale(identifier: "de_DE")), "7,5×")
        XCTAssertEqual(ScrollingSlider.speed.spokenValue(for: 6.3, locale: english), "6.3×", "VoiceOver reads what is shown")

        for slider in [ScrollingSlider.glideTime, .smallestStep] {
            let range = slider.setting.range
            for value in [range.lowerBound, (range.lowerBound + range.upperBound) / 2, range.upperBound] {
                XCTAssertEqual(slider.shownText(for: value, locale: english), "", "\(slider) shows no number")
            }
        }
        XCTAssertEqual(ScrollingSlider.glideTime.spokenValue(for: 1, locale: english), "0%")
        XCTAssertEqual(ScrollingSlider.glideTime.spokenValue(for: 3.69, locale: english), "67%")
        XCTAssertEqual(ScrollingSlider.glideTime.spokenValue(for: 5, locale: english), "100%")
        XCTAssertEqual(ScrollingSlider.smallestStep.spokenValue(for: 33.6, locale: english), "34%")
        XCTAssertEqual(ScrollingSlider.smallestStep.spokenValue(for: 250, locale: english), "100%", "kept on the slider")
        XCTAssertEqual(ScrollingSlider.smallestStep.spokenValue(for: .nan, locale: english), "0%")
        XCTAssertTrue(ScrollingSlider.glideTime.spokenValue(for: 3.69, locale: slovenian).hasPrefix("67"))
        XCTAssertEqual(ScrollingSlider.allCases.map(\.setting), [.speed, .glideTime, .smallestStep])
    }

    // MARK: - Values off the grid

    /// Speed and Duration tuned by feel (values off the sliders' steps): the steps must not move them.
    func testStoredValuesOffTheGridAreShownAndNeverRewritten() throws {
        let scroll = Options.shared.scroll
        scroll.speed = 6.31
        scroll.duration = 3.687
        scroll.step = 33.6
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let before = try encoder.encode(scroll)

        let controller = makeController(advanced: true)
        controller.viewWillAppear()
        controller.setAdvancedExpanded(false)
        controller.setAdvancedExpanded(true)
        controller.syncViewWithOptions()

        XCTAssertEqual(
            String(decoding: try encoder.encode(Options.shared.scroll), as: UTF8.self),
            String(decoding: before, as: UTF8.self),
            "loading and showing writes nothing"
        )
        XCTAssertEqual(controller.scrollSpeedSlider.doubleValue, 6.31, accuracy: 1e-9, "the knob shows the value itself")
        XCTAssertEqual(controller.scrollSpeedValueLabel.stringValue, speedText(6.31), "not shown as 6.3, which it is not")
        XCTAssertEqual(controller.glideTimeSlider.doubleValue, 3.687, accuracy: 1e-9)
        XCTAssertEqual(controller.glideTimeValueLabel.stringValue, "")
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.smooth.rawValue, "3.687 reads as Smooth")
        XCTAssertEqual(controller.smallestStepSlider.doubleValue, 33.6, accuracy: 1e-9)
        XCTAssertEqual(controller.smallestStepValueLabel.stringValue, "")

        // The same for an app with values of its own.
        let application = makeApplication(inherit: false)
        application.scroll.speed = 6.31
        application.scroll.duration = 3.687
        let perApp = makeController(target: application, advanced: true)
        perApp.syncViewWithOptions()
        XCTAssertEqual(application.scroll.speed, 6.31)
        XCTAssertEqual(application.scroll.duration, 3.687)
        XCTAssertEqual(perApp.scrollSpeedSlider.numberOfTickMarks, 10)
        XCTAssertEqual(perApp.glideTimeSlider.numberOfTickMarks, 9)
        XCTAssertEqual(perApp.smallestStepSlider.numberOfTickMarks, 11)

        // Only a move of the slider writes a value of the grid.
        let speed = try XCTUnwrap(controller.scrollSpeedSlider as? PreferencesSlider)
        XCTAssertTrue(speed.moveKnob(by: 1))
        XCTAssertEqual(Options.shared.scroll.speed, 6.5, "an arrow key goes to the next half")
        XCTAssertEqual(Options.shared.scroll.duration, 3.687, "the other sliders keep their values")
        XCTAssertEqual(Options.shared.scroll.step, 33.6)
        XCTAssertTrue(speed.moveKnob(by: 1))
        XCTAssertEqual(Options.shared.scroll.speed, 7)
    }

    func testEachSliderWritesValuesOfItsGrid() throws {
        let controller = makeController(advanced: true)
        let sliders: [(NSSlider, ScrollSliderSetting, () -> Double)] = [
            (controller.scrollSpeedSlider, .speed, { Options.shared.scroll.speed }),
            (controller.glideTimeSlider, .glideTime, { Options.shared.scroll.duration }),
            (controller.smallestStepSlider, .smallestStep, { Options.shared.scroll.step }),
        ]
        for (slider, setting, stored) in sliders {
            for fraction in stride(from: 0.0, through: 1.0, by: 0.037) {
                drag(slider, to: setting.range.lowerBound + fraction * (setting.range.upperBound - setting.range.lowerBound))
                let value = stored()
                XCTAssertEqual(setting.snapped(value), value, "\(setting.range) \(fraction)")
                XCTAssertEqual(slider.doubleValue, value, accuracy: 1e-9, "the knob sits on the value it wrote")
            }
        }

        // A stop of the glide time slider next to a preset selects that preset.
        drag(controller.glideTimeSlider, to: 3.16)
        XCTAssertEqual(Options.shared.scroll.duration, 3.15)
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.quick.rawValue)
        drag(controller.glideTimeSlider, to: 3.7)
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.smooth.rawValue)
        drag(controller.glideTimeSlider, to: 3.65)
        XCTAssertEqual(controller.feelControl.selectedSegment, -1, "two steps from Smooth is custom")
        // Picking a preset still writes its own Duration, off the slider's grid.
        choose(.quick, in: controller)
        XCTAssertEqual(Options.shared.scroll.duration, 3.13)
        XCTAssertEqual(controller.glideTimeSlider.doubleValue, 3.13, accuracy: 1e-9)

        // Arrow keys: one step of each slider's grid.
        let glide = try XCTUnwrap(controller.glideTimeSlider as? PreferencesSlider)
        XCTAssertTrue(glide.moveKnob(by: 1))
        XCTAssertEqual(Options.shared.scroll.duration, 3.15)
        XCTAssertTrue(glide.moveKnob(by: -1))
        XCTAssertEqual(Options.shared.scroll.duration, 3.1)
        Options.shared.scroll.step = OPTIONS_SCROLL_DEFAULT().step
        controller.syncViewWithOptions()
        let step = try XCTUnwrap(controller.smallestStepSlider as? PreferencesSlider)
        XCTAssertTrue(step.moveKnob(by: -1))
        XCTAssertEqual(Options.shared.scroll.step, 33, "from the default 33.6 down to the next whole number")
    }

    // MARK: - Direction

    func testReverseSwitchTurnsEverythingOnOrTheMainFlagOff() {
        let scroll = Options.shared.scroll
        scroll.reverse = false
        scroll.reverseVertical = false
        scroll.reverseHorizontal = false
        let controller = makeController()
        XCTAssertEqual(controller.reverseSwitch.state, .off)

        set(controller.reverseSwitch, true)
        XCTAssertTrue(scroll.reverse)
        XCTAssertTrue(scroll.reverseVertical)
        XCTAssertTrue(scroll.reverseHorizontal)
        XCTAssertEqual(controller.reverseSwitch.state, .on)

        set(controller.reverseSwitch, false)
        XCTAssertFalse(scroll.reverse)
        XCTAssertTrue(scroll.reverseVertical, "off only clears the main flag")
        XCTAssertTrue(scroll.reverseHorizontal)
        XCTAssertEqual(controller.reverseSwitch.state, .off)
    }

    // MARK: - Trackpad-style events

    /// The row of "Trackpad-style scrolling" says what it needs where macOS cannot do it, and
    /// its switch is dimmed there: one switch for every app, nothing under it.
    func testTheTrackpadStyleRow_isForMacOS27AndLater() {
        let controller = makeController(advanced: true)
        let here = ScrollHardwareRecord.isTriedHere
        XCTAssertEqual(here, ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27)
        XCTAssertEqual(controller.trackpadEventsRow.explanation,
                       text(here ? "scrolling-trackpad-events-hint" : "scrolling-trackpad-events-old-macos-hint"))
        XCTAssertEqual(controller.trackpadEventsSwitch.isEnabled, here)
    }

    func testTrackpadStyleEventsIsAPlainSwitchThatLeavesDurationAlone() {
        let controller = makeController(advanced: true)
        XCTAssertEqual(controller.trackpadEventsSwitch.state, .off, "off by default")

        let durations: [Double] = ScrollFeel.allCases.map(\.duration) + [1.0, 2.6, 5.0]
        for duration in durations {
            Options.shared.scroll.duration = duration
            controller.syncViewWithOptions()

            set(controller.trackpadEventsSwitch, true)
            XCTAssertTrue(Options.shared.scroll.smoothSimTrackpad)
            XCTAssertEqual(Options.shared.scroll.duration, duration, "on at \(duration)")
            XCTAssertEqual(controller.glideTimeSlider.doubleValue, duration, accuracy: 1e-9)

            set(controller.trackpadEventsSwitch, false)
            XCTAssertFalse(Options.shared.scroll.smoothSimTrackpad)
            XCTAssertEqual(Options.shared.scroll.duration, duration, "off at \(duration)")
        }
    }

    // MARK: - Keys

    /// Whether an accessibility client finds the button: itself or its cell, which is the
    /// element of a button by default. (The button alone was asked here, and a hidden one
    /// that had its cell in the tree passed for one that was out of it.)
    private func isInTheAccessibilityTree(_ button: NSButton) -> Bool {
        return !NSAccessibility.unignoredChildren(from: [button]).isEmpty
    }

    func testKeyRowsShowTheStoredKeysAndClearThem() {
        let controller = makeController(advanced: true)
        XCTAssertEqual(controller.keyBindButtons.map(\.title), ["⌥", "None", "⇧", "None", "⌘"],
                       "the default keys, named as the Buttons pane names them; \"Scroll slower\" and \"Zoom\" have none")
        let keyless = [ScrollHoldKey.slower.rawValue, ScrollHoldKey.zoom.rawValue]
        for (index, clear) in controller.keyClearButtons.enumerated() {
            // Three keys to clear; nothing to clear on the rows without a key.
            XCTAssertEqual(clear.isEnabled, !keyless.contains(index))
            XCTAssertEqual(clear.alphaValue, keyless.contains(index) ? 0 : 1)
            XCTAssertEqual(isInTheAccessibilityTree(clear), !keyless.contains(index))
        }
        XCTAssertEqual(
            controller.keyClearButtons.map { $0.accessibilityLabel() },
            ["Clear key for Scroll faster", "Clear key for Scroll slower", "Clear key for Scroll sideways", "Clear key for Zoom",
             "Clear key for Pause smoothing"],
            "VoiceOver tells the five apart"
        )

        send(controller.keyClearButtons[ScrollHoldKey.sideways.rawValue])

        XCTAssertNil(Options.shared.scroll.toggle)
        XCTAssertNotNil(Options.shared.scroll.dash)
        XCTAssertNotNil(Options.shared.scroll.block)
        XCTAssertEqual(controller.keyBindButtons.map(\.title), ["⌥", "None", "None", "None", "⌘"])
        let cleared = controller.keyClearButtons[ScrollHoldKey.sideways.rawValue]
        XCTAssertFalse(cleared.isEnabled)
        XCTAssertEqual(cleared.alphaValue, 0, "nothing to clear")
        XCTAssertFalse(isInTheAccessibilityTree(cleared), "a hidden button is not in the accessibility tree")
        XCTAssertTrue(isInTheAccessibilityTree(controller.keyClearButtons[ScrollHoldKey.faster.rawValue]))

        send(controller.keyClearButtons[ScrollHoldKey.faster.rawValue])
        send(controller.keyClearButtons[ScrollHoldKey.pause.rawValue])
        XCTAssertNil(Options.shared.scroll.dash)
        XCTAssertNil(Options.shared.scroll.block)
        XCTAssertFalse(controller.keyClearButtons.contains { isInTheAccessibilityTree($0) })

        // A key again: the button is back in the tree.
        Options.shared.scroll.dash = ScrollHotkey(type: .keyboard, code: KeyCode.optionL)
        controller.syncViewWithOptions()
        XCTAssertTrue(isInTheAccessibilityTree(controller.keyClearButtons[ScrollHoldKey.faster.rawValue]))
    }

    /// VoiceOver: each key's button says which row it belongs to, besides the key it shows,
    /// and what a client finds of a clear button is a button, whose press clears the key.
    /// (It had no role: "Clear key for Zoom", unknown.)
    func testTheKeyRowsAreNamedForVoiceOver() throws {
        let controller = makeController(advanced: true)
        func names() -> [String?] { return controller.keyBindButtons.map { $0.accessibilityLabel() } }
        XCTAssertEqual(names(), ["Scroll faster, ⌥", "Scroll slower, None", "Scroll sideways, ⇧", "Zoom, None", "Pause smoothing, ⌘"])
        XCTAssertEqual(controller.keyBindButtons.map(\.title), ["⌥", "None", "⇧", "None", "⌘"], "the key stays the title")

        Options.shared.scroll.zoom = ScrollHotkey(type: .keyboard, code: KeyCode.controlR)
        controller.syncViewWithOptions()
        let zoom = ScrollHoldKey.zoom.rawValue
        XCTAssertEqual(names()[zoom], "Zoom, ⌃")
        for key in [ScrollHoldKey.faster, .sideways, .zoom, .pause] {
            let found = NSAccessibility.unignoredChildren(from: [controller.keyClearButtons[key.rawValue]])
            XCTAssertEqual(found.count, 1, "\(key)")
            XCTAssertEqual((found.first as? NSAccessibilityProtocol)?.accessibilityRole(), .button, "\(key)")
        }
        let clear = try XCTUnwrap(NSAccessibility.unignoredChildren(from: [controller.keyClearButtons[zoom]]).first as? NSAccessibilityProtocol)
        _ = clear.accessibilityPerformPress()
        XCTAssertNil(Options.shared.scroll.zoom, "its press clears the key")
        XCTAssertEqual(names()[zoom], "Zoom, None")
    }

    func testARecordedKeyGoesToTheRowThatRecorded() {
        let controller = makeController(advanced: true)
        let recorder = KeyRecorder()
        let stored: [(ScrollHoldKey, UInt16, String)] = [
            (.faster, KeyCode.controlL, "⌃"),
            (.slower, KeyCode.optionR, "⌥"),
            (.sideways, KeyCode.optionL, "⌥"),
            (.zoom, KeyCode.controlR, "⌃"),
            (.pause, KeyCode.shiftL, "⇧"),
        ]
        for (key, code, name) in stored {
            controller.recordingKey = key
            let event = InputEvent(type: .keyboard, code: code, modifiers: [], phase: .down, source: .hidPP, device: nil)
            controller.onEventRecorded(recorder, didRecordEvent: event, isDuplicate: false)

            XCTAssertEqual(key.hotkey(in: Options.shared.scroll), ScrollHotkey(type: .keyboard, code: code), "\(key)")
            XCTAssertEqual(controller.keyBindButtons[key.rawValue].title, name)
            XCTAssertNil(controller.recordingKey)
        }
        XCTAssertEqual(Options.shared.scroll.dash, ScrollHotkey(type: .keyboard, code: KeyCode.controlL))
        XCTAssertEqual(Options.shared.scroll.slow, ScrollHotkey(type: .keyboard, code: KeyCode.optionR))
        XCTAssertEqual(Options.shared.scroll.toggle, ScrollHotkey(type: .keyboard, code: KeyCode.optionL))
        XCTAssertEqual(Options.shared.scroll.zoom, ScrollHotkey(type: .keyboard, code: KeyCode.controlR))
        XCTAssertEqual(Options.shared.scroll.block, ScrollHotkey(type: .keyboard, code: KeyCode.shiftL))

        // An event that arrives while no row records changes nothing.
        let stray = InputEvent(type: .keyboard, code: KeyCode.commandL, modifiers: [], phase: .down, source: .hidPP, device: nil)
        controller.onEventRecorded(recorder, didRecordEvent: stray, isDuplicate: false)
        XCTAssertEqual(Options.shared.scroll.dash, ScrollHotkey(type: .keyboard, code: KeyCode.controlL))
    }

    func testHoldKeysAreNamedAsTheButtonsPaneNamesTriggers() {
        let unnamed = ButtonTriggerNaming.Logitech(role: { _ in nil }, name: { _ in nil })
        let names = PreferencesScrollingViewController.holdKeyTitles(for: [
            ScrollHotkey(type: .keyboard, code: KeyCode.controlL),
            ScrollHotkey(type: .keyboard, code: 40),
            ScrollHotkey(type: .mouse, code: 2),
            ScrollHotkey(type: .mouse, code: 3),
            ScrollHotkey(type: .mouse, code: 5),
            ScrollHotkey(type: .mouse, code: 1234),
            nil,
        ], logitech: unnamed)
        XCTAssertEqual(names, ["⌃", "K", "Middle button", "Back button", "Button 5", "1234 button", "None"])
        XCTAssertFalse(names.contains { $0.isEmpty || $0.contains("🖱") }, "no empty title, no mouse emoji")
        for (index, hotkey) in [ScrollHotkey(type: .mouse, code: 3), ScrollHotkey(type: .mouse, code: 5)].enumerated() {
            let event = RecordedEvent(type: hotkey.type, code: hotkey.code, modifiers: 0, deviceFilter: nil)
            XCTAssertEqual(names[3 + index], ButtonTriggerNaming.title(for: event), "the Buttons pane's name")
        }

        // A Logitech Back button next to the standard one says which it is, as in the Buttons pane.
        let back = ButtonTriggerNaming.Logitech(role: { _ in .back }, name: { _ in "Back" })
        XCTAssertEqual(
            PreferencesScrollingViewController.holdKeyTitles(for: [
                ScrollHotkey(type: .mouse, code: 3), nil, ScrollHotkey(type: .mouse, code: 1234),
            ], logitech: back),
            ["Back button", "None", "Back button (Logitech)"]
        )
    }

    func testKeyRowsNameAModifierAMouseButtonAndNoKey() {
        let controller = makeController(advanced: true)
        let scroll = Options.shared.scroll
        scroll.dash = ScrollHotkey(type: .keyboard, code: KeyCode.optionL)
        scroll.toggle = ScrollHotkey(type: .mouse, code: 3)
        scroll.block = nil
        controller.syncViewWithOptions()

        XCTAssertEqual(controller.keyBindButtons.map(\.title), ["⌥", "None", "Back button", "None", "None"])
    }

    func testHoldKeysMapToTheThreeHotkeys() {
        let scroll = OPTIONS_SCROLL_DEFAULT()
        XCTAssertEqual(ScrollHoldKey.allCases, [.faster, .slower, .sideways, .zoom, .pause], "\"Scroll slower\" stands under \"Scroll faster\", \"Zoom\" under \"Scroll sideways\"")
        XCTAssertEqual(ScrollHoldKey.faster.hotkey(in: scroll), scroll.dash)
        XCTAssertNil(scroll.slow, "no key until the user records one")
        scroll.slow = ScrollHotkey(type: .keyboard, code: KeyCode.controlR)
        XCTAssertEqual(ScrollHoldKey.slower.hotkey(in: scroll), scroll.slow)
        XCTAssertEqual(scroll.dash, OPTIONS_SCROLL_DEFAULT().dash, "a key of its own, not another's")
        scroll.slow = nil
        XCTAssertEqual(ScrollHoldKey.sideways.hotkey(in: scroll), scroll.toggle)
        XCTAssertNil(scroll.zoom, "no key until the user records one")
        scroll.zoom = ScrollHotkey(type: .keyboard, code: KeyCode.optionR)
        XCTAssertEqual(ScrollHoldKey.zoom.hotkey(in: scroll), scroll.zoom)
        XCTAssertEqual(ScrollHoldKey.pause.hotkey(in: scroll), scroll.block)
        // The model's default keys are what every Mac app expects and are not changed here.
        XCTAssertEqual(scroll.dash, ScrollHotkey(type: .keyboard, code: KeyCode.optionL))
        XCTAssertEqual(scroll.toggle, ScrollHotkey(type: .keyboard, code: KeyCode.shiftL))
        XCTAssertEqual(scroll.block, ScrollHotkey(type: .keyboard, code: KeyCode.commandL))
    }

    // MARK: - Thumb wheel

    /// Counts the changes of the thumb wheel settings (what both panes hear) until the test ends.
    private func countThumbWheelChanges() -> () -> Int {
        var count = 0
        let observer = ThumbWheelSettingsChange.addObserver { count += 1 }
        addTeardownBlock { ThumbWheelSettingsChange.removeObserver(observer) }
        return { count }
    }

    private func choose(_ function: ThumbWheelFunction, in controller: PreferencesScrollingViewController) {
        let popUp = controller.thumbWheelFunctionPopUp!
        popUp.selectItem(at: ThumbWheelFunction.allCases.firstIndex(of: function)!)
        send(popUp)
    }

    func testThumbWheelPopUpOffersTheSixFunctionsAndSaysWhatEachDoes() {
        let controller = makeController()
        let popUp = controller.thumbWheelFunctionPopUp!
        XCTAssertFalse(popUp.pullsDown)
        XCTAssertEqual(popUp.itemTitles, ["Scroll Sideways", "Zoom", "Switch Tabs", "Switch Desktops", "Back and Forward", "Volume"])
        XCTAssertEqual(popUp.itemArray.compactMap(ThumbWheelPresentation.function(of:)), ThumbWheelFunction.allCases)
        XCTAssertTrue(popUp.itemArray.allSatisfy { $0.image?.isTemplate == true }, "a symbol each, in the text's colour")
        if #available(macOS 27.0, *) {
            XCTAssertTrue(popUp.itemArray.allSatisfy { $0.preferredImageVisibility == .visible }, "macOS 27 keeps them")
        }
        XCTAssertEqual(popUp.indexOfSelectedItem, 0, "scrolls sideways by default")
        XCTAssertEqual(controller.thumbWheelFunctionRow.explanation, "Scrolls sideways.")

        let lines: [ThumbWheelFunction: String] = [
            .scroll: "Scrolls sideways.", .zoom: "Zooms the page in and out.", .tabs: "Switches between tabs.",
            .desktops: "Switches between desktops.", .backForward: "Goes back and forward.",
            .volume: "Turns the volume up and down.",
        ]
        let height = controller.view.fittingSize.height
        for function in ThumbWheelFunction.allCases.reversed() {
            choose(function, in: controller)
            XCTAssertEqual(Options.shared.thumbWheel.function, function)
            XCTAssertEqual(controller.thumbWheelFunctionRow.explanation, lines[function])
            XCTAssertEqual(controller.thumbWheelFunctionPopUp.accessibilityHelp(), lines[function], "VoiceOver reads the line")
            if function == .desktops {
                // Its "Follow the wheel" row comes: the tab grows by that row.
                XCTAssertGreaterThan(controller.view.fittingSize.height, height)
            } else {
                XCTAssertEqual(controller.view.fittingSize.height, height, "\(function): the tab never jumps")
            }
        }
    }

    /// Choosing a function writes the function only, once; choosing the one there writes
    /// nothing. The scroll options are not touched.
    func testChoosingAThumbWheelFunctionWritesOnlyTheFunction() {
        let controller = makeController()
        Options.shared.thumbWheel = ThumbWheelSettings(function: .scroll, speed: 1.4, swapsDirection: true)
        let changes = countThumbWheelChanges()

        choose(.desktops, in: controller)
        XCTAssertEqual(Options.shared.thumbWheel, ThumbWheelSettings(function: .desktops, speed: 1.4, swapsDirection: true))
        XCTAssertEqual(changes(), 1)
        choose(.desktops, in: controller)
        XCTAssertEqual(changes(), 1, "the same function is not written again")
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled, "the thumb wheel is off its defaults")
    }

    /// The speed: 0.25× to 3× on a grid of 0.05, shown and spoken as "1.25×", written only
    /// when the knob moved, never moved by a refresh while it is dragged.
    func testThumbWheelSpeedSnapsShowsItsFactorAndWritesOnlyWhenMoved() {
        let controller = makeController()
        let slider = controller.thumbWheelSpeedSlider as! PreferencesSlider
        let row = controller.thumbWheelSpeedRow!
        XCTAssertEqual(slider.minValue, 0.25)
        XCTAssertEqual(slider.maxValue, 3.0)
        XCTAssertEqual(slider.numberOfTickMarks, 12, "a tick every quarter")
        XCTAssertEqual(slider.doubleValue, 1.0, accuracy: 1e-9)
        XCTAssertEqual(row.valueText, ThumbWheelPresentation.speedText(1.0))
        XCTAssertEqual(slider.accessibilityValueDescription(), ThumbWheelPresentation.speedText(1.0))
        let changes = countThumbWheelChanges()

        drag(slider, to: 1.27)
        XCTAssertEqual(Options.shared.thumbWheel.speed, 1.25, accuracy: 1e-9, "on the grid of 0.05")
        XCTAssertEqual(row.valueText, ThumbWheelPresentation.speedText(1.25))
        XCTAssertEqual(slider.accessibilityValueDescription(), ThumbWheelPresentation.speedText(1.25))
        XCTAssertEqual(changes(), 1)
        drag(slider, to: 1.26)
        XCTAssertEqual(changes(), 1, "the same value is not written again")
        drag(slider, to: 0)
        XCTAssertEqual(Options.shared.thumbWheel.speed, 0.25)
        drag(slider, to: 9)
        XCTAssertEqual(Options.shared.thumbWheel.speed, 3.0)
        XCTAssertEqual(Options.shared.thumbWheel.function, .scroll, "only the speed")
        XCTAssertFalse(Options.shared.thumbWheel.swapsDirection)

        // The arrow keys and VoiceOver move it a step of the grid.
        Options.shared.thumbWheel.speed = 1.0
        XCTAssertTrue(slider.moveKnob(by: 1))
        XCTAssertEqual(Options.shared.thumbWheel.speed, 1.05, accuracy: 1e-9)

        // A value off the grid (set elsewhere) is shown as it is; a press that does not move
        // the knob writes nothing.
        Options.shared.thumbWheel.speed = 1.234
        XCTAssertEqual(slider.doubleValue, 1.234, accuracy: 1e-9)
        let before = changes()
        slider.beginTracking()
        slider.endTracking()
        XCTAssertEqual(changes(), before)
        XCTAssertEqual(Options.shared.thumbWheel.speed, 1.234, accuracy: 1e-9)

        // While the knob is dragged a refresh leaves it where the hand is.
        slider.beginTracking()
        slider.doubleValue = 2.0
        Options.shared.thumbWheel.swapsDirection = true
        XCTAssertEqual(slider.doubleValue, 2.0, accuracy: 1e-9)
        slider.endTracking()
        XCTAssertEqual(Options.shared.thumbWheel.speed, 2.0, accuracy: 1e-9, "let go: the move is written")
    }

    /// One decimal, a second only when it is not zero: as Speed and the Swipe speed of Gestures.
    func testThumbWheelSpeedIsWrittenAsEveryFactor() {
        XCTAssertEqual(ThumbWheelPresentation.speedText(1.25, locale: Locale(identifier: "en_US")), "1.25×")
        XCTAssertEqual(ThumbWheelPresentation.speedText(1.0, locale: Locale(identifier: "en_US")), "1.0×")
        XCTAssertEqual(ThumbWheelPresentation.speedText(3.0, locale: Locale(identifier: "en_US")), "3.0×")
        XCTAssertEqual(ThumbWheelPresentation.speedText(1.25, locale: Locale(identifier: "sl_SI")), "1,25×")
        XCTAssertEqual(ThumbWheelPresentation.speedSetting.snapped(1.274), 1.25)
        XCTAssertEqual(ThumbWheelPresentation.speedSetting.snapped(1.276), 1.3)
        XCTAssertEqual(ThumbWheelPresentation.speedSetting.range, ThumbWheelSettings.speedRange)
    }

    /// The line under Speed follows the function, and while the wheel scrolls with "Smooth
    /// scrolling" off it says where the speed still applies; every line takes one line, so
    /// the row is as tall as the main Speed row and never jumps. The slider is never off.
    func testThumbWheelSpeedLineFollowsTheFunctionAndSmoothing() {
        let controller = makeController()
        let row = controller.thumbWheelSpeedRow!
        controller.view.layoutSubtreeIfNeeded()
        let height = controller.view.fittingSize.height
        let rowHeight = row.frame.height
        let measure = NSTextField(wrappingLabelWithString: "X")
        measure.font = PreferencesForm.hintFont
        let oneLine = measure.fittingSize.height
        XCTAssertEqual(rowHeight, controller.speedRow.frame.height, accuracy: 0.5)
        XCTAssertEqual(row.explanation, "How far a turn scrolls sideways.")
        XCTAssertEqual(row.explanationLabel.frame.height, oneLine, accuracy: 0.5)

        func check(_ line: String, _ label: String) {
            controller.view.layoutSubtreeIfNeeded()
            XCTAssertEqual(row.explanation, line, label)
            XCTAssertEqual(controller.thumbWheelSpeedSlider.accessibilityHelp(), line, "\(label): VoiceOver reads the line")
            XCTAssertEqual(row.explanationLabel.frame.height, oneLine, accuracy: 0.5, "\(label): one line")
            XCTAssertEqual(row.frame.height, rowHeight, accuracy: 0.5, "\(label): the row keeps its height")
            // With "Smooth scrolling" off the tab is taller by the line under the keys' box,
            // whatever the thumb wheel does; the thumb wheel's row itself never changes it.
            let keysLine = controller.keysNote.superview.map { $0.isHidden ? 0 : $0.frame.height + PreferencesGroupedForm.noteSpacing } ?? 0
            XCTAssertEqual(controller.view.fittingSize.height, height + keysLine, accuracy: 0.5, "\(label): the tab never jumps")
            XCTAssertTrue(row.isEnabled, label)
            XCTAssertTrue(controller.thumbWheelSpeedSlider.isEnabled, label)
            XCTAssertEqual(row.titleLabel.textColor, .labelColor, label)
        }
        choose(.tabs, in: controller)
        check("Faster means less of a turn for each step.", "tabs")
        set(controller.smoothSwitch, false)
        check("Faster means less of a turn for each step.", "tabs without smoothing")
        choose(.scroll, in: controller)
        check("Applies where Smooth scrolling is on.", "scroll without smoothing")
        XCTAssertEqual(row.valueText, ThumbWheelPresentation.speedText(1.0), "the value still shows")
        set(controller.smoothSwitch, true)
        check("How far a turn scrolls sideways.", "scroll")

        XCTAssertEqual(ThumbWheelPresentation.speedHintKey(for: .scroll, smoothing: true), "scrolling-thumb-wheel-speed-hint-scroll")
        XCTAssertEqual(ThumbWheelPresentation.speedHintKey(for: .scroll, smoothing: false), "scrolling-thumb-wheel-speed-hint-smoothing-off")
        for function in ThumbWheelFunction.allCases where function != .scroll {
            for smoothing in [true, false] {
                XCTAssertEqual(ThumbWheelPresentation.speedHintKey(for: function, smoothing: smoothing), "scrolling-thumb-wheel-speed-hint-steps")
            }
        }
    }

    /// "Reverse direction" is the chosen action's own: on for Scroll Sideways it reverses
    /// that action only; another action shows its own switch, and its line says what the
    /// switch does for it; switched there it leaves Scroll Sideways' as it was. Written once,
    /// nothing else.
    func testTheReverseSwitchIsTheChosenActionsOwn() {
        let controller = makeController()
        XCTAssertEqual(controller.thumbWheelReverseRow.title, "Reverse direction")
        XCTAssertEqual(controller.thumbWheelReverseSwitch.state, .off)
        XCTAssertEqual(controller.thumbWheelReverseRow.explanation, "Swaps the two directions: the wheel scrolls sideways the other way.")
        let changes = countThumbWheelChanges()
        set(controller.thumbWheelReverseSwitch, true)
        var expected = ThumbWheelReversal.none
        expected[.scroll] = true
        XCTAssertEqual(Options.shared.thumbWheel.reverses, expected, "Scroll Sideways only")
        set(controller.thumbWheelReverseSwitch, true)
        XCTAssertEqual(changes(), 1, "a state it has is not written again")

        choose(.volume, in: controller)
        XCTAssertEqual(controller.thumbWheelReverseSwitch.state, .off, "Volume's own")
        XCTAssertEqual(controller.thumbWheelReverseRow.explanation, "Swaps the two directions: a turn that raised the volume lowers it.")
        set(controller.thumbWheelReverseSwitch, true)
        expected[.volume] = true
        XCTAssertEqual(Options.shared.thumbWheel.reverses, expected)
        choose(.scroll, in: controller)
        XCTAssertEqual(controller.thumbWheelReverseSwitch.state, .on)
        set(controller.thumbWheelReverseSwitch, false)
        expected[.scroll] = false
        XCTAssertEqual(Options.shared.thumbWheel.reverses, expected, "Volume keeps its own")
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT(), "nothing else")

        // Every action has its line, and the row keeps room for the tallest (two lines at
        // most: `testExplanationsAreShortLinesInTheHintStyle`), so choosing another action
        // never changes the box's height.
        let height = controller.thumbWheelSection.fittingSize.height
        for function in ThumbWheelFunction.allCases where function != .desktops {
            choose(function, in: controller)
            XCTAssertEqual(controller.thumbWheelReverseRow.explanation, ThumbWheelPresentation.reverseHint(for: function))
            XCTAssertFalse(controller.thumbWheelReverseRow.explanation?.isEmpty ?? true)
            XCTAssertEqual(controller.thumbWheelSection.fittingSize.height, height, accuracy: 0.5, "\(function)")
        }
    }

    /// The Speed slider is the chosen action's own, as "Reverse direction" is: moved for
    /// Switch Desktops it sets that action's speed only; another action shows its own, with
    /// its own line under it, and moved there it leaves Switch Desktops' as it was. Written
    /// once, nothing else.
    func testTheSpeedSliderIsTheChosenActionsOwn() {
        let controller = makeController()
        let slider = controller.thumbWheelSpeedSlider!
        let row = controller.thumbWheelSpeedRow!
        choose(.desktops, in: controller)
        let changes = countThumbWheelChanges()
        drag(slider, to: 0.75)
        var expected = ThumbWheelSpeeds.default
        expected[.desktops] = 0.75
        XCTAssertEqual(Options.shared.thumbWheel.speeds, expected, "Switch Desktops only")
        drag(slider, to: 0.75)
        XCTAssertEqual(changes(), 1, "a value it has is not written again")
        XCTAssertEqual(row.explanation, "Faster means less of a turn for each step.")

        choose(.scroll, in: controller)
        XCTAssertEqual(slider.doubleValue, 1.0, accuracy: 1e-9, "Scroll Sideways' own")
        XCTAssertEqual(row.valueText, ThumbWheelPresentation.speedText(1.0))
        XCTAssertEqual(slider.accessibilityValueDescription(), ThumbWheelPresentation.speedText(1.0))
        XCTAssertEqual(row.explanation, text("scrolling-thumb-wheel-speed-hint-scroll"), "the line stays the action's own")
        drag(slider, to: 2)
        expected[.scroll] = 2
        XCTAssertEqual(Options.shared.thumbWheel.speeds, expected, "Switch Desktops keeps its own")
        choose(.desktops, in: controller)
        XCTAssertEqual(slider.doubleValue, 0.75, accuracy: 1e-9)
        XCTAssertEqual(row.valueText, ThumbWheelPresentation.speedText(0.75))
        // One speed for its steps and for Follow the wheel.
        set(controller.thumbWheelFollowSwitch, true)
        XCTAssertEqual(slider.doubleValue, 0.75, accuracy: 1e-9)
        XCTAssertEqual(row.explanation, "How far a turn slides the desktop.")
        for function in ThumbWheelFunction.allCases where function != .desktops && function != .scroll {
            choose(function, in: controller)
            XCTAssertEqual(slider.doubleValue, 1.0, accuracy: 1e-9, "\(function): never set")
        }
        XCTAssertEqual(Options.shared.thumbWheel.speeds, expected)
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT(), "nothing else")

        // A change from elsewhere (the Buttons pane's row) shows that action's speed.
        Options.shared.thumbWheel.function = .scroll
        XCTAssertEqual(slider.doubleValue, 2, accuracy: 1e-9)
    }

    /// "Reset to Defaults" gives every action its speed of 1× again, also when the action
    /// shown is at 1× and only another one was changed; Undo brings each back, Redo resets.
    func testResetGivesEveryActionItsDefaultSpeedAndUndoBringsThemBack() {
        let controller = makeController()
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        XCTAssertFalse(controller.hasSettingsToReset)
        var changed = ThumbWheelSettings.default
        changed.speeds[.desktops] = 0.75
        changed.speeds[.volume] = 2
        Options.shared.thumbWheel = changed
        XCTAssertEqual(controller.thumbWheelSpeedSlider.doubleValue, 1, accuracy: 1e-9, "Scroll Sideways shows, at 1×")
        XCTAssertTrue(controller.hasSettingsToReset, "another action's speed counts")
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)

        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.thumbWheel, .default)
        XCTAssertEqual(Options.shared.thumbWheel.speeds, ThumbWheelSpeeds(all: 1))
        undo.undo()
        XCTAssertEqual(Options.shared.thumbWheel, changed)
        choose(.desktops, in: controller)
        XCTAssertEqual(controller.thumbWheelSpeedSlider.doubleValue, 0.75, accuracy: 1e-9)
        choose(.scroll, in: controller)
        undo.redo()
        XCTAssertEqual(Options.shared.thumbWheel, .default)
    }

    /// On an app's page the slider shows and sets the speed of the action the app runs, in
    /// the app's own values, never the general ones; "Copy from Scrolling" gives the app
    /// every action's speed of Scrolling › Thumb wheel, and its Undo the app's own again.
    func testAnAppsPageSetsTheSpeedOfTheAppsActionOnly() {
        var general = ThumbWheelSettings(function: .desktops)
        general.speeds[.desktops] = 0.75
        general.speeds[.zoom] = 2.25
        Options.shared.thumbWheel = general
        let application = makeApplication(inherit: false)
        let undo = UndoManager()
        undo.groupsByEvent = false
        let controller = makeController(target: application)
        controller.paneUndoManager = undo
        let slider = controller.thumbWheelSpeedSlider!
        XCTAssertEqual(slider.doubleValue, 0.75, accuracy: 1e-9, "Scrolling's speed of Switch Desktops runs there")
        XCTAssertFalse(controller.hasSettingsToReset, "a copy already")

        drag(slider, to: 1.5)
        var own = general.speeds
        own[.desktops] = 1.5
        XCTAssertEqual(application.scroll.thumbWheel?.speeds, own, "the app's action; the others as they ran")
        XCTAssertEqual(Options.shared.thumbWheel, general, "not the general ones")
        XCTAssertTrue(controller.hasSettingsToReset)

        // The app's own action: its own speed shows, and is the one that is set.
        choose(.zoom, in: controller)
        XCTAssertEqual(application.ownThumbWheelFunction, .zoom)
        XCTAssertEqual(slider.doubleValue, 2.25, accuracy: 1e-9, "Zoom's, as copied from Scrolling when the app got its own")
        drag(slider, to: 0.5)
        own[.zoom] = 0.5
        XCTAssertEqual(application.scroll.thumbWheel?.speeds, own)
        XCTAssertEqual(application.thumbWheelThatRuns(general: general).speed, 0.5)
        choose(.desktops, in: controller)
        XCTAssertEqual(slider.doubleValue, 1.5, accuracy: 1e-9)
        XCTAssertEqual(Options.shared.thumbWheel, general)

        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(application.scroll.thumbWheel, ApplicationThumbWheelScrolling(general), "every action's speed of Scrolling")
        XCTAssertNil(application.thumbWheel)
        XCTAssertEqual(slider.doubleValue, 0.75, accuracy: 1e-9)
        XCTAssertFalse(controller.hasSettingsToReset)
        undo.undo()
        XCTAssertEqual(application.scroll.thumbWheel?.speeds, own)
        XCTAssertEqual(application.ownThumbWheelFunction, .desktops)
        XCTAssertEqual(slider.doubleValue, 1.5, accuracy: 1e-9)
        XCTAssertEqual(Options.shared.thumbWheel, general)
    }

    /// Same as Scrolling: the app follows Scrolling's speed of the action IT runs (its own
    /// action, another than the wheel's in other apps), and a change of that speed in
    /// Scrolling reaches it.
    func testAnAppThatUsesTheScrollingSettingsFollowsTheSpeedOfItsAction() {
        var general = ThumbWheelSettings(function: .scroll)
        general.speeds[.scroll] = 0.5
        general.speeds[.zoom] = 2.25
        Options.shared.thumbWheel = general
        let application = makeApplication(inherit: true)
        application.setOwnThumbWheelFunction(.zoom)
        let controller = makeController(target: application)
        XCTAssertEqual(controller.thumbWheelSpeedSlider.doubleValue, 2.25, accuracy: 1e-9, "Scrolling's speed of Zoom")
        XCTAssertFalse(controller.thumbWheelSpeedRow.isEnabled, "Scrolling's, not the app's")
        XCTAssertEqual(application.thumbWheelThatRuns(general: general).speed, 2.25)
        Options.shared.thumbWheel.speeds[.zoom] = 1.25
        XCTAssertEqual(controller.thumbWheelSpeedSlider.doubleValue, 1.25, accuracy: 1e-9)
        XCTAssertNil(application.scroll.thumbWheel, "nothing stored for the app")
    }

    /// "Follow the wheel" shows for Switch Desktops only, off by default; it writes Switch
    /// Desktops' follow switch, and the speed's line says what the speed then does.
    func testFollowTheWheelShowsForSwitchDesktopsOnly() {
        let controller = makeController()
        XCTAssertTrue(controller.thumbWheelFollowRow.isHidden, "Scroll Sideways: no such row")
        choose(.desktops, in: controller)
        XCTAssertFalse(controller.thumbWheelFollowRow.isHidden)
        XCTAssertEqual(controller.thumbWheelFollowRow.title, "Follow the wheel")
        XCTAssertEqual(controller.thumbWheelFollowSwitch.state, .off, "off by default")
        XCTAssertFalse(Options.shared.thumbWheel.followsWheel)
        XCTAssertEqual(controller.thumbWheelSpeedRow.explanation, "Faster means less of a turn for each step.")
        let changes = countThumbWheelChanges()
        set(controller.thumbWheelFollowSwitch, true)
        XCTAssertTrue(Options.shared.thumbWheel.followsWheel)
        XCTAssertTrue(Options.shared.thumbWheel.followsWheelNow)
        XCTAssertEqual(changes(), 1)
        XCTAssertEqual(controller.thumbWheelSpeedRow.explanation, "How far a turn slides the desktop.")
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)

        choose(.volume, in: controller)
        XCTAssertTrue(controller.thumbWheelFollowRow.isHidden)
        XCTAssertTrue(Options.shared.thumbWheel.followsWheel, "kept for Switch Desktops")
        XCTAssertFalse(Options.shared.thumbWheel.followsWheelNow, "Volume steps")
        choose(.desktops, in: controller)
        XCTAssertEqual(controller.thumbWheelFollowSwitch.state, .on)
        set(controller.thumbWheelFollowSwitch, false)
        XCTAssertFalse(Options.shared.thumbWheel.followsWheel)
    }

    /// On an app's page the switches write the app's own values (the app's action's
    /// reverse; the follow switch), never the general ones.
    func testAnAppsPageReversesAndFollowsForTheAppOnly() {
        Options.shared.thumbWheel = ThumbWheelSettings(function: .desktops)
        let application = makeApplication(inherit: false)
        let controller = makeController(target: application)
        XCTAssertFalse(controller.thumbWheelFollowRow.isHidden, "the general action runs there: Switch Desktops")
        set(controller.thumbWheelFollowSwitch, true)
        set(controller.thumbWheelReverseSwitch, true)
        var reversed = ThumbWheelReversal.none
        reversed[.desktops] = true
        XCTAssertEqual(application.scroll.thumbWheel, ApplicationThumbWheelScrolling(speeds: ThumbWheelSpeeds(all: 1), reverses: reversed, followsWheel: true))
        XCTAssertEqual(Options.shared.thumbWheel, ThumbWheelSettings(function: .desktops), "not the general ones")
        XCTAssertTrue(controller.hasSettingsToReset)
    }

    /// A change made elsewhere (the Buttons pane) shows at once, and showing it writes
    /// nothing back.
    func testAThumbWheelChangeElsewhereShowsWithoutBeingWrittenBack() {
        let controller = makeController()
        let changes = countThumbWheelChanges()
        Options.shared.thumbWheel = ThumbWheelSettings(function: .volume, speed: 2.5, swapsDirection: true)
        XCTAssertEqual(changes(), 1, "only the change itself")
        XCTAssertEqual(controller.thumbWheelFunctionPopUp.indexOfSelectedItem, ThumbWheelFunction.allCases.firstIndex(of: .volume))
        XCTAssertEqual(controller.thumbWheelFunctionRow.explanation, "Turns the volume up and down.")
        XCTAssertEqual(controller.thumbWheelSpeedSlider.doubleValue, 2.5, accuracy: 1e-9)
        XCTAssertEqual(controller.thumbWheelSpeedRow.valueText, ThumbWheelPresentation.speedText(2.5))
        XCTAssertEqual(controller.thumbWheelReverseSwitch.state, .on)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)
        Options.shared.thumbWheel.function = .zoom
        XCTAssertEqual(changes(), 2)
        XCTAssertEqual(controller.thumbWheelFunctionPopUp.titleOfSelectedItem, "Zoom")
        XCTAssertEqual(Options.shared.thumbWheel, ThumbWheelSettings(function: .zoom, speed: 2.5, swapsDirection: true))
    }

    /// "Reset to Defaults" also gives the thumb wheel its defaults, and Undo brings back
    /// what it had; Redo resets it again.
    func testResetAlsoResetsTheThumbWheelAndUndoBringsItBack() {
        let controller = makeController()
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        let changed = ThumbWheelSettings(function: .tabs, speed: 1.5, swapsDirection: true)
        Options.shared.thumbWheel = changed
        XCTAssertTrue(controller.hasSettingsToReset, "the thumb wheel alone counts")
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)

        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.thumbWheel, .default)
        XCTAssertEqual(controller.thumbWheelFunctionPopUp.indexOfSelectedItem, 0)
        XCTAssertEqual(controller.thumbWheelReverseSwitch.state, .off)
        // With an Undo to take, the button offers it for a moment (it was greyed out).
        XCTAssertEqual(controller.resetToDefaultsButton.title, "Undo Reset")
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Reset Scrolling")

        undo.undo()
        XCTAssertEqual(Options.shared.thumbWheel, changed)
        XCTAssertEqual(controller.thumbWheelFunctionPopUp.titleOfSelectedItem, "Switch Tabs")
        XCTAssertEqual(controller.thumbWheelSpeedSlider.doubleValue, 1.5, accuracy: 1e-9)
        XCTAssertEqual(controller.thumbWheelReverseSwitch.state, .on)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)

        undo.redo()
        XCTAssertEqual(Options.shared.thumbWheel, .default)
        undo.undo()
        XCTAssertEqual(Options.shared.thumbWheel, changed)

        // With scroll options changed too, one reset and one Undo cover both.
        Options.shared.scroll.speed = 2.0
        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertEqual(Options.shared.thumbWheel, .default)
        undo.undo()
        XCTAssertEqual(Options.shared.scroll.speed, 2.0)
        XCTAssertEqual(Options.shared.thumbWheel, changed)
    }

    /// An app's page edits the app's own thumb wheel, never the general one: its "Copy from
    /// Scrolling" gives the app the general speed and swap and takes its own action away,
    /// its Undo brings back what the app had (here: nothing of its own, so the general
    /// values run again); the general thumb wheel is not touched by either. The speed a
    /// turn runs with in the app counts for the button, as the values on the tab do.
    func testAnAppsPageCopiesTheGeneralThumbWheelAndLeavesItAlone() {
        let changed = ThumbWheelSettings(function: .zoom, speed: 0.5, swapsDirection: true)
        Options.shared.thumbWheel = changed
        let application = makeApplication(inherit: false)
        let undo = UndoManager()
        undo.groupsByEvent = false
        let controller = makeController(target: application, advanced: true)
        controller.paneUndoManager = undo
        XCTAssertFalse(controller.thumbWheelSection.isHiddenOrHasHiddenAncestor)
        XCTAssertEqual(controller.thumbWheelSpeedSlider.doubleValue, 0.5, accuracy: 1e-9, "the general speed runs there")
        XCTAssertFalse(controller.hasSettingsToReset, "the general speed and swap run there: a copy already")
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)
        XCTAssertEqual(controller.resetToDefaultsButton.title, "Copy from Scrolling")

        application.scroll.speed = 4.5
        application.setOwnThumbWheelFunction(.volume)
        controller.syncViewWithOptions()
        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(application.scroll, Options.shared.scroll)
        XCTAssertEqual(application.scroll.thumbWheel, ApplicationThumbWheelScrolling(changed))
        XCTAssertNil(application.thumbWheel, "the action is the general one again")
        XCTAssertEqual(application.thumbWheelThatRuns(general: changed), changed)
        XCTAssertEqual(Options.shared.thumbWheel, changed, "not the app's")
        XCTAssertFalse(controller.hasSettingsToReset)
        undo.undo()
        XCTAssertEqual(application.scroll.speed, 4.5)
        XCTAssertNil(application.scroll.thumbWheel)
        XCTAssertEqual(application.ownThumbWheelFunction, .volume)
        XCTAssertEqual(Options.shared.thumbWheel, changed)
        undo.redo()
        XCTAssertNil(application.thumbWheel)
        XCTAssertEqual(application.scroll.thumbWheel?.speeds, ThumbWheelSpeeds(all: 0.5))

        // A change from elsewhere shows on the page at once (the app has no action of its
        // own: the general one runs there); the section stays.
        XCTAssertEqual(ThumbWheelPresentation.function(of: controller.thumbWheelFunctionPopUp.selectedItem), .zoom)
        XCTAssertEqual(controller.thumbWheelFunctionRow.explanation, ThumbWheelFunction.zoom.localizedHint)
        Options.shared.thumbWheel = .default
        XCTAssertEqual(ThumbWheelPresentation.function(of: controller.thumbWheelFunctionPopUp.selectedItem), .scroll)
        XCTAssertEqual(controller.thumbWheelFunctionRow.explanation, ThumbWheelFunction.scroll.localizedHint)
        XCTAssertFalse(controller.thumbWheelSection.isHidden)
    }

    /// A reset with the thumb wheel at its defaults writes the scroll options only: the
    /// thumb wheel is neither changed nor saved, and neither is it by the Undo.
    func testResetLeavesTheThumbWheelUnwrittenWhenItIsAtItsDefaults() {
        let controller = makeController()
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        Options.shared.scroll.speed = 2.0
        controller.syncViewWithOptions()
        Options.shared.flushPendingSaves()
        var flushed: [Set<OptionsGroup>] = []
        Options.shared.onFlushForTests = { flushed.append($0) }
        defer { Options.shared.onFlushForTests = nil }
        let changes = countThumbWheelChanges()

        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertEqual(changes(), 0, "the thumb wheel is not written")
        Options.shared.flushPendingSaves()
        XCTAssertEqual(flushed, [[.scroll]], "only the scroll options are saved")

        undo.undo()
        XCTAssertEqual(Options.shared.scroll.speed, 2.0)
        XCTAssertEqual(changes(), 0, "nor by the Undo")
        XCTAssertEqual(Options.shared.thumbWheel, .default)
    }

    /// Every Scrolling tab and app page listens for thumb wheel changes while it exists and
    /// stops when it goes: opening and closing pages leaves no listener behind.
    func testScrollingTabsAndAppPagesLeaveNoThumbWheelObserverBehind() {
        let before = ThumbWheelSettingsChange.observerCount
        weak var lastTab: PreferencesScrollingViewController?
        weak var lastPage: ApplicationDetailViewController?
        autoreleasepool {
            var pages: [ApplicationDetailViewController] = []
            for _ in 0..<3 {
                let page = ApplicationDetailViewController(application: makeApplication(inherit: false), uiStateDefaults: uiDefaults)
                _ = page.view
                pages.append(page)
            }
            let tab = makeController()
            XCTAssertEqual(ThumbWheelSettingsChange.observerCount, before + 4, "one per tab while it exists")
            lastTab = tab
            lastPage = pages.last
            Options.shared.thumbWheel.function = .zoom
            XCTAssertEqual(tab.thumbWheelFunctionPopUp.titleOfSelectedItem, "Zoom")
        }
        XCTAssertNil(lastTab, "the tab is gone")
        XCTAssertNil(lastPage, "the pages are gone")
        XCTAssertEqual(ThumbWheelSettingsChange.observerCount, before, "and so are their observers")
        Options.shared.thumbWheel = .default
    }

    /// The accessibility group that names `view` (its nearest ancestor that is an
    /// accessibility group), nil when none does.
    private func accessibilityGroup(of view: NSView) -> NSView? {
        var current = view.superview
        while let candidate = current {
            if candidate.isAccessibilityElement(), candidate.accessibilityRole() == .group {
                return candidate
            }
            current = candidate.superview
        }
        return nil
    }

    /// VoiceOver tells the two "Speed" sliders apart: the thumb wheel's controls are in a
    /// group named "Thumb wheel" (with the line under its box as help), the main wheel's are
    /// not. The name is the group's, so setting a row's line (which names its controls again)
    /// cannot take it away.
    func testTheThumbWheelControlsAreInAGroupNamedThumbWheel() {
        let controller = makeController()
        let section = controller.thumbWheelSection!
        XCTAssertTrue(section.isAccessibilityElement())
        XCTAssertEqual(section.accessibilityRole(), .group)
        XCTAssertEqual(section.accessibilityLabel(), "Thumb wheel")
        XCTAssertEqual(section.accessibilityHelp(), controller.thumbWheelNote.stringValue)
        XCTAssertEqual(section.titleLabel?.isAccessibilityElement(), false, "the title is the group's name, not read twice")
        for control in [controller.thumbWheelFunctionPopUp!, controller.thumbWheelSpeedSlider!, controller.thumbWheelReverseSwitch!] as [NSControl] {
            XCTAssertTrue(accessibilityGroup(of: control) === section, "\(control)")
        }
        XCTAssertNil(accessibilityGroup(of: controller.scrollSpeedSlider), "the main wheel's Speed is in no such group")
        XCTAssertEqual(controller.thumbWheelSpeedSlider.accessibilityLabel(), "Speed")

        // Choosing a function relabels the row's controls; the group keeps its name.
        choose(.zoom, in: controller)
        Options.shared.scroll.smooth = false
        controller.syncViewWithOptions()
        XCTAssertEqual(section.accessibilityLabel(), "Thumb wheel")
        XCTAssertTrue(accessibilityGroup(of: controller.thumbWheelSpeedSlider) === section)
    }

    /// With "Smooth scrolling" off an app with settings of its own may still smooth the thumb
    /// wheel, at this speed (it has no per-app speed): the slider stays on, and while the
    /// wheel scrolls its line says where the speed applies.
    func testTheThumbWheelSpeedStaysOnWhileSmoothingIsOff() {
        let saved = Options.shared.application.applications
        addTeardownBlock { Options.shared.application.applications = saved }
        let application = makeApplication(inherit: false)
        application.scroll.smooth = true
        Options.shared.application.applications = EnhanceArray<Application>(withArray: [application], matchKey: "path")
        Options.shared.scroll.smooth = false
        XCTAssertTrue(application.isSmooth(false), "the app's own rule smooths it")

        let controller = makeController()
        XCTAssertEqual(Options.shared.thumbWheel.function, .scroll)
        XCTAssertTrue(controller.thumbWheelSpeedSlider.isEnabled, "the speed still applies in the app with smoothing on")
        XCTAssertTrue(controller.thumbWheelSpeedRow.isEnabled)
        XCTAssertEqual(controller.thumbWheelSpeedRow.explanation, "Applies where Smooth scrolling is on.")
        drag(controller.thumbWheelSpeedSlider, to: 1.5)
        XCTAssertEqual(Options.shared.thumbWheel.speed, 1.5, accuracy: 1e-9, "and it can be set")
    }

    // MARK: - Advanced

    func testAdvancedIsClosedByDefaultAndHidesItsRows() {
        uiDefaults.removeObject(forKey: PreferencesScrollingViewController.advancedExpandedDefaultsKey)
        let controller = storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.scrolling) as! PreferencesScrollingViewController
        controller.uiStateDefaults = uiDefaults
        _ = controller.view

        XCTAssertFalse(controller.isAdvancedExpanded)
        let opened: [NSView] = [
            controller.glideTimeRow, controller.smallestStepRow, controller.trackpadEventsRow, controller.reverseScreenZoomRow,
        ]
        XCTAssertEqual(controller.advancedRows, opened, "two sliders and two switches")
        XCTAssertTrue(controller.advancedRows.allSatisfy(\.isHidden))
        // The box of "Advanced" shows only its header row, without hairlines.
        XCTAssertEqual(controller.advancedSection.box.visibleRows, [controller.advancedRow])
        XCTAssertEqual(controller.advancedSection.box.separatorRects, [])
        // What is always there: the keys too, which work from the first launch.
        var alwaysThere: [NSView] = [
            controller.previewView, controller.smoothSwitch, controller.feelControl,
            controller.scrollSpeedSlider, controller.reverseSwitch, controller.advancedButton,
            controller.resetToDefaultsButton, controller.sections[0], controller.advancedSection,
            controller.keysSection,
        ]
        alwaysThere.append(contentsOf: controller.keyBindButtons)
        alwaysThere.append(contentsOf: controller.keyRows)
        for view in alwaysThere {
            XCTAssertFalse(view.isHiddenOrHasHiddenAncestor)
        }
        XCTAssertFalse(controller.advancedButton.isAccessibilityExpanded())
    }

    func testAdvancedOpensClosesAndIsRemembered() {
        let key = PreferencesScrollingViewController.advancedExpandedDefaultsKey
        let controller = makeController()
        let closedHeight = controller.view.fittingSize.height

        send(controller.advancedButton)

        XCTAssertTrue(controller.isAdvancedExpanded)
        XCTAssertTrue(controller.advancedRows.allSatisfy { !$0.isHidden })
        controller.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(controller.advancedSection.box.separatorRects.count, 4, "a hairline above each opened row")
        XCTAssertTrue(uiDefaults.bool(forKey: key))
        XCTAssertTrue(controller.advancedButton.isAccessibilityExpanded())
        XCTAssertFalse(controller.keysSection.isHidden, "the keys show either way")
        let openHeight = controller.view.fittingSize.height
        XCTAssertGreaterThan(openHeight, closedHeight + 150)
        XCTAssertEqual(controller.view.frame.height, openHeight, "the pane follows its content")

        // The next time the tab is made it opens as it was left.
        let again = storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.scrolling) as! PreferencesScrollingViewController
        again.uiStateDefaults = uiDefaults
        _ = again.view
        XCTAssertTrue(again.isAdvancedExpanded)
        XCTAssertEqual(again.view.frame.height, openHeight)

        send(controller.advancedButton)
        XCTAssertFalse(controller.isAdvancedExpanded)
        XCTAssertTrue(controller.advancedRows.allSatisfy(\.isHidden))
        XCTAssertFalse(controller.keysSection.isHidden)
        XCTAssertFalse(uiDefaults.bool(forKey: key))
        XCTAssertEqual(controller.view.frame.height, closedHeight)
    }

    func testAdvancedStateIsNotAScrollOption() {
        let controller = makeController()
        send(controller.advancedButton)
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertFalse(controller.hasSettingsToReset)
    }

    // MARK: - Reverse screen zoom

    /// The rows "Advanced" opens are set while the pane syncs, after its open or closed
    /// state was read: they follow it from the first moment, on the tab and on an app's page.
    func testReverseScreenZoomIsOnTheTabAloneWhetherAdvancedOpensOrNot() {
        for advanced in [false, true] {
            let tab = makeController(advanced: advanced)
            XCTAssertEqual(tab.advancedRows.count, 4)
            XCTAssertEqual(tab.advancedRows.map(\.isHidden), Array(repeating: !advanced, count: 4), "advanced: \(advanced)")
            XCTAssertEqual(tab.reverseScreenZoomSwitch.isHiddenOrHasHiddenAncestor, !advanced)

            let page = makeController(target: makeApplication(inherit: false), advanced: advanced)
            XCTAssertEqual(page.advancedRows, [page.glideTimeRow, page.smallestStepRow, page.trackpadEventsRow] as [NSView])
            XCTAssertEqual(page.advancedRows.map(\.isHidden), Array(repeating: !advanced, count: 3), "advanced: \(advanced)")
            XCTAssertTrue(page.reverseScreenZoomRow.isHidden, "the zoom is the screen's, not an app's")

            // Opened and closed, or the other way round: the page's row stays away.
            for _ in 0..<2 {
                send(tab.advancedButton)
                send(page.advancedButton)
                XCTAssertEqual(tab.reverseScreenZoomRow.isHidden, !tab.isAdvancedExpanded)
                XCTAssertTrue(page.advancedRows.allSatisfy { $0.isHidden == !page.isAdvancedExpanded })
                XCTAssertTrue(page.reverseScreenZoomRow.isHidden)
            }
        }
    }

    /// The app may be named after the view loaded: the row goes and the pane gets shorter,
    /// and back again.
    func testReverseScreenZoomLeavesWhenTheViewIsGivenAnApp() {
        let controller = makeController(advanced: true)
        controller.view.layoutSubtreeIfNeeded()
        let tab = controller.view.frame.height
        let row = controller.reverseScreenZoomRow.frame.height
        XCTAssertGreaterThan(row, 30)

        controller.currentTargetApplication = makeApplication(inherit: false)
        XCTAssertTrue(controller.reverseScreenZoomRow.isHidden)
        XCTAssertFalse(controller.trackpadEventsRow.isHidden)
        XCTAssertLessThan(controller.view.frame.height, tab - row + 1)

        controller.currentTargetApplication = nil
        XCTAssertFalse(controller.reverseScreenZoomRow.isHidden)
        XCTAssertEqual(controller.view.fittingSize.height, tab, accuracy: 0.5)
    }

    func testReverseScreenZoomWritesItsOwnSettingAndNothingElse() {
        let controller = makeController(advanced: true)
        XCTAssertEqual(controller.reverseScreenZoomSwitch.state, .off, "off by default")

        set(controller.reverseScreenZoomSwitch, true)
        XCTAssertTrue(Options.shared.reversesScreenZoom)
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT(), "scrolling keeps its direction")

        // The wheel's direction leaves it alone, and so does smoothing.
        set(controller.reverseSwitch, false)
        set(controller.smoothSwitch, false)
        XCTAssertTrue(Options.shared.reversesScreenZoom)
        XCTAssertEqual(controller.reverseScreenZoomSwitch.state, .on)

        set(controller.reverseScreenZoomSwitch, false)
        XCTAssertFalse(Options.shared.reversesScreenZoom)

        // Changed elsewhere (an import): shown when the tab is.
        Options.shared.reversesScreenZoom = true
        controller.viewWillAppear()
        XCTAssertEqual(controller.reverseScreenZoomSwitch.state, .on)
    }

    /// It alone makes the tab offer the reset; the reset turns it off, Undo brings it back,
    /// Redo turns it off again. An app's page neither counts it nor changes it.
    func testResetTurnsReverseScreenZoomOffAndUndoBringsItBack() {
        let controller = makeController(advanced: true)
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)
        set(controller.reverseScreenZoomSwitch, true)
        XCTAssertTrue(controller.hasSettingsToReset)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)

        let page = makeController(target: makeApplication(inherit: false), advanced: true)
        XCTAssertFalse(page.hasSettingsToReset, "not the app's")
        page.currentTargetApplication?.scroll.speed = 2
        page.syncViewWithOptions()
        send(page.resetToDefaultsButton)
        XCTAssertTrue(Options.shared.reversesScreenZoom, "\"Copy from Scrolling\" leaves it alone")

        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertFalse(Options.shared.reversesScreenZoom)
        XCTAssertEqual(controller.reverseScreenZoomSwitch.state, .off)
        XCTAssertFalse(controller.hasSettingsToReset)

        undo.undo()
        XCTAssertTrue(Options.shared.reversesScreenZoom)
        XCTAssertEqual(controller.reverseScreenZoomSwitch.state, .on, "and shown")
        undo.redo()
        XCTAssertFalse(Options.shared.reversesScreenZoom)
        XCTAssertEqual(controller.reverseScreenZoomSwitch.state, .off)
    }

    // MARK: - Reset

    func testResetIsOnlyOfferedWhenSomethingDiffers() {
        let controller = makeController()
        XCTAssertFalse(controller.hasSettingsToReset)
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)

        choose(.glide, in: controller)

        XCTAssertTrue(controller.hasSettingsToReset)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)
    }

    /// On a Mac with Natural scrolling off a new installation starts with "Reverse wheel
    /// direction" off (the main flag; the axes keep theirs): nothing differs from the
    /// defaults then, and a reset keeps the wheel in the classic direction.
    func testResetKeepsTheClassicDirectionOfAMacWithoutNaturalScrolling() {
        macOSNaturalScrolling(false)
        Options.shared.scroll.reverse = false
        let controller = makeController()
        XCTAssertEqual(controller.reverseSwitch.state, .off)
        XCTAssertFalse(controller.hasSettingsToReset)
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)

        choose(.glide, in: controller)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)
        send(controller.resetToDefaultsButton)

        XCTAssertFalse(Options.shared.scroll.reversesWheel)
        XCTAssertEqual(Options.shared.scroll.duration, OPTIONS_SCROLL_DEFAULT().duration)
        XCTAssertEqual(controller.reverseSwitch.state, .off)
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)

        // The direction turned on by hand differs from this Mac's defaults, and a reset
        // turns it off again.
        set(controller.reverseSwitch, true)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)
        send(controller.resetToDefaultsButton)
        XCTAssertFalse(Options.shared.scroll.reversesWheel)
    }

    func testResetRestoresTheDefaultsAndLeavesAdvancedOpen() {
        let controller = makeController(advanced: true)
        let scroll = Options.shared.scroll
        scroll.slow = ScrollHotkey(type: .keyboard, code: KeyCode.controlR)
        scroll.smooth = false
        scroll.reversesWheel = false
        scroll.speed = 2.0
        scroll.duration = 4.9
        scroll.step = 12
        scroll.smoothSimTrackpad = true
        scroll.dash = nil
        scroll.toggle = ScrollHotkey(type: .keyboard, code: KeyCode.controlL)
        scroll.block = nil
        controller.syncViewWithOptions()
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)

        send(controller.resetToDefaultsButton)

        let reset = Options.shared.scroll
        XCTAssertEqual(reset, OPTIONS_SCROLL_DEFAULT())
        XCTAssertTrue(reset.smooth)
        XCTAssertEqual(reset.duration, 3.69)
        XCTAssertEqual(reset.speed, 6.5)
        XCTAssertEqual(reset.step, 33.6)
        XCTAssertFalse(reset.smoothSimTrackpad)
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.smooth.rawValue)
        XCTAssertEqual(controller.scrollSpeedSlider.doubleValue, 6.5, accuracy: 1e-9)
        XCTAssertEqual(controller.smallestStepSlider.doubleValue, 33.6, accuracy: 1e-9)
        XCTAssertEqual(controller.trackpadEventsSwitch.state, .off)
        XCTAssertEqual(controller.reverseSwitch.state, .on)
        XCTAssertEqual(controller.keyBindButtons.map(\.title), ["⌥", "None", "⇧", "None", "⌘"])
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)
        XCTAssertTrue(controller.isAdvancedExpanded, "reset closes nothing")
        XCTAssertTrue(uiDefaults.bool(forKey: PreferencesScrollingViewController.advancedExpandedDefaultsKey))
    }

    /// "Reset to Defaults" asks nothing: Edit › Undo ("Undo Reset Scrolling") brings back
    /// every value it changed, the direction and the three keys too, and Redo resets again.
    func testResetCanBeUndoneAndRedone() throws {
        let controller = makeController(advanced: true)
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        let scroll = Options.shared.scroll
        scroll.smooth = false
        scroll.reversesWheel = false
        scroll.speed = 2.0
        scroll.duration = 4.9
        scroll.step = 12
        scroll.smoothSimTrackpad = true
        scroll.dash = nil
        scroll.toggle = ScrollHotkey(type: .keyboard, code: KeyCode.controlL)
        scroll.block = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let before = String(decoding: try encoder.encode(scroll), as: UTF8.self)
        controller.syncViewWithOptions()
        let titlesBefore = controller.keyBindButtons.map(\.title)

        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertTrue(undo.canUndo)
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Reset Scrolling")

        undo.undo()
        XCTAssertEqual(String(decoding: try encoder.encode(Options.shared.scroll), as: UTF8.self), before, "every value is back")
        XCTAssertEqual(controller.smoothSwitch.state, .off, "and shown")
        XCTAssertEqual(controller.reverseSwitch.state, .off)
        XCTAssertEqual(controller.scrollSpeedSlider.doubleValue, 2.0, accuracy: 1e-9)
        XCTAssertEqual(controller.glideTimeSlider.doubleValue, 4.9, accuracy: 1e-9)
        XCTAssertEqual(controller.smallestStepSlider.doubleValue, 12, accuracy: 1e-9)
        XCTAssertEqual(controller.trackpadEventsSwitch.state, .on)
        XCTAssertEqual(controller.keyBindButtons.map(\.title), titlesBefore)
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled)
        XCTAssertTrue(undo.canRedo)
        XCTAssertEqual(undo.redoMenuItemTitle, "Redo Reset Scrolling")

        undo.redo()
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT(), "reset again")
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)
        XCTAssertTrue(undo.canUndo, "the chain goes on")
        undo.undo()
        XCTAssertEqual(String(decoding: try encoder.encode(Options.shared.scroll), as: UTF8.self), before)

        // In the window, the window's undo manager takes it.
        controller.paneUndoManager = nil
        XCTAssertNil(controller.undoTarget, "no window, no Undo")
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(controller.view)
        XCTAssertTrue(controller.undoTarget === window.undoManager)
        controller.view.removeFromSuperview()
        window.close()
    }

    /// "Undo Reset Scrolling" from another pane (⌘Z after a switch elsewhere, which
    /// registers nothing): Scrolling comes forward and shows the values that are back;
    /// Redo too. The reset itself, clicked on the pane, moves nothing.
    func testUndoOfTheResetFromAnotherPaneShowsScrolling() throws {
        Options.shared.scroll.speed = 2.0
        let preferences = PreferencesSplitViewController(storyboard: storyboard, uiStateDefaults: nil)
        let scrolling = try XCTUnwrap(preferences.controller(for: PANEL_IDENTIFIER.scrolling) as? PreferencesScrollingViewController)
        scrolling.uiStateDefaults = uiDefaults
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 700),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = preferences
        addTeardownBlock { window.close() }
        let undo = try XCTUnwrap(window.undoManager)
        undo.groupsByEvent = false
        XCTAssertTrue(preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.scrolling))

        undo.beginUndoGrouping()
        send(scrolling.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Reset Scrolling")
        XCTAssertEqual(preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.scrolling)

        XCTAssertTrue(preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        undo.undo()
        XCTAssertEqual(Options.shared.scroll.speed, 2.0)
        XCTAssertEqual(preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.scrolling, "the pane comes forward")
        XCTAssertEqual(scrolling.scrollSpeedSlider.doubleValue, 2.0, accuracy: 1e-9, "and shows the values")

        XCTAssertTrue(preferences.selectPane(withIdentifier: PANEL_IDENTIFIER.general))
        undo.redo()
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertEqual(preferences.selectedPaneIdentifier, PANEL_IDENTIFIER.scrolling, "Redo too")
    }

    /// On an app's page the reset and its Undo touch that app's own options only, and the
    /// Undo still works once the page (and its controller) is gone.
    func testResetOnAnAppsPageCanBeUndoneAfterThePageIsGone() {
        let application = makeApplication(inherit: false)
        application.scroll.speed = 4.5
        application.scroll.reversesWheel = false
        application.scroll.dash = nil
        let undo = UndoManager()
        undo.groupsByEvent = false
        autoreleasepool {
            let controller = makeController(target: application, advanced: true)
            controller.paneUndoManager = undo
            undo.beginUndoGrouping()
            send(controller.resetToDefaultsButton)
            undo.endUndoGrouping()
            XCTAssertEqual(application.scroll, OPTIONS_SCROLL_DEFAULT())
        }

        undo.undo()
        XCTAssertEqual(application.scroll.speed, 4.5)
        XCTAssertFalse(application.scroll.reverse)
        XCTAssertNil(application.scroll.dash)
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT(), "the Scrolling settings are not touched")
        undo.redo()
        XCTAssertEqual(application.scroll, OPTIONS_SCROLL_DEFAULT())
    }

    // MARK: - Preview

    /// A refresh leaves only the knob the user is dragging alone; every other knob shows
    /// its stored value at once, and the dragged one too once it is let go.
    func testARefreshLeavesOnlyTheDraggedKnobAlone() {
        let controller = makeController(advanced: true)
        let speed = controller.scrollSpeedSlider as! PreferencesSlider
        speed.beginTracking()
        drag(speed, to: 8)
        XCTAssertEqual(Options.shared.scroll.speed, 8)

        Options.shared.scroll.speed = 3
        Options.shared.scroll.duration = 1.5
        controller.syncViewWithOptions()
        XCTAssertEqual(speed.doubleValue, 8, accuracy: 1e-9, "under the pointer")
        XCTAssertEqual(controller.glideTimeSlider.doubleValue, 1.5, accuracy: 1e-9, "not being dragged")

        // Let go: the slider's last action stores where it was left, and the knob shows it.
        speed.endTracking()
        XCTAssertFalse(speed.isTracking)
        XCTAssertEqual(Options.shared.scroll.speed, 8)
        XCTAssertEqual(speed.doubleValue, 8, accuracy: 1e-9)
        Options.shared.scroll.speed = 3
        controller.syncViewWithOptions()
        XCTAssertEqual(speed.doubleValue, 3, accuracy: 1e-9)
    }

    func testPreviewFollowsTheOptions() {
        let controller = makeController()
        var expected = ScrollPreviewView.Scene()
        expected.smoothing = true
        expected.duration = 3.69
        expected.speed = 6.5
        // With Natural scrolling on (the tests' answer) "Reverse wheel direction" turns the
        // wheel back to the classic direction: down the page.
        expected.reversed = false
        expected.emphasis = .wheel
        XCTAssertEqual(controller.previewView.scene, expected)
        XCTAssertFalse(controller.previewView.isHidden)

        choose(.float, in: controller)
        drag(controller.scrollSpeedSlider, to: 8.5)
        set(controller.reverseSwitch, false)
        set(controller.smoothSwitch, false)

        expected.smoothing = false
        expected.duration = 4.6
        expected.speed = 8.5
        expected.reversed = true
        XCTAssertEqual(controller.previewView.scene, expected)

        send(controller.resetToDefaultsButton)
        XCTAssertEqual(controller.previewView.scene.duration, 3.69)
        XCTAssertTrue(controller.previewView.scene.smoothing)
    }

    /// The preview shows the vertical wheel: only the horizontal axis reversed (settings
    /// from older builds) leaves it as macOS turns it (with Natural scrolling, up the page),
    /// while the switch is on.
    func testPreviewIsReversedOnlyWhenTheVerticalWheelIs() {
        Options.shared.scroll.reverse = true
        Options.shared.scroll.reverseVertical = false
        Options.shared.scroll.reverseHorizontal = true
        let controller = makeController()
        XCTAssertTrue(controller.reverseRow.isOn, "the switch: either axis")
        XCTAssertTrue(controller.previewView.scene.reversed, "the preview: the vertical wheel, as macOS turns it")

        Options.shared.scroll.reverseVertical = true
        Options.shared.scroll.reverseHorizontal = false
        controller.syncViewWithOptions()
        XCTAssertFalse(controller.previewView.scene.reversed, "turned back: down the page")

        Options.shared.scroll.reverse = false
        Options.shared.scroll.reverseVertical = true
        controller.syncViewWithOptions()
        XCTAssertTrue(controller.previewView.scene.reversed, "the main flag off stops both axes")
    }

    /// The preview moves the page as the wheel really moves it on this Mac: with Natural
    /// scrolling off the wheel is classic (down the page) while the switch is off, the other
    /// way while it is on; with it on, the opposite. Read again when the tab appears.
    /// Regression: the preview followed the switch alone and showed the default wheel
    /// (Natural on, switch on: classic) going up the page.
    func testPreviewShowsTheDirectionTheWheelHasOnThisMac() {
        macOSNaturalScrolling(false)
        Options.shared.scroll.reverse = false
        let controller = makeController()
        XCTAssertFalse(controller.previewView.scene.reversed, "classic: down the page")
        set(controller.reverseSwitch, true)
        XCTAssertTrue(controller.previewView.scene.reversed)

        macOSNaturalScrolling(true)
        controller.viewWillAppear()
        XCTAssertFalse(controller.previewView.scene.reversed, "turned back: classic")
        set(controller.reverseSwitch, false)
        XCTAssertTrue(controller.previewView.scene.reversed, "as macOS turns it: natural")
    }

    /// Natural scrolling switched in System Settings while the tab stays on show: back in
    /// Scrollio the preview moves the page as the wheel moves it now, and "Reset to
    /// Defaults" compares with this Mac's defaults as they are now. Regression: both were
    /// read only when the tab appeared, so they stayed as before until another pane had
    /// been shown in between.
    func testPreviewAndResetFollowNaturalScrollingWhenScrollioComesToTheFront() {
        // A new installation on a Mac with Natural scrolling on: the defaults, nothing to reset.
        let controller = makeController()
        XCTAssertFalse(controller.previewView.scene.reversed, "turned back: classic")
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)

        macOSNaturalScrolling(false)
        XCTAssertFalse(controller.previewView.scene.reversed, "not before Scrollio is back")
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        XCTAssertTrue(controller.previewView.scene.reversed, "reversed on a Mac that scrolls classic: up the page")
        XCTAssertTrue(controller.resetToDefaultsButton.isEnabled, "Reverse wheel direction is on, this Mac's default is off")

        macOSNaturalScrolling(true)
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        XCTAssertFalse(controller.previewView.scene.reversed)
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)
    }

    func testPreviewPointsOutAKeyWhileItsRowIsHoveredFocusedOrRecording() {
        let controller = makeController(advanced: true)
        XCTAssertEqual(controller.previewView.scene.emphasis, .wheel)

        let expected: [(ScrollHoldKey, ScrollPreviewView.Emphasis)] = [
            (.faster, .faster), (.slower, .slower), (.sideways, .sideways), (.zoom, .zoom), (.pause, .paused),
        ]
        for (key, emphasis) in expected {
            controller.keyRowHoverChanged(key, inside: true)
            XCTAssertEqual(controller.previewView.scene.emphasis, emphasis, "pointer over \(key)")
            controller.keyRowHoverChanged(key, inside: false)
            XCTAssertEqual(controller.previewView.scene.emphasis, .wheel)

            controller.keyFocusChanged(key, focused: true)
            XCTAssertEqual(controller.previewView.scene.emphasis, emphasis, "focus on \(key)")
            controller.keyFocusChanged(key, focused: false)
            XCTAssertEqual(controller.previewView.scene.emphasis, .wheel)

            controller.recordingKey = key
            XCTAssertEqual(controller.previewView.scene.emphasis, emphasis, "recording \(key)")
            controller.onRecordingStopped(KeyRecorder(), didRecord: false)
            XCTAssertEqual(controller.previewView.scene.emphasis, .wheel)
        }

        // Leaving one row after entering the next keeps the next one.
        controller.keyRowHoverChanged(.faster, inside: true)
        controller.keyRowHoverChanged(.sideways, inside: true)
        controller.keyRowHoverChanged(.faster, inside: false)
        XCTAssertEqual(controller.previewView.scene.emphasis, .sideways)
        // The row that records wins over the pointer.
        controller.recordingKey = .pause
        XCTAssertEqual(controller.previewView.scene.emphasis, .paused)
        controller.recordingKey = nil
        XCTAssertEqual(controller.previewView.scene.emphasis, .sideways)
    }

    /// The keys always show: the preview points out the key of the row under the pointer,
    /// focused or recording, whether "Advanced" is open or not.
    func testPreviewPointsOutTheKeysWithAdvancedClosedOrOpen() {
        let controller = makeController(advanced: false)
        XCTAssertFalse(controller.isAdvancedExpanded)
        controller.keyRowHoverChanged(.faster, inside: true)
        XCTAssertEqual(controller.previewView.scene.emphasis, .faster)
        controller.keyRowHoverChanged(.faster, inside: false)
        controller.keyFocusChanged(.pause, focused: true)
        XCTAssertEqual(controller.previewView.scene.emphasis, .paused)
        controller.recordingKey = .sideways
        XCTAssertEqual(controller.previewEmphasis, .sideways)

        // Opening and closing "Advanced" leaves it as it is.
        send(controller.advancedButton)
        XCTAssertTrue(controller.isAdvancedExpanded)
        XCTAssertEqual(controller.previewView.scene.emphasis, .sideways)
        send(controller.advancedButton)
        XCTAssertEqual(controller.previewView.scene.emphasis, .sideways)

        controller.recordingKey = nil
        controller.keyFocusChanged(.pause, focused: false)
        XCTAssertEqual(controller.previewView.scene.emphasis, .wheel)
    }

    func testKeyRowsReportThePointerThroughTrackingAreas() {
        let controller = makeController(advanced: true)
        for row in controller.keyRows {
            XCTAssertEqual(row.trackingAreas.count, 1)
            let area = row.trackingAreas[0]
            XCTAssertTrue(area.owner === controller)
            XCTAssertTrue(area.options.contains(.mouseEnteredAndExited))
            XCTAssertTrue(area.options.contains(.inVisibleRect))
        }
        // The recorder buttons report the keyboard focus.
        for (index, button) in controller.keyBindButtons.enumerated() {
            let recorder = button as? ScrollKeyRecorderButton
            XCTAssertNotNil(recorder?.onFocusChange)
            recorder?.onFocusChange?(true)
            XCTAssertEqual(controller.previewView.scene.emphasis, ScrollHoldKey.allCases[index].emphasis)
            recorder?.onFocusChange?(false)
        }
        XCTAssertEqual(controller.previewView.scene.emphasis, .wheel)
    }

    // MARK: - Per-app settings

    func testAnAppWithItsOwnSettingsEditsOnlyItsOwn() {
        let application = makeApplication(inherit: false)
        let controller = makeController(target: application, advanced: true)

        set(controller.smoothSwitch, false)
        set(controller.smoothSwitch, true)
        choose(.direct, in: controller)
        drag(controller.scrollSpeedSlider, to: 4.4)
        set(controller.reverseSwitch, false)
        drag(controller.smallestStepSlider, to: 20)
        set(controller.trackpadEventsSwitch, true)
        send(controller.keyClearButtons[ScrollHoldKey.faster.rawValue])

        XCTAssertEqual(application.scroll.duration, 2.0)
        XCTAssertEqual(application.scroll.speed, 4.5, "the app's slider has the tab's steps")
        XCTAssertFalse(application.scroll.reverse)
        XCTAssertEqual(application.scroll.step, 20)
        XCTAssertTrue(application.scroll.smoothSimTrackpad)
        XCTAssertNil(application.scroll.dash)
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT(), "the global options are untouched")
        XCTAssertTrue(controller.hasSettingsToReset)

        send(controller.resetToDefaultsButton)
        XCTAssertEqual(application.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)
    }

    /// An app that uses the Scrolling settings: its page keeps the settings out of sight
    /// (`ApplicationPageTests`); should they be reached all the same, they hold the global
    /// values and take no click, which would change the Scrolling settings.
    func testAnAppThatInheritsHasTheGlobalValuesAndNoControlOn() {
        Options.shared.scroll.speed = 8.5
        Options.shared.scroll.duration = 4.35
        Options.shared.scroll.smoothSimTrackpad = true
        let application = makeApplication(inherit: true)
        application.scroll.speed = 1.5
        let controller = makeController(target: application, advanced: true)

        XCTAssertEqual(controller.scrollSpeedSlider.doubleValue, 8.5, accuracy: 1e-9)
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.glide.rawValue)
        XCTAssertEqual(controller.trackpadEventsSwitch.state, .on)
        var controls: [NSControl] = [
            controller.smoothSwitch, controller.feelControl, controller.scrollSpeedSlider,
            controller.reverseSwitch, controller.glideTimeSlider, controller.smallestStepSlider,
            controller.trackpadEventsSwitch, controller.resetToDefaultsButton,
        ]
        controls.append(contentsOf: controller.keyBindButtons)
        controls.append(contentsOf: controller.keyClearButtons)
        XCTAssertTrue(controls.allSatisfy { !$0.isEnabled })
        XCTAssertTrue(controller.advancedButton.isEnabled, "looking is always allowed")
        XCTAssertFalse(controller.hasSettingsToReset)

        // The page's "Use settings from Scrolling" switch turns the app's own values on.
        application.inherit = false
        controller.syncViewWithOptions()
        XCTAssertEqual(controller.scrollSpeedSlider.doubleValue, 1.5, accuracy: 1e-9)
        XCTAssertEqual(controller.feelControl.selectedSegment, ScrollFeel.smooth.rawValue)
        XCTAssertTrue(controller.smoothSwitch.isEnabled)
        XCTAssertTrue(controller.scrollSpeedSlider.isEnabled)
        XCTAssertTrue(controller.keyBindButtons.allSatisfy(\.isEnabled))
        XCTAssertTrue(controller.hasSettingsToReset)
    }

    /// The page has no preview, and the thumb wheel's box in the same place as the tab,
    /// with a line of its own under it: the action is the app's Buttons part's, the speed
    /// and the direction are the app's own settings.
    func testThePerAppViewHasNoPreviewAndItsOwnThumbWheel() throws {
        let global = makeController()
        let perApp = makeController(target: makeApplication(inherit: false))
        XCTAssertFalse(global.previewView.isHidden)
        XCTAssertTrue(perApp.previewView.isHidden)
        for controller in [global, perApp] {
            XCTAssertFalse(controller.thumbWheelSection.isHiddenOrHasHiddenAncestor)
            XCTAssertFalse(controller.thumbWheelNote.isHiddenOrHasHiddenAncestor)
            XCTAssertTrue(controller.sections[1] === controller.thumbWheelSection, "under the main box")
        }
        XCTAssertEqual(global.thumbWheelNote.stringValue, "For the sideways wheel: an MX Master's thumb wheel, or a wheel that tilts.")
        let name = try XCTUnwrap(perApp.currentTargetApplication).getName()
        XCTAssertEqual(perApp.thumbWheelNote.stringValue,
                       "The action is also set in \(name) › Buttons. With Same as Scrolling, speed, direction and Follow the wheel follow Scrolling.")
        XCTAssertEqual(perApp.thumbWheelSection.accessibilityHelp(), perApp.thumbWheelNote.stringValue)
        global.view.layoutSubtreeIfNeeded()
        perApp.view.layoutSubtreeIfNeeded()
        // The line fits two lines of the box (the tab's takes one).
        let oneLine = global.thumbWheelNote.fittingSize.height
        XCTAssertGreaterThan(oneLine, 10)
        XCTAssertLessThanOrEqual(perApp.thumbWheelNote.fittingSize.height, 2 * oneLine + 0.5)
        // Shorter by the preview only (and the line's difference).
        let noteDifference = (global.thumbWheelNote.superview?.fittingSize.height ?? 0)
            - (perApp.thumbWheelNote.superview?.fittingSize.height ?? 0)
        XCTAssertEqual(
            global.view.fittingSize.height - perApp.view.fittingSize.height,
            ScrollPreviewView.preferredHeight + PreferencesGroupedForm.boxSpacing + noteDifference,
            accuracy: 0.5,
            "shorter by the preview and its space"
        )
    }

    func testAnAppsPageEmbedsTheTabWithItsApplication() throws {
        let application = makeApplication(inherit: false)
        application.scroll.speed = 4.2
        let page = ApplicationDetailViewController(application: application, uiStateDefaults: uiDefaults)
        var heightChanges = 0
        page.onHeightChange = { heightChanges += 1 }
        _ = page.view
        let tab = try XCTUnwrap(page.scrollingController)
        XCTAssertTrue(page.scrollingPart.children.first === tab, "in the page's Scrolling part")
        XCTAssertTrue(tab.isViewLoaded, "the settings load with the page")
        XCTAssertTrue(tab.view.isDescendant(of: page.view))

        XCTAssertTrue(tab.currentTargetApplication === application)
        XCTAssertEqual(page.view.fittingSize.width, PreferencesScrollingViewController.paneWidth)
        XCTAssertEqual(tab.scrollSpeedSlider.doubleValue, 4.2, accuracy: 1e-9)
        XCTAssertTrue(tab.previewView.isHidden)
        XCTAssertEqual(page.scrollingChoicePopUp.selectedTag(), ApplicationScrollingChoice.ownSettings.rawValue)
        // "Scrolling in …" is a pop-up row in a box of its own over the settings, as in the
        // boxes under it; the app's box holds the app alone.
        XCTAssertEqual(page.scrollingChoicePopUp.identifier?.rawValue, "apps-detail-inherit", "the switch's identifier")
        XCTAssertFalse(page.scrollingChoicePopUp.pullsDown)
        XCTAssertEqual(page.scrollingChoicePopUp.itemTitles, ["Same as Scrolling", "Own Settings", "Left to macOS"])
        XCTAssertEqual(page.scrollingChoiceRow.title, "Scrolling in \(application.getName())")
        XCTAssertEqual(page.scrollingChoicePopUp.accessibilityLabel(), page.scrollingChoiceRow.title, "named by its row")
        XCTAssertEqual(page.headerSection.box.rows.count, 1)
        XCTAssertTrue(page.headerSection.box.rows.first === page.headerRow)
        XCTAssertTrue(page.scrollingPart.choiceSection.box.rows.first === page.scrollingChoiceRow)

        // The page is as tall as the app's box and the settings under it, and follows
        // when "Advanced" opens and closes.
        page.view.layoutSubtreeIfNeeded()
        let header = page.view.fittingSize.height - tab.view.fittingSize.height
        XCTAssertGreaterThan(header, 100)
        tab.setAdvancedExpanded(false)
        let closed = page.view.fittingSize.height
        let changes = heightChanges
        tab.setAdvancedExpanded(true)
        XCTAssertEqual(heightChanges, changes + 1, "the page hears of it")
        let open = page.view.fittingSize.height
        XCTAssertEqual(open, tab.view.fittingSize.height + header, accuracy: 0.5)
        XCTAssertGreaterThan(open, closed + 150)
        tab.setAdvancedExpanded(false)
        XCTAssertEqual(page.view.fittingSize.height, closed, accuracy: 0.5)

        // Same as Scrolling takes the settings out of the page (the tab stays its child), and
        // the page hears of it.
        let beforeSwitch = heightChanges
        page.scrollingChoicePopUp.selectItem(withTag: ApplicationScrollingChoice.sameAsScrolling.rawValue)
        page.scrollingPart.choiceChanged(page.scrollingChoicePopUp)
        XCTAssertTrue(application.inherit)
        XCTAssertFalse(tab.view.isDescendant(of: page.view))
        XCTAssertTrue(page.scrollingPart.children.first === tab)
        XCTAssertEqual(heightChanges, beforeSwitch + 1)
        XCTAssertLessThan(page.view.fittingSize.height, header + 100, "the app's box and the switch's")
        // Out of sight, the settings take no click: one would change the Scrolling settings.
        XCTAssertFalse(tab.scrollSpeedSlider.isEnabled)
        XCTAssertEqual(tab.scrollSpeedSlider.doubleValue, 6.5, accuracy: 1e-9, "the global value")
        // "Advanced" out of sight changes nothing of the page's height.
        tab.setAdvancedExpanded(true)
        XCTAssertEqual(heightChanges, beforeSwitch + 1)
        tab.setAdvancedExpanded(false)
    }

    /// Left to macOS on an app's page: only what still acts there shows, the Thumb wheel
    /// box (editable: its action and Reverse stay as set). The main box, "Advanced", "Copy
    /// from Scrolling" and "While you hold a key" with its line are hidden (the engine lets an
    /// unsmoothed wheel through untouched, the keys act on a smoothed one only), and so is
    /// the thumb wheel's Speed while it scrolls sideways (applied to smoothed events only);
    /// a stepped action keeps it (its steps run unsmoothed). No line that shows names the
    /// hidden "Smooth scrolling". Every value stays stored. The pane hears of its new
    /// height, and of the old one when it goes back.
    func testLeftToMacOSShowsOnlyWhatStillActs() {
        let application = makeApplication(inherit: false)
        application.scroll.smooth = false
        application.scroll.reversesWheel = false
        application.scroll.speed = 2.5
        let controller = makeController(target: application, advanced: true)
        let full = controller.view.fittingSize.height
        XCTAssertFalse(controller.isLeftToMacOS)
        XCTAssertFalse(controller.keysNote.isHiddenOrHasHiddenAncestor, "smoothing is off: the keys' line")
        XCTAssertFalse(controller.thumbWheelSpeedRow.isHiddenOrHasHiddenAncestor)
        func visibleTexts() -> [String] {
            return allSubviews(of: controller.view).compactMap { $0 as? NSTextField }
                .filter { !$0.isHiddenOrHasHiddenAncestor }.map(\.stringValue)
        }
        XCTAssertTrue(visibleTexts().contains { $0.contains("Smooth scrolling") }, "the check below can see it")

        controller.isLeftToMacOS = true
        for view: NSView in [controller.smoothSwitch, controller.feelControl, controller.scrollSpeedSlider, controller.reverseSwitch,
                             controller.advancedButton, controller.glideTimeSlider, controller.resetToDefaultsButton,
                             controller.keysSection, controller.keyBindButtons[0], controller.keysNote, controller.thumbWheelSpeedSlider] {
            XCTAssertTrue(view.isHiddenOrHasHiddenAncestor)
        }
        for view: NSView in [controller.thumbWheelSection, controller.thumbWheelNote, controller.thumbWheelFunctionPopUp,
                             controller.thumbWheelReverseSwitch] {
            XCTAssertFalse(view.isHiddenOrHasHiddenAncestor)
        }
        XCTAssertEqual(visibleTexts().filter { $0.contains("Smooth scrolling") }, [])
        XCTAssertTrue(controller.thumbWheelReverseRow.isEnabled)
        XCTAssertTrue(controller.thumbWheelFunctionPopUp.isEnabled)
        XCTAssertLessThan(controller.view.fittingSize.height, full - 250)
        controller.view.layoutSubtreeIfNeeded()
        XCTAssertFalse(controller.view.hasAmbiguousLayout)
        XCTAssertEqual(application.scroll.speed, 2.5, "kept")

        // A stepped action uses the speed unsmoothed too: its row comes back, and its line
        // does not name smoothing.
        let folded = controller.view.fittingSize.height
        application.setOwnThumbWheelFunction(.tabs)
        controller.syncViewWithOptions()
        XCTAssertFalse(controller.thumbWheelSpeedSlider.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(controller.thumbWheelSpeedRow.isEnabled)
        XCTAssertGreaterThan(controller.view.fittingSize.height, folded + 20)
        XCTAssertEqual(visibleTexts().filter { $0.contains("Smooth scrolling") }, [])
        application.setOwnThumbWheelFunction(nil)
        controller.syncViewWithOptions()
        XCTAssertTrue(controller.thumbWheelSpeedSlider.isHiddenOrHasHiddenAncestor)
        XCTAssertEqual(controller.view.fittingSize.height, folded, accuracy: 0.5)

        controller.isLeftToMacOS = false
        XCTAssertFalse(controller.smoothSwitch.isHiddenOrHasHiddenAncestor)
        XCTAssertFalse(controller.resetToDefaultsButton.isHiddenOrHasHiddenAncestor)
        XCTAssertFalse(controller.keysNote.isHiddenOrHasHiddenAncestor, "the keys and their line come back")
        XCTAssertFalse(controller.keyBindButtons[0].isHiddenOrHasHiddenAncestor)
        XCTAssertFalse(controller.thumbWheelSpeedSlider.isHiddenOrHasHiddenAncestor)
        XCTAssertEqual(controller.view.fittingSize.height, full, accuracy: 0.5)
    }

    // MARK: - Layout

    func testRowsSitInTheirBoxes() {
        let controller = makeController(advanced: true)
        controller.view.layoutSubtreeIfNeeded()
        let inset = PreferencesGroupedForm.rowHorizontalInset
        let margin = PreferencesGroupedForm.margin
        let boxRight = PreferencesScrollingViewController.paneWidth - margin

        // The boxes span the pane between its margins.
        for section in controller.sections {
            let box = frame(of: section.box, in: controller)
            XCTAssertEqual(box.minX, margin, accuracy: 0.5)
            XCTAssertEqual(box.maxX, boxRight, accuracy: 0.5)
        }
        // Titles start at the box's inset; controls end at it. The sideways direction under
        // the wheel's stands further in.
        let rows: [PreferencesGroupRow] = controller.sections.flatMap(\.box.rows).filter { !($0 is PreferencesDisclosureRow) }
        let dependent: [PreferencesGroupRow] = [controller.reverseSidewaysRow]
        for row in rows {
            let indent = dependent.contains { $0 === row } ? PreferencesGroupedForm.dependentRowIndent : 0
            XCTAssertEqual(frame(of: row.titleLabel, in: controller).minX, margin + inset + indent, accuracy: 0.5, row.title)
        }
        var rightEdges: [NSView] = [
            controller.smoothSwitch, controller.reverseSwitch, controller.reverseSidewaysSwitch, controller.trackpadEventsSwitch,
            controller.reverseScreenZoomSwitch, controller.scrollSpeedValueLabel, controller.glideTimeValueLabel, controller.smallestStepValueLabel,
            controller.feelControl, controller.thumbWheelFunctionPopUp, controller.thumbWheelReverseSwitch,
        ]
        rightEdges.append(contentsOf: controller.keyClearButtons)
        rightEdges.append(contentsOf: [controller.thumbWheelSpeedRow.valueLabel].compactMap { $0 })
        for view in rightEdges {
            XCTAssertEqual(frame(of: view, in: controller).maxX, boxRight - inset, accuracy: 1, "\(view)")
        }
        // The sliders form one column (the thumb wheel's too), and so do the key recorders.
        let sliders = [
            controller.scrollSpeedSlider!, controller.glideTimeSlider!, controller.smallestStepSlider!,
            controller.thumbWheelSpeedSlider!,
        ]
        let sliderFrames = sliders.map { frame(of: $0, in: controller) }
        XCTAssertEqual(Set(sliderFrames.map { $0.minX.rounded() }).count, 1)
        XCTAssertEqual(Set(sliderFrames.map { $0.width.rounded() }).count, 1)
        XCTAssertEqual(Set(controller.keyBindButtons.map { frame(of: $0, in: controller).minX.rounded() }).count, 1)

        // Each control sits on the line of its title.
        var lines: [(NSView, PreferencesGroupRow)] = []
        lines.append((controller.smoothSwitch, controller.smoothRow))
        lines.append((controller.scrollSpeedSlider, controller.speedRow))
        lines.append((controller.reverseSwitch, controller.reverseRow))
        lines.append((controller.glideTimeSlider, controller.glideTimeRow))
        lines.append((controller.smallestStepSlider, controller.smallestStepRow))
        lines.append((controller.trackpadEventsSwitch, controller.trackpadEventsRow))
        lines.append((controller.reverseScreenZoomSwitch, controller.reverseScreenZoomRow))
        lines.append((controller.thumbWheelFunctionPopUp, controller.thumbWheelFunctionRow))
        lines.append((controller.thumbWheelSpeedSlider, controller.thumbWheelSpeedRow))
        lines.append((controller.thumbWheelReverseSwitch, controller.thumbWheelReverseRow))
        for (button, row) in zip(controller.keyBindButtons, controller.keyRows) {
            lines.append((button, row))
        }
        for (control, row) in lines {
            XCTAssertEqual(frame(of: control, in: controller).midY, frame(of: row.titleLabel, in: controller).midY, accuracy: 1, row.title)
        }

        // The five presets fill the width of the box under the text of "Feel".
        let feel = frame(of: controller.feelControl, in: controller)
        XCTAssertEqual(feel.minX, margin + inset, accuracy: 1)
        XCTAssertLessThan(feel.maxY, frame(of: controller.feelHintLabel, in: controller).minY)

        // The switches are the small ones of System Settings.
        for toggle in [controller.smoothSwitch!, controller.reverseSwitch!, controller.trackpadEventsSwitch!, controller.reverseScreenZoomSwitch!] {
            XCTAssertEqual(toggle.controlSize, PreferencesGroupedForm.switchControlSize)
        }
    }

    func testExplanationsAreShortLinesInTheHintStyle() {
        let controller = makeController(advanced: true)
        controller.view.layoutSubtreeIfNeeded()
        let measure = NSTextField(wrappingLabelWithString: "X")
        measure.font = PreferencesForm.hintFont
        let oneLine = measure.fittingSize.height
        let keys = [
            "scrolling-smooth-hint", "scrolling-speed-hint", "scrolling-reverse-hint",
            "scrolling-glide-time-hint", "scrolling-step-hint",
            "scrolling-key-faster-hint", "scrolling-key-slower-hint", "scrolling-key-sideways-hint", "scrolling-key-zoom-hint", "scrolling-key-pause-hint",
            "thumb-wheel-function-scroll-hint", "scrolling-thumb-wheel-speed-hint-scroll", "scrolling-thumb-wheel-note",
        ]
        let fields = allSubviews(of: controller.view).compactMap { $0 as? NSTextField }
        for key in keys {
            let field = fields.first { $0.stringValue == text(key) }
            XCTAssertEqual(field?.font?.pointSize, PreferencesForm.hintFontSize, key)
            XCTAssertEqual(field?.textColor, .secondaryLabelColor, key)
            XCTAssertEqual(field?.frame.height ?? 0, oneLine, accuracy: 0.5, "\(key) takes one line")
        }
        // The two explanations with a second sentence take two lines.
        for key in ["scrolling-trackpad-events-hint", "scrolling-reverse-zoom-hint"] {
            let field = fields.first { $0.stringValue == text(key) }
            XCTAssertEqual(field?.frame.height ?? 0, 2 * oneLine, accuracy: 0.5, key)
        }
        // The thumb wheel's "Reverse direction" keeps room for the longest action's line, and
        // Follow the wheel's line: two lines at most, in the hint style.
        for label in [controller.thumbWheelReverseRow.explanationLabel, controller.thumbWheelFollowRow.explanationLabel] {
            XCTAssertEqual(label.font?.pointSize, PreferencesForm.hintFontSize)
            XCTAssertEqual(label.textColor, .secondaryLabelColor)
        }
        XCTAssertLessThanOrEqual(controller.thumbWheelReverseRow.explanationLabel.frame.height, 2 * oneLine + 0.5)
        XCTAssertGreaterThanOrEqual(controller.thumbWheelReverseRow.explanationLabel.frame.height, oneLine - 0.5)
        choose(.desktops, in: controller)
        controller.view.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(controller.thumbWheelFollowRow.explanationLabel.frame.height, 2 * oneLine + 0.5)
        // Every preset's line fits the room kept for it, so the tab never jumps.
        let lines: [String] = ScrollFeel.allCases.map(\.localizedHint) + [ScrollFeel.customHint]
        for line in lines {
            controller.feelHintLabel.stringValue = line
            controller.view.layoutSubtreeIfNeeded()
            XCTAssertEqual(controller.feelHintLabel.frame.height, oneLine, accuracy: 0.5, line)
        }
    }

    func testPickingAFeelNeverChangesTheHeight() {
        let controller = makeController(advanced: true)
        let height = controller.view.fittingSize.height
        for feel in ScrollFeel.allCases {
            choose(feel, in: controller)
            XCTAssertEqual(controller.view.fittingSize.height, height, "\(feel)")
        }
        drag(controller.glideTimeSlider, to: 2.6)
        XCTAssertEqual(controller.view.fittingSize.height, height, "custom")
    }

    // MARK: - "Undo Reset"

    /// A reset can be undone with Edit › Undo, where nobody looks: for a few seconds after
    /// a reset the button itself reads "Undo Reset" and takes it back. Then, or as soon as a
    /// setting changes, it is "Reset to Defaults" again, and Edit › Undo still works.
    func testAfterAResetTheButtonOffersToUndoItForAMoment() {
        let controller = makeController(advanced: true)
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        controller.undoOfferDuration = 0.15
        let button = controller.resetToDefaultsButton!
        /// A click that resets, as one event: its Undo is one group.
        func click() {
            undo.beginUndoGrouping()
            send(button)
            undo.endUndoGrouping()
        }
        let scroll = Options.shared.scroll
        scroll.speed = 2.0
        scroll.dash = nil
        Options.shared.thumbWheel.speed = 2
        controller.syncViewWithOptions()
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertTrue(button.isEnabled)
        XCTAssertFalse(controller.offersUndoOfReset)

        click()
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertEqual(Options.shared.thumbWheel, .default)
        XCTAssertTrue(controller.offersUndoOfReset)
        XCTAssertEqual(button.title, "Undo Reset")
        XCTAssertTrue(button.isEnabled, "it was greyed out right after the reset")

        // "Undo Reset": every value is back, as with Edit › Undo, and Redo is there.
        send(button)
        XCTAssertEqual(Options.shared.scroll.speed, 2.0)
        XCTAssertNil(Options.shared.scroll.dash)
        XCTAssertEqual(Options.shared.thumbWheel.speed, 2)
        XCTAssertFalse(controller.offersUndoOfReset)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertTrue(button.isEnabled)
        XCTAssertTrue(undo.canRedo)
        XCTAssertEqual(undo.redoMenuItemTitle, "Redo Reset Scrolling")

        // The offer ends by itself; Edit › Undo still takes the reset back.
        click()
        XCTAssertEqual(button.title, "Undo Reset")
        // (Waited for, not timed: after a fixed 0.4 s a busy main queue had not ended it yet.)
        let deadline = Date().addingTimeInterval(10)
        while controller.offersUndoOfReset, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertFalse(controller.offersUndoOfReset)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertFalse(button.isEnabled, "nothing differs from the defaults")
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Reset Scrolling")
        undo.undo()
        XCTAssertEqual(Options.shared.scroll.speed, 2.0)
        XCTAssertTrue(button.isEnabled)

        // A change after a reset ends the offer: the next click resets, it does not undo.
        click()
        XCTAssertTrue(controller.offersUndoOfReset)
        drag(controller.scrollSpeedSlider, to: 8)
        XCTAssertFalse(controller.offersUndoOfReset)
        XCTAssertEqual(button.title, "Reset to Defaults")
        XCTAssertTrue(button.isEnabled)
        click()
        XCTAssertEqual(Options.shared.scroll.speed, 6.5, "a reset")
        XCTAssertTrue(controller.offersUndoOfReset)

        // A setting changed behind the pane's back (the menu bar, another pane): the click
        // still resets.
        Options.shared.scroll.speed = 3
        click()
        XCTAssertEqual(Options.shared.scroll.speed, 6.5, "a reset, not an Undo of the one before")

        // The pane goes away: the offer goes with it.
        XCTAssertTrue(controller.offersUndoOfReset)
        controller.viewDidDisappear()
        XCTAssertFalse(controller.offersUndoOfReset)
        XCTAssertEqual(button.title, "Reset to Defaults")
    }

    /// Without an undo manager (the pane in no window) there is no Undo to offer: the button
    /// stays "Reset to Defaults", greyed out after a reset as before.
    func testWithoutUndoTheButtonOffersNone() {
        let controller = makeController()
        XCTAssertNil(controller.undoTarget)
        Options.shared.scroll.speed = 2.0
        controller.syncViewWithOptions()
        send(controller.resetToDefaultsButton)
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT())
        XCTAssertFalse(controller.offersUndoOfReset)
        XCTAssertEqual(controller.resetToDefaultsButton.title, "Reset to Defaults")
        XCTAssertFalse(controller.resetToDefaultsButton.isEnabled)
    }

    /// "Undo Reset" takes back only the reset: with something else on top of the Undo stack
    /// (a button removed under Buttons, in the same window) it does nothing.
    func testUndoResetLeavesAnotherUndoAlone() {
        let controller = makeController()
        let undo = UndoManager()
        undo.groupsByEvent = false
        controller.paneUndoManager = undo
        Options.shared.scroll.speed = 2.0
        controller.syncViewWithOptions()
        undo.beginUndoGrouping()
        send(controller.resetToDefaultsButton)
        undo.endUndoGrouping()
        XCTAssertTrue(controller.offersUndoOfReset)

        var otherUndone = false
        undo.beginUndoGrouping()
        undo.registerUndo(withTarget: self) { _ in otherUndone = true }
        undo.setActionName("Remove Button")
        undo.endUndoGrouping()

        send(controller.resetToDefaultsButton)
        XCTAssertFalse(otherUndone, "not its Undo to take")
        XCTAssertEqual(Options.shared.scroll, OPTIONS_SCROLL_DEFAULT(), "the reset stays")
        XCTAssertFalse(controller.offersUndoOfReset)
        XCTAssertEqual(undo.undoMenuItemTitle, "Undo Remove Button")
    }

    // MARK: - The keys need a smoothed wheel

    /// The keys of "While you hold a key" but Zoom act on a smoothed wheel only (the 5× and the
    /// sideways turn are the smoothing engine's; pausing needs something to pause). With
    /// "Smooth scrolling" off they stayed on and did nothing, without a word: now a muted
    /// line under their box says so, close under it, and the pane grows by exactly that line.
    /// The keys stay editable for when smoothing is on again.
    func testWithSmoothingOffALineUnderTheKeysSaysTheyNeedIt() throws {
        let controller = makeController(advanced: true)
        let holder = try XCTUnwrap(controller.keysNote.superview)
        controller.view.layoutSubtreeIfNeeded()
        let smoothHeight = controller.view.fittingSize.height
        XCTAssertTrue(holder.isHidden, "nothing to say while the wheel is smoothed")
        XCTAssertEqual(controller.keysNote.identifier, PreferencesScrollingViewController.Identifier.keysNote)

        set(controller.smoothSwitch, false)
        controller.view.setFrameSize(controller.view.fittingSize)
        controller.view.layoutSubtreeIfNeeded()
        XCTAssertFalse(holder.isHidden)
        XCTAssertEqual(controller.keysNote.stringValue, "While Smooth scrolling is off, only Zoom works.")
        XCTAssertEqual(controller.keysNote.font?.pointSize, PreferencesForm.hintFontSize)
        XCTAssertEqual(controller.keysNote.textColor, .secondaryLabelColor)
        XCTAssertTrue(controller.keyRows.allSatisfy(\.isEnabled), "still editable")
        XCTAssertTrue(controller.keyBindButtons.allSatisfy(\.isEnabled))
        // Close under the keys' box, at the rows' inset; "Advanced" a box's gap under the line.
        let keysBox = frame(of: controller.keysSection.box, in: controller)
        let line = frame(of: holder, in: controller)
        let advancedBox = frame(of: controller.advancedSection.box, in: controller)
        XCTAssertEqual(keysBox.minY - line.maxY, PreferencesGroupedForm.noteSpacing, accuracy: 1)
        XCTAssertEqual(line.minY - advancedBox.maxY, PreferencesGroupedForm.boxSpacing, accuracy: 1)
        XCTAssertEqual(
            frame(of: controller.keysNote, in: controller).minX,
            keysBox.minX + PreferencesGroupedForm.rowHorizontalInset, accuracy: 1
        )
        XCTAssertEqual(
            controller.view.fittingSize.height, smoothHeight + line.height + PreferencesGroupedForm.noteSpacing, accuracy: 1,
            "taller by the line and its gap, nothing else"
        )

        // On again: the line goes and the boxes stand as before.
        set(controller.smoothSwitch, true)
        controller.view.setFrameSize(controller.view.fittingSize)
        controller.view.layoutSubtreeIfNeeded()
        XCTAssertTrue(holder.isHidden)
        XCTAssertEqual(controller.view.fittingSize.height, smoothHeight, accuracy: 0.5)
        XCTAssertEqual(
            frame(of: controller.keysSection.box, in: controller).minY - frame(of: controller.advancedSection.box, in: controller).maxY,
            PreferencesGroupedForm.boxSpacing, accuracy: 1
        )
    }

    /// The line follows the settings shown: stored smoothing off shows it from the start, an
    /// app's own settings on its page, and an app that inherits shows what Scrolling has.
    func testTheKeysLineFollowsTheSettingsShown() throws {
        Options.shared.scroll.smooth = false
        let tab = makeController()
        XCTAssertEqual(tab.keysNote.superview?.isHidden, false, "from the start")
        XCTAssertEqual(tab.view.frame.size, tab.view.fittingSize, "the pane is as tall as what it shows")

        Options.shared.scroll.smooth = true
        let own = makeApplication(inherit: false)
        own.scroll.smooth = false
        let page = makeController(target: own)
        XCTAssertEqual(page.keysNote.superview?.isHidden, false, "the app's own smoothing is off")
        own.scroll.smooth = true
        page.syncViewWithOptions()
        XCTAssertEqual(page.keysNote.superview?.isHidden, true)

        let inherits = makeApplication(inherit: true)
        inherits.scroll.smooth = false
        let inherited = makeController(target: inherits)
        XCTAssertEqual(inherited.keysNote.superview?.isHidden, true, "it follows Scrolling, where smoothing is on")
    }
}

/// Renders the tab off screen for a look at it: light and dark, "Advanced" closed and
/// open, the defaults, a custom glide time and smoothing off, the tab and an app's page
/// under Apps. Off screen the window's material draws a flat grey and vibrant text is not
/// blended, so text looks a little dimmer than on screen. Only runs when asked to:
/// `TEST_RUNNER_SCROLLIO_SHOTS_DIR=<folder> xcodebuild … test -only-testing:ScrollioTests/PreferencesScrollingRenderTests`.
final class PreferencesScrollingRenderTests: XCTestCase {

    private var originalScroll: OPTIONS_SCROLL_DEFAULT!
    private var uiDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        originalScroll = Options.shared.scroll
        Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
        uiDefaults = TestDefaults.make(for: self)
    }

    override func tearDown() {
        Options.shared.scroll = originalScroll
        originalScroll = nil
        uiDefaults = nil
        super.tearDown()
    }

    func testRenderTheTab() throws {
        let directory = try RenderShots.directory(for: "the Scrolling tab")
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesScrollingViewController.self))
        let key = PreferencesScrollingViewController.advancedExpandedDefaultsKey

        for advanced in [false, true] {
            uiDefaults.set(advanced, forKey: key)
            let state = advanced ? "advanced" : "basic"

            // The defaults: the "Smooth" feel at speed 6.3.
            Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
            let tab = storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.scrolling) as! PreferencesScrollingViewController
            tab.uiStateDefaults = uiDefaults
            try render(tab.view, name: "tab-\(state)", into: directory)

            // A custom glide time, smoothing off, a key cleared.
            Options.shared.scroll.duration = 2.6
            Options.shared.scroll.toggle = nil
            tab.syncViewWithOptions()
            try render(tab.view, name: "tab-\(state)-custom", into: directory)
            Options.shared.scroll.smooth = false
            tab.syncViewWithOptions()
            try render(tab.view, name: "tab-\(state)-smooth-off", into: directory)

            // "Reverse wheel direction" off: the sideways switch under it dims.
            Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
            Options.shared.scroll.reversesWheel = false
            tab.syncViewWithOptions()
            try render(tab.view, name: "tab-\(state)-reverse-off", into: directory)

            // Three kinds of hold key: a modifier, a mouse button, none.
            if advanced {
                Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
                Options.shared.scroll.dash = ScrollHotkey(type: .keyboard, code: KeyCode.optionL)
                Options.shared.scroll.toggle = ScrollHotkey(type: .mouse, code: 3)
                Options.shared.scroll.block = nil
                tab.syncViewWithOptions()
                try render(tab.view, name: "tab-advanced-keys", into: directory)
            }

            // An app's page, with settings of its own and inheriting.
            Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
            for inherit in [false, true] {
                let application = Application(path: "/System/Applications/Calculator.app")
                application.inherit = inherit
                application.scroll.duration = ScrollFeel.direct.duration
                let page = ApplicationDetailViewController(application: application, uiStateDefaults: uiDefaults)
                // On the pane's background, as the Apps pane shows it.
                let pane = PreferencesForm.makeBackground()
                pane.addSubview(page.view)
                NSLayoutConstraint.activate([
                    page.view.topAnchor.constraint(equalTo: pane.topAnchor),
                    page.view.bottomAnchor.constraint(equalTo: pane.bottomAnchor),
                    page.view.leadingAnchor.constraint(equalTo: pane.leadingAnchor),
                    page.view.trailingAnchor.constraint(equalTo: pane.trailingAnchor),
                ])
                pane.setFrameSize(pane.fittingSize)
                try render(pane, name: "per-app-\(state)\(inherit ? "-inherit" : "")", into: directory)
            }
        }

        // The Gestures tab next to it, to compare the grid and the spacing.
        let gestures = GesturesPreferencesViewController(isInteractiveAvailable: { true })
        gestures.deviceSource = MouseGestureDeviceSource(support: { .none }, refresh: {})
        gestures.bindingSummary = { MouseGestureBindingSummary(hasGestureButton: true, hasLogitechGestureButton: false) }
        try render(gestures.view, name: "reference-gestures", into: directory)
    }

    /// Writes `<name>-light.png` and `<name>-dark.png`. The pane's own background is a
    /// behind-window material that draws nothing off screen, so the window colour stands in.
    /// The appearance is set on a parent, as the window sets it: the pane's material then
    /// gives its content the vibrant appearance it has on screen.
    private func render(_ view: NSView, name: String, into directory: URL) throws {
        let host = NSView(frame: view.frame)
        host.addSubview(view)
        defer { view.removeFromSuperview() }
        for (suffix, appearanceName) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
            host.appearance = appearance
            view.layoutSubtreeIfNeeded()
            view.display()
            let bounds = view.bounds
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: bounds))
            view.cacheDisplay(in: bounds, to: rep)

            let image = NSImage(size: bounds.size)
            image.addRepresentation(try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            )))
            let canvas = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            canvas.size = bounds.size
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: canvas))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            appearance.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                bounds.fill()
            }
            rep.draw(in: bounds)
            NSGraphicsContext.restoreGraphicsState()

            let png = try XCTUnwrap(canvas.representation(using: .png, properties: [:]))
            try png.write(to: directory.appendingPathComponent("\(name)-\(suffix).png"))
        }
    }
}
