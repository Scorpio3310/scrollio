import XCTest
@testable import Scrollio_Debug

/// The listed actions of Media and Display, Move & Resize, Full Screen, Notification
/// Center and Control Center: what each sends, through the executor's seams (nothing is
/// posted on the Mac the tests run on), where each is offered, and from which macOS.
final class ListedActionsTests: XCTestCase {

    private let control = UInt64(NSEvent.ModifierFlags.control.rawValue)
    private let command = UInt64(NSEvent.ModifierFlags.command.rawValue)
    private let function = UInt64(NSEvent.ModifierFlags.function.rawValue)

    /// The special keys and the key type each sends (IOKit/hidsystem/ev_keymap.h).
    private let specialKeys: [(identifier: String, keyType: Int)] = [
        ("mediaPlayPause", 16),      // NX_KEYTYPE_PLAY
        ("mediaNextTrack", 19),      // NX_KEYTYPE_FAST, the ⏩ key (F9)
        ("mediaPreviousTrack", 20),  // NX_KEYTYPE_REWIND, the ⏪ key (F7)
        ("volumeMute", 7),           // NX_KEYTYPE_MUTE
        ("volumeUp", 0),             // NX_KEYTYPE_SOUND_UP
        ("volumeDown", 1),           // NX_KEYTYPE_SOUND_DOWN
        ("brightnessUp", 2),         // NX_KEYTYPE_BRIGHTNESS_UP
        ("brightnessDown", 3),       // NX_KEYTYPE_BRIGHTNESS_DOWN
    ]

    private let moveAndResize = [
        "windowFill", "windowCenter", "windowLeftHalf", "windowRightHalf", "windowTopHalf", "windowBottomHalf",
        "windowPreviousSize",
    ]

    private let halves: Set<String> = ["windowLeftHalf", "windowRightHalf", "windowTopHalf", "windowBottomHalf"]

    private var everyNewIdentifier: [String] {
        return specialKeys.map(\.identifier) + moveAndResize + ["toggleFullScreen", "notificationCenter", "controlCenter"]
    }

    // MARK: Stored names

    /// The identifiers are stored in the buttons, the gestures, the rings and settings
    /// files: they never change.
    func testTheStoredNamesStay() throws {
        let names: [String: String] = [
            "mediaPlayPause": "Play/Pause", "mediaNextTrack": "Next Track", "mediaPreviousTrack": "Previous Track",
            "volumeMute": "Mute", "volumeUp": "Volume Up", "volumeDown": "Volume Down",
            "brightnessUp": "Brightness Up", "brightnessDown": "Brightness Down",
            "windowFill": "Fill Screen", "windowCenter": "Center Window", "windowLeftHalf": "Left Half",
            "windowRightHalf": "Right Half", "windowTopHalf": "Top Half", "windowBottomHalf": "Bottom Half",
            "windowPreviousSize": "Return to Previous Size", "toggleFullScreen": "Enter or Exit Full Screen",
            "notificationCenter": "Notification Center", "controlCenter": "Control Center",
        ]
        XCTAssertEqual(Set(names.keys), Set(everyNewIdentifier))
        for (identifier, name) in names {
            let shortcut = try XCTUnwrap(SystemShortcut.getShortcut(named: identifier), identifier)
            XCTAssertEqual(shortcut.identifier, identifier)
            XCTAssertEqual(shortcut.localizedName, name, identifier)
            XCTAssertEqual(shortcut.executionMode, .trigger, "\(identifier): one press, at the press")
        }
        XCTAssertEqual(SystemShortcut.localizedCategoryName("categoryMoveAndResize"), "Move & Resize")
        XCTAssertEqual(SystemShortcut.localizedCategoryName("categoryMedia"), "Media")
        XCTAssertEqual(SystemShortcut.localizedCategoryName("categoryDisplay"), "Display")
    }

