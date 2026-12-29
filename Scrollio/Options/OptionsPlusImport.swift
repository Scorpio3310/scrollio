//
//  OptionsPlusImport.swift
//  Scrollio
//
//  The settings of Logi Options+ in Scrollio's own terms (General › Settings from Logi
//  Options+). Pure: what comes in is an `OptionsPlusDocument`, what goes out are names and
//  values of a settings file (`SettingsFile`), so a value from Options+ passes the same
//  checks, is shown in the same sheet and is stored in the same way as one from a file.
//
//  1. `OptionsPlusCard` says what one card means: the action a button or a direction of a
//     gesture gets, or that it has none here.
//  2. `OptionsPlusTranslation.make` goes through the profiles of one mouse: its buttons, the
//     gestures, the thumb wheel, the pointer speed, SmartShift, and per app what differs.
//  3. `OptionsPlusTranslation.merged` puts that into the settings this Mac has. It adds and
//     replaces, it never removes: a button Options+ says nothing about stays, and so does
//     everything else of an app or a group that is touched, also what a newer version of
//     Scrollio stored there.
//
//  What the Actions Ring holds is another store of Options+'s and belongs to no mouse:
//  `OptionsPlusRings.swift` translates it, and what comes of it is merged here with the rest.
//
//  What the mouse does by itself is not brought over (a middle click, the plain buttons 4 and
//  5, a thumb wheel that scrolls, SmartShift as it was set at the factory): it does that
//  without Scrollio. What Options+ does by itself is nobody's choice either, but it ends with
//  Options+: Back and Forward (a swipe only Options+ sends), the gestures of the gesture
//  button, the Actions Ring on its button (`OptionsPlusCard.isFactory`). So it comes over to a
//  button that has no action here, and never takes the place of one; nor do the gestures
//  Options+ comes with take the place of gestures that were set up here (`Translator`).
//
//  What was chosen and has no counterpart is named (`leftOut`), and the sheet lists it.
//  No script is run by Scrollio itself: a file to open is opened as Finder opens it, as
//  Options+ does it. That runs a .command file, and an address can run a shortcut
//  ("shortcuts://…"): the sheet says so before the import.
//

import Cocoa

// MARK: - One card

/// What a card of Options+ becomes.
enum OptionsPlusAction: Equatable {
    /// What the mouse does by itself, without any app.
    case nothingSet
    /// A listed action, or a recorded shortcut with its name.
    case action(String, ShortcutLabel?)
    /// An app, a file or a web address to open.
    case open(OpenTargetPayload)
    case gestures(Gestures)
    case doNothing
    /// No counterpart in Scrollio: what Options+ calls it.
    case leftOut(String)

    /// The gestures of a button: an action for each direction and the click.
    struct Gestures: Equatable {
        var actions: GestureActions
        /// The directions whose action has no counterpart (they have none in `actions`).
        var leftOut: [LeftOut]

        struct LeftOut: Equatable {
            let slot: MouseGestureSettingsControls.Slot
            let name: String
        }
    }

    /// Something of it is imported.
    var comesOver: Bool {
        switch self {
        case .action, .open, .gestures: return true
        case .nothingSet, .doNothing, .leftOut: return false
        }
    }
}

/// Reads one card. A card says what it does in its "macro" (a type and one enum); its "id"
/// counts only where it has none, or names a preset Scrollio has under a name too.
enum OptionsPlusCard {

    typealias JSON = [String: Any]

    // MARK: Buttons

    /// What the card does on the button with this control id.
    static func action(of card: JSON, on control: Int) -> OptionsPlusAction {
        let id = card["id"] as? String ?? ""
        if isOwnDefault(id: id, card: card, on: control) { return .nothingSet }
        return action(of: card, id: id)
    }

    /// The gestures of the gesture button as Options+ comes with them: Mission Control up and
    /// on a click, App Exposé down, the desktops to the sides.
    static let factoryGestures: GestureActions = {
        var actions = GestureActions.default
        if case .action(let name, let label)? = system("APP_EXPOSE") { actions.down = GestureAction(action: name, label: label) }
        return actions
    }()

    /// What Options+ itself gives a button nobody set, and no mouse does without it: Back and
    /// Forward on their own buttons (it sends a swipe), its gestures on the gesture button,
    /// the Actions Ring on the button MX Master 4 has for it.
    static func isFactory(_ action: OptionsPlusAction, on control: Int) -> Bool {
        switch (control, action) {
        case (83, .action(let name, _)): return name == SystemShortcut.navigateBack.identifier
        case (86, .action(let name, _)): return name == SystemShortcut.navigateForward.identifier
        case (195, .gestures(let set)): return set.actions == factoryGestures
        case (416, .action(let name, _)): return name == SystemShortcut.shortcutRing.identifier
        default: return false
        }
    }

    /// What every button does by itself: middle, back and forward as the plain buttons they
    /// are, the mode shift button behind the wheel, the pointer speed button, the precision
    /// button of a trackball, and the wheel tilted to a side.
    private static func isOwnDefault(id: String, card: JSON, on control: Int) -> Bool {
        let macro = card["macro"] as? JSON ?? [:]
        let mouse = part("mouse", of: macro)
        let button = mouse["action"] as? String == "BUTTON" ? integer(mouse["hidUsage"]) : 0
        switch control {
        case 82: return button == 3 || isPlainMiddleClick(macro) || (macro.isEmpty && id.hasSuffix("middle_button"))
        case 83: return button == 4
        case 86: return button == 5
        case 91, 93: return ["SCROLL_LEFT", "SCROLL_RIGHT"].contains(part("system", of: macro)["action"] as? String)
        case 196: return id.hasSuffix("mode_shift")
        case 237: return id.hasSuffix("toggle_precision_mode")
        case 253: return id.hasSuffix("change_pointer_speed")
        default: return false
        }
    }

    private static func isPlainMiddleClick(_ macro: JSON) -> Bool {
        guard macro["type"] as? String == "ADVANCED_CLICK" else { return false }
        let click = part("advancedclick", of: macro)
        return click["clickType"] as? String == "MIDDLE_CLICK" && modifiers(ofClick: click) == 0
    }

    /// What the card does wherever it stands.
    private static func action(of card: JSON, id: String) -> OptionsPlusAction {
        if card["attribute"] as? String == "ONE_OF" { return gestures(of: card) }
        if id.hasSuffix("mode_shift") { return .action(SystemShortcut.logiSmartShiftToggle.identifier, nil) }
        if id.hasSuffix("change_pointer_speed") { return .action(SystemShortcut.logiPointerSpeedCycle.identifier, nil) }
        if id.hasSuffix("toggle_precision_mode") { return .action(SystemShortcut.precisePointer.identifier, nil) }
        // (The two cards of App Navigation that go to the next app hold no macro.)
        if id.hasSuffix("an_left_application") { return .action(SystemShortcut.switchAppReverse.identifier, nil) }
        if id.hasSuffix("an_right_application") { return .action(SystemShortcut.switchApp.identifier, nil) }
        if let shortcut = presets.first(where: { id.hasSuffix($0.ending) })?.shortcut { return .action(shortcut.identifier, nil) }

        return action(ofMacro: card["macro"] as? JSON ?? [:], named: card["name"] as? String) ?? .leftOut(name(of: card))
    }

