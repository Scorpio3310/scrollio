import XCTest
@testable import Scrollio_Debug

private final class ShortcutMenuTestTarget: NSObject {
    @objc func noop(_ sender: Any?) {}
}

final class ButtonBindingTests: XCTestCase {

    private func makeResolvedPresentation(
        shortcut: SystemShortcut.Shortcut? = nil,
        customBindingName: String? = nil,
        isRecording: Bool = false
    ) -> ActionPresentation {
        ActionDisplayResolver().resolve(
            shortcut: shortcut,
            customBindingName: customBindingName,
            isRecording: isRecording
        )
    }

    /// A button's action pull-down, as the Buttons pane makes it. Nothing is recorded:
    /// tests call the recorder's delegate methods themselves.
    private func makePullDown(
        binding: ButtonBinding,
        onShortcutSelected: @escaping (SystemShortcut.Shortcut?) -> Void = { _ in },
        onOpenTargetSelectionRequested: @escaping () -> Void = {},
        onGestureSettingsRequested: @escaping () -> Void = {}
    ) -> ButtonActionPullDown {
        let pullDown = ButtonActionPullDown(binding: binding)
        pullDown.onShortcutSelected = onShortcutSelected
        pullDown.onOpenTargetSelectionRequested = onOpenTargetSelectionRequested
        pullDown.onGestureSettingsRequested = onGestureSettingsRequested
        pullDown.startShortcutRecorder = { _ in }
        return pullDown
    }

    /// The title a pull-down shows: its first item.
    private func shownTitle(_ pullDown: NSPopUpButton) -> String? {
        return pullDown.menu?.items.first?.title
    }