    /// A binding with one of them is written as any listed action is: its identifier in
    /// "systemShortcutName", no other field. (An older version, which does not know the
    /// name, keeps such a binding at launch and runs nothing for it; its import leaves it
    /// out and counts it.)
    func testABindingWithOneIsStoredByItsIdentifierAlone() throws {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil)
        let binding = ButtonBinding(triggerEvent: trigger, systemShortcutName: "mediaPlayPause")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(binding)) as? [String: Any])
        XCTAssertEqual(object["systemShortcutName"] as? String, "mediaPlayPause")
        XCTAssertEqual(Set(object.keys), ["id", "triggerEvent", "systemShortcutName", "isEnabled", "createdAt"])
        let read = try JSONDecoder().decode(ButtonBinding.self, from: JSONEncoder().encode(binding))
        XCTAssertEqual(read.systemShortcutName, "mediaPlayPause")
        XCTAssertEqual(read.systemShortcut?.identifier, "mediaPlayPause")
    }

    /// No two listed actions are equal (`Shortcut ==` compares the key and the modifiers),
    /// except the two that always were (Italic and Get Info, both ⌘I).
    func testEachNewActionIsToldFromEveryOther() throws {
        for identifier in everyNewIdentifier {
            let shortcut = try XCTUnwrap(SystemShortcut.getShortcut(named: identifier))
            let equal = SystemShortcut.allShortcuts.values.filter { $0 == shortcut }.map(\.identifier)
            XCTAssertEqual(equal, [identifier], identifier)
        }
    }

    // MARK: Media and Display

    /// Each is one press of the special key, down and up, as an Apple keyboard sends it:
    /// a system-defined event of the auxiliary control buttons, marked as Scrollio's own.
    /// Through the executor's `post`: nothing reaches the system here.
    func testEachSpecialKeyIsPressedAsTheKeyboardSendsIt() throws {
        for (identifier, keyType) in specialKeys {
            let executor = ShortcutExecutor()
            var events: [CGEvent] = []
            executor.post = { events.append($0) }
            var keys = 0
            executor.setTestingKeyboardShortcutObserver { _, _, _ in keys += 1 }

            let action = try XCTUnwrap(executor.resolveAction(named: identifier), identifier)
            guard case .systemShortcut(let resolved) = action else { return XCTFail("\(identifier) is a listed action") }
            XCTAssertEqual(resolved, identifier)
            XCTAssertEqual(action.executionMode, .trigger)
            let result = executor.execute(action: action, phase: .down)
            XCTAssertNil(result.refusal, identifier)
            executor.execute(action: action, phase: .up)

            XCTAssertEqual(keys, 0, "\(identifier): no key code is sent")
            XCTAssertEqual(events.count, 2, "\(identifier): a down and an up, at the press only")
            for (event, down) in zip(events, [true, false]) {
                let nsEvent = try XCTUnwrap(NSEvent(cgEvent: event))
                XCTAssertEqual(nsEvent.type, .systemDefined, identifier)
                XCTAssertEqual(nsEvent.subtype.rawValue, 8, "\(identifier): NX_SUBTYPE_AUX_CONTROL_BUTTONS")
                XCTAssertEqual(nsEvent.data1, keyType << 16 | (down ? 0x0A00 : 0x0B00), identifier)
                XCTAssertEqual(event.getIntegerValueField(.eventSourceUserData), ScrollioEventMarker.syntheticCustom,
                               "\(identifier): marked as Scrollio's own")
            }
            XCTAssertEqual(SystemKey(shortcutIdentifier: identifier)?.keyType, keyType)
            XCTAssertEqual(SystemKey(shortcutIdentifier: identifier)?.shortcut.identifier, identifier)
        }
        XCTAssertEqual(SystemKey.allCases.count, specialKeys.count)
        XCTAssertNil(SystemKey(shortcutIdentifier: "copy"))
        XCTAssertNil(SystemKey(shortcutIdentifier: ""))
    }

    /// The volume keys the thumb wheel presses are the same events as the listed ones.
    func testTheThumbWheelsVolumeKeysAreTheListedOnes() throws {
        for (wheel, listed) in [(SystemVolumeKey.up, SystemKey.volumeUp), (.down, .volumeDown)] {
            XCTAssertEqual(wheel.keyType, listed.keyType)
            for down in [true, false] {
                let a = try XCTUnwrap(wheel.event(down: down).flatMap { NSEvent(cgEvent: $0) })
                let b = try XCTUnwrap(listed.event(down: down).flatMap { NSEvent(cgEvent: $0) })
                XCTAssertEqual(a.data1, b.data1)
                XCTAssertEqual(a.subtype, b.subtype)
                XCTAssertEqual(a.modifierFlags, b.modifierFlags)
            }
        }
    }

    /// Under XCTest the executor posts nothing unless a test gives it a `post`.
    func testWithoutASeamNothingIsPosted() throws {
        let executor = ShortcutExecutor()
        // The default `post` does nothing under XCTest: pressing every key changes nothing
        // on this Mac (no sound, no brightness, no track skipped).
        for (identifier, _) in specialKeys {
            executor.execute(named: identifier)
        }
        XCTAssertTrue(AppRuntime.isRunningXCTest)
    }

    // MARK: Keys

    /// Fill, Center and Return to Previous Size: the menu items' own keys, Globe (fn) and
    /// Control with a letter. Full Screen ⌃⌘F, Notification Center 🌐N, Control Center 🌐C.
    func testTheWindowAndSystemActionsSendTheirKeys() throws {
        let expected: [(identifier: String, code: CGKeyCode, flags: UInt64)] = [
            ("windowFill", 3, control | function),           // F
            ("windowCenter", 8, control | function),         // C
            ("windowPreviousSize", 15, control | function),  // R
            ("toggleFullScreen", 3, control | command),      // F
            ("notificationCenter", 45, function),            // N
            ("controlCenter", 8, function),                  // C
        ]
        XCTAssertEqual(Set(expected.map(\.identifier)),
                       Set(moveAndResize + ["toggleFullScreen", "notificationCenter", "controlCenter"]).subtracting(halves))
        for (identifier, code, flags) in expected {
            let executor = ShortcutExecutor()
            executor.macOSMajorVersion = 15
            executor.post = { _ in XCTFail("\(identifier): keys go through the keyboard path") }
            executor.tileWindow = { _ in XCTFail("\(identifier) is a key") }
            var sent: [[UInt64]] = []
            executor.setTestingKeyboardShortcutObserver { code, flags, preserve in
                XCTAssertFalse(preserve, identifier)
                sent.append([UInt64(code), flags])
            }
            let action = try XCTUnwrap(executor.resolveAction(named: identifier))
            XCTAssertNil(executor.execute(action: action, phase: .down).refusal, identifier)
            executor.execute(action: action, phase: .up)
            XCTAssertEqual(sent, [[UInt64(code), flags]], identifier)
        }
    }

    /// The halves are no keys: macOS 26 takes no posted 🌐⌃ arrow for them, nor Home, End,
    /// Page Up or Page Down (seen in a VM), and ⌃← and ⌃→ are "Move left / right a
    /// space". Each goes to `tileWindow`, once, at the press; nothing is posted or typed.
    func testAHalfPressesTheMenuItemInsteadOfAKey() throws {
        let expected: [(String, WindowHalf)] = [
            ("windowLeftHalf", .left), ("windowRightHalf", .right), ("windowTopHalf", .top), ("windowBottomHalf", .bottom),
        ]
        for (identifier, half) in expected {
            let executor = ShortcutExecutor()
            executor.macOSMajorVersion = 26
            executor.post = { _ in XCTFail("\(identifier) posts nothing") }
            executor.setTestingKeyboardShortcutObserver { _, _, _ in XCTFail("\(identifier) sends no key") }
            var tiled: [WindowHalf] = []
            executor.tileWindow = { tiled.append($0) }
            let action = try XCTUnwrap(executor.resolveAction(named: identifier))
            XCTAssertNil(executor.execute(action: action, phase: .down).refusal, identifier)
            executor.execute(action: action, phase: .up)
            XCTAssertEqual(tiled, [half], identifier)
            XCTAssertEqual(WindowHalf(shortcutIdentifier: identifier), half)
            XCTAssertEqual(half.identifier, identifier)

            let shortcut = try XCTUnwrap(SystemShortcut.getShortcut(named: identifier))
            XCTAssertEqual(shortcut.code, SystemShortcut.windowHalfCode, "\(identifier) is no key")
        }
        XCTAssertNil(WindowHalf(shortcutIdentifier: "windowFill"))
        // On macOS 14 they send nothing, as the rest of Move & Resize.
        let old = ShortcutExecutor()
        old.macOSMajorVersion = 14
        old.tileWindow = { _ in XCTFail("not on macOS 14") }
        XCTAssertEqual(old.execute(action: try XCTUnwrap(old.resolveAction(named: "windowLeftHalf")), phase: .down).refusal,
                       .notOnThisMacOS)
        // A recorded ⌃← (with the fn flag every arrow carries) or ⌃Home is not shown as a half.
        for code in [123, 124, 125, 126, 115, 119, 116, 121] as [UInt16] {
            let name = ButtonBinding.normalizedCustomBindingName(
                code: code, modifiers: CGEventFlags.maskControl.rawValue | CGEventFlags.maskSecondaryFn.rawValue)
            XCTAssertFalse(halves.contains(SystemShortcut.displayShortcut(matchingBindingName: name)?.identifier ?? ""), name)
        }
    }

    /// The letters follow the keyboard layout as every listed letter shortcut does.
    func testTheLettersAreThoseOfTheLayoutInUse() {
        // A layout with F where K is on the US one (and K where F is).
        let moved = FakeCommandLayout(id: "test.moved-f", plain: FakeCommandLayout.usKeys.merging([3: "k", 40: "f"]) { $1 })
        let keys = KeyboardLayoutKeys(layout: moved)
        XCTAssertEqual(SystemShortcut.windowFill.letter, "f")
        XCTAssertEqual(SystemShortcut.windowCenter.letter, "c")
        XCTAssertEqual(SystemShortcut.windowPreviousSize.letter, "r")
        XCTAssertEqual(SystemShortcut.notificationCenter.letter, "n")
        XCTAssertEqual(SystemShortcut.controlCenter.letter, "c")
        XCTAssertEqual(SystemShortcut.toggleFullScreen.letter, "f")
        XCTAssertNil(SystemShortcut.windowLeftHalf.letter, "a half is no key")
        XCTAssertEqual(keys.keyCode(for: SystemShortcut.windowFill), 40)
        XCTAssertEqual(keys.keyCode(for: SystemShortcut.toggleFullScreen), 40)
        XCTAssertNil(SystemShortcut.mediaPlayPause.letter, "a special key is no letter")
    }

    /// The special keys are no keys: a menu shows no key equivalent for them, a recorded
    /// key is never taken for one, and a Globe shortcut shows none either (only macOS's own
    /// menu items can show 🌐).
    func testNoKeyEquivalentIsShownAndNoRecordedKeyIsTakenForASpecialKey() throws {
        for identifier in specialKeys.map(\.identifier) + moveAndResize + ["notificationCenter", "controlCenter"] {
            let shortcut = try XCTUnwrap(SystemShortcut.getShortcut(named: identifier))
            XCTAssertEqual(shortcut.keyEquivalent.keyEquivalent, "", identifier)
            XCTAssertEqual(shortcut.keyEquivalent.modifierMask, [], identifier)
        }
        XCTAssertEqual(SystemShortcut.toggleFullScreen.keyEquivalent.keyEquivalent, "f")
        XCTAssertEqual(SystemShortcut.toggleFullScreen.keyEquivalent.modifierMask, [.control, .command])
        for (_, keyType) in specialKeys {
            XCTAssertNil(SystemShortcut.displayShortcut(matchingBindingName: "custom::65530:\(keyType)"))
        }
        for raw in 0...3 {
            XCTAssertNil(SystemShortcut.displayShortcut(matchingBindingName: "custom::65529:\(raw)"))
        }
    }

    // MARK: Which macOS

    /// Move & Resize came with macOS 15: before, its group is not offered, and a stored
    /// binding (a settings file of a Mac with a newer macOS) sends nothing: its keys would
    /// reach the app in front as plain keys. Everything else is offered on every version.
    func testMoveAndResizeIsOfferedFromMacOS15On() throws {
        func identifiers(onMacOS version: Int) -> [String] {
            SystemShortcut.categories(onMacOS: version).flatMap(\.shortcuts).map(\.identifier)
        }
        let categories14 = SystemShortcut.categories(onMacOS: 14).map(\.category)
        XCTAssertFalse(categories14.contains("categoryMoveAndResize"))
        for identifier in moveAndResize {
            XCTAssertFalse(identifiers(onMacOS: 14).contains(identifier), identifier)
            XCTAssertTrue(identifiers(onMacOS: 15).contains(identifier), identifier)
            XCTAssertTrue(identifiers(onMacOS: 26).contains(identifier), identifier)
            XCTAssertFalse(SystemShortcut.isOffered(identifier, onMacOS: 14))
            XCTAssertTrue(SystemShortcut.isOffered(identifier, onMacOS: 15))
        }
        for identifier in specialKeys.map(\.identifier) + ["toggleFullScreen", "notificationCenter", "controlCenter"] {
            XCTAssertTrue(identifiers(onMacOS: 14).contains(identifier), identifier)
        }
        XCTAssertEqual(
            identifiers(onMacOS: 14),
            identifiers(onMacOS: 15).filter { !moveAndResize.contains($0) },
            "only Move & Resize differs"
        )
        XCTAssertEqual(SystemShortcut.categories(onMacOS: 15).map(\.category), SystemShortcut.allCategories.map(\.category))

        // The menus follow the running macOS.
        let running = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        XCTAssertEqual(SystemShortcut.shortcutsByCategory.map(\.category),
                       SystemShortcut.categories(onMacOS: running).map(\.category))

        // On macOS 14 a stored one sends nothing, and says why.
        let executor = ShortcutExecutor()
        executor.macOSMajorVersion = 14
        var sent = 0
        executor.setTestingKeyboardShortcutObserver { _, _, _ in sent += 1 }
        for identifier in moveAndResize {
            let action = try XCTUnwrap(executor.resolveAction(named: identifier), "\(identifier) still resolves")
            XCTAssertEqual(executor.execute(action: action, phase: .down).refusal, .notOnThisMacOS, identifier)
        }
        XCTAssertEqual(sent, 0)
        executor.execute(named: "toggleFullScreen")
        XCTAssertEqual(sent, 1, "Full Screen is there on macOS 14")
    }

    /// A gesture whose action needs a newer macOS says so in its one line of the log.
    func testTheGesturesLineSaysWhenAnActionNeedsANewerMacOS() {
        XCTAssertEqual(
            InputProcessor.mouseGestureRunLine(GestureAction(action: "windowFill"), part: .direction(.up),
                                               outcome: .sentNothing(.notOnThisMacOS)),
            "Gestures: up sent nothing: windowFill needs a newer macOS"
        )
    }

    // MARK: Where they are offered

    /// The Buttons menus list the three new groups, each with its symbol, and Full Screen,
    /// Notification Center and Control Center in theirs; the Gestures menus and a place of
    /// the Shortcut Ring offer them too, and an import keeps them.
    func testTheyAreOfferedWhereverAListedActionIs() throws {
        guard SystemShortcut.runningMajorVersion >= 15 else {
            throw XCTSkip("Move & Resize is offered from macOS 15 on")
        }
        let menu = NSMenu()
        let target = ListedActionsMenuTarget()
        ShortcutManager.buildShortcutMenu(into: menu, target: target, action: #selector(ListedActionsMenuTarget.noop(_:)))
        func identifiers(in title: String) throws -> [String] {
            let item = try XCTUnwrap(menu.items.first { $0.title == title }, title)
            XCTAssertNotNil(item.image, "\(title) has a symbol")
            return try XCTUnwrap(item.submenu).items.compactMap { ($0.representedObject as? SystemShortcut.Shortcut)?.identifier }
        }
        XCTAssertEqual(try identifiers(in: "Move & Resize"), moveAndResize)
        XCTAssertEqual(try identifiers(in: "Media"), [
            "mediaPlayPause", "mediaPreviousTrack", "mediaNextTrack", "volumeMute", "volumeDown", "volumeUp",
        ])
        XCTAssertEqual(try identifiers(in: "Display"), ["brightnessDown", "brightnessUp"])
        XCTAssertTrue(try identifiers(in: "Apps & Windows").contains("toggleFullScreen"))
        XCTAssertTrue(try identifiers(in: "System").contains("notificationCenter"))
        XCTAssertTrue(try identifiers(in: "System").contains("controlCenter"))

        let gestures = MouseGestureSettingsControls.actionCategories(showLogiActions: false).flatMap(\.shortcuts).map(\.identifier)
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil)
        for identifier in everyNewIdentifier {
            XCTAssertTrue(gestures.contains(identifier), "\(identifier) in the Gestures menus")
            XCTAssertNotNil(ShortcutRingPlace.shortcut(named: identifier), "\(identifier) in a place of the ring")
            XCTAssertTrue(ShortcutRingPlace(action: identifier).runs, identifier)
            XCTAssertTrue(StoredAction.isKnown(ButtonBinding(triggerEvent: trigger, systemShortcutName: identifier)), identifier)
            XCTAssertTrue(StoredAction.isKnown(gestureAction: identifier), identifier)
        }
        let ringMenu = NSMenu()
        ShortcutManager.buildShortcutMenu(into: ringMenu, target: target, action: #selector(ListedActionsMenuTarget.noop(_:)),
                                          forRingPlace: true)
        let ringIdentifiers = ringMenu.items.compactMap(\.submenu).flatMap(\.items)
            .compactMap { ($0.representedObject as? SystemShortcut.Shortcut)?.identifier }
        XCTAssertEqual(Set(everyNewIdentifier).subtracting(ringIdentifiers), [], "a place's menu offers them")
    }

    /// On macOS 14 neither a place of the ring nor an import takes a Move & Resize action:
    /// it would run nothing there.
    func testOnMacOS14MoveAndResizeIsNoActionAPlaceOrAnImportTakes() {
        guard SystemShortcut.runningMajorVersion < 15 else {
            // The rule itself, which the running macOS cannot show.
            XCTAssertFalse(SystemShortcut.isOffered("windowFill", onMacOS: 14))
            return
        }
        XCTAssertNil(ShortcutRingPlace.shortcut(named: "windowFill"))
        XCTAssertFalse(StoredAction.isKnown(gestureAction: "windowFill"))
    }

    /// Keys recorded on macOS 14 that are a Move & Resize action's (🌐⌃F, 🌐⌃C, 🌐⌃R) were
    /// stored as that action, which sends nothing there. They stay the keys.
    func testKeysRecordedOnMacOS14AreNoMoveAndResizeAction() {
        for (code, identifier) in [(UInt16(3), "windowFill"), (8, "windowCenter"), (15, "windowPreviousSize")] {
            let name = ButtonBinding.normalizedCustomBindingName(code: code, modifiers: control | function)
            XCTAssertNil(SystemShortcut.displayShortcut(matchingBindingName: name, onMacOS: 14), identifier)
            XCTAssertEqual(SystemShortcut.displayShortcut(matchingBindingName: name, onMacOS: 15)?.identifier, identifier)
            // One stored under its identifier keeps its name, whatever it does.
            XCTAssertEqual(SystemShortcut.displayShortcut(matchingBindingName: identifier, onMacOS: 14)?.identifier, identifier)
        }
        let copy = ButtonBinding.normalizedCustomBindingName(code: 8, modifiers: command)
        XCTAssertEqual(SystemShortcut.displayShortcut(matchingBindingName: copy, onMacOS: 14)?.identifier, "copy")
    }

    /// Every action has its own symbol, which exists (from macOS 12 at the latest, so on
    /// every supported version), and so has every new group.
    func testEverySymbolExists() throws {
        for identifier in everyNewIdentifier {
            let shortcut = try XCTUnwrap(SystemShortcut.getShortcut(named: identifier))
            XCTAssertNotEqual(shortcut.symbolName, "questionmark.circle", identifier)
            XCTAssertNotNil(NSImage(systemSymbolName: shortcut.symbolName, accessibilityDescription: nil), shortcut.symbolName)
        }
        for category in ["categoryMoveAndResize", "categoryMedia", "categoryDisplay"] {
            let symbol = SystemShortcut.categorySymbolName(category)
            XCTAssertNotEqual(symbol, "questionmark.folder", category)
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
        let symbols = everyNewIdentifier.compactMap { SystemShortcut.getShortcut(named: $0)?.symbolName }
        XCTAssertEqual(Set(symbols).count, symbols.count, "no two of them look alike")
    }

    /// A place of the ring shows the action's name and symbol.
    func testAPlaceOfTheRingShowsTheNameAndTheSymbol() {
        let place = ShortcutRingFace.place(ShortcutRingPlace(action: "mediaPlayPause"), looksOnDisk: false)
        XCTAssertEqual(place.title, "Play/Pause")
        XCTAssertEqual(place.symbolName, "playpause")
        XCTAssertFalse(place.isEmpty)
    }
}