    /// Nil: nothing Scrollio has.
    private static func action(ofMacro macro: JSON, named name: String?) -> OptionsPlusAction? {
        func value(_ name: String, of partName: String) -> String? {
            return part(partName, of: macro)[name] as? String
        }
        switch macro["type"] as? String {
        case "KEYSTROKE":
            return keystroke(part("keystroke", of: macro))
        case "MOUSE":
            return mouse(part("mouse", of: macro))
        case "ADVANCED_CLICK":
            return click(part("advancedclick", of: macro))
        case "MEDIA":
            return value("usage", of: "media").flatMap { mediaActions[$0] }.map { .action($0.identifier, nil) }
        case "AUDIO":
            return value("action", of: "audio") == "MUTE_SPEAKERS" ? .action(SystemShortcut.volumeMute.identifier, nil) : nil
        case "QUICK_LAUNCH":
            // (Calculator is the first value of its enum, and so the one a missing name means.)
            return system(value("action", of: "quickLaunch") ?? "CALCULATOR")
        case "SYSTEM":
            return value("action", of: "system").flatMap(system)
        case "SCREEN_CAPTURE":
            return screenCapture(part("screenCapture", of: macro))
        case "OPEN_FILE_FOLDER":
            return file(value("path", of: "openFileFolder")).map(OptionsPlusAction.open)
        case "OPEN_WEB_PAGE":
            guard case .address(let url) = OpenTargetPayload.reading(typedAddress: value("url", of: "openWebPage") ?? "") else { return nil }
            return .open(.address(url))
        case "DO_NOTHING":
            // (Two cards for Siri say so as well: those are left out by their name.)
            return name == "ASSIGNMENT_NAME_DONOTHING" ? .doNothing : nil
        default:
            return nil
        }
    }

    // MARK: Tables

    /// Presets that send a shortcut Scrollio lists: by name they also follow the keyboard
    /// layout, and their row says what they do.
    private static let presets: [(ending: String, shortcut: SystemShortcut.Shortcut)] = [
        ("_osx_cut", SystemShortcut.cut), ("_osx_copy", SystemShortcut.copy), ("_osx_paste", SystemShortcut.paste),
        ("_osx_undo", SystemShortcut.undo), ("_osx_redo", SystemShortcut.redo), ("_osx_search", SystemShortcut.spotlight),
        ("_osx_emojis_menu", SystemShortcut.characterViewer), ("_osx_close_tab", SystemShortcut.closeWindow),
    ]

    private static let mediaActions: [String: SystemShortcut.Shortcut] = [
        "VOLUME_UP": SystemShortcut.volumeUp, "VOLUME_DOWN": SystemShortcut.volumeDown, "MUTE": SystemShortcut.volumeMute,
        "PLAY_PAUSE": SystemShortcut.mediaPlayPause, "NEXT_TRACK": SystemShortcut.mediaNextTrack,
        "PREVIOUS_TRACK": SystemShortcut.mediaPreviousTrack,
    ]

    /// The names of "system" and "quickLaunch", which share some. `appExpose` is what
    /// Scrollio stores for Launchpad (Apps); App Exposé itself is a key of macOS (`system(_:)`).
    private static let systemActions: [String: String] = [
        "MISSION_CONTROL": SystemShortcut.missionControl.identifier, "LAUNCHPAD": SystemShortcut.appExpose.identifier,
        "SHOW_DESKTOP": SystemShortcut.showDesktop.identifier,
        "SWITCH_BETWEEN_DESKTOPS_LEFT": SystemShortcut.moveSpaceLeft.identifier,
        "SWITCH_BETWEEN_DESKTOPS_RIGHT": SystemShortcut.moveSpaceRight.identifier,
        "SWITCH_APPS": SystemShortcut.switchApp.identifier, "SHIFT_SWITCH_APPS": SystemShortcut.switchAppReverse.identifier,
        "CLOSE": SystemShortcut.closeWindow.identifier, "MINIMIZE": SystemShortcut.minimizeWindow.identifier,
        "MAXIMIZE": SystemShortcut.windowFill.identifier, "FULLSCREEN": SystemShortcut.toggleFullScreen.identifier,
        "COPY": SystemShortcut.copy.identifier, "PASTE": SystemShortcut.paste.identifier,
        "UNDO": SystemShortcut.undo.identifier, "REDO": SystemShortcut.redo.identifier,
        "LOCK": SystemShortcut.lockScreen.identifier, "ENABLE_DICTATION": SystemShortcut.dictation.identifier,
        "DO_NOT_DISTURB": SystemShortcut.doNotDisturb.identifier,
        "BRIGHTNESS_UP": SystemShortcut.brightnessUp.identifier, "BRIGHTNESS_DOWN": SystemShortcut.brightnessDown.identifier,
        "SHOW_RADIAL_MENU": SystemShortcut.shortcutRing.identifier, "SMART_ZOOM": SystemShortcut.smartZoom.identifier,
    ]

    private static func system(_ name: String) -> OptionsPlusAction? {
        if let identifier = systemActions[name] { return .action(identifier, nil) }
        switch name {
        // Two things macOS does at a key, as recorded shortcuts: ⌃↓ and ⌃⌘D. (Their labels
        // are names a user could have typed, stored as such.)
        case "APP_EXPOSE":
            return .action(
                ButtonBinding.normalizedCustomBindingName(code: KeyCode.arrowDown, modifiers: flags([.maskControl, .maskSecondaryFn])),
                ShortcutLabel(name: NSLocalizedString("general-options-plus-name-app-expose", comment: ""), icon: .symbol("macwindow.on.rectangle"))
            )
        case "LOOK_UP":
            return .action(
                ButtonBinding.normalizedCustomBindingName(code: 2, modifiers: flags([.maskControl, .maskCommand])),
                ShortcutLabel(name: NSLocalizedString("general-options-plus-name-look-up", comment: ""), icon: .symbol("text.magnifyingglass"))
            )
        case "CALCULATOR":
            return .open(OpenTargetPayload(
                path: "/System/Applications/Calculator.app", bundleID: "com.apple.calculator", arguments: "", kind: .application
            ))
        case "SYSTEM_PREFERENCES":
            return .open(OpenTargetPayload(
                path: "/System/Applications/System Settings.app", bundleID: "com.apple.systempreferences", arguments: "", kind: .application
            ))
        default:
            return nil
        }
    }

    // MARK: Clicks and keys

    /// Back and Forward, and a button by its number (1 left, 2 right, 3 middle, 4 back,
    /// 5 forward).
    private static func mouse(_ mouse: JSON) -> OptionsPlusAction? {
        switch mouse["action"] as? String {
        case "OSX_GESTURE_BACK": return .action(SystemShortcut.navigateBack.identifier, nil)
        case "OSX_GESTURE_FORWARD": return .action(SystemShortcut.navigateForward.identifier, nil)
        case "BUTTON":
            let buttons = [
                SystemShortcut.mouseLeftClick, SystemShortcut.mouseRightClick, SystemShortcut.mouseMiddleClick,
                SystemShortcut.mouseBackClick, SystemShortcut.mouseForwardClick,
            ]
            let index = integer(mouse["hidUsage"]) - 1
            return buttons.indices.contains(index) ? .action(buttons[index].identifier, nil) : nil
        default: return nil
        }
    }