    private func makeBinding(_ shortcut: SystemShortcut.Shortcut) -> ButtonBinding {
        return ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: shortcut.identifier
        )
    }

    // MARK: - Gesture Navigation in the action menu

    func testShowGestureSettings_onlyWhileGestureNavigationIsTheAction() throws {
        let gesture = makePullDown(binding: makeBinding(SystemShortcut.mouseGestureNavigation))
        let menu = try XCTUnwrap(gesture.menu)
        let item = try XCTUnwrap(gesture.gestureSettingsItem)
        XCTAssertFalse(item.isHidden)
        XCTAssertEqual(item.title, "Show in Gestures")
        // Under Gesture Navigation, after "Own Gestures…".
        let gestureIndex = try XCTUnwrap(menu.items.firstIndex {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == SystemShortcut.mouseGestureNavigation.identifier
        })
        let own = try XCTUnwrap(gesture.ownGesturesItem)
        XCTAssertFalse(own.isHidden)
        XCTAssertEqual(own.title, "Own Gestures…")
        XCTAssertEqual(menu.index(of: own), gestureIndex + 1)
        XCTAssertEqual(menu.index(of: item), gestureIndex + 2)

        let copy = makePullDown(binding: makeBinding(SystemShortcut.copy))
        XCTAssertEqual(copy.gestureSettingsItem?.isHidden, true)
        XCTAssertEqual(copy.ownGesturesItem?.isHidden, true)
    }

    func testShowGestureSettings_asksForTheGesturesPaneWithoutChangingTheBinding() throws {
        var requests = 0
        var selected = 0
        let pullDown = makePullDown(
            binding: makeBinding(SystemShortcut.mouseGestureNavigation),
            onShortcutSelected: { _ in selected += 1 },
            onGestureSettingsRequested: { requests += 1 }
        )
        let item = try XCTUnwrap(pullDown.gestureSettingsItem)

        pullDown.shortcutSelected(item)

        XCTAssertEqual(requests, 1)
        XCTAssertEqual(selected, 0)
        XCTAssertEqual(shownTitle(pullDown), SystemShortcut.mouseGestureNavigation.localizedName)
    }

    func testSelectingGestureNavigation_bindsItAndOffersItsSettings() throws {
        var requests = 0
        var selected: [String?] = []
        let pullDown = makePullDown(
            binding: makeBinding(SystemShortcut.copy),
            onShortcutSelected: { selected.append($0?.identifier) },
            onGestureSettingsRequested: { requests += 1 }
        )
        let menu = try XCTUnwrap(pullDown.menu)
        let item = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        item.representedObject = SystemShortcut.mouseGestureNavigation

        pullDown.shortcutSelected(item)

        XCTAssertEqual(selected, [SystemShortcut.mouseGestureNavigation.identifier])
        XCTAssertEqual(requests, 0, "no popover any more: the menu offers the Gestures pane")
        XCTAssertTrue(pullDown.menu === menu, "choosing an item never replaces the menu it came from")
        XCTAssertEqual(pullDown.gestureSettingsItem?.isHidden, false)
    }

    func testGestureActionCategories_offerOneShotActionsOnly() {
        let identifiers = MouseGestureSettingsControls.actionCategories(showLogiActions: false)
            .flatMap { $0.shortcuts.map(\.identifier) }

        XCTAssertTrue(identifiers.contains(SystemShortcut.moveSpaceLeft.identifier))
        XCTAssertTrue(identifiers.contains(SystemShortcut.navigateBack.identifier))
        XCTAssertTrue(identifiers.contains(SystemShortcut.mouseBackClick.identifier))
        XCTAssertFalse(identifiers.contains(SystemShortcut.mouseGestureNavigation.identifier))
        XCTAssertFalse(identifiers.contains(SystemShortcut.modifierShift.identifier))
        XCTAssertFalse(identifiers.contains(SystemShortcut.scrollDash.identifier))
        XCTAssertFalse(identifiers.contains(SystemShortcut.logiSmartShiftToggle.identifier))

        let withLogi = MouseGestureSettingsControls.actionCategories(showLogiActions: true)
            .flatMap { $0.shortcuts.map(\.identifier) }
        XCTAssertTrue(withLogi.contains(SystemShortcut.logiSmartShiftToggle.identifier))
    }

    private func flushMainQueue() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }

    private func advanceMainRunLoop(by interval: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(interval))
    }

    func testPrepareCustomCache_regularKey() {
        var binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::40:1048576"
        )
        binding.prepareCustomCache()
        XCTAssertEqual(binding.cachedCustomCode, 40)
        XCTAssertEqual(binding.cachedCustomModifiers, 1048576)
    }

    func testPrepareCustomCache_modifierKey_stripsRedundantFlag() {
        var binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::56:131072"
        )
        binding.prepareCustomCache()
        XCTAssertEqual(binding.cachedCustomCode, 56)
        XCTAssertEqual(binding.cachedCustomModifiers, 0)
    }

    func testPrepareCustomCache_nonCustomBinding() {
        var binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "missionControl"
        )
        binding.prepareCustomCache()
        XCTAssertNil(binding.cachedCustomCode)
        XCTAssertNil(binding.cachedCustomModifiers)
    }

    func testPrepareCustomCache_invalidFormat() {
        var binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::abc:xyz"
        )
        binding.prepareCustomCache()
        XCTAssertNil(binding.cachedCustomCode)
        XCTAssertNil(binding.cachedCustomModifiers)
    }

    func testPrepareCustomCache_masksIrrelevantModifierFlags() {
        let rawModifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue) | (1 << 24)
        var binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::21:\(rawModifiers)"
        )

        binding.prepareCustomCache()

        XCTAssertEqual(binding.cachedCustomCode, 21)
        XCTAssertEqual(
            binding.cachedCustomModifiers,
            UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue)
        )
    }

    func testPrepareCustomCache_typedMouseBindingPreservesMouseType() {
        var binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 5, modifiers: 0, displayComponents: ["🖱5"], deviceFilter: nil),
            systemShortcutName: "custom::mouse:3:0"
        )

        binding.prepareCustomCache()

        XCTAssertEqual(binding.cachedCustomType, .mouse)
        XCTAssertEqual(binding.cachedCustomCode, 3)
        XCTAssertEqual(binding.cachedCustomModifiers, 0)
    }

    func testPrepareCustomCache_legacyHighCodeBindingInfersMouseType() {
        var binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 5, modifiers: 0, displayComponents: ["🖱5"], deviceFilter: nil),
            systemShortcutName: "custom::1006:0"
        )

        binding.prepareCustomCache()

        XCTAssertEqual(binding.cachedCustomType, .mouse)
        XCTAssertEqual(binding.cachedCustomCode, 1006)
        XCTAssertEqual(binding.cachedCustomModifiers, 0)
    }

    func testNormalizedCustomBindingName_encodesMouseType() {
        XCTAssertEqual(
            ButtonBinding.normalizedCustomBindingName(type: .mouse, code: 3, modifiers: 0),
            "custom::mouse:3:0"
        )
    }

    func testInit_withCreatedAt_preservesTimestamp() {
        let pastDate = Date(timeIntervalSince1970: 1000000)
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "test",
            createdAt: pastDate
        )
        XCTAssertEqual(binding.createdAt, pastDate)
    }

    func testInit_defaultCreatedAt_usesNow() {
        let before = Date()
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "test"
        )
        let after = Date()
        XCTAssertGreaterThanOrEqual(binding.createdAt, before)
        XCTAssertLessThanOrEqual(binding.createdAt, after)
    }

    func testCodableRoundtrip_preservesFields() {
        let original = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::56:0"
        )
        let data = try! JSONEncoder().encode(original)
        let decoded = try! JSONDecoder().decode(ButtonBinding.self, from: data)
        XCTAssertEqual(decoded.id, original.id)
        XCTAssertEqual(decoded.systemShortcutName, "custom::56:0")
        XCTAssertNil(decoded.cachedCustomCode)
    }

    func testEquatable_ignoresTransientCache() {
        var a = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::56:0"
        )
        let b = a
        a.prepareCustomCache()
        XCTAssertEqual(a, b)
    }

    func testPredefinedModifierShortcut_matchesEquivalentCustomBinding() {
        XCTAssertEqual(
            SystemShortcut.predefinedModifierShortcut(matchingCustomBinding: "custom::56:0")?.identifier,
            "modifierShift"
        )
        XCTAssertEqual(
            SystemShortcut.predefinedModifierShortcut(matchingCustomBinding: "custom::56:131072")?.identifier,
            "modifierShift"
        )
        XCTAssertEqual(
            SystemShortcut.predefinedModifierShortcut(matchingCustomBinding: "custom::58:524288")?.identifier,
            "modifierOption"
        )
        XCTAssertNil(SystemShortcut.predefinedModifierShortcut(matchingCustomBinding: "custom::58:131072"))
    }

    func testDisplayShortcut_matchesUniqueCustomBindingEquivalent() {
        let modifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue)
        XCTAssertEqual(
            SystemShortcut.displayShortcut(matchingBindingName: "custom::21:\(modifiers)")?.identifier,
            "screenshotSelection"
        )
    }

    func testDisplayShortcut_matchesUniqueCustomBindingEquivalentWithIrrelevantFlags() {
        let modifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue) | (1 << 24)
        XCTAssertEqual(
            SystemShortcut.displayShortcut(matchingBindingName: "custom::21:\(modifiers)")?.identifier,
            "screenshotSelection"
        )
    }

    func testDisplayShortcut_returnsNilForAmbiguousCustomBindingEquivalent() {
        let modifiers = UInt64(NSEvent.ModifierFlags.command.rawValue)
        XCTAssertNil(SystemShortcut.displayShortcut(matchingBindingName: "custom::34:\(modifiers)"))
    }

    func testDisplayShortcut_doesNotMatchScrollActionPlaceholderCode() {
        XCTAssertNil(SystemShortcut.displayShortcut(matchingBindingName: "custom::65532:0"))
    }

    func testDisplayShortcut_matchesTypedMouseBackCustomBinding() {
        XCTAssertEqual(
            SystemShortcut.displayShortcut(matchingBindingName: "custom::mouse:3:0")?.identifier,
            "mouseBackClick"
        )
    }

    func testActionDisplayResolver_prioritizesRecordingPromptOverExistingShortcut() {
        let presentation = makeResolvedPresentation(
            shortcut: SystemShortcut.screenshotSelection,
            customBindingName: "custom::1007:0",
            isRecording: true
        )

        XCTAssertEqual(presentation.kind, .recordingPrompt)
        XCTAssertEqual(presentation.title, NSLocalizedString("custom-recording-prompt", comment: ""))
        XCTAssertNil(presentation.symbolName)
        XCTAssertNil(presentation.image)
    }

    func testActionDisplayResolver_upgradesRecognizedCustomBindingToNamedAction() {
        let modifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue)
        let presentation = makeResolvedPresentation(customBindingName: "custom::21:\(modifiers)")

        XCTAssertEqual(presentation.kind, .namedAction)
        XCTAssertEqual(presentation.title, SystemShortcut.screenshotSelection.localizedName)
        XCTAssertEqual(presentation.symbolName, SystemShortcut.screenshotSelection.symbolName)
    }

    func testActionDisplayResolver_upgradesTypedMouseBackCustomBindingToNamedAction() {
        let presentation = makeResolvedPresentation(customBindingName: "custom::mouse:3:0")

        XCTAssertEqual(presentation.kind, .namedAction)
        XCTAssertEqual(presentation.title, SystemShortcut.mouseBackClick.localizedName)
    }

    func testActionDisplayResolver_showsTypedMouseCustomBindingAsText() {
        let presentation = makeResolvedPresentation(customBindingName: "custom::mouse:5:0")

        XCTAssertEqual(presentation.kind, .keyCombo)
        XCTAssertEqual(presentation.title, "Button 5")
        XCTAssertEqual(presentation.symbolName, "computermouse")
    }

    func testActionDisplayResolver_showsAKeyboardShortcutAsTextInMenuOrder() {
        // ⌘⇧ and 4, stored in any order of flags, reads as macOS menus write it. Code 21 is
        // the 4 key; the combination is not a listed action once ⌥ is added.
        let modifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).union(.option).rawValue)
        let presentation = makeResolvedPresentation(customBindingName: "custom::21:\(modifiers)")

        XCTAssertEqual(presentation.kind, .keyCombo)
        XCTAssertEqual(presentation.title, "⌥⇧⌘4")
        XCTAssertEqual(presentation.symbolName, "keyboard")
    }

    func testInputEventUsesSemanticNamesForStandardMouseBackAndForwardButtons() {
        let back = InputEvent(
            type: .mouse,
            code: 3,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )
        let forward = InputEvent(
            type: .mouse,
            code: 4,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )

        XCTAssertEqual(back.displayComponents, ["🖱️ Back"])
        XCTAssertEqual(forward.displayComponents, ["🖱️ Forward"])
    }

    func testRecordedEventDisplayComponentsRefreshLegacyStandardMouseButtonNames() {
        let back = RecordedEvent(
            type: .mouse,
            code: 3,
            modifiers: 0,
            displayComponents: ["🖱4"],
            deviceFilter: nil
        )
        let forward = RecordedEvent(
            type: .mouse,
            code: 4,
            modifiers: UInt(CGEventFlags.maskShift.rawValue),
            displayComponents: ["⇧", "🖱5"],
            deviceFilter: nil
        )

        XCTAssertEqual(back.displayComponents, ["🖱️ Back"])
        XCTAssertEqual(forward.displayComponents, ["⇧", "🖱️ Forward"])
    }

    func testRecordedEventDecodesLegacyDisplayComponentsButIgnoresStoredPresentation() throws {
        let modifiers = UInt(CGEventFlags.maskShift.rawValue)
        let json = """
        {
            "type": "mouse",
            "code": 3,
            "modifiers": \(modifiers),
            "displayComponents": ["Legacy Back"],
            "deviceFilter": null
        }
        """

        let event = try JSONDecoder().decode(RecordedEvent.self, from: json.data(using: .utf8)!)

        XCTAssertEqual(event.displayComponents, ["⇧", "🖱️ Back"])
    }

    func testRecordedEventEncodingOmitsDisplayComponents() throws {
        let event = RecordedEvent(
            type: .mouse,
            code: 3,
            modifiers: 0,
            displayComponents: ["Legacy Back"],
            deviceFilter: nil
        )

        let data = try JSONEncoder().encode(event)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertNil(object["displayComponents"])
        XCTAssertEqual(object["type"] as? String, "mouse")
        XCTAssertEqual(object["code"] as? Int, 3)
    }

    func testActionDisplayResolver_namesASingleLogitechButtonShortcutLikeARow() {
        // Code 1007 is the Logitech Forward control: it reads as the row of that button would.
        let presentation = makeResolvedPresentation(customBindingName: "custom::1007:0")

        XCTAssertEqual(presentation.kind, .keyCombo)
        XCTAssertEqual(presentation.title, "Forward button")
    }

    func testActionDisplayResolver_scrollActionsHaveASymbolAndNoBrandTag() {
        let presentation = makeResolvedPresentation(shortcut: SystemShortcut.scrollDash)

        XCTAssertEqual(presentation.kind, .namedAction)
        XCTAssertEqual(presentation.title, "Scroll Faster")
        XCTAssertEqual(presentation.symbolName, "speedometer")
        XCTAssertNil(presentation.image)
    }

    func testPullDown_showsASingleLogitechButtonShortcutWithASymbol() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::1007:0"
        )

        let pullDown = makePullDown(binding: binding)

        XCTAssertEqual(shownTitle(pullDown), "Forward button")
        XCTAssertNotNil(pullDown.menu?.items.first?.image)
    }

    func testActionDisplayResolver_returnsUnboundWhenNoActionExists() {
        let presentation = makeResolvedPresentation()

        XCTAssertEqual(presentation.kind, .unbound)
        XCTAssertEqual(presentation.title, NSLocalizedString("unbound", comment: ""))
    }

    func testPullDown_recordingPromptHasNoPicture() {
        let pullDown = makePullDown(binding: makeBinding(SystemShortcut.copy))
        XCTAssertNotNil(pullDown.menu?.items.first?.image)

        pullDown.beginCustomShortcutSelection(startRecorder: false)

        XCTAssertEqual(shownTitle(pullDown), NSLocalizedString("custom-recording-prompt", comment: ""))
        XCTAssertNil(pullDown.menu?.items.first?.image)
    }

    /// (The pull-downs of the Gestures pane were as wide until a direction's title could be
    /// a sentence, "Mission Control follows the hand": they are 24 pt wider now.)
    func testPullDown_isAPullDown240PointsWideAndTheGesturesPullDownsAreWider() {
        let pullDown = makePullDown(binding: makeBinding(SystemShortcut.scrollDash))
        XCTAssertTrue(pullDown.pullsDown)
        XCTAssertEqual(ButtonActionPullDown.width, 240)
        // A language with longer words gets more, within limits: "Default (Scroll Sideways)" in
        // Spanish, and one that is too long for any row.
        func width(_ titles: [String], actions: [String] = []) -> CGFloat {
            return ButtonActionPullDown.width(forTitles: titles, actions: actions, from: 240, to: 272)
        }
        XCTAssertEqual(width(["Default"], actions: ["Copy"]), 240)
        XCTAssertEqual(width(["Por omisión (Desplazar en horizontal)"]), 268, accuracy: 3)
        XCTAssertEqual(width([String(repeating: "Wort ", count: 20)]), 272)
        XCTAssertEqual(width(["Default"], actions: ["Уменьшить скорость указателя"]), 260, accuracy: 3, "the symbol before it has its room")
        XCTAssertEqual(width(["Default"], actions: [String(repeating: "Wort ", count: 20)]), 240, "cut in any case")
        XCTAssertEqual(ButtonActionPullDown.gestureWidth, 264)
        XCTAssertEqual(ButtonActionPullDown.width, RingPreferencesViewController.popUpWidth)
        XCTAssertEqual(GesturesPreferencesViewController.popUpWidth, ButtonActionPullDown.gestureWidth)
        XCTAssertGreaterThan(ButtonActionPullDown.gestureWidth, ButtonActionPullDown.width)
        XCTAssertEqual(shownTitle(pullDown), "Scroll Faster")
        // The symbol alone: no brand tag drawn in front of it.
        let image = pullDown.menu?.items.first?.image
        let symbol = NSImage(systemSymbolName: "speedometer", accessibilityDescription: nil)
        XCTAssertEqual(image?.size, symbol?.size)
    }

    func testPullDown_showsAKeyboardShortcutAsText() {
        let modifiers = UInt64(NSEvent.ModifierFlags.control.rawValue)
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::40:\(modifiers)"
        )

        let pullDown = makePullDown(binding: binding)

        XCTAssertEqual(shownTitle(pullDown), "⌃K")
    }

    // MARK: - ActionPresentation openTarget

    func testActionDisplayResolver_returnsOpenTargetKindWhenPayloadProvided() {
        let payload = OpenTargetPayload(
            path: "/Applications/Safari.app",
            bundleID: "com.apple.Safari",
            arguments: "",
            kind: .application
        )
        let presentation = ActionDisplayResolver().resolve(
            shortcut: nil,
            customBindingName: nil,
            isRecording: false,
            openTarget: payload
        )
        XCTAssertEqual(presentation.kind, .openTarget)
        // Title should be either the file's basename or app displayName — both acceptable.
        XCTAssertFalse(presentation.title.isEmpty)
    }

    func testActionDisplayResolver_openTargetStalePathProducesUnavailableTitle() {
        let payload = OpenTargetPayload(
            path: "/totally-fake-path-do-not-exist.app",
            bundleID: "com.does.not.exist",
            arguments: "",
            kind: .application
        )
        let presentation = ActionDisplayResolver().resolve(
            shortcut: nil,
            customBindingName: nil,
            isRecording: false,
            openTarget: payload
        )
        XCTAssertEqual(presentation.kind, .openTarget)
        XCTAssertTrue(
            presentation.title.contains(NSLocalizedString("open-target-placeholder-stale", comment: ""))
                || presentation.title.contains("totally-fake-path-do-not-exist"),
            "Stale path should produce either filename + (unavailable) suffix or just '(unavailable)'; got: \(presentation.title)"
        )
    }

    func testPullDown_showsAnAppWithItsIcon() {
        let payload = OpenTargetPayload(
            path: "/System/Applications/Calculator.app",
            bundleID: "com.apple.calculator",
            arguments: "",
            kind: .application
        )
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        let pullDown = makePullDown(binding: ButtonBinding(triggerEvent: trigger, openTarget: payload))

        XCTAssertFalse(shownTitle(pullDown)?.isEmpty ?? true)
        let image = try? XCTUnwrap(pullDown.menu?.items.first?.image)
        XCTAssertEqual(image?.size, NSSize(width: ButtonActionPullDown.imageSize, height: ButtonActionPullDown.imageSize))
    }

    func testBuildShortcutMenu_includesModifierCategoryWithSingleModifierShortcuts() {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:))
        )

        let modifierCategoryName = SystemShortcut.localizedCategoryName(SystemShortcut.modifierKeysCategory.category)
        let mouseCategoryName = SystemShortcut.localizedCategoryName(SystemShortcut.mouseButtonsCategory.category)

        guard let modifierIndex = menu.items.firstIndex(where: { $0.title == modifierCategoryName }),
              let mouseIndex = menu.items.firstIndex(where: { $0.title == mouseCategoryName }) else {
            return XCTFail("Expected modifier and mouse categories to exist in shortcut menu")
        }

        XCTAssertLessThan(modifierIndex, mouseIndex)

        let modifierItems = menu.items[modifierIndex].submenu?.items.compactMap {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier
        }
        XCTAssertEqual(
            modifierItems,
            ["modifierShift", "modifierOption", "modifierControl", "modifierCommand", "modifierFn"]
        )

        let mouseItems = menu.items[mouseIndex].submenu?.items.compactMap {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier
        }
        XCTAssertEqual(
            mouseItems,
            ["mouseLeftClick", "mouseRightClick", "mouseMiddleClick", "mouseBackClick", "mouseForwardClick"]
        )
    }

    func testBuildShortcutMenu_placesMouseScrollBelowMouseButtons() {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:)),
            showLogiActions: true
        )

        let mouseCategoryName = SystemShortcut.localizedCategoryName(SystemShortcut.mouseButtonsCategory.category)
        let scrollCategoryName = SystemShortcut.localizedCategoryName(SystemShortcut.mouseScrollCategory.category)
        let logiCategoryName = SystemShortcut.localizedCategoryName(SystemShortcut.logiActionsCategory.category)

        guard let mouseIndex = menu.items.firstIndex(where: { $0.title == mouseCategoryName }),
              let scrollIndex = menu.items.firstIndex(where: { $0.title == scrollCategoryName }),
              let logiIndex = menu.items.firstIndex(where: { $0.title == logiCategoryName }) else {
            return XCTFail("Expected mouse, scroll, and Logi categories to exist in shortcut menu")
        }

        XCTAssertLessThan(mouseIndex, scrollIndex)
        XCTAssertLessThan(scrollIndex, logiIndex)
        XCTAssertNotNil(menu.items[scrollIndex].image)

        let scrollItems = menu.items[scrollIndex].submenu?.items.compactMap {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier
        }
        XCTAssertEqual(scrollItems, ["scrollDash", "scrollSlow", "scrollToggle", "scrollZoom", "scrollBlock", "scrollDrag", "scrollAuto"])
    }

    func testBuildShortcutMenu_includesOpenTargetEntryAboveCustom() {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:))
        )

        guard let openIndex = menu.items.firstIndex(where: {
            ($0.representedObject as? String) == "__open__"
        }) else {
            return XCTFail("Expected '__open__' menu entry to exist")
        }
        guard let customIndex = menu.items.firstIndex(where: {
            ($0.representedObject as? String) == "__custom__"
        }) else {
            return XCTFail("Expected '__custom__' menu entry to exist")
        }
        XCTAssertLessThan(openIndex, customIndex, "Open Application should appear above Custom Shortcut")

        let openItem = menu.items[openIndex]
        XCTAssertEqual(openItem.title, NSLocalizedString("open-target-action", comment: ""))
    }

    func testBuildShortcutMenu_disablesMouseLeftClickAction() {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:))
        )

        let mouseCategoryName = SystemShortcut.localizedCategoryName(SystemShortcut.mouseButtonsCategory.category)
        guard let mouseCategory = menu.items.first(where: { $0.title == mouseCategoryName }),
              let leftClickItem = mouseCategory.submenu?.items.first(where: {
                  ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == "mouseLeftClick"
              }) else {
            return XCTFail("Expected mouse left click item in mouse buttons category")
        }

        XCTAssertFalse(leftClickItem.isEnabled)
    }

    func testBuildShortcutMenu_keepsManualDisabledStateDuringMenuPresentation() {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:))
        )

        let mouseCategoryName = SystemShortcut.localizedCategoryName(SystemShortcut.mouseButtonsCategory.category)
        guard let mouseCategory = menu.items.first(where: { $0.title == mouseCategoryName }),
              let mouseSubmenu = mouseCategory.submenu,
              let leftClickItem = mouseSubmenu.items.first(where: {
                  ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == "mouseLeftClick"
              }) else {
            return XCTFail("Expected mouse left click item in mouse buttons category")
        }

        XCTAssertFalse(menu.autoenablesItems)
        XCTAssertFalse(mouseSubmenu.autoenablesItems)
        mouseSubmenu.update()
        XCTAssertFalse(leftClickItem.isEnabled)
    }

    func testBuildShortcutMenu_usesShortCustomShortcutTitle() {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:))
        )

        guard let customItem = menu.items.first(where: {
            ($0.representedObject as? String) == "__custom__"
        }) else {
            return XCTFail("Expected custom shortcut item")
        }

        XCTAssertEqual(customItem.title, "Keyboard Shortcut…")
    }

    func testShortcutSelected_openSentinel_invokesOpenSelectionCallback() {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        let binding = ButtonBinding(triggerEvent: trigger, systemShortcutName: "")

        var openSelectionInvoked = false
        let pullDown = makePullDown(binding: binding, onOpenTargetSelectionRequested: {
            openSelectionInvoked = true
        })

        let openItem = NSMenuItem(title: "Open App or File…", action: nil, keyEquivalent: "")
        openItem.representedObject = ShortcutManager.MenuMarker.openTarget as NSString
        pullDown.shortcutSelected(openItem)

        XCTAssertTrue(openSelectionInvoked, "Open App or File… asks the pane for the app or file")
    }

    func testShortcutSelected_openSentinelRestoresCurrentActionDisplay() {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        let binding = ButtonBinding(triggerEvent: trigger, systemShortcutName: "copy")
        let pullDown = makePullDown(binding: binding)
        pullDown.menu?.items.first?.title = NSLocalizedString("open-target-action", comment: "")

        let openItem = NSMenuItem(title: "Open App or File…", action: nil, keyEquivalent: "")
        openItem.representedObject = ShortcutManager.MenuMarker.openTarget as NSString
        pullDown.shortcutSelected(openItem)

        XCTAssertEqual(shownTitle(pullDown), SystemShortcut.copy.localizedName)
    }

    /// The groups say what the actions do: "Mission Control & Spaces" first, the other keys
    /// of Apple keyboards and Escape under System. Order and titles only: every action
    /// keeps its identifier, and a stored binding still finds it.
    func testBuildShortcutMenu_groupsMissionControlAndSpacesAndMovesTheRestToSystem() throws {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:))
        )

        func identifiers(in categoryTitle: String) throws -> [String] {
            let item = try XCTUnwrap(menu.items.first { $0.title == categoryTitle }, categoryTitle)
            XCTAssertNotNil(item.image, "\(categoryTitle) has a symbol")
            return try XCTUnwrap(item.submenu).items.compactMap {
                ($0.representedObject as? SystemShortcut.Shortcut)?.identifier
            }
        }
        let categoryTitles = menu.items.filter { $0.submenu != nil }.map(\.title)
        XCTAssertEqual(categoryTitles.first, "Mission Control & Spaces", "first, where Function Keys was")
        XCTAssertFalse(categoryTitles.contains("Function Keys"))
        XCTAssertEqual(try identifiers(in: "Mission Control & Spaces"), [
            "missionControl", "appExpose", "showDesktop", "moveSpaceLeft", "moveSpaceRight",
        ])
        XCTAssertEqual(try identifiers(in: "System"), [
            "spotlight", "dictation", "characterViewer", "doNotDisturb", "notificationCenter", "controlCenter", "escapeKey",
            "forceQuit", "lockScreen", "logout",
        ], "\"Shut Down…\" is no longer offered: it sent Control-Z")
        XCTAssertFalse(SystemShortcut.shortcutsByCategory.flatMap(\.shortcuts).contains { $0.identifier == "mouseGestureNavigation" })
        XCTAssertEqual(SystemShortcut.shutdownDialog.localizedName, "Shut Down…")
        XCTAssertEqual(SystemShortcut.shutdownDialog.identifier, "shutdownDialog")

        // The Gestures pane offers the same groups.
        XCTAssertEqual(
            MouseGestureSettingsControls.actionCategories(showLogiActions: false).first?.category,
            "categoryMissionControlAndSpaces"
        )

        // Stored bindings of every moved action resolve and run as before.
        for identifier in ["missionControl", "appExpose", "showDesktop", "moveSpaceLeft", "moveSpaceRight",
                           "dictation", "doNotDisturb", "escapeKey", "shutdownDialog"] {
            let stored = try XCTUnwrap(SystemShortcut.getShortcut(named: identifier), identifier)
            XCTAssertEqual(stored.identifier, identifier)
            guard case .systemShortcut(let resolved)? = ShortcutExecutor.shared.resolveAction(named: identifier) else {
                XCTFail("\(identifier) is still an action")
                continue
            }
            XCTAssertEqual(resolved, identifier)
        }
    }

    func testBuildShortcutMenu_listsGestureNavigationAtTopLevelNextToOpen() throws {
        let menu = NSMenu()
        let target = ShortcutMenuTestTarget()

        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: target,
            action: #selector(ShortcutMenuTestTarget.noop(_:)),
            showLogiActions: true
        )

        let gestureIdentifier = SystemShortcut.mouseGestureNavigation.identifier
        let gestureIndex = try XCTUnwrap(menu.items.firstIndex {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == gestureIdentifier
        })
        let openIndex = try XCTUnwrap(menu.items.firstIndex { ($0.representedObject as? String) == "__open__" })
        let addressIndex = try XCTUnwrap(menu.items.firstIndex { ($0.representedObject as? String) == "__openAddress__" })
        let runIndex = try XCTUnwrap(menu.items.firstIndex { ($0.representedObject as? String) == "__runShortcut__" })
        let customIndex = try XCTUnwrap(menu.items.firstIndex { ($0.representedObject as? String) == "__custom__" })

        let ringIndex = try XCTUnwrap(menu.items.firstIndex {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == SystemShortcut.shortcutRing.identifier
        })

        // One group after the last separator: Gesture Navigation, the Shortcut Ring, Open…,
        // Open Web Address…, Run Shortcut, Custom….
        XCTAssertTrue(menu.items[gestureIndex - 1].isSeparatorItem)
        XCTAssertEqual(ringIndex, gestureIndex + 1)
        XCTAssertEqual(openIndex, gestureIndex + 2)
        XCTAssertEqual(addressIndex, gestureIndex + 3)
        XCTAssertEqual(runIndex, gestureIndex + 4)
        XCTAssertEqual(customIndex, gestureIndex + 5)
        XCTAssertEqual(customIndex, menu.items.count - 1)

        let gestureItem = menu.items[gestureIndex]
        XCTAssertEqual(gestureItem.title, SystemShortcut.mouseGestureNavigation.localizedName)
        XCTAssertNil(gestureItem.submenu)
        XCTAssertTrue(gestureItem.isEnabled)
        XCTAssertTrue(gestureItem.target === target)
        XCTAssertEqual(gestureItem.action, #selector(ShortcutMenuTestTarget.noop(_:)))
        XCTAssertEqual(gestureItem.keyEquivalent, "")

        // It is offered once: no category repeats it.
        let inSubmenus = menu.items.compactMap(\.submenu).flatMap(\.items).filter {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == gestureIdentifier
        }
        XCTAssertTrue(inSubmenus.isEmpty)
        XCTAssertFalse(SystemShortcut.shortcutsByCategory.flatMap(\.shortcuts).contains { $0.identifier == gestureIdentifier })
    }

    // MARK: - One name for one thing

    /// Every action of the menu has a name of its own: the mouse buttons are "Back Button"
    /// and "Forward Button", apart from Back and Forward (⌘← / ⌘→) under Navigation, and
    /// Spotlight is offered once.
    func testEveryActionOfTheMenuHasANameOfItsOwn() {
        let menu = NSMenu()
        ShortcutManager.buildShortcutMenu(
            into: menu,
            target: ShortcutMenuTestTarget(),
            action: #selector(ShortcutMenuTestTarget.noop(_:)),
            showLogiActions: true,
            showsGestureSettings: true
        )
        func actions(in menu: NSMenu) -> [NSMenuItem] {
            return menu.items.flatMap { item -> [NSMenuItem] in
                if let submenu = item.submenu { return actions(in: submenu) }
                return item.representedObject is SystemShortcut.Shortcut ? [item] : []
            }
        }
        let titles = actions(in: menu).map(\.title)
        XCTAssertGreaterThan(titles.count, 60)
        var seen = Set<String>()
        XCTAssertEqual(titles.filter { !seen.insert($0).inserted }, [], "a name used twice")
        XCTAssertEqual(SystemShortcut.mouseBackClick.localizedName, "Back Button")
        XCTAssertEqual(SystemShortcut.mouseForwardClick.localizedName, "Forward Button")
        XCTAssertEqual(SystemShortcut.navigateBack.localizedName, "Back")
        XCTAssertEqual(SystemShortcut.navigateForward.localizedName, "Forward")
        XCTAssertEqual(titles.filter { $0.localizedCaseInsensitiveContains("Spotlight") }, ["Spotlight"])
    }

    /// Apps replaced Launchpad in macOS 26: the F4 key's action is named after what it opens
    /// on the running system. Only the name changes: the identifier, the key it sends and a
    /// stored binding stay as they are.
    func testTheF4KeyIsNamedLaunchpadBeforeMacOS26AndAppsFromThenOn() throws {
        XCTAssertEqual(SystemShortcut.Shortcut.nameKey(of: "appExpose", onMacOS: 14), "appExpose")
        XCTAssertEqual(SystemShortcut.Shortcut.nameKey(of: "appExpose", onMacOS: 15), "appExpose")
        XCTAssertEqual(SystemShortcut.Shortcut.nameKey(of: "appExpose", onMacOS: 26), "appExposeApps")
        XCTAssertEqual(SystemShortcut.Shortcut.nameKey(of: "appExpose", onMacOS: 27), "appExposeApps")
        for identifier in SystemShortcut.allShortcuts.keys where identifier != "appExpose" {
            XCTAssertEqual(SystemShortcut.Shortcut.nameKey(of: identifier, onMacOS: 26), identifier)
        }
        XCTAssertEqual(NSLocalizedString("appExpose", comment: ""), "Launchpad")
        XCTAssertEqual(NSLocalizedString("appExposeApps", comment: ""), "Apps")
        let expected = ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
        ) ? "Apps" : "Launchpad"
        XCTAssertEqual(SystemShortcut.appExpose.localizedName, expected)

        // The action itself is unchanged, and a stored binding still finds it.
        XCTAssertEqual(SystemShortcut.appExpose.identifier, "appExpose")
        XCTAssertEqual(SystemShortcut.appExpose.code, 131)
        XCTAssertEqual(SystemShortcut.appExpose.modifiers, .function)
        let stored = try XCTUnwrap(SystemShortcut.getShortcut(named: "appExpose"))
        XCTAssertEqual(stored.localizedName, expected)
        XCTAssertEqual(ActionDisplayResolver().actionName(of: makeBinding(stored)), expected)
        XCTAssertEqual(MouseGestureSettings.default.actionIdentifier(for: .down), "appExpose", "still the Down gesture's default")
    }

    /// Spotlight is listed once: ⌘Space, under System. The Spotlight key of Apple keyboards
    /// ("Spotlight (System)") is no longer offered, but a binding stored with it still runs
    /// and shows under its own name, in the Buttons and the Gestures pane.
    func testSpotlightIsListedOnceAndAStoredSpotlightKeyStillShowsAndRuns() throws {
        let listed = SystemShortcut.shortcutsByCategory.flatMap(\.shortcuts).map(\.identifier)
        XCTAssertTrue(listed.contains("spotlight"))
        XCTAssertFalse(listed.contains("spotlightSys"))
        let system = try XCTUnwrap(SystemShortcut.shortcutsByCategory.first { $0.category == "categorySystem" })
        XCTAssertTrue(system.shortcuts.contains { $0.identifier == "spotlight" })
        XCTAssertFalse(MouseGestureSettingsControls.actionCategories(showLogiActions: true)
            .flatMap(\.shortcuts).contains { $0.identifier == "spotlightSys" }, "nor in the Gestures pane")

        // Stored before: still known, named and run as the Spotlight key.
        let stored = try XCTUnwrap(SystemShortcut.getShortcut(named: "spotlightSys"))
        XCTAssertEqual(stored.code, 177)
        XCTAssertEqual(stored.localizedName, "Spotlight (System)")
        XCTAssertEqual(SystemShortcut.spotlight.localizedName, "Spotlight")
        XCTAssertEqual(SystemShortcut.spotlight.code, 49)
        XCTAssertEqual(SystemShortcut.spotlight.modifiers, .command)
        let pullDown = makePullDown(binding: makeBinding(stored))
        XCTAssertEqual(pullDown.menu?.items.first?.title, "Spotlight (System)")
        XCTAssertEqual(ActionDisplayResolver().actionName(of: makeBinding(stored)), "Spotlight (System)")
        guard case .systemShortcut(let identifier)? = ShortcutExecutor.shared.resolveAction(named: "spotlightSys") else {
            return XCTFail("a stored Spotlight key is still an action")
        }
        XCTAssertEqual(identifier, "spotlightSys")
    }

    func testGestureNavigationKeepsItsIdentifierAndLookup() {
        XCTAssertEqual(SystemShortcut.mouseGestureNavigation.identifier, "mouseGestureNavigation")
        XCTAssertEqual(
            SystemShortcut.getShortcut(named: "mouseGestureNavigation")?.identifier,
            SystemShortcut.mouseGestureNavigation.identifier
        )
    }

    func testSelectingTheTopLevelGestureItem_bindsGestureNavigation() throws {
        var selected: [String?] = []
        let pullDown = makePullDown(binding: makeBinding(SystemShortcut.copy), onShortcutSelected: { selected.append($0?.identifier) })
        let menu = try XCTUnwrap(pullDown.menu)
        let item = try XCTUnwrap(menu.items.first {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == SystemShortcut.mouseGestureNavigation.identifier
        })

        pullDown.shortcutSelected(item)

        XCTAssertEqual(selected, [SystemShortcut.mouseGestureNavigation.identifier])
        XCTAssertEqual(menu.items.first?.title, SystemShortcut.mouseGestureNavigation.localizedName)
        XCTAssertEqual(pullDown.binding.systemShortcutName, SystemShortcut.mouseGestureNavigation.identifier)
    }

    func testPredefinedModifierShortcut_localizedNamesAreSemanticLabels() {
        let symbolFallbacks = [
            "modifierShift": "⇧",
            "modifierOption": "⌥",
            "modifierControl": "⌃",
            "modifierCommand": "⌘",
            "modifierFn": "Fn",
        ]

        for (identifier, symbolFallback) in symbolFallbacks {
            guard let shortcut = SystemShortcut.getShortcut(named: identifier) else {
                return XCTFail("Expected shortcut \(identifier) to exist")
            }
            XCTAssertFalse(shortcut.localizedName.isEmpty)
            XCTAssertNotEqual(shortcut.localizedName, symbolFallback)
        }
    }

    func testEscapeShortcut_localizedNameIsSemanticLabel() {
        guard let shortcut = SystemShortcut.getShortcut(named: "escapeKey") else {
            return XCTFail("Expected escape shortcut to exist")
        }

        XCTAssertEqual(shortcut.localizedName, NSLocalizedString("escapeKey", comment: ""))
        XCTAssertNotEqual(shortcut.localizedName, "escapeKey")
    }

    func testPullDown_showsNamedShortcutForEquivalentCustomBinding() {
        let modifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue)
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::21:\(modifiers)"
        )

        let pullDown = makePullDown(binding: binding)

        XCTAssertEqual(pullDown.menu?.items.first?.title, SystemShortcut.screenshotSelection.localizedName)
    }

    func testPullDown_preservesDirectNamedShortcutForEquivalentConflictingCombo() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "getInfo"
        )

        let pullDown = makePullDown(binding: binding)

        XCTAssertEqual(pullDown.menu?.items.first?.title, SystemShortcut.getInfo.localizedName)
    }

    func testBeginCustomShortcutSelection_showsRecordingPromptWhileAwaitingRecording() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)

        pullDown.beginCustomShortcutSelection(startRecorder: false)
        flushMainQueue()

        XCTAssertEqual(
            pullDown.menu?.items.first?.title,
            NSLocalizedString("custom-recording-prompt", comment: "")
        )
    }

    func testCustomRecordingDidStop_restoresUnboundDisplayWhenNoKeyRecorded() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)

        pullDown.beginCustomShortcutSelection(startRecorder: false)
        flushMainQueue()
        pullDown.onRecordingStopped(KeyRecorder(), didRecord: false)
        flushMainQueue()

        XCTAssertEqual(pullDown.menu?.items.first?.title, NSLocalizedString("buttons-default", comment: ""), "a pull-down of Buttons says Default")
    }

    func testCustomRecordingDidStop_restoresExistingDisplayWhenNoKeyRecorded() {
        let modifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue)
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "custom::21:\(modifiers)"
        )
        let pullDown = makePullDown(binding: binding)

        pullDown.beginCustomShortcutSelection(startRecorder: false)
        flushMainQueue()
        pullDown.onRecordingStopped(KeyRecorder(), didRecord: false)
        flushMainQueue()

        XCTAssertEqual(pullDown.menu?.items.first?.title, SystemShortcut.screenshotSelection.localizedName)
    }

    func testRecordedEquivalentCustomShortcut_updatesSelectedActionDisplayToNamedShortcut() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)
        let event = InputEvent(
            type: .keyboard,
            code: 21,
            modifiers: [.maskCommand, .maskShift],
            phase: .down,
            source: .hidPP,
            device: nil
        )

        pullDown.onEventRecorded(KeyRecorder(), didRecordEvent: event, isDuplicate: false)
        advanceMainRunLoop(by: 0.75)

        XCTAssertEqual(pullDown.menu?.items.first?.title, SystemShortcut.screenshotSelection.localizedName)
    }

    func testRecordedEquivalentCustomShortcut_withIrrelevantFlagsStillDisplaysNamedShortcut() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)
        let event = InputEvent(
            type: .keyboard,
            code: 21,
            modifiers: CGEventFlags(rawValue: UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue) | (1 << 24)),
            phase: .down,
            source: .hidPP,
            device: nil
        )

        pullDown.onEventRecorded(KeyRecorder(), didRecordEvent: event, isDuplicate: false)
        advanceMainRunLoop(by: 0.75)

        XCTAssertEqual(pullDown.menu?.items.first?.title, SystemShortcut.screenshotSelection.localizedName)
    }

    func testRecordedMouseCustomShortcut_updatesSelectedActionDisplayToNamedMouseAction() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 5, modifiers: 0, displayComponents: ["🖱5"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)
        let event = InputEvent(
            type: .mouse,
            code: 3,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )

        pullDown.onEventRecorded(KeyRecorder(), didRecordEvent: event, isDuplicate: false)
        advanceMainRunLoop(by: 0.75)

        XCTAssertEqual(pullDown.menu?.items.first?.title, SystemShortcut.mouseBackClick.localizedName)
    }

    func testPrimaryMouseButtonsRecordabilityInAdaptiveMode() {
        let leftClick = InputEvent(
            type: .mouse,
            code: 0,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )
        let rightClick = InputEvent(
            type: .mouse,
            code: 1,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )

        XCTAssertFalse(leftClick.isRecordableAsAdaptive)
        XCTAssertFalse(leftClick.isRecordableAsSingleKey)
        XCTAssertFalse(leftClick.isRecordable)

        XCTAssertTrue(rightClick.isRecordableAsAdaptive)
        XCTAssertFalse(rightClick.isRecordableAsSingleKey)
        XCTAssertFalse(rightClick.isRecordable)
    }

    func testKeyPopoverDuplicateHintUsesDedicatedTextAndEscHintStyle() {
        let popover = KeyPopover()
        popover.testingPrepareContent()

        popover.showRefusalHint(nil)   // a duplicate, as the recorder reports one

        XCTAssertEqual(
            popover.testingHintText,
            NSLocalizedString("button-recording-duplicate-hint", comment: "")
        )
        XCTAssertEqual(popover.testingHintText, "Already has an action", "not \"Duplicate key\": it may be a button")
        XCTAssertEqual(popover.testingHintFontPointSize, NSFont.smallSystemFontSize, "the hint size of the panes (it was 10 pt)")
        XCTAssertEqual(popover.testingHintAlignment, NSTextAlignment.center)
        XCTAssertTrue(popover.testingHintIsVisible)

        popover.hide()
    }

    /// What each mode takes, in words: the popover said nothing but "?" while it waited.
    func testKeyRecorderWaitingHintSaysWhatEachModeTakes() {
        XCTAssertEqual(KeyRecordingMode.combination.waitingHint, "Press a mouse button,\nor a key with ⌘, ⌥, ⌃ or ⇧")
        XCTAssertEqual(KeyRecordingMode.singleKey.waitingHint, "Press a key or a mouse button")
        XCTAssertEqual(KeyRecordingMode.adaptive.waitingHint, "Press a shortcut, a key or a mouse button")

        // The recorder asks its delegate first; nil (and no delegate) is the mode's own text.
        final class Delegate: KeyRecorderDelegate {
            var hint: String?
            func onEventRecorded(_ recorder: KeyRecorder, didRecordEvent event: InputEvent, isDuplicate: Bool) {}
            func waitingHint(_ recorder: KeyRecorder, mode: KeyRecordingMode) -> String? { hint }
        }
        final class Silent: KeyRecorderDelegate {
            func onEventRecorded(_ recorder: KeyRecorder, didRecordEvent event: InputEvent, isDuplicate: Bool) {}
        }
        let recorder = KeyRecorder()
        XCTAssertEqual(recorder.waitingHint(for: .singleKey), KeyRecordingMode.singleKey.waitingHint)
        let silent = Silent()
        recorder.delegate = silent
        XCTAssertEqual(recorder.waitingHint(for: .adaptive), KeyRecordingMode.adaptive.waitingHint, "the default answer is nil")
        let delegate = Delegate()
        recorder.delegate = delegate
        XCTAssertEqual(recorder.waitingHint(for: .combination), KeyRecordingMode.combination.waitingHint)
        delegate.hint = "Press a mouse button"
        XCTAssertEqual(recorder.waitingHint(for: .combination), "Press a mouse button")
    }

    /// The popover says what to press and "Press Esc to cancel" from the start; a refused
    /// press replaces the Esc line, and the waiting hint stays above.
    func testKeyPopoverSaysWhatToPressFromTheStart() throws {
        let popover = KeyPopover()
        var spoken: [String] = []
        popover.announce = { spoken.append($0) }
        popover.testingPrepareContent(waitingHint: KeyRecordingMode.combination.waitingHint)

        XCTAssertEqual(popover.testingWaitingText, KeyRecordingMode.combination.waitingHint)
        XCTAssertEqual(popover.testingHintText, "Press Esc to cancel")
        XCTAssertTrue(popover.testingHintIsVisible, "on from the start, not after five refused presses")
        let content = try XCTUnwrap(popover.testingContentView)
        XCTAssertEqual(content.accessibilityLabel(), "Press a mouse button, or a key with ⌘, ⌥, ⌃ or ⇧")

        // Five refused presses ask for Esc again: it is there already, nothing changes.
        popover.showEscHint()
        XCTAssertEqual(popover.testingHintText, "Press Esc to cancel")
        XCTAssertEqual(spoken, [])

        popover.showRefusalHint("Gestures need a mouse button")
        XCTAssertEqual(popover.testingHintText, "Gestures need a mouse button")
        XCTAssertEqual(popover.testingWaitingText, KeyRecordingMode.combination.waitingHint, "the waiting hint stays")
        XCTAssertEqual(spoken, ["Gestures need a mouse button"], "VoiceOver hears why")
        popover.hide()
    }

    /// The popover grows to fit its texts: two lines are taller than one, a long one is as
    /// wide as its text, and none is cut.
    func testKeyPopoverGrowsToFitTheWaitingHint() throws {
        func size(_ hint: String) throws -> NSSize {
            let popover = KeyPopover()
            popover.testingPrepareContent(waitingHint: hint)
            defer { popover.hide() }
            let content = try XCTUnwrap(popover.testingContentView)
            XCTAssertEqual(popover.testingContentSize, content.fittingSize, hint)
            // Each row centred, off the sides; the "?" slot as small as its key.
            let rows = popover.testingRowFrames
            XCTAssertEqual(rows.count, 3)
            for row in rows {
                XCTAssertGreaterThanOrEqual(row.minX, 16 - 0.5, hint)
                XCTAssertLessThanOrEqual(row.maxX, content.bounds.width - 16 + 0.5, hint)
                XCTAssertEqual(row.midX, content.bounds.midX, accuracy: 1, hint)
            }
            XCTAssertLessThanOrEqual(rows[1].width, 40, "the \"?\" slot is not stretched")
            return content.fittingSize
        }
        let twoLines = try size(KeyRecordingMode.combination.waitingHint)
        let oneLine = try size(KeyRecordingMode.singleKey.waitingHint)
        let long = try size(KeyRecordingMode.adaptive.waitingHint)
        let short = try size("Press a mouse button")
        XCTAssertGreaterThan(twoLines.height, oneLine.height + 10, "the second line has its room")
        XCTAssertEqual(oneLine.height, long.height)
        XCTAssertGreaterThan(long.width, oneLine.width)
        XCTAssertGreaterThan(long.width, 250, "as wide as its text, not the old 165")
        XCTAssertLessThanOrEqual(long.width, KeyPopover.maxTextWidth + 40, "wraps rather than grows past its width")
        XCTAssertGreaterThanOrEqual(short.width, 165, "never narrower than before")
        XCTAssertLessThan(short.width, oneLine.width)
        let wrapped = try size(String(repeating: "Press a shortcut, a key or a mouse button. ", count: 3))
        XCTAssertGreaterThan(wrapped.height, twoLines.height, "a longer text wraps")
        XCTAssertLessThanOrEqual(wrapped.width, KeyPopover.maxTextWidth + 40)
    }

    func testKeyPopoverSpokenTextJoinsItsLines() {
        XCTAssertEqual(
            KeyPopover.spokenText(["Press a mouse button,\nor a key", "Press Esc to cancel"]),
            "Press a mouse button, or a key. Press Esc to cancel"
        )
        XCTAssertEqual(KeyPopover.spokenText(["Press a key…", "", "Esc?"]), "Press a key… Esc?")
        XCTAssertEqual(KeyPopover.spokenText(["One"]), "One")
    }

    /// A refusal the delegate gives a reason for shows that reason in the hint's place;
    /// without one it is "Already has an action".
    func testKeyPopoverRefusalHintSaysWhyOrDuplicate() {
        let reasoned = KeyPopover()
        reasoned.testingPrepareContent()
        reasoned.showRefusalHint("Gestures need a mouse button")
        XCTAssertEqual(reasoned.testingHintText, "Gestures need a mouse button")
        XCTAssertEqual(reasoned.testingHintFontPointSize, 11)
        reasoned.hide()

        let duplicate = KeyPopover()
        duplicate.testingPrepareContent()
        duplicate.showRefusalHint(nil)
        XCTAssertEqual(duplicate.testingHintText, NSLocalizedString("button-recording-duplicate-hint", comment: ""))
        duplicate.hide()
    }

    /// A recorded press (green) takes "Press Esc to cancel" away: nothing is left to cancel.
    /// The line keeps its room, so the popover does not jump while it stays open a moment.
    func testKeyPopoverDropsTheEscLineOnceAPressIsRecorded() throws {
        let popover = KeyPopover()
        popover.announce = { _ in }
        popover.testingPrepareContent(waitingHint: KeyRecordingMode.combination.waitingHint)
        defer { popover.hide() }
        let content = try XCTUnwrap(popover.testingContentView)
        let waiting = content.fittingSize
        XCTAssertTrue(popover.testingHintIsVisible)

        popover.keyPreview.updateForRecording(modifiers: .maskCommand)
        XCTAssertTrue(popover.testingHintIsVisible, "still waiting: Esc still cancels")

        popover.keyPreview.update(from: ["⌥", "Back button"], status: .recorded)
        XCTAssertFalse(popover.testingHintIsVisible, "\"Press Esc to cancel\" under a recorded shortcut")
        XCTAssertGreaterThanOrEqual(content.fittingSize.height, waiting.height, "the line keeps its room")

        // A refused press shows its reason.
        popover.keyPreview.update(from: ["⌘", "C"], status: .duplicate)
        popover.showRefusalHint(nil)
        XCTAssertTrue(popover.testingHintIsVisible)
        XCTAssertEqual(popover.testingHintText, "Already has an action")
    }

    /// A refused press is orange with dark text (the accent colour means "selected"
    /// elsewhere); a recorded one stays green with white text.
    func testKeyPreviewColoursARefusedPressOrange() {
        XCTAssertEqual(KeyPreview.backgroundColor(for: .duplicate, in: nil), .systemOrange)
        XCTAssertNotEqual(KeyPreview.backgroundColor(for: .duplicate, in: nil), .controlAccentColor)
        XCTAssertEqual(KeyPreview.backgroundColor(for: .recorded, in: nil), .mainGreen)
        XCTAssertEqual(KeyPreview.textColor(for: .recorded), .white)
        XCTAssertEqual(KeyPreview.textColor(for: .recording), .labelColor)
        let dark = KeyPreview.textColor(for: .duplicate).usingColorSpace(.deviceGray)
        XCTAssertLessThan(dark?.whiteComponent ?? 1, 0.2, "near black on orange: white there is too faint")
    }

    /// With Reduce Motion the "?" does not pulse and a refused press does not shake.
    func testKeyPreviewHonoursReduceMotion() throws {
        let original = KeyPreview.prefersReducedMotion
        defer { KeyPreview.prefersReducedMotion = original }
        func waitingLayer(_ preview: KeyPreview) throws -> CALayer {
            return try XCTUnwrap(preview.arrangedSubviews.last?.layer)
        }

        KeyPreview.prefersReducedMotion = { false }
        let moving = KeyPreview()
        XCTAssertNotNil(try waitingLayer(moving).animation(forKey: "breathingAnimation"), "the \"?\" pulses")
        moving.shakeWarning()
        XCTAssertNotNil(try waitingLayer(moving).animation(forKey: "shakeWarning"))

        KeyPreview.prefersReducedMotion = { true }
        let still = KeyPreview()
        XCTAssertNil(try waitingLayer(still).animation(forKey: "breathingAnimation"), "it stands still")
        still.shakeWarning()
        XCTAssertNil(try waitingLayer(still).animation(forKey: "shakeWarning"), "no shake")
        XCTAssertNotNil(try waitingLayer(still).animation(forKey: "colorWarning"), "the colour alone says refused")
    }

    func testKeyRecorderDuplicateFeedbackDelayIsLongerThanRecordedFeedback() {
        XCTAssertEqual(KeyRecorder.recordingFeedbackDelay(isDuplicate: false), 0.7)
        XCTAssertEqual(KeyRecorder.recordingFeedbackDelay(isDuplicate: true), 1.0)
    }

    func testCustomRecordingValidationRejectsRecordingTriggerItself() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱3"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)
        let event = InputEvent(
            type: .mouse,
            code: 3,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )

        XCTAssertFalse(pullDown.validateRecordedEvent(KeyRecorder(), event: event))
        // The recorder says why (QA B1): it said "Already has an action" of a button that
        // has none; the reason is that a button cannot be its own shortcut.
        XCTAssertEqual(pullDown.refusalHint(KeyRecorder(), event: event), "A button can't press itself")
        let other = InputEvent(type: .mouse, code: 4, modifiers: [], phase: .down, source: .hidPP, device: nil)
        XCTAssertTrue(pullDown.validateRecordedEvent(KeyRecorder(), event: other))
        XCTAssertNil(pullDown.refusalHint(KeyRecorder(), event: other))

        // A key's row the same way, in its own words.
        let keyRow = makePullDown(binding: ButtonBinding(
            triggerEvent: RecordedEvent(type: .keyboard, code: 40, modifiers: UInt(CGEventFlags.maskCommand.rawValue), deviceFilter: nil),
            systemShortcutName: "", isEnabled: false
        ))
        let itsKey = InputEvent(type: .keyboard, code: 40, modifiers: .maskCommand, phase: .down, source: .hidPP, device: nil)
        XCTAssertFalse(keyRow.validateRecordedEvent(KeyRecorder(), event: itsKey))
        XCTAssertEqual(keyRow.refusalHint(KeyRecorder(), event: itsKey), "A key can't press itself")
    }

    func testDuplicateCustomRecordingRestoresPreviousActionDisplay() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱3"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)
        let event = InputEvent(
            type: .mouse,
            code: 3,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )

        pullDown.beginCustomShortcutSelection(startRecorder: false)
        flushMainQueue()
        pullDown.onEventRecorded(KeyRecorder(), didRecordEvent: event, isDuplicate: true)
        pullDown.onRecordingStopped(KeyRecorder(), didRecord: true)
        advanceMainRunLoop(by: KeyRecorder.recordingFeedbackDelay(isDuplicate: true) + 0.05)

        XCTAssertEqual(pullDown.menu?.items.first?.title, NSLocalizedString("buttons-default", comment: ""), "a pull-down of Buttons says Default")
    }

    func testDuplicateCustomRecordingKeepsPromptUntilDuplicateFeedbackEnds() {
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱3"], deviceFilter: nil),
            systemShortcutName: "",
            isEnabled: false
        )
        let pullDown = makePullDown(binding: binding)
        let event = InputEvent(
            type: .mouse,
            code: 3,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )

        pullDown.beginCustomShortcutSelection(startRecorder: false)
        flushMainQueue()
        pullDown.onEventRecorded(KeyRecorder(), didRecordEvent: event, isDuplicate: true)

        advanceMainRunLoop(by: KeyRecorder.recordingFeedbackDelay(isDuplicate: false) + 0.05)
        XCTAssertEqual(pullDown.menu?.items.first?.title, NSLocalizedString("custom-recording-prompt", comment: ""))

        advanceMainRunLoop(by: KeyRecorder.recordingFeedbackDelay(isDuplicate: true))
        XCTAssertEqual(pullDown.menu?.items.first?.title, NSLocalizedString("buttons-default", comment: ""), "a pull-down of Buttons says Default")
    }

    // MARK: - OpenTarget extension

    func testOpenTargetSentinel_isStableConstant() {
        XCTAssertEqual(ButtonBinding.openTargetSentinel, "openTarget")
    }

    func testInit_withOpenTargetPayload_setsSentinelName() {
        let payload = OpenTargetPayload(
            path: "/Applications/Safari.app",
            bundleID: "com.apple.Safari",
            arguments: "",
            kind: .application
        )
        let binding = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            openTarget: payload
        )
        XCTAssertEqual(binding.systemShortcutName, "openTarget")
        XCTAssertEqual(binding.openTarget, payload)
    }

    func testCodableRoundtrip_preservesOpenTarget() {
        let payload = OpenTargetPayload(
            path: "/Applications/Safari.app",
            bundleID: "com.apple.Safari",
            arguments: "https://example.com",
            kind: .application
        )
        let original = ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            openTarget: payload
        )
        let data = try! JSONEncoder().encode(original)
        let decoded = try! JSONDecoder().decode(ButtonBinding.self, from: data)
        XCTAssertEqual(decoded.systemShortcutName, "openTarget")
        XCTAssertEqual(decoded.openTarget, payload)
    }

    func testCodableRoundtrip_legacyBindingHasNilOpenTarget() {
        // Old JSON format: no openTarget field
        let legacyJSON = """
        {
            "id": "11111111-1111-1111-1111-111111111111",
            "triggerEvent": {
                "type": "mouse",
                "code": 3,
                "modifiers": 0,
                "displayComponents": ["🖱4"],
                "deviceFilter": null
            },
            "systemShortcutName": "copy",
            "isEnabled": true,
            "createdAt": "2025-01-01T00:00:00Z"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = legacyJSON.data(using: .utf8)!
        let decoded = try! decoder.decode(ButtonBinding.self, from: data)
        XCTAssertEqual(decoded.systemShortcutName, "copy")
        XCTAssertNil(decoded.openTarget)
    }

    func testEquatable_distinguishesByOpenTarget() {
        let payloadA = OpenTargetPayload(path: "/a.app", bundleID: nil, arguments: "", kind: .application)
        let payloadB = OpenTargetPayload(path: "/b.app", bundleID: nil, arguments: "", kind: .application)
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        let id = UUID()
        let createdAt = Date(timeIntervalSince1970: 0)

        let a = ButtonBinding(id: id, triggerEvent: trigger, openTarget: payloadA, isEnabled: true, createdAt: createdAt)
        let b = ButtonBinding(id: id, triggerEvent: trigger, openTarget: payloadA, isEnabled: true, createdAt: createdAt)
        let c = ButtonBinding(id: id, triggerEvent: trigger, openTarget: payloadB, isEnabled: true, createdAt: createdAt)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - Sentinel/payload consistency (decode 拒绝 mismatch)

    func testCodable_sentinelWithoutPayload_throws() {
        // {"systemShortcutName":"openTarget", 缺 openTarget} → 不一致, 应该 throw
        let json = """
        {
            "id": "11111111-1111-1111-1111-111111111111",
            "triggerEvent": {"type":"mouse","code":3,"modifiers":0,"displayComponents":["🖱4"],"deviceFilter":null},
            "systemShortcutName": "openTarget",
            "isEnabled": true,
            "createdAt": "2025-01-01T00:00:00Z"
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertThrowsError(try decoder.decode(ButtonBinding.self, from: json)) { error in
            guard case DecodingError.dataCorrupted = error else {
                XCTFail("Expected DecodingError.dataCorrupted, got \(error)")
                return
            }
        }
    }

    func testCodable_payloadWithNonSentinelName_throws() {
        // {"systemShortcutName":"copy", "openTarget":{...}} → 不一致, 应该 throw
        let json = """
        {
            "id": "22222222-2222-2222-2222-222222222222",
            "triggerEvent": {"type":"mouse","code":3,"modifiers":0,"displayComponents":["🖱4"],"deviceFilter":null},
            "systemShortcutName": "copy",
            "isEnabled": true,
            "createdAt": "2025-01-01T00:00:00Z",
            "openTarget": {
                "path": "/Applications/Safari.app",
                "bundleID": "com.apple.Safari",
                "arguments": "",
                "kind": "application"
            }
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertThrowsError(try decoder.decode(ButtonBinding.self, from: json)) { error in
            guard case DecodingError.dataCorrupted = error else {
                XCTFail("Expected DecodingError.dataCorrupted, got \(error)")
                return
            }
        }
    }

    func testCodable_sentinelWithPayload_decodesOK() {
        // 一致状态: 应正常 decode
        let json = """
        {
            "id": "33333333-3333-3333-3333-333333333333",
            "triggerEvent": {"type":"mouse","code":3,"modifiers":0,"displayComponents":["🖱4"],"deviceFilter":null},
            "systemShortcutName": "openTarget",
            "isEnabled": true,
            "createdAt": "2025-01-01T00:00:00Z",
            "openTarget": {
                "path": "/Applications/Safari.app",
                "bundleID": "com.apple.Safari",
                "arguments": "https://example.com",
                "kind": "application"
            }
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let binding = try! decoder.decode(ButtonBinding.self, from: json)
        XCTAssertEqual(binding.systemShortcutName, "openTarget")
        XCTAssertNotNil(binding.openTarget)
        XCTAssertEqual(binding.openTarget?.kind, .application)
    }

    func testCodable_nonSentinelWithoutPayload_decodesOK() {
        // 一致状态: 普通 system shortcut, 无 openTarget. 应正常 decode.
        let json = """
        {
            "id": "44444444-4444-4444-4444-444444444444",
            "triggerEvent": {"type":"mouse","code":3,"modifiers":0,"displayComponents":["🖱4"],"deviceFilter":null},
            "systemShortcutName": "copy",
            "isEnabled": true,
            "createdAt": "2025-01-01T00:00:00Z"
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let binding = try! decoder.decode(ButtonBinding.self, from: json)
        XCTAssertEqual(binding.systemShortcutName, "copy")
        XCTAssertNil(binding.openTarget)
    }
}

// MARK: - The tick at the action a row shows (round 3)

extension ButtonBindingTests {

    /// Every item of `menu` and of its submenus in `state`.
    private func items(of menu: NSMenu, in state: NSControl.StateValue) -> [NSMenuItem] {
        return menu.items.flatMap { item -> [NSMenuItem] in
            (item.state == state ? [item] : []) + (item.submenu.map { items(of: $0, in: state) } ?? [])
        }
    }

    /// Opens and closes the menu as AppKit does (its delegate is told) and returns the one
    /// ticked item; fails unless there is exactly one.
    private func ticked(_ pullDown: ButtonActionPullDown, file: StaticString = #filePath, line: UInt = #line) throws -> NSMenuItem {
        let menu = try XCTUnwrap(pullDown.menu, file: file, line: line)
        pullDown.menuWillOpen(menu)
        let on = items(of: menu, in: .on)
        pullDown.menuDidClose(menu)
        XCTAssertEqual(on.count, 1, "exactly one ticked item: \(on.map(\.title))", file: file, line: line)
        return try XCTUnwrap(on.first, file: file, line: line)
    }

    private func shortcut(of item: NSMenuItem) -> String? {
        return (item.representedObject as? SystemShortcut.Shortcut)?.identifier
    }

    private func marker(of item: NSMenuItem) -> String? {
        return item.representedObject as? String
    }

    /// A listed action is ticked inside its category, and the category has the dash; the
    /// ticked item reads what the row shows. Key equivalents still show only while open.
    func testTheMenuTicksTheListedActionInsideItsCategory() throws {
        let pullDown = makePullDown(binding: makeBinding(SystemShortcut.copy))
        let item = try ticked(pullDown)
        XCTAssertEqual(shortcut(of: item), SystemShortcut.copy.identifier)
        XCTAssertEqual(item.title, shownTitle(pullDown))
        let menu = try XCTUnwrap(pullDown.menu)
        let dashed = items(of: menu, in: .mixed)
        XCTAssertEqual(dashed.count, 1)
        XCTAssertTrue(dashed.first?.submenu === item.menu, "the dash is on the category that holds it")
        XCTAssertTrue((menu.items + menu.items.compactMap(\.submenu).flatMap(\.items)).allSatisfy { $0.keyEquivalent.isEmpty })
    }

    /// Without an action "Default" is ticked (the Buttons pane), as the row reads.
    func testTheMenuTicksDefaultWithoutAnAction() throws {
        let pullDown = makePullDown(binding: ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "", isEnabled: false
        ))
        let item = try ticked(pullDown)
        XCTAssertTrue(item === pullDown.noActionItem)
        XCTAssertEqual(item.title, shownTitle(pullDown))
        XCTAssertTrue(items(of: try XCTUnwrap(pullDown.menu), in: .mixed).isEmpty)
    }

    /// Recorded keys tick "Keyboard Shortcut…", with a name or without; keys that are a
    /// listed action (and have no name) read and tick as that action.
    func testTheMenuTicksKeyboardShortcutForRecordedKeys() throws {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        let keys = makePullDown(binding: ButtonBinding(triggerEvent: trigger, systemShortcutName: "custom::40:1048576"))
        XCTAssertEqual(marker(of: try ticked(keys)), ShortcutManager.MenuMarker.keyboardShortcut)

        let named = makePullDown(binding: ButtonBinding(
            triggerEvent: trigger, systemShortcutName: "custom::40:1048576", isEnabled: true,
            label: ShortcutLabel(name: "Kill Line", icon: nil)
        ))
        XCTAssertEqual(marker(of: try ticked(named)), ShortcutManager.MenuMarker.keyboardShortcut)

        let modifiers = UInt64(NSEvent.ModifierFlags.command.union(.shift).rawValue)
        let listed = makePullDown(binding: ButtonBinding(triggerEvent: trigger, systemShortcutName: "custom::21:\(modifiers)"))
        let item = try ticked(listed)
        XCTAssertEqual(shortcut(of: item), "screenshotSelection")
        XCTAssertEqual(item.title, shownTitle(listed))
    }

    func testTheMenuTicksOpenAppOrFileForAnApp() throws {
        let pullDown = makePullDown(binding: ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            openTarget: OpenTargetPayload(path: "/Applications/Safari.app", bundleID: "com.apple.Safari", arguments: "", kind: .application)
        ))
        XCTAssertEqual(marker(of: try ticked(pullDown)), ShortcutManager.MenuMarker.openTarget)
    }

    /// Gesture Navigation and the Shortcut Ring tick their own items, at the top level.
    func testTheMenuTicksGestureNavigationAndTheShortcutRingThemselves() throws {
        for action in [SystemShortcut.mouseGestureNavigation, SystemShortcut.shortcutRing] {
            let pullDown = makePullDown(binding: makeBinding(action))
            let item = try ticked(pullDown)
            XCTAssertEqual(shortcut(of: item), action.identifier)
            XCTAssertTrue(item.menu === pullDown.menu)
            XCTAssertEqual(item.title, shownTitle(pullDown))
        }
    }

    /// "Same as Other Apps (…)" (an app's Buttons part) is never ticked: the row's own
    /// "Default" is.
    func testSameAsOtherAppsIsNeverTicked() throws {
        let pullDown = makePullDown(binding: ButtonBinding(
            triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil),
            systemShortcutName: "", isEnabled: false
        ))
        pullDown.sameAsOtherAppsTitle = "Same as Other Apps (Copy)"
        XCTAssertTrue(try ticked(pullDown) === pullDown.noActionItem)
        XCTAssertEqual(pullDown.sameAsOtherAppsItem?.state, .off)
    }

    /// The tick follows the row: after a choice in the menu, and after the pane shows
    /// another binding (`configure(with:)`), the next opening ticks the new action only.
    func testTheTickMovesAfterAChoiceAndAfterConfigure() throws {
        let pullDown = makePullDown(binding: makeBinding(SystemShortcut.copy))
        let menu = try XCTUnwrap(pullDown.menu)
        XCTAssertEqual(shortcut(of: try ticked(pullDown)), SystemShortcut.copy.identifier)

        let paste = try XCTUnwrap(menu.items.compactMap(\.submenu).flatMap(\.items).first {
            shortcut(of: $0) == SystemShortcut.paste.identifier
        })
        pullDown.shortcutSelected(paste)
        XCTAssertTrue(try ticked(pullDown) === paste)

        pullDown.configure(with: makeBinding(SystemShortcut.mouseGestureNavigation))
        XCTAssertEqual(shortcut(of: try ticked(pullDown)), SystemShortcut.mouseGestureNavigation.identifier)
        XCTAssertTrue(items(of: menu, in: .mixed).isEmpty, "no category holds it")

        pullDown.configure(with: makeBinding(SystemShortcut.copy).disabledCopy())
        XCTAssertTrue(try ticked(pullDown) === pullDown.noActionItem)
    }

    /// A place of the ring and a direction of the gestures use the same pull-down: "No
    /// Action" or the listed action, ticked the same way.
    func testRingPlacesAndGestureDirectionsTickTheirActionToo() throws {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        for use in [ButtonActionPullDown.Use.ringPlace, .gesture(showsLogiActions: false)] {
            let empty = ButtonActionPullDown(binding: ButtonBinding(triggerEvent: trigger, systemShortcutName: "", isEnabled: false), use: use)
            let none = try ticked(empty)
            XCTAssertTrue(none === empty.noActionItem)
            XCTAssertEqual(none.title, "No Action")

            let first = try XCTUnwrap(try XCTUnwrap(empty.menu).items.compactMap(\.submenu).first?.items.first)
            let action = try XCTUnwrap(first.representedObject as? SystemShortcut.Shortcut)
            let bound = ButtonActionPullDown(binding: makeBinding(action), use: use)
            let item = try ticked(bound)
            XCTAssertEqual(shortcut(of: item), action.identifier)
            XCTAssertEqual(item.title, shownTitle(bound))
            XCTAssertEqual(items(of: try XCTUnwrap(bound.menu), in: .mixed).count, 1)
        }
    }
}

private extension ButtonBinding {
    /// The same trigger without an action.
    func disabledCopy() -> ButtonBinding {
        return ButtonBinding(id: id, triggerEvent: triggerEvent, systemShortcutName: "", isEnabled: false, createdAt: createdAt)
    }
}

// MARK: - "Show in <Place>" (round 3)

extension ButtonBindingTests {

    /// The actions inside the categories get their symbols when the menu opens, not when a row
    /// is made: Settings holds some twenty such menus, and few are ever opened. The menu's own
    /// level has its symbols from the start, and an open menu every action's.
    func testTheActionsOfTheCategoriesGetTheirSymbolsWhenTheMenuOpens() throws {
        for use in [ButtonActionPullDown.Use.binding, .ringPlace, .gesture(showsLogiActions: true)] {
            let pullDown = ButtonActionPullDown(binding: makeBinding(SystemShortcut.missionControl), use: use)
            let menu = try XCTUnwrap(pullDown.menu)
            func actions() -> [NSMenuItem] {
                return menu.items.flatMap { $0.submenu?.items ?? [] }.filter { $0.representedObject is SystemShortcut.Shortcut }
            }
            XCTAssertGreaterThan(actions().count, 40)
            XCTAssertEqual(actions().filter { $0.image != nil }.map(\.title), [])
            XCTAssertTrue(menu.items.filter { $0.submenu != nil }.allSatisfy { $0.image != nil })
            XCTAssertNotNil(menu.items.first?.image, "the row's own action has its symbol")

            pullDown.menuWillOpen(menu)
            for item in actions() {
                let shortcut = try XCTUnwrap(item.representedObject as? SystemShortcut.Shortcut)
                let exists = NSImage(systemSymbolName: shortcut.symbolName, accessibilityDescription: nil) != nil
                XCTAssertEqual(item.image != nil, exists, item.title)
                if #available(macOS 27.0, *), exists {
                    XCTAssertEqual(item.preferredImageVisibility, .visible, item.title)
                }
            }
        }
    }

    /// "Show in Shortcut Ring" stands right under the Shortcut Ring while the ring is the
    /// action, as "Show in Gestures" under Gesture Navigation; it asks for the pane and
    /// changes nothing, and is never ticked.
    func testShowInShortcutRing_onlyWhileTheRingIsTheAction() throws {
        var requests = 0
        var selected = 0
        let ring = makePullDown(binding: makeBinding(SystemShortcut.shortcutRing), onShortcutSelected: { _ in selected += 1 })
        ring.onRingSettingsRequested = { requests += 1 }
        let menu = try XCTUnwrap(ring.menu)
        let item = try XCTUnwrap(ring.ringSettingsItem)
        XCTAssertFalse(item.isHidden)
        XCTAssertEqual(item.title, "Show in Shortcut Ring")
        XCTAssertNotNil(item.image)
        let ringIndex = try XCTUnwrap(menu.items.firstIndex {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == SystemShortcut.shortcutRing.identifier
        })
        XCTAssertEqual(menu.index(of: item), ringIndex + 1)
        XCTAssertEqual(ring.gestureSettingsItem?.isHidden, true)

        ring.menuWillOpen(menu)
        XCTAssertEqual(item.state, .off)
        ring.menuDidClose(menu)

        ring.shortcutSelected(item)
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(selected, 0)
        XCTAssertEqual(shownTitle(ring), SystemShortcut.shortcutRing.localizedName)

        XCTAssertEqual(makePullDown(binding: makeBinding(SystemShortcut.copy)).ringSettingsItem?.isHidden, true)
        let gesture = makePullDown(binding: makeBinding(SystemShortcut.mouseGestureNavigation))
        XCTAssertEqual(gesture.ringSettingsItem?.isHidden, true)
        XCTAssertEqual(gesture.gestureSettingsItem?.isHidden, false)
    }

    /// A place of the ring and a direction of the gestures have no "Show in" items.
    func testRingPlacesAndGestureDirectionsHaveNoShowInItems() {
        for use in [ButtonActionPullDown.Use.ringPlace, .gesture(showsLogiActions: false)] {
            let pullDown = ButtonActionPullDown(binding: makeBinding(SystemShortcut.copy), use: use)
            XCTAssertNil(pullDown.gestureSettingsItem)
            XCTAssertNil(pullDown.ringSettingsItem)
        }
    }

    /// On an app's Buttons part the items name the app's part, as the sidebar and the
    /// page's segments name places; without an app, the panes.
    func testShowInItemsNameTheAppsPartOnAnAppsPage() throws {
        let pullDown = makePullDown(binding: makeBinding(SystemShortcut.shortcutRing))
        pullDown.showsInApplication = "Safari"
        XCTAssertEqual(pullDown.gestureSettingsItem?.title, "Show in Safari › Gestures")
        XCTAssertEqual(pullDown.ringSettingsItem?.title, "Show in Safari › Shortcut Ring")
        // (A trigger of another kind builds the menu anew: the titles stay the app's.)
        pullDown.configure(with: ButtonBinding(
            triggerEvent: RecordedEvent(type: .keyboard, code: 40, modifiers: 0, displayComponents: ["K"], deviceFilter: nil),
            systemShortcutName: SystemShortcut.shortcutRing.identifier
        ))
        XCTAssertEqual(pullDown.ringSettingsItem?.title, "Show in Safari › Shortcut Ring")
        pullDown.showsInApplication = nil
        XCTAssertEqual(pullDown.gestureSettingsItem?.title, "Show in Gestures")
        XCTAssertEqual(pullDown.ringSettingsItem?.title, "Show in Shortcut Ring")

        XCTAssertEqual(ThumbWheelPresentation.settingsItemTitle, "Show in Scrolling")
        XCTAssertEqual(ThumbWheelPresentation.settingsItemTitle(application: "Safari"), "Show in Safari › Scrolling")
    }
}