private final class ListedActionsMenuTarget: NSObject {
    @objc func noop(_ sender: Any?) {}
}

/// The halves of Move & Resize (`WindowTiling`): which menu item is the half's, whatever
/// the app's language; the half of a screen; the way chosen; and that nothing reaches
/// another app under XCTest.
final class WindowTilingTests: XCTestCase {

    /// `AXMenuItemCmdModifiers`: control 4 and "no command" 8; shift 1 (the Arrange items).
    private let controlOnly = 4 | 8
    private let controlShift = 4 | 8 | 1

    /// The items of TextEdit's Window › Move & Resize on macOS 26, as Accessibility gives
    /// their keys (titles left out: they are not read), and an item without a key.
    private func moveAndResizeMenu(arrowsAs style: String) -> [MenuItemKey] {
        func arrow(_ half: WindowHalf, _ modifiers: Int) -> MenuItemKey {
            switch style {
            case "glyph": return MenuItemKey(glyph: half.arrowGlyph, modifiers: modifiers)
            case "character":
                return MenuItemKey(character: String(UnicodeScalar(UInt32(half.arrowCharacter))!), modifiers: modifiers)
            default: return MenuItemKey(virtualKey: half.arrowKeyCode, modifiers: modifiers)
            }
        }
        return [
            MenuItemKey(character: "F", modifiers: controlOnly),             // Fill
            MenuItemKey(character: "C", modifiers: controlOnly),             // Center
            MenuItemKey(),                                                   // a separator
            arrow(.left, controlOnly), arrow(.right, controlOnly), arrow(.top, controlOnly), arrow(.bottom, controlOnly),
            MenuItemKey(),                                                   // Top Left … (no key)
            arrow(.left, controlShift), arrow(.right, controlShift),         // Arrange Left & Right …
            arrow(.top, controlShift), arrow(.bottom, controlShift),
            MenuItemKey(character: "R", modifiers: controlOnly),             // Return to Previous Size
        ]
    }