    /// USB's number of a key → the key code of macOS: both name a place on the keyboard, not
    /// what it types.
    static let keyCodes: [Int: UInt16] = [
        // A to Z
        4: 0, 5: 11, 6: 8, 7: 2, 8: 14, 9: 3, 10: 5, 11: 4, 12: 34, 13: 38, 14: 40, 15: 37, 16: 46, 17: 45, 18: 31,
        19: 35, 20: 12, 21: 15, 22: 1, 23: 17, 24: 32, 25: 9, 26: 13, 27: 7, 28: 16, 29: 6,
        // 1 to 9, 0
        30: 18, 31: 19, 32: 20, 33: 21, 34: 23, 35: 22, 36: 26, 37: 28, 38: 25, 39: 29,
        // Return, Escape, Delete, Tab, Space
        40: 36, 41: 53, 42: 51, 43: 48, 44: 49,
        // - = [ ] \ (and the same key of other layouts) ; ' ` , . /
        45: 27, 46: 24, 47: 33, 48: 30, 49: 42, 50: 42, 51: 41, 52: 39, 53: 50, 54: 43, 55: 47, 56: 44,
        // F1 to F12, F13 to F20
        58: 122, 59: 120, 60: 99, 61: 118, 62: 96, 63: 97, 64: 98, 65: 100, 66: 101, 67: 109, 68: 103, 69: 111,
        104: 105, 105: 107, 106: 113, 107: 106, 108: 64, 109: 79, 110: 80, 111: 90,
        // Help, Home, Page Up, Forward Delete, End, Page Down, → ← ↓ ↑
        73: 114, 74: 115, 75: 116, 76: 117, 77: 119, 78: 121, 79: 124, 80: 123, 81: 125, 82: 126,
        // The keypad: Clear, / * - + Enter, 1 to 9, 0, . and =
        83: 71, 84: 75, 85: 67, 86: 78, 87: 69, 88: 76, 89: 83, 90: 84, 91: 85, 92: 86, 93: 87, 94: 88, 95: 89, 96: 91, 97: 92,
        98: 82, 99: 65, 103: 81,
        // The extra key of ISO keyboards
        100: 10,
    ]

    /// Options+'s names for the keys that type a character ("virtualKeyId") → the character
    /// on a US keyboard. (Every other key is the same key on every layout.)
    private static let virtualKeys: [String: String] = {
        var characters: [String: String] = [
            "VK_MINUS": "-", "VK_EQUAL": "=", "VK_LEFT_BRACKET": "[", "VK_RIGHT_BRACKET": "]", "VK_BACKSLASH": "\\",
            "VK_SEMICOLON": ";", "VK_QUOTE": "'", "VK_GRAVE": "`", "VK_COMMA": ",", "VK_PERIOD": ".", "VK_SLASH": "/",
        ]
        for character in "abcdefghijklmnopqrstuvwxyz0123456789" { characters["VK_\(character.uppercased())"] = String(character) }
        return characters
    }()

    /// The key a card presses on `layout`. A card names its key twice: `code` is the place of
    /// the key (for a recorded card of the one that was pressed, for a preset of its US key),
    /// `virtualKey` what it types, by its US name: a Z recorded on a German keyboard is the
    /// place of the US Y and "VK_Z". Options+ goes by the second and presses the key that
    /// types it on the layout in use; a card without it (older ones) is pressed by its place.
    /// Going by the place alone, the preset ⌘R was ⌘P on Dvorak, and "Z" a Y on German.
    ///
    /// Where the place gives this name on the layout in use, the card was recorded on it, and
    /// the place is the key that was pressed. (The name is wrong for some of these: Options+
    /// calls the M of a French keyboard "VK_COMMA".)
    static func key(_ code: UInt16, virtualKey: String?, modifiers: UInt64, on layout: KeyboardLayoutLayers) -> UInt16 {
        let us = KeyboardLayoutLayers.us.plain
        guard let character = virtualKey.flatMap({ virtualKeys[$0] }),
              let named = KeyboardLayoutLayers.key(typing: character, in: us) else { return code }
        let place = us[code].flatMap { KeyboardLayoutLayers.key(typing: $0, in: layout.plain) } ?? code
        if place == named { return code }
        let withCommand = modifiers & CGEventFlags.maskCommand.rawValue != 0
        return (withCommand ? KeyboardLayoutLayers.key(typing: character, in: layout.command) : nil)
            ?? KeyboardLayoutLayers.key(typing: character, in: layout.plain) ?? named
    }

    /// Keys macOS reports with Fn held; a recorded shortcut stores it for them.
    static let keysWithFn: Set<UInt16> = KeyCode.functionKeys.union(KeyCode.arrowKeys).union([115, 116, 117, 119, 121])

    private static func keystroke(_ keystroke: JSON) -> OptionsPlusAction? {
        var held: Set<Int> = []
        for modifier in keystroke["modifiers"] as? [Any] ?? [] {
            // 224 to 227 are the left ⌃ ⇧ ⌥ ⌘, 228 to 231 the right ones.
            guard let usage = SettingsFile.integer(modifier), (224...231).contains(usage) else { return nil }
            held.insert((usage - 224) % 4)
        }
        let key = integer(keystroke["code"])
        guard key != 0 else {
            let modifiers = [
                SystemShortcut.modifierControl, SystemShortcut.modifierShift, SystemShortcut.modifierOption, SystemShortcut.modifierCommand,
            ]
            guard held.count == 1, let one = held.first else { return nil }
            return .action(modifiers[one].identifier, nil)
        }
        guard let place = keyCodes[key] else { return nil }
        let masks: [CGEventFlags] = [.maskControl, .maskShift, .maskAlternate, .maskCommand]
        var modifiers = held.reduce(UInt64(0)) { $0 | masks[$1].rawValue }
        let code = self.key(
            place, virtualKey: keystroke["virtualKeyId"] as? String, modifiers: modifiers, on: ShortcutRingSuggestions.layout()
        )
        if keysWithFn.contains(code) { modifiers |= CGEventFlags.maskSecondaryFn.rawValue }
        return .action(ButtonBinding.normalizedCustomBindingName(code: code, modifiers: modifiers), nil)
    }

    private static func modifiers(ofClick click: JSON) -> UInt64 {
        let masks: [(name: String, mask: CGEventFlags)] = [
            ("isShiftEnabled", .maskShift), ("isCtrlEnabled", .maskControl), ("isAltEnabled", .maskAlternate), ("isWinEnabled", .maskCommand),
        ]
        return flags(masks.filter { SettingsFile.bool(click[$0.name]) == true }.map(\.mask))
    }

    private static func click(_ click: JSON) -> OptionsPlusAction? {
        let buttons: [String: (number: UInt16, shortcut: SystemShortcut.Shortcut)] = [
            "SINGLE_CLICK": (0, SystemShortcut.mouseLeftClick), "RIGHT_CLICK": (1, SystemShortcut.mouseRightClick),
            "MIDDLE_CLICK": (2, SystemShortcut.mouseMiddleClick),
        ]
        guard let button = buttons[click["clickType"] as? String ?? "SINGLE_CLICK"] else { return nil }
        let modifiers = modifiers(ofClick: click)
        guard modifiers != 0 else { return .action(button.shortcut.identifier, nil) }
        return .action(ButtonBinding.normalizedCustomBindingName(type: .mouse, code: button.number, modifiers: modifiers), nil)
    }

    private static func screenCapture(_ capture: JSON) -> OptionsPlusAction? {
        let areas: [String: (file: SystemShortcut.Shortcut, key: UInt16)] = [
            "CAPTURE_SCREEN": (SystemShortcut.screenshot, 20), "CAPTURE_REGION": (SystemShortcut.screenshotSelection, 21),
        ]
        guard let area = (capture["areatocapture"] as? String).flatMap({ areas[$0] }) else { return nil }
        guard capture["destinationfolder"] as? String == "CAPTURE_CLIPBOARD" else { return .action(area.file.identifier, nil) }
        // ⌃⇧⌘3 and ⌃⇧⌘4 are macOS's own for the clipboard.
        let modifiers = flags([.maskControl, .maskShift, .maskCommand])
        return .action(ButtonBinding.normalizedCustomBindingName(code: area.key, modifiers: modifiers), nil)
    }

    /// An app, or a file or folder that is opened with its app; never a script to run.
    static func file(_ path: String?) -> OpenTargetPayload? {
        guard var path, path.hasPrefix("/"), StoredPathLinks.canBeAPath(path) else { return nil }
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return OpenTargetPayload(path: path, bundleID: nil, arguments: "", kind: path.hasSuffix(".app") ? .application : .file)
    }