    func testTheHalvesAreFoundByTheirKeysInEveryForm() throws {
        for style in ["virtualKey", "glyph", "character"] {
            let found = try XCTUnwrap(WindowTiling.tilingItems(moveAndResizeMenu(arrowsAs: style)), style)
            XCTAssertEqual(found, [.left: 3, .right: 4, .top: 5, .bottom: 6], "\(style): not the Arrange items (⌃⇧)")
        }
    }

    func testOnlyControlAndAnArrowIsAHalf() {
        XCTAssertEqual(WindowTiling.half(for: MenuItemKey(virtualKey: 123, modifiers: controlOnly)), .left)
        XCTAssertEqual(WindowTiling.half(for: MenuItemKey(virtualKey: 126, modifiers: controlOnly)), .top)
        XCTAssertEqual(WindowTiling.half(for: MenuItemKey(virtualKey: 125, modifiers: controlOnly)), .bottom)
        XCTAssertEqual(WindowTiling.half(for: MenuItemKey(glyph: 0x65, modifiers: controlOnly)), .right)
        // ⌘← (no modifiers given, or 0), ⌃⌘←, ⌃⇧←, ⌃⌥←: no half.
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(virtualKey: 123)))
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(virtualKey: 123, modifiers: 0)))
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(virtualKey: 123, modifiers: 4)))
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(virtualKey: 123, modifiers: controlShift)))
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(virtualKey: 123, modifiers: 4 | 8 | 2)))
        // ⌃ and a key that is no arrow.
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(virtualKey: 3, character: "F", modifiers: controlOnly)))
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(character: "\u{F702}x", modifiers: controlOnly)))
        XCTAssertNil(WindowTiling.half(for: MenuItemKey(modifiers: controlOnly)))
    }

    /// A menu with one ⌃ arrow (an editor's own command) is not Move & Resize: all four
    /// must be in the same menu.
    func testAMenuWithoutAllFourIsNotMoveAndResize() {
        XCTAssertNil(WindowTiling.tilingItems([
            MenuItemKey(virtualKey: 123, modifiers: controlOnly), MenuItemKey(virtualKey: 124, modifiers: controlOnly),
        ]))
        XCTAssertNil(WindowTiling.tilingItems(moveAndResizeMenu(arrowsAs: "virtualKey").map {
            var shifted = $0
            if shifted.modifiers == self.controlOnly { shifted.modifiers = self.controlShift }
            return shifted
        }))
        XCTAssertNil(WindowTiling.tilingItems([]))
        // The first of each wins.
        let twice = [MenuItemKey(virtualKey: 123, modifiers: controlOnly)] + moveAndResizeMenu(arrowsAs: "virtualKey")
        XCTAssertEqual(WindowTiling.tilingItems(twice)?[.left], 0)
    }

    func testAHalfOfTheVisibleFrame() {
        let area = CGRect(x: 0, y: 25, width: 1441, height: 875)
        XCTAssertEqual(WindowHalf.left.frame(in: area), CGRect(x: 0, y: 25, width: 720, height: 875))
        XCTAssertEqual(WindowHalf.right.frame(in: area), CGRect(x: 720, y: 25, width: 721, height: 875))
        XCTAssertEqual(WindowHalf.top.frame(in: area), CGRect(x: 0, y: 25, width: 1441, height: 437))
        XCTAssertEqual(WindowHalf.bottom.frame(in: area), CGRect(x: 0, y: 462, width: 1441, height: 438))
        let second = CGRect(x: 1440, y: -280, width: 1920, height: 1055)
        XCTAssertEqual(WindowHalf.right.frame(in: second), CGRect(x: 2400, y: -280, width: 960, height: 1055))
    }

    /// The screen that holds most of the window, its visible frame turned into
    /// Accessibility's coordinates (y down from the top of the primary screen).
    func testTheWindowsScreenIsTheOneThatHoldsMostOfIt() throws {
        let screens = [
            // The primary: the menu bar on top (25), the Dock at the bottom (50).
            ScreenArea(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 50, width: 1440, height: 825)),
            // To its right, its bottom 100 points higher; no menu bar there.
            ScreenArea(frame: CGRect(x: 1440, y: 100, width: 1920, height: 1080), visibleFrame: CGRect(x: 1440, y: 100, width: 1920, height: 1080)),
        ]
        XCTAssertEqual(WindowTiling.visibleArea(for: CGRect(x: 100, y: 100, width: 800, height: 600), screens: screens),
                       CGRect(x: 0, y: 25, width: 1440, height: 825))
        XCTAssertEqual(WindowTiling.visibleArea(for: CGRect(x: 1600, y: -200, width: 800, height: 600), screens: screens),
                       CGRect(x: 1440, y: -280, width: 1920, height: 1080))
        // Across both: the one with more of it.
        XCTAssertEqual(WindowTiling.visibleArea(for: CGRect(x: 1300, y: 0, width: 800, height: 600), screens: screens)?.minX, 1440)
        XCTAssertEqual(WindowTiling.visibleArea(for: CGRect(x: 1000, y: 0, width: 800, height: 600), screens: screens)?.minX, 0)
        // On none: the primary.
        XCTAssertEqual(WindowTiling.visibleArea(for: CGRect(x: -5000, y: 0, width: 10, height: 10), screens: screens)?.minX, 0)
        XCTAssertNil(WindowTiling.visibleArea(for: .zero, screens: []))
    }

    // MARK: The way chosen

    private final class FakeSystem: WindowTilingSystem {
        var menu = WindowMenuPress.pressed
        /// Runs while the app's menu is looked through.
        var whileLooking: () -> Void = {}
        var canMoveAndResize = true
        /// How often the window was asked, and what runs while it is.
        var windowAsked = 0
        var whileAsking: () -> Void = {}
        var window: CGRect? = CGRect(x: 100, y: 100, width: 800, height: 600)
        var takesFrame = true
        var pressed: [(WindowHalf, pid_t)] = []
        var framesSet: [CGRect] = []

        func pressMenuItem(for half: WindowHalf, ofProcess pid: pid_t, isTooLate: () -> Bool) -> WindowMenuPress {
            pressed.append((half, pid))
            whileLooking()
            return menu
        }
        func focusedWindowCanMoveAndResize(ofProcess pid: pid_t, isTooLate: () -> Bool) -> Bool {
            windowAsked += 1
            whileAsking()
            return canMoveAndResize
        }
        func focusedWindowFrame(ofProcess pid: pid_t) -> CGRect? { return window }
        func setFocusedWindowFrame(_ frame: CGRect, ofProcess pid: pid_t) -> Bool {
            framesSet.append(frame)
            return takesFrame
        }
    }

    private let screens = [
        ScreenArea(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)),
    ]

    func testTheMenuItemFirstThenTheWindowsFrame() {
        let system = FakeSystem()
        XCTAssertEqual(WindowTiling.run(.left, ofProcess: 42, screens: screens, system: system), .menu)
        XCTAssertEqual(system.pressed.map(\.0), [.left])
        XCTAssertEqual(system.pressed.map(\.1), [42])
        XCTAssertEqual(system.framesSet, [], "the menu item did it")

        system.menu = .notFound
        XCTAssertEqual(WindowTiling.run(.right, ofProcess: 42, screens: screens, system: system), .frame)
        XCTAssertEqual(system.framesSet, [CGRect(x: 720, y: 25, width: 720, height: 875)])
        XCTAssertEqual(system.windowAsked, 0, "only an item that is switched off leaves it to the window")

        system.takesFrame = false
        XCTAssertEqual(WindowTiling.run(.top, ofProcess: 42, screens: screens, system: system),
                       .notPossible("the window did not take the frame"))
        system.window = nil
        XCTAssertEqual(WindowTiling.run(.top, ofProcess: 42, screens: screens, system: system),
                       .notPossible("no window that can move"))
        system.window = CGRect(x: 0, y: 0, width: 10, height: 10)
        XCTAssertEqual(WindowTiling.run(.top, ofProcess: 42, screens: [], system: system), .notPossible("no screen"))
    }

    /// An app that was slow to say that it took the press got the window's frame as well.
    func testAPressTheAppIsSlowToAnswerIsAPress() {
        XCTAssertEqual(WindowMenuPress(answer: .success), .pressed)
        XCTAssertEqual(WindowMenuPress(answer: .cannotComplete), .pressed, "no answer in time: it has the press")
        for answer in [AXError.actionUnsupported, .invalidUIElement, .failure, .notImplemented] {
            XCTAssertEqual(WindowMenuPress(answer: answer), .notFound, "\(answer.rawValue): not pressed")
        }
    }

    /// The app's item for the half is switched off for a window of a fixed size: the window
    /// was moved to the half's corner all the same.
    func testAnItemThatIsSwitchedOffLeavesAWindowOfAFixedSizeWhereItIs() {
        let system = FakeSystem()
        system.menu = .switchedOff
        system.canMoveAndResize = false
        XCTAssertEqual(WindowTiling.run(.left, ofProcess: 42, screens: screens, system: system),
                       .notPossible("the app's menu item is switched off, and the window can't be moved and resized"))
        XCTAssertEqual(system.windowAsked, 1)
        XCTAssertEqual(system.framesSet, [])
    }

    /// An item that is switched off says nothing about a window that can be resized (an app
    /// may say so until its menu was opened once): the half still happens, by the frame, and
    /// the log says why. Not when the window's answer comes too late.
    func testAnItemThatIsSwitchedOffStillSetsAWindowThatCanBeResized() {
        let system = FakeSystem()
        system.menu = .switchedOff
        let way = WindowTiling.run(.right, ofProcess: 42, screens: screens, system: system)
        XCTAssertEqual(way, .frameAsItemIsOff)
        XCTAssertEqual(system.framesSet, [CGRect(x: 720, y: 25, width: 720, height: 875)])
        XCTAssertEqual(WindowTiling.logLine(.right, way),
                       "Move & Resize: windowRightHalf set the window's frame (the app's menu item is switched off)")

        system.framesSet = []
        for answer in [true, false] {
            var isTooLate = false
            system.canMoveAndResize = answer
            system.whileAsking = { isTooLate = true }
            XCTAssertEqual(WindowTiling.run(.right, ofProcess: 42, screens: screens, system: system, isTooLate: { isTooLate }),
                           .notPossible("the app took too long to answer"))
        }
        XCTAssertEqual(system.framesSet, [])
    }

    /// An app that takes long to answer: no window jumps after `timeLimit`, and a half that
    /// waited that long behind another one is not begun.
    func testNothingHappensLongAfterThePress() {
        let system = FakeSystem()
        system.menu = .notFound
        var now: TimeInterval = 100
        var lines: [String] = []
        let tiling = WindowTiling(system: system, frontAppPID: { 42 }, screens: { self.screens }, clock: { now },
                                  log: { lines.append($0) })
        system.whileLooking = { now += WindowTiling.timeLimit + 0.1 }
        tiling.tile(.left)
        tiling.queue.sync {}
        XCTAssertEqual(system.pressed.count, 1)
        XCTAssertEqual(system.framesSet, [], "too late for the frame")

        system.whileLooking = {}
        tiling.queue.suspend()
        tiling.tile(.right)
        now += WindowTiling.timeLimit + 0.1
        tiling.queue.resume()
        tiling.queue.sync {}
        XCTAssertEqual(system.pressed.count, 1, "waited too long: not begun")

        tiling.tile(.right)
        tiling.queue.sync {}
        XCTAssertEqual(system.framesSet.count, 1, "in time")
        XCTAssertEqual(lines, [
            "Move & Resize: windowLeftHalf not possible: the app took too long to answer",
            "Move & Resize: windowRightHalf not possible: the app took too long to answer",
            "Move & Resize: windowRightHalf set the window's frame (the app has no menu item for it)",
        ])
    }

    /// One line per action, with the action's identifier and the way; off the main
    /// thread, on the tiling queue. Scrollio's own windows and no app in front: nothing is
    /// asked of the system.
    func testEachRunSaysWhichWayItWent() {
        let system = FakeSystem()
        var front: pid_t? = 42
        var lines: [String] = []
        let lock = NSLock()
        let tiling = WindowTiling(system: system, frontAppPID: { front }, screens: { self.screens }, log: { line in
            XCTAssertFalse(Thread.isMainThread, "the Accessibility work is off the main thread")
            lock.lock(); lines.append(line); lock.unlock()
        })
        tiling.tile(.left)
        tiling.queue.sync {}
        system.menu = .notFound
        tiling.tile(.bottom)
        tiling.queue.sync {}
        front = getpid()
        tiling.tile(.right)
        front = nil
        tiling.tile(.top)
        tiling.queue.sync {}
        XCTAssertEqual(lines, [
            "Move & Resize: windowLeftHalf pressed the app's menu item",
            "Move & Resize: windowBottomHalf set the window's frame (the app has no menu item for it)",
            "Move & Resize: windowRightHalf not possible: Scrollio is in front",
            "Move & Resize: windowTopHalf not possible: no app in front",
        ])
        XCTAssertEqual(system.pressed.count, 2, "nothing asked for Scrollio itself or for no app")
    }

    /// Under XCTest the executor's seam does nothing, and the shared tiling has no system:
    /// no other app's menu is pressed and no window moves on the Mac the tests run on.
    func testNothingReachesAnotherAppUnderXCTest() {
        XCTAssertTrue(AppRuntime.isRunningXCTest)
        XCTAssertNil(WindowTiling.shared.system)
        // Even called, it reads nothing and runs nothing.
        var asked = false
        let inert = WindowTiling(system: nil, frontAppPID: { asked = true; return 42 }, screens: { asked = true; return [] },
                                 log: { _ in XCTFail("nothing ran") })
        inert.tile(.left)
        inert.queue.sync {}
        XCTAssertFalse(asked)
        // The executor's default runs a half without a crash and without reaching out.
        let executor = ShortcutExecutor()
        executor.macOSMajorVersion = 26
        executor.execute(named: "windowLeftHalf")
    }
}