    // MARK: Gestures

    /// The set a gesture button uses, of the several its card holds.
    static func gestureSet(of card: JSON) -> (key: String, card: JSON) {
        let selected = card["selectedNestedCard"] as? String ?? "window_navigation"
        let set = (card["nestedCards"] as? JSON)?[selected] as? JSON
        return (selected, set ?? ["id": selected])
    }

    /// The actions of that set. Pan is Drag to Scroll; a set that zooms and turns has no
    /// counterpart.
    private static func gestures(of card: JSON) -> OptionsPlusAction {
        let (selected, set) = gestureSet(of: card)
        guard selected != "pan" else { return .action(SystemShortcut.scrollDrag.identifier, nil) }
        guard selected != "zoom_rotate", let cards = set["nestedCards"] as? JSON else { return .leftOut(name(of: set)) }
        var actions = GestureActions(up: .none, down: .none, left: .none, right: .none, click: .none)
        var leftOut: [OptionsPlusAction.Gestures.LeftOut] = []
        for slot in MouseGestureSettingsControls.Slot.allCases {
            guard let card = cards[slot.name] as? JSON else { continue }
            switch action(of: card, id: card["id"] as? String ?? "") {
            // A modifier key means something only while it is held.
            case .action(let name, let label) where !name.hasPrefix("modifier"):
                actions[keyPath: slot.path] = GestureAction(action: name, label: label)
            case .doNothing, .nothingSet:
                break
            case .action, .open, .gestures, .leftOut:
                leftOut.append(.init(slot: slot, name: name(of: card)))
            }
        }
        return .gestures(.init(actions: actions, leftOut: leftOut))
    }

    // MARK: The thumb wheel

    enum ThumbWheel: Equatable {
        case function(ThumbWheelFunction)
        case leftOut(String)
    }

    static func thumbWheel(_ card: JSON) -> ThumbWheel {
        let id = card["id"] as? String ?? ""
        let byID: [(ending: String, function: ThumbWheelFunction)] = [
            ("horizontal_scroll", .scroll), ("osx_zoom", .zoom), ("tab_navigation", .tabs), ("switch_desktops", .desktops),
            ("forward_back", .backForward), ("swipe_pages", .backForward), ("volume_control", .volume),
        ]
        if let known = byID.first(where: { id.hasSuffix($0.ending) }) { return .function(known.function) }
        let byKind: [String: ThumbWheelFunction] = [
            "CUSTOM_HORIZONTAL_SCROLL": .scroll, "CUSTOM_ZOOM_IN_OUT": .zoom, "CUSTOM_SWITCH_DESKTOPS": .desktops,
            "CUSTOM_SWIPE_PAGES": .backForward, "CUSTOM_VOLUME_CONTROL": .volume,
        ]
        if let kind = part("gestureInfo", of: card)["implementation"] as? String, let function = byKind[kind] { return .function(function) }
        return .leftOut(name(of: card))
    }

    // MARK: Names

    /// What Options+ calls the card, for the list of what does not come over: the words of
    /// its own name for it ("ASSIGNMENT_NAME_BRIGHTNESS_UP": "Brightness Up"). A name, so it
    /// is not translated.
    static func name(of card: JSON) -> String {
        if card["attribute"] as? String == "MACRO_REF" {
            return NSLocalizedString("general-options-plus-left-out-smart-action", comment: "")
        }
        let name = card["name"] as? String ?? ""
        let prefix = "ASSIGNMENT_NAME_"
        guard name.hasPrefix(prefix) else {
            return name.isEmpty ? words(of: card["id"] as? String ?? "?") : String(name.prefix(60))
        }
        let own = String(name.dropFirst(prefix.count))
        let plain = ["DONOTHING": "DO_NOTHING", "ZOOM_ROTATE": "ZOOM_AND_ROTATE", "BRIGHTNESS_UP_DOWN": "BRIGHTNESS",
                     "NEXT_PREVIOUS_TRACK": "NEXT_AND_PREVIOUS_TRACK", "APP_COMMON_KEYSTROKE": "KEYBOARD_SHORTCUTS",
                     "SHOW_RADIAL_MENU": "ACTIONS_RING"]
        return words(of: plain[own] ?? own)
    }

    /// "ZOOM_AND_ROTATE", "zoom_rotate": "Zoom and Rotate", "Zoom Rotate".
    private static func words(of identifier: String) -> String {
        let small: Set<String> = ["and", "or", "of", "to", "in", "the"]
        let words = identifier.lowercased().split(separator: "_").enumerated().map { index, word in
            index > 0 && small.contains(String(word)) ? String(word) : word.prefix(1).uppercased() + word.dropFirst()
        }
        return String(words.joined(separator: " ").prefix(60))
    }

    // MARK: JSON

    /// A part of a macro or card, under its name or the name's older spelling
    /// ("quickLaunch", "quick_launch").
    private static func part(_ name: String, of object: JSON) -> JSON {
        if let part = object[name] as? JSON { return part }
        let older = name.reduce(into: "") { $0 += $1.isUppercase ? "_" + $1.lowercased() : String($1) }
        return object[older] as? JSON ?? [:]
    }

    /// A whole number; 0 for a missing one, as Options+ means it, and for anything else.
    private static func integer(_ value: Any?) -> Int {
        return SettingsFile.integer(value) ?? 0
    }

    private static func flags(_ flags: [CGEventFlags]) -> UInt64 {
        return flags.reduce(0) { $0 | $1.rawValue }
    }
}

// MARK: - The settings of one mouse

struct OptionsPlusTranslation {

    /// Names and values of a settings file: only what comes over.
    private(set) var settings: [String: Any] = [:]
    /// What does not, one line each, for the sheet.
    private(set) var leftOut: [String] = []

    /// What the translation asks this Mac. A test gives its own.
    struct World {
        /// The code Scrollio stores the button with this control id under.
        var code: (Int) -> UInt16?
        /// There is an app at this path.
        var appExists: (String) -> Bool
        /// This version runs the action of a binding, or of a gesture.
        var isKnown: (ButtonBinding) -> Bool
        var isKnownGesture: (String) -> Bool
        /// Scrollio's SmartShift sensitivity for a percent of Options+'s.
        var sensitivity: (Int) -> Int?
        /// What Buttons calls a button.
        var triggerName: (RecordedEvent) -> String
        /// For the rings: the listed action that sends a recorded key combination on this Mac now.
        var listed: (String) -> SystemShortcut.Shortcut? = OptionsPlusRings.listedAction(sending:)
        /// For the rings: what a place opens is on this Mac, as far as that may be looked at.
        var targetExists: (OpenTargetPayload) -> Bool = { !$0.kind.isFile || !OptionsPlusApplicationFinder.isKnownToBeMissing($0.path) }
        /// The settings this Mac has.
        var here = SettingsFile.Contents()

        static let live = World(
            code: LogiCenter.code(ofControl:),
            // Only looked at where macOS asks nobody; anywhere else an app counts as there.
            appExists: { !ApplicationIdentity.mayRead($0) || ApplicationLocation.isAtStoredPath($0) },
            isKnown: StoredAction.isKnown,
            isKnownGesture: StoredAction.isKnown(gestureAction:),
            sensitivity: LogiWheelSettings.sensitivity(ofOptionsPlusPercent:),
            triggerName: { ButtonTriggerNaming.title(for: $0) }
        )
    }

    /// What of `count` Options+ does by itself, and nobody chose.
    private var factoryCount = 0

    /// Neither anything to import nor anything to say.
    var isEmpty: Bool {
        return settings.isEmpty && leftOut.isEmpty
    }

    /// How much comes over: each button, value and app counts.
    var count: Int {
        return settings.values.reduce(0) { $0 + (($1 as? [Any])?.count ?? 1) }
    }

    /// The same without what Options+ does by itself: what somebody set.
    var chosenCount: Int {
        return count - factoryCount
    }

    /// The settings `mouse` has in `document`, translated.
    static func make(_ document: OptionsPlusDocument, mouse: OptionsPlusDocument.Mouse, world: World) -> OptionsPlusTranslation {
        var translation = OptionsPlusTranslation()
        let profiles = document.profiles(of: mouse)
        guard let general = profiles.first, general.isGeneral else { return translation }
        var translator = Translator(world: world)
        translator.takeGeneral(general, model: mouse.model)
        for profile in profiles.dropFirst() {
            translator.takeApplication(profile)
        }
        translation.settings = translator.settings
        translation.leftOut = translator.leftOut
        translation.factoryCount = translator.factoryCount
        // The Shortcut Ring opens, and nobody knows what the one in Options+ held.
        if translator.opensTheRing, !document.rings.hasRingForEveryApp {
            translation.leftOut.append(translator.text("general-options-plus-left-out-ring"))
        }
        // It opens with what Scrollio starts with: nothing was forgotten.
        if translator.opensTheRing, document.rings.ringForEveryAppIsAsInstalled {
            translation.leftOut.append(translator.text("general-options-plus-left-out-ring-stock"))
        }
        return translation
    }

    /// `settings` as the bytes of a settings file, for `SettingsFile.read`.
    static func file(_ settings: [String: Any]) -> Data {
        let root: [String: Any] = [
            SettingsFile.Field.format: SettingsFile.formatName, SettingsFile.Field.formatVersion: SettingsFile.formatVersion,
            SettingsFile.Field.settings: settings,
        ]
        guard JSONSerialization.isValidJSONObject(root) else { return Data() }
        return (try? JSONSerialization.data(withJSONObject: root)) ?? Data()
    }
}

/// Goes through the profiles of one mouse, the one for every app first.
private struct Translator {

    typealias JSON = [String: Any]
    typealias Gestures = OptionsPlusAction.Gestures

    let world: OptionsPlusTranslation.World
    var settings: JSON = [:]
    var leftOut: [String] = []
    /// A button opens the Shortcut Ring. (What is in it comes from elsewhere, `OptionsPlusRings`.)
    var opensTheRing = false
    /// How much of `settings` Options+ does by itself.
    var factoryCount = 0

    /// What every button does in every app, by control id: in Options+, and as far as it
    /// comes over.
    private var inOptionsPlus: [Int: OptionsPlusAction] = [:]
    private var general: [Int: OptionsPlusAction] = [:]
    /// The general gestures after the import, once a button runs them.
    private var sharedGestures: GestureActions?
    private var generalThumbWheel: OptionsPlusCard.ThumbWheel?

    init(world: OptionsPlusTranslation.World) {
        self.world = world
    }

    func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    // MARK: Every app

    mutating func takeGeneral(_ profile: OptionsPlusDocument.Profile, model: String) {
        inOptionsPlus = actions(of: profile)
        general = inOptionsPlus
        // Gestures that were set up here give way to a set somebody chose, not to the one
        // Options+ comes with: the gesture button then runs the ones that are here.
        let here = world.here.gesture ?? .default
        let staysAsItIs = wereSetUp(here)
        for (control, action) in inOptionsPlus where OptionsPlusCard.isFactory(action, on: control) {
            if hasAction(control, besides: action, among: world.here.bindings) {
                general[control] = .nothingSet
            } else if staysAsItIs, case .gestures = action {
                general[control] = .gestures(.init(actions: here.actions, leftOut: []))
            }
        }
        var bindings: [JSON] = []
        // The first gesture button's set is the one of Gestures; a button with another one gets
        // it as its own (`binding`). Where that first set does not come over, the ones that are
        // here stay the shared ones.
        var directions: [String] = []
        var first: Gestures?
        for control in gestureOrder(inOptionsPlus) {
            guard case .gestures(let set)? = inOptionsPlus[control] else { continue }
            if first == nil {
                first = set
                let isFactory = set.actions == OptionsPlusCard.factoryGestures
                if general[control] == .nothingSet || (isFactory && staysAsItIs) {
                    sharedGestures = here.actions
                } else {
                    sharedGestures = set.actions
                    settings[OptionItem.Gesture.Settings] = object(set.actions)
                    directions = set.leftOut.map { line(ofDirection: $0) }
                    factoryCount += isFactory ? 1 : 0
                }
            } else if set != first, let trigger = trigger(control) {
                directions += set.leftOut.map { line(ofDirection: $0, with: world.triggerName(trigger)) }
            }
        }
        for (control, action) in general.sorted(by: { $0.key < $1.key }) {
            guard let trigger = trigger(control) else { continue }
            if let binding = binding(action, on: trigger, sharing: sharedGestures) {
                bindings.append(binding)
                factoryCount += inOptionsPlus[control].map { OptionsPlusCard.isFactory($0, on: control) } == true ? 1 : 0
            } else if let name = nameOfWhatIsLeftOut(action) {
                leftOut.append(line("general-options-plus-item", world.triggerName(trigger), name))
            }
        }
        if !bindings.isEmpty { settings[OptionItem.Button.Bindings] = bindings }
        leftOut += directions

        generalThumbWheel = profile.thumbWheel.map(OptionsPlusCard.thumbWheel)
        switch generalThumbWheel {
        case .function(.scroll)?, nil: break
        case .function(let function)?: settings[OptionItem.ThumbWheel.Settings] = ["function": function.rawValue]
        case .leftOut(let name)?: leftOut.append(line("general-options-plus-item", ThumbWheelPresentation.title, noCounterpart(name)))
        }
        takePointer(profile.pointer, model: model)
        takeWheel(profile.wheel, model: model)
    }

    /// The lowest and the highest DPI of a model, and the middle of Options+'s slider, which is
    /// the speed the mouse has without it. By Options+'s own list of mice and Logitech's pages; none for a model whose
    /// range is not known: a guess would be a wrong speed.
    private static func pointerRange(ofModel model: String, highResolution: Bool) -> (lowest: Double, middle: Double, highest: Double)? {
        // MX Master 3S and 4, MX Anywhere 3S: a sensor that can be switched to 8000 DPI.
        let switching: Set<String> = ["2b034", "2b035", "2b043", "2b044", "2b037", "2b038", "2b042", "2b048"]
        // MX Master 2S and 3, MX Anywhere 2S and 3.
        let others: Set<String> = ["6b019", "6b01a", "6b023", "2b028", "6b025", "2b02d"]
        if switching.contains(model) { return highResolution ? (200, 2000, 8000) : (200, 1000, 4000) }
        return others.contains(model) ? (200, 1000, 4000) : nil
    }

    /// "Pointer speed": Options+ stores where its slider stands, -1 to 1.
    private mutating func takePointer(_ pointer: JSON?, model: String) {
        let active = (pointer?["pointerSpeed"] as? JSON)?["active"] as? JSON
        let value = min(1, max(-1, SettingsFile.number(active?["value"]) ?? 0))
        let highResolution = SettingsFile.bool(active?["highResolutionSensorActive"]) == true
        // The middle is the mouse's own speed, but not with the sensor switched to 8000 DPI.
        guard value != 0 || highResolution else { return }
        guard let range = Self.pointerRange(ofModel: model, highResolution: highResolution) else {
            leftOut.append(text("general-options-plus-left-out-pointer-speed"))
            return
        }
        let exact = pow(range.middle, 1 - abs(value)) * pow(value < 0 ? range.lowest : range.highest, abs(value))
        let dpi = Int((exact / 50).rounded()) * 50
        guard highResolution || dpi != Int(range.middle) else { return }
        settings[OptionItem.MouseBasics.Settings] = ["pointerDPI": dpi]
    }