/// The trackpad's gesture events that Scrollio makes itself (`SyntheticGestureEvent`), read
/// back by value. Nothing here is posted.
final class SyntheticGestureEventTests: XCTestCase {

    /// The values the apps read, seen to work on macOS 26.6 and 27.3: type 29 with field
    /// 110 = 22, which AppKit gives a view as a smart magnify.
    func testSmartZoomIsTheEventOfATrackpadsDoubleTap() throws {
        let event = try XCTUnwrap(SyntheticGestureEvent.smartZoom())
        XCTAssertEqual(event.type.rawValue, 29)
        XCTAssertEqual(event.getIntegerValueField(SyntheticGestureEvent.field(110)), 22)
        XCTAssertEqual(event.flags, [], "the modifier keys held belong to the trigger")
        XCTAssertEqual(event.getIntegerValueField(.eventSourceUserData), ScrollioEventMarker.syntheticCustom,
                       "marked as Scrollio's own")
        XCTAssertEqual(NSEvent(cgEvent: event)?.type, .smartMagnify)
    }

    /// The event's own location says what is zoomed: the point given, else the pointer's.
    func testTheEventIsWhereItWasAskedForElseAtThePointer() throws {
        let point = CGPoint(x: 321, y: 234)
        XCTAssertEqual(try XCTUnwrap(SyntheticGestureEvent.smartZoom(at: point)).location, point)

        let before = try XCTUnwrap(CGEvent(source: nil)).location
        let event = try XCTUnwrap(SyntheticGestureEvent.smartZoom())
        let after = try XCTUnwrap(CGEvent(source: nil)).location
        XCTAssertTrue([before, after].contains(event.location), "\(event.location): the pointer is at \(before)")
    }