    /// The scroll wheel's mode, SmartShift and force. A mouse without SmartShift has no
    /// sensitivity there.
    private mutating func takeWheel(_ wheel: JSON?, model: String) {
        guard let shift = wheel?["smartshift"] as? JSON, let percent = SettingsFile.integer(shift["sensitivity"]), percent > 0 else { return }
        var values: JSON = [:]
        let mode: LogiWheelMode = shift["mode"] as? String == "FREESPIN"
            ? .freeSpin : SettingsFile.bool(shift["isEnabled"]) == true ? .smartShift : .ratchet
        if mode != .smartShift {
            values["mode"] = mode.rawValue
        } else if percent != (["6b019", "6b012", "6b01e", "6b017"].contains(model) ? 26 : 83), let sensitivity = world.sensitivity(percent) {
            values["smartShiftSensitivity"] = sensitivity
        }
        if SettingsFile.bool(shift["isScrollForceEnabled"]) == true, let force = SettingsFile.integer(shift["scrollForce"]),
           force > 0, force != (["2b042", "2b048"].contains(model) ? 75 : 50) {
            values["scrollForce"] = force
        }
        if !values.isEmpty { settings[OptionItem.MouseWheel.Settings] = values }
    }

    // MARK: One app

    /// Adds the app with what it does differently from every other app, if anything.
    mutating func takeApplication(_ profile: OptionsPlusDocument.Profile) {
        let path = profile.applicationPath
        let bundleID = ApplicationIdentity.bundleIDToStore(profile.applicationBundleID, forStoredPath: path)
        let here = world.here.application(path: path, bundleID: bundleID)
        let own = actions(of: profile).filter { control, action in
            guard inOptionsPlus[control] != action else { return false }
            guard OptionsPlusCard.isFactory(action, on: control) else { return true }
            // The action the button has here in this app: the app's own, or the one of every
            // app where none from Options+ takes its place.
            return !hasAction(control, besides: action, among: here?.ownButtonBindings)
                && (general[control]?.comesOver == true || !hasAction(control, besides: action, among: world.here.bindings))
        }
        let name = path.isEmpty ? profile.applicationName : SettingsFileText.fileName(ofApplicationAt: path)
        let openedTheRing = opensTheRing
        var entry: JSON = [:]
        var lines: [String] = []
        var bindings: [JSON] = []

        // The gestures: a button whose set is the app's shared one runs it, any other needs
        // a set of its own. A button that runs the same own set as in every app is no concern.
        let effective = general.merging(own) { $1 }
        let holds = gestureOrder(effective).compactMap { control -> (control: Int, set: Gestures)? in
            guard case .gestures(let set)? = effective[control] else { return nil }
            let runsItsOwn = own[control] == nil && set.actions != sharedGestures
            return runsItsOwn ? nil : (control, set)
        }
        // (What such a button runs in this app: the app's own set where it has one here.)
        let ofTheApp = here?.ownGestures?.actions
        var shared = ofTheApp ?? sharedGestures
        if let first = holds.first, own[first.control] != nil, first.set.actions != shared,
           ofTheApp == nil || first.set.actions != OptionsPlusCard.factoryGestures {
            shared = first.set.actions
            entry["gestures"] = object(first.set.actions).merging(["inherit": false]) { $1 }
            lines += first.set.leftOut.map { line(ofDirection: $0, in: name) }
        }
        let getsGestures = entry["gestures"] != nil
        for hold in holds where own[hold.control] != nil || (getsGestures && hold.set.actions != shared) {
            guard let trigger = trigger(hold.control) else { continue }
            if hold.set.actions != shared || !runsSharedGestures(hold.control) {
                binding(.gestures(hold.set), on: trigger, sharing: shared).map { bindings.append($0) }
            }
            // (What it has in every app is said there.)
            if own[hold.control] != nil, hold.set.actions != shared {
                let button = line("general-settings-import-launch-trigger-app", world.triggerName(trigger), name)
                lines += hold.set.leftOut.map { line(ofDirection: $0, with: button) }
            }
        }

        for (control, action) in own.sorted(by: { $0.key < $1.key }) {
            guard let trigger = trigger(control) else { continue }
            switch action {
            case .gestures:
                break
            case .nothingSet:
                // The button does what it does by itself, where it would do something else.
                if general[control]?.comesOver == true { binding(nil, on: trigger).map { bindings.append($0) } }
            case .action, .open:
                binding(action, on: trigger, sharing: shared).map { bindings.append($0) }
            case .doNothing, .leftOut:
                lines.append(line("general-options-plus-left-out-app", world.triggerName(trigger), name, nameOfWhatIsLeftOut(action) ?? ""))
            }
        }
        if !bindings.isEmpty { entry["buttons"] = ["binding": bindings] }

        let thumbWheel = profile.thumbWheel.map(OptionsPlusCard.thumbWheel)
        if let thumbWheel, thumbWheel != generalThumbWheel {
            switch thumbWheel {
            case .leftOut(let wheel):
                lines.append(line("general-options-plus-left-out-app", ThumbWheelPresentation.title, name, noCounterpart(wheel)))
            case .function(let function):
                // Scrolling is said only where the wheel would do something else.
                if function != .scroll || settings[OptionItem.ThumbWheel.Settings] != nil {
                    entry["thumbWheel"] = ["function": function.rawValue]
                }
            }
        }

        guard !entry.isEmpty || !lines.isEmpty, !name.isEmpty else { return }
        guard path.hasPrefix("/"), StoredPathLinks.canBeAPath(path), world.appExists(path) else {
            leftOut.append(line("general-options-plus-left-out-missing-app", name))
            opensTheRing = openedTheRing
            return
        }
        // What this version cannot read stays as it is stored, so nothing can go into it.
        guard !world.here.unreadApplications.contains(where: { ($0 as? JSON)?["path"] as? String == path }) else {
            leftOut.append(line("general-options-plus-left-out-unknown-app", name))
            opensTheRing = openedTheRing
            return
        }
        leftOut += lines
        guard !entry.isEmpty else { return }
        entry["path"] = path
        entry["bundleID"] = bundleID
        entry["inherit"] = true
        settings[OptionItem.Application.Applications] = (settings[OptionItem.Application.Applications] as? [JSON] ?? []) + [entry]
    }

    /// The button runs the general gestures in every app.
    private func runsSharedGestures(_ control: Int) -> Bool {
        guard case .gestures(let set)? = general[control] else { return false }
        return set.actions == sharedGestures
    }

    // MARK: Pieces

    /// What each button does in `profile`; an action this version does not run is left out.
    private func actions(of profile: OptionsPlusDocument.Profile) -> [Int: OptionsPlusAction] {
        var actions: [Int: OptionsPlusAction] = [:]
        for slot in profile.buttons {
            actions[slot.control] = known(OptionsPlusCard.action(of: slot.card, on: slot.control), card: slot.card)
        }
        return actions
    }

    private func known(_ action: OptionsPlusAction, card: JSON) -> OptionsPlusAction {
        switch action {
        case .nothingSet, .doNothing, .leftOut:
            return action
        case .action, .open:
            let anyTrigger = RecordedEvent(type: .mouse, code: 1000, modifiers: 0, deviceFilter: nil)
            return button(action, on: anyTrigger).map(world.isKnown) == true ? action : .leftOut(OptionsPlusCard.name(of: card))
        case .gestures(var set):
            let chosen = OptionsPlusCard.gestureSet(of: card).card
            let cards = chosen["nestedCards"] as? JSON
            for slot in MouseGestureSettingsControls.Slot.allCases where !world.isKnownGesture(set.actions[keyPath: slot.path].action) {
                set.actions[keyPath: slot.path] = .none
                set.leftOut.append(.init(slot: slot, name: OptionsPlusCard.name(of: cards?[slot.name] as? JSON ?? [:])))
            }
            set.leftOut.sort { $0.slot.rawValue < $1.slot.rawValue }
            guard set.actions.all.contains(where: { !$0.isEmpty }) else {
                // No action in any direction: a button that does nothing.
                return set.leftOut.isEmpty ? .doNothing : .leftOut(OptionsPlusCard.name(of: chosen))
            }
            return .gestures(set)
        }
    }

    /// The buttons with gestures: the gesture button (195) first, then by control id.
    private func gestureOrder(_ actions: [Int: OptionsPlusAction]) -> [Int] {
        return actions.keys.sorted { ($0 == 195 ? 0 : 1, $0) < ($1 == 195 ? 0 : 1, $1) }
    }

    /// The gestures were set up here: they are not the ones Scrollio starts with.
    private func wereSetUp(_ gestures: MouseGestureSettings) -> Bool {
        let start = MouseGestureSettings.default
        return gestures.actions != start.actions || gestures.mode != start.mode
            || gestures.invertHorizontal != start.invertHorizontal || gestures.actionsFollowHand != start.actionsFollowHand
    }

    /// The button has an action on this Mac, among `bindings`. One that runs the shared
    /// gestures already is free for `action` when that is gestures: it gets what it has.
    private func hasAction(_ control: Int, besides action: OptionsPlusAction, among bindings: [ButtonBinding]?) -> Bool {
        guard let trigger = trigger(control) else { return false }
        return (bindings ?? []).contains { binding in
            guard binding.identity == ButtonBindingIdentity(trigger), !binding.systemShortcutName.isEmpty else { return false }
            guard case .gestures = action, binding.isEnabled, binding.gestures == nil else { return true }
            return binding.systemShortcutName != SystemShortcut.mouseGestureNavigation.identifier
        }
    }

    /// Nil for a button Scrollio takes no action for (the left and the right one).
    private func trigger(_ control: Int) -> RecordedEvent? {
        return world.code(control).map { RecordedEvent(type: .mouse, code: $0, modifiers: 0, deviceFilter: nil) }
    }

    private func button(_ action: OptionsPlusAction?, on trigger: RecordedEvent) -> ButtonBinding? {
        switch action {
        case nil: return ButtonBinding(triggerEvent: trigger, systemShortcutName: "")
        case .action(let name, let label)?: return ButtonBinding(triggerEvent: trigger, systemShortcutName: name, label: label)
        case .open(let target)?: return ButtonBinding(triggerEvent: trigger, openTarget: target)
        case .gestures?: return ButtonBinding(triggerEvent: trigger, systemShortcutName: SystemShortcut.mouseGestureNavigation.identifier)
        case .nothingSet?, .doNothing?, .leftOut?: return nil
        }
    }

    /// The binding as it is stored; nil for an action that does not come over. `action` nil:
    /// "Default" of an app. A gesture button whose set is not `shared` gets it as its own: one
    /// action per hold, as Options+ runs it.
    private mutating func binding(_ action: OptionsPlusAction?, on trigger: RecordedEvent, sharing shared: GestureActions? = nil) -> JSON? {
        guard let binding = button(action, on: trigger) else { return nil }
        var stored = object(binding)
        if case .gestures(let set)? = action, set.actions != shared {
            stored["gestures"] = object(set.actions).merging(
                ["mode": MouseGestureMode.discrete.rawValue, "actionsFollowHand": false] as JSON
            ) { $1 }
        }
        if binding.systemShortcutName == SystemShortcut.shortcutRing.identifier { opensTheRing = true }
        return stored
    }

    private func object<Value: Encodable>(_ value: Value) -> JSON {
        guard let data = try? JSONEncoder().encode(value) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
    }

    // MARK: Lines

    private func noCounterpart(_ name: String) -> String {
        return line(OptionsPlusTranslation.noCounterpart, name)
    }

    /// Its name and why it stays behind; nil for what comes over and for what nobody set.
    private func nameOfWhatIsLeftOut(_ action: OptionsPlusAction) -> String? {
        switch action {
        case .leftOut(let name): return noCounterpart(name)
        case .doNothing: return noCounterpart(OptionsPlusCard.name(of: ["name": "ASSIGNMENT_NAME_DONOTHING"]))
        case .nothingSet, .action, .open, .gestures: return nil
        }
    }

    private func line(_ key: String, _ arguments: String...) -> String {
        return String(format: text(key), arguments: arguments)
    }

    private func line(ofDirection direction: Gestures.LeftOut, in application: String? = nil) -> String {
        guard let application else {
            return line("general-options-plus-left-out-gesture", text(direction.slot.labelKey), noCounterpart(direction.name))
        }
        return line("general-settings-import-gesture-line-app", application, text(direction.slot.labelKey), noCounterpart(direction.name))
    }

    /// The same of a button's own gestures.
    private func line(ofDirection direction: Gestures.LeftOut, with button: String) -> String {
        return line("general-settings-import-gesture-line-button", button, text(direction.slot.labelKey), noCounterpart(direction.name))
    }
}

// MARK: - Into the settings of this Mac

extension OptionsPlusTranslation {

    typealias JSON = [String: Any]

    /// "“Sleep” has no counterpart in Scrollio": why something stays behind that has a name.
    static let noCounterpart = "general-options-plus-left-out-no-counterpart"

    /// What of `current` ("settings" of an export) belongs to a group Options+ can bring
    /// something of.
    static func touchable(_ current: JSON) -> JSON {
        let groups: Set<OptionsGroup> = [.buttons, .gesture, .thumbWheel, .application, .logiWheel, .logiMouse, .ring]
        let names = SettingsFile.exportedKeys.filter { groups.contains($0.group) }.map(\.name)
        return current.filter { names.contains($0.key) }
    }

    /// What comes over with a mouse (`settings`) and the rings `rings` bring, together: names
    /// and values of a settings file.
    static func joined(_ settings: JSON, _ rings: JSON) -> JSON {
        return settings.merging(rings) { ofTheMouse, ofTheRings in
            // (Only the list of apps can be in both. An app that is in it twice becomes one
            // entry in `merged`.)
            return (ofTheMouse as? [Any] ?? []) + (ofTheRings as? [Any] ?? [])
        }
    }

    /// The settings of this Mac (`current`: "settings" of an export) with what Options+
    /// brings in them: every name of the groups an import would replace.
    ///
    /// A button's Click gets the new action, its Double Click and Hold stay; the gestures get
    /// the new actions; an app that is on the list keeps its scrolling and its other buttons,
    /// and its ring unless one comes over for it. A ring that comes over has all eight places of
    /// its own; its "Freeze pointer …" stays as it is. Everything Options+ says nothing about stays as it is, also how an app
    /// scrolls that is new on the list (`scrollingLeftToMacOS`).
    static func merged(_ brought: JSON, into current: JSON) -> JSON {
        let groups = Set(SettingsFile.exportedKeys.filter { brought[$0.name] != nil }.map(\.group))
        var result: JSON = [:]
        for key in SettingsFile.exportedKeys where groups.contains(key.group) {
            result[key.name] = current[key.name]
        }
        for (name, value) in brought {
            let before = result[name]
            switch name {
            case OptionItem.Button.Bindings:
                result[name] = merged(bindings: value, into: before)
            case OptionItem.Gesture.Settings:
                result[name] = merged(gestures: value as? JSON ?? [:], into: before as? JSON ?? [:], generalMode: nil)
            case OptionItem.ThumbWheel.Settings:
                result[name] = merged(thumbWheel: value as? JSON ?? [:], into: before as? JSON ?? [:])
            case OptionItem.Application.Applications:
                break
            default:
                result[name] = (before as? JSON ?? [:]).merging(value as? JSON ?? [:]) { $1 }
            }
        }
        if let applications = brought[OptionItem.Application.Applications] as? [JSON] {
            let gestures = result[OptionItem.Gesture.Settings] ?? current[OptionItem.Gesture.Settings]
            let mode = (gestures as? JSON)?["mode"] as? String
            let onlyListedApps = SettingsFile.bool(current[OptionItem.Application.Allowlist]) == true
            let scrolling = onlyListedApps ? scrollingLeftToMacOS(current) : [:]
            result[OptionItem.Application.Applications] = applications.reduce(
                result[OptionItem.Application.Applications] as? [Any] ?? []
            ) { merged(application: $1, into: $0, generalMode: mode, scrolling: scrolling) }
        }
        return result
    }