    /// Scrollio never hears its own gestures: none of its taps asks for their type.
    func testNoEventTapOfScrollioListensToThem() {
        let masks: [(String, CGEventMask)] = [
            ("motion", MouseInteractionSessionController.motionEventMask),
            ("buttons", ButtonCore.shared.dispatchEventMask),
            ("keys", ButtonCore.shared.keyEventMask),
            ("scroll", ScrollCore.shared.scrollEventMask),
            ("hotkey", ScrollCore.shared.hotkeyEventMask),
            ("left mouse", ScrollCore.shared.mouseLeftEventMask),
            ("Auto Scroll clicks", AutoScrollClickTap.eventMask),
        ]
        for (name, mask) in masks {
            XCTAssertNotEqual(mask, 0, name)
            XCTAssertEqual(mask & (CGEventMask(1) << CGEventMask(SyntheticGestureEvent.eventType)), 0, name)
        }
    }
}

/// The listed action Smart Zoom: its stored name, the one event a press sends (through the
/// executor's `post`, so nothing is posted on the Mac the tests run on), and where it is
/// offered. A press through the buttons is in `ButtonPressKindInputTests`, one through the
/// Shortcut Ring in `ShortcutRingControllerTests`.
final class SmartZoomTests: XCTestCase {

    private let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil)

    // MARK: Stored name

    /// The identifier is stored in the buttons, the gestures, the rings and settings
    /// files: it never changes.
    func testTheStoredNameStays() throws {
        let shortcut = try XCTUnwrap(SystemShortcut.getShortcut(named: "smartZoom"))
        XCTAssertEqual(shortcut.identifier, "smartZoom")
        XCTAssertEqual(shortcut.localizedName, "Smart Zoom")
        XCTAssertEqual(shortcut.executionMode, .trigger, "one press, at the press")

        let binding = ButtonBinding(triggerEvent: trigger, systemShortcutName: "smartZoom")
        let data = try JSONEncoder().encode(binding)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["systemShortcutName"] as? String, "smartZoom")
        XCTAssertEqual(Set(object.keys), ["id", "triggerEvent", "systemShortcutName", "isEnabled", "createdAt"],
                       "stored as any listed action is")
        XCTAssertEqual(try JSONDecoder().decode(ButtonBinding.self, from: data).systemShortcut?.identifier, "smartZoom")
    }

    /// It is no key: no other action equals it, a menu shows no key for it, and no recorded
    /// key is taken for it (its placeholder code is the lowest of all, so the border in
    /// `displayShortcut` had to move down to it).
    func testItIsNoKeyAndNoOtherAction() {
        let equal = SystemShortcut.allShortcuts.values.filter { $0 == SystemShortcut.smartZoom }
        XCTAssertEqual(equal.map(\.identifier), ["smartZoom"])
        XCTAssertEqual(SystemShortcut.smartZoom.keyEquivalent.keyEquivalent, "")
        XCTAssertNil(SystemShortcut.smartZoom.letter)
        XCTAssertLessThan(SystemShortcut.gestureEventCode, SystemShortcut.windowHalfCode)
        // (A key by name: without "keyboard" a code this high is read as a mouse button.)
        for code in SystemShortcut.gestureEventCode...UInt16(0xFFFA) {
            XCTAssertNil(SystemShortcut.displayShortcut(matchingBindingName: "custom::keyboard:\(code):0"), "\(code)")
        }
        // By its own name it is found, as every stored action.
        XCTAssertEqual(SystemShortcut.displayShortcut(matchingBindingName: "smartZoom")?.identifier, "smartZoom")
    }

    /// Its symbol exists and is not that of the retired Zoom In or Zoom Out.
    func testItsSymbol() {
        let symbol = SystemShortcut.smartZoom.symbolName
        XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        let others = SystemShortcut.allShortcuts.values.filter { $0.identifier != "smartZoom" }.map(\.symbolName)
        XCTAssertFalse(others.contains(symbol), "\(symbol) is another action's too")
        XCTAssertNotEqual(symbol, "questionmark.circle")
    }

    // MARK: What a press sends

    /// One event at the press, nothing at the release, and no key.
    func testAPressSendsTheGestureOnce() throws {
        let executor = ShortcutExecutor()
        var events: [CGEvent] = []
        executor.post = { events.append($0) }
        executor.setTestingKeyboardShortcutObserver { _, _, _ in XCTFail("no key is sent") }
        executor.tileWindow = { _ in XCTFail("no window is moved") }

        let action = try XCTUnwrap(executor.resolveAction(named: "smartZoom"))
        XCTAssertEqual(action.executionMode, .trigger)
        XCTAssertNil(executor.execute(action: action, phase: .down).refusal)
        XCTAssertEqual(events.count, 1)
        executor.execute(action: action, phase: .up)
        XCTAssertEqual(events.count, 1, "at the press only")
        let event = try XCTUnwrap(events.first)
        XCTAssertEqual(NSEvent(cgEvent: event)?.type, .smartMagnify)
        XCTAssertEqual(event.flags, [])
        XCTAssertEqual(event.getIntegerValueField(.eventSourceUserData), ScrollioEventMarker.syntheticCustom)
    }

    /// Under a point it was given, and never on a version of macOS that would not take it:
    /// it is offered on every one.
    func testItGoesToThePointItWasGiven() throws {
        let point = CGPoint(x: 700, y: 500)
        for version in [14, 15, 26, 27] {
            let executor = ShortcutExecutor()
            executor.macOSMajorVersion = version
            var events: [CGEvent] = []
            executor.post = { events.append($0) }
            let action = try XCTUnwrap(executor.resolveAction(named: "smartZoom"))
            XCTAssertNil(executor.executeOnePress(action, pointer: point).refusal, "macOS \(version)")
            XCTAssertEqual(events.map(\.location), [point], "macOS \(version)")
        }
    }

    /// The Back and Forward clicks of a place of the ring go to a point the same way, the
    /// press and the release; without one they go where the pointer is.
    func testTheBackAndForwardClicksGoToThePointTheyWereGiven() throws {
        let point = CGPoint(x: 701, y: 503)
        for (name, button) in [("mouseBackClick", Int64(3)), ("mouseForwardClick", 4)] {
            let executor = ShortcutExecutor()
            var events: [CGEvent] = []
            executor.post = { events.append($0) }
            let action = try XCTUnwrap(ShortcutRingPlace(action: name).resolvedAction)
            executor.executeOnePress(action, pointer: point)
            XCTAssertEqual(events.map(\.type), [.otherMouseDown, .otherMouseUp], name)
            XCTAssertEqual(events.map { $0.getIntegerValueField(.mouseEventButtonNumber) }, [button, button], name)
            XCTAssertEqual(events.map(\.location), [point, point], name)

            events = []
            executor.executeOnePress(action)
            let pointer = ShortcutExecutor.cgEventLocation(
                fromCocoa: NSEvent.mouseLocation, primaryScreenHeight: NSScreen.screens.first?.frame.height ?? 0
            )
            XCTAssertEqual(events.map(\.location), [pointer, pointer], name)
        }
    }

    // MARK: Where it is offered

    /// The last action of Navigation in the menus of the buttons, of the gestures and of a
    /// place of the ring, on every macOS; an import keeps it.
    func testItIsOfferedWhereverAListedActionIs() throws {
        let target = ListedActionsMenuTarget()
        for forRingPlace in [false, true] {
            let menu = NSMenu()
            ShortcutManager.buildShortcutMenu(into: menu, target: target, action: #selector(ListedActionsMenuTarget.noop(_:)),
                                              forRingPlace: forRingPlace)
            let navigation = try XCTUnwrap(menu.items.first { $0.title == "Navigation" }?.submenu)
            XCTAssertEqual(navigation.items.last?.title, "Smart Zoom")
            XCTAssertEqual((navigation.items.last?.representedObject as? SystemShortcut.Shortcut)?.identifier, "smartZoom")
            ShortcutManager.addSymbols(to: menu)
            XCTAssertNotNil(navigation.items.last?.image)
        }
        let gestures = MouseGestureSettingsControls.actionCategories(showLogiActions: false)
        XCTAssertEqual(gestures.first { $0.category == "categoryNavigation" }?.shortcuts.last?.identifier, "smartZoom")
        for version in [14, 15, 26, 27] {
            let navigation = SystemShortcut.categories(onMacOS: version).first { $0.category == "categoryNavigation" }
            XCTAssertEqual(navigation?.shortcuts.last?.identifier, "smartZoom", "macOS \(version)")
        }

        XCTAssertTrue(StoredAction.isKnown(ButtonBinding(triggerEvent: trigger, systemShortcutName: "smartZoom")))
        XCTAssertTrue(StoredAction.isKnown(gestureAction: "smartZoom"))
        XCTAssertTrue(ShortcutRingPlace(action: "smartZoom").runs)
        XCTAssertTrue(ShortcutRingPlace(action: "smartZoom").isAimedAtThePointer)
        for click in ["mouseBackClick", "mouseForwardClick"] {
            XCTAssertTrue(ShortcutRingPlace(action: click).isAimedAtThePointer, click)
        }
        for other in ["copy", "windowLeftHalf", "mediaPlayPause", "navigateBack", "navigateForward", "custom::40:1179648", ""] {
            XCTAssertFalse(ShortcutRingPlace(action: other).isAimedAtThePointer, other)
        }
    }
}