    /// Each brought binding takes the place of the bindings of the same button; the others
    /// are added at the end.
    private static func merged(bindings brought: Any, into current: Any?) -> [Any] {
        var result = current as? [Any] ?? []
        for case var binding as JSON in brought as? [Any] ?? [] {
            guard let identity = identity(of: binding) else { continue }
            let same = result.indices.filter { Self.identity(of: result[$0]) == identity }
            guard let first = same.first else {
                result.append(binding)
                continue
            }
            // The same entry with another action, so a second import changes nothing.
            if let before = result[first] as? JSON {
                binding["id"] = before["id"]
                binding["createdAt"] = before["createdAt"]
            }
            result[first] = binding
            for index in same.dropFirst().reversed() { result.remove(at: index) }
        }
        return result
    }

    private static func identity(of binding: Any) -> ButtonBindingIdentity? {
        guard let object = binding as? JSON, JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        return (try? JSONDecoder().decode(ButtonBinding.self, from: data))?.identity
    }

    /// The five actions with their labels. In Options+ moving left runs the action of Left,
    /// once: so "Invert left and right" goes off, and "Follow the hand", where Left and Right
    /// always move between desktops, stays only for a set that does just that.
    ///
    /// `generalMode`: for an app's own set, the mode it has where it says nothing.
    private static func merged(gestures brought: JSON, into current: JSON, generalMode: String?) -> JSON {
        var result = current
        for slot in MouseGestureSettingsControls.Slot.allCases {
            result[slot.name + "Action"] = brought[slot.name + "Action"]
            result[slot.name + "Label"] = brought[slot.name + "Label"]
        }
        if SettingsFile.bool(result["invertHorizontal"]) == true { result["invertHorizontal"] = false }
        let movesDesktops = brought["leftAction"] as? String == SystemShortcut.moveSpaceLeft.identifier
            && brought["rightAction"] as? String == SystemShortcut.moveSpaceRight.identifier
        if (result["mode"] as? String ?? generalMode) == MouseGestureMode.interactive.rawValue, !movesDesktops {
            result["mode"] = MouseGestureMode.discrete.rawValue
        }
        return result
    }

    /// Only the function: every function keeps its speed and direction. (Read and written by
    /// the model, because an entry with one "speed" means it for every function.)
    private static func merged(thumbWheel brought: JSON, into current: JSON) -> JSON {
        guard let function = (brought["function"] as? String).flatMap(ThumbWheelFunction.init(rawValue:)) else { return current }
        var settings = ThumbWheelSettings.default
        if JSONSerialization.isValidJSONObject(current), let data = try? JSONSerialization.data(withJSONObject: current),
           let stored = try? JSONDecoder().decode(ThumbWheelSettings.self, from: data) {
            settings = stored
        }
        settings.function = function
        guard let data = try? JSONEncoder().encode(settings),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return current }
        return current.merging(object) { $1 }
    }

    /// The app's entry on a list. An entry is the app's when it has its path, or its file name
    /// and no other identifier.
    fileprivate static func index(ofPath path: String, bundleID: String?, in list: [(path: String?, bundleID: String?)]) -> Int? {
        if let same = list.firstIndex(where: { $0.path == path }) { return same }
        guard let file = ApplicationIdentity.bundleFileName(ofStoredPath: path) else { return nil }
        return list.firstIndex { entry in
            guard let stored = entry.path, ApplicationIdentity.bundleFileName(ofStoredPath: stored) == file else { return false }
            return entry.bundleID == nil || bundleID == nil || entry.bundleID == bundleID
        }
    }

    /// What an app that is new on the list stores about its scrolling while "Change scrolling
    /// only in these apps" is on: "Left to macOS", with the values of Scrolling for the day it
    /// gets settings of its own (as `Application.choose` stores that choice). On the list with
    /// the Scrolling settings Scrollio would change its scrolling from then on.
    private static func scrollingLeftToMacOS(_ current: JSON) -> JSON {
        let names = SettingsFile.exportedKeys.filter { $0.group == .scroll }.map(\.name)
        let stored = current.filter { names.contains($0.key) }
        var general: OPTIONS_SCROLL_DEFAULT?
        if JSONSerialization.isValidJSONObject(stored), let data = try? JSONSerialization.data(withJSONObject: stored) {
            general = try? JSONDecoder().decode(OPTIONS_SCROLL_DEFAULT.self, from: data)
        }
        guard let data = try? JSONEncoder().encode(general ?? .installationDefaults()),
              var scroll = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return [:] }
        // (In the JSON: a change of the object would be told as a change of an app's settings.)
        scroll[OptionItem.Scroll.Smooth] = false
        scroll[OptionItem.Scroll.Reverse] = false
        return ["inherit": false, "scroll": scroll]
    }

    /// The app's entry on the list, or a new one at its end, with `scrolling` in it.
    private static func merged(application brought: JSON, into list: [Any], generalMode: String?, scrolling: JSON) -> [Any] {
        var list = list
        let index = index(
            ofPath: brought["path"] as? String ?? "", bundleID: brought["bundleID"] as? String,
            in: list.map { entry in ((entry as? JSON)?["path"] as? String, (entry as? JSON)?["bundleID"] as? String) }
        )
        var entry = index.flatMap { list[$0] as? JSON }
            ?? brought.filter { ["path", "bundleID", "inherit"].contains($0.key) }.merging(scrolling) { $1 }
        if entry["bundleID"] == nil { entry["bundleID"] = brought["bundleID"] }
        if let buttons = brought["buttons"] as? JSON {
            var own = entry["buttons"] as? JSON ?? [:]
            own["binding"] = merged(bindings: buttons["binding"] ?? [Any](), into: own["binding"])
            entry["buttons"] = own
        }
        if let gestures = brought["gestures"] as? JSON {
            entry["gestures"] = merged(gestures: gestures, into: entry["gestures"] as? JSON ?? [:], generalMode: generalMode)
                .merging(["inherit": false]) { $1 }
        }
        if let thumbWheel = brought["thumbWheel"] { entry["thumbWheel"] = thumbWheel }
        if let ring = brought["ring"] as? JSON { entry["ring"] = (entry["ring"] as? JSON ?? [:]).merging(ring) { $1 } }
        guard let index else { return list + [entry] }
        list[index] = entry
        return list
    }
}

extension SettingsFile.Contents {

    /// A button or key opens the Shortcut Ring, in every app or in one.
    var opensTheRing: Bool {
        return SettingsFileCenter.opensTheRing(bindings ?? [], applications ?? [])
    }

    /// The entry of the app at `path` on the list, found as an import finds it.
    func application(path: String, bundleID: String?) -> Application? {
        let list = applications ?? []
        return OptionsPlusTranslation.index(ofPath: path, bundleID: bundleID, in: list.map { ($0.path, $0.bundleID) }).map { list[$0] }
    }
}
