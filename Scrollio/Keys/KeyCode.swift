//
//  KeyCode.swift
//  Mos
//  键盘和事件相关的常量定义
//  Created by Claude on 2025/9/13.
//  Copyright © 2025年 Caldis. All rights reserved.
//

import Cocoa

struct KeyCode {
    /// 修饰键
    static let commandL: UInt16 = 55
    static let commandR: UInt16 = 54
    static let shiftL: UInt16 = 56
    static let shiftR: UInt16 = 60
    static let optionL: UInt16 = 58
    static let optionR: UInt16 = 61
    static let controlL: UInt16 = 59
    static let controlR: UInt16 = 62
    static let fnL: UInt16 = 63
    static let fnR: UInt16 = 179
    static let commandKeys: Set<UInt16> = [KeyCode.commandL, KeyCode.commandR]
    static let shiftKeys: Set<UInt16> = [KeyCode.shiftL, KeyCode.shiftR]
    static let optionKeys: Set<UInt16> = [KeyCode.optionL, KeyCode.optionR]
    static let controlKeys: Set<UInt16> = [KeyCode.controlL, KeyCode.controlR]
    static let fnKeys: Set<UInt16> = [KeyCode.fnL, KeyCode.fnR]
    static let modifierKeys: Set<UInt16> = [
        KeyCode.controlL,
        KeyCode.controlR,
        KeyCode.optionL,
        KeyCode.optionR,
        KeyCode.commandL,
        KeyCode.commandR,
        KeyCode.shiftL,
        KeyCode.shiftR,
        KeyCode.fnL,
        KeyCode.fnR
    ]
    // 掩码
    static let modifiersMask: UInt64 =
        CGEventFlags.maskControl.rawValue |
        CGEventFlags.maskAlternate.rawValue |
        CGEventFlags.maskCommand.rawValue |
        CGEventFlags.maskShift.rawValue
    static let keyCodeToMask: [UInt16: CGEventFlags] = [
        KeyCode.controlL: .maskControl,
        KeyCode.controlR: .maskControl,
        KeyCode.optionL: .maskAlternate,
        KeyCode.optionR: .maskAlternate,
        KeyCode.commandL: .maskCommand,
        KeyCode.commandR: .maskCommand,
        KeyCode.shiftL: .maskShift,
        KeyCode.shiftR: .maskShift,
        KeyCode.fnL: .maskSecondaryFn,
        KeyCode.fnR: .maskSecondaryFn,
    ]
    static func getKeyMask(_ keyCode: UInt16) -> CGEventFlags {
        return keyCodeToMask[keyCode] ?? CGEventFlags(rawValue: 0)
    }

    /// F键系列
    static let F1: UInt16 = 122
    static let F2: UInt16 = 120
    static let F3: UInt16 = 99
    static let F4: UInt16 = 118
    static let F5: UInt16 = 96
    static let F6: UInt16 = 97
    static let F7: UInt16 = 98
    static let F8: UInt16 = 100
    static let F9: UInt16 = 101
    static let F10: UInt16 = 109
    static let F11: UInt16 = 103
    static let F12: UInt16 = 111
    static let F13: UInt16 = 105
    static let F14: UInt16 = 107
    static let F15: UInt16 = 113
    static let F16: UInt16 = 106
    static let F17: UInt16 = 64
    static let F18: UInt16 = 79
    static let F19: UInt16 = 80
    static let F20: UInt16 = 90
    static let functionKeys: Set<UInt16> = [
        KeyCode.F1,
        KeyCode.F2,
        KeyCode.F3,
        KeyCode.F4,
        KeyCode.F5,
        KeyCode.F6,
        KeyCode.F7,
        KeyCode.F8,
        KeyCode.F9,
        KeyCode.F10,
        KeyCode.F11,
        KeyCode.F12,
        KeyCode.F13,
        KeyCode.F14,
        KeyCode.F15,
        KeyCode.F16,
        KeyCode.F17,
        KeyCode.F18,
        KeyCode.F19,
        KeyCode.F20
    ]

    /// 方向系列
    static let arrowUp: UInt16 = 126
    static let arrowDown: UInt16 = 125
    static let arrowLeft: UInt16 = 123
    static let arrowRight: UInt16 = 124
    static let arrowKeys: Set<UInt16> = [
        KeyCode.arrowUp,
        KeyCode.arrowDown,
        KeyCode.arrowLeft,
        KeyCode.arrowRight
    ]

    /// 其他
    static let escape: UInt16 = 53

    /// 键盘字符映射
    /// https://eastmanreference.com/complete-list-of-applescript-key-codes
    static let keyMap: [UInt16: String] = [
        // 字母键
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        31: "O", 32: "U", 34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
        // 数字键
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 26: "7", 28: "8", 29: "0", 25: "9",
        // 符号键
        24: "=", 27: "-", 30: "]", 33: "[", 39: "'", 41: ";", 42: "\\", 43: ",", 44: "/", 47: ".", 50: "`",
        // 特殊键
        49: "⎵", 51: "⌫", 53: "⎋", 76: "↩", 36: "↩", 48: "↹", 57: "CapsLock",
        // F区
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
        // F区: 不按 FN 时触发的键 (其他录制不到) 而且录制时会自带 FN 的 flag
        160: "F3 (MissionControl)", // 调度中心
        177: "F4 (Spotlight)", // 搜索
        131: "F4 (AppExposé)", // 显示所有窗口 (新款的键盘这个位置都是 Spotlight 了
        176: "F5 (Dictating)", // 听写
        178: "F6 (DND)", // 勿扰
        // Direction
        126: "↑", 125: "↓", 123: "←", 124: "→",
        // Navigation (FN + Direction)
        116: "PageUp", 121: "PageDown", 115: "Home", 119: "End",
        // The keypad (76, its Enter, is above): the same keys on every layout. A suggested
        // ring of Blender uses three of them.
        65: "Keypad .", 67: "Keypad *", 69: "Keypad +", 71: "Keypad Clear", 75: "Keypad /", 78: "Keypad -",
        81: "Keypad =", 82: "Keypad 0", 83: "Keypad 1", 84: "Keypad 2", 85: "Keypad 3", 86: "Keypad 4",
        87: "Keypad 5", 88: "Keypad 6", 89: "Keypad 7", 91: "Keypad 8", 92: "Keypad 9",
        // The extra keys of ISO keyboards (left of 1) and of Japanese ones (¥, _, the keypad's
        // comma, and the two beside the space bar), as they are printed there.
        10: "§", 93: "¥", 94: "_", 95: "Keypad ,", 102: "英数", 104: "かな",
        // Keys of a full-size keyboard
        114: "Help", 117: "⌦",
        // Modifier keys
        63: "Fn", 59: "⌃", 58: "⌥", 55: "⌘", 56: "⇧",
        62: "⌃ (R)", 61: "⌥ (R)", 54: "⌘ (R)", 60: "⇧ (R)", // 键盘不会直接触发这些右侧修饰键, 但是系统预留了
        179: "Fn (179)", // 179 可以通过双击 FN 触发
    ]

    // MARK: - The keyboard layout in use

    /// The letter keys of the US layout: key code → its letter in lower case ("a" for 0).
    /// `keyMap` and the listed shortcuts (`SystemShortcut`) are written in these codes.
    static let usLetters: [UInt16: String] = {
        var letters: [UInt16: String] = [:]
        for (code, name) in keyMap where name.count == 1 {
            guard let scalar = name.unicodeScalars.first, scalar.isASCII,
                  CharacterSet.letters.contains(scalar) else { continue }
            letters[code] = name.lowercased()
        }
        return letters
    }()

    /// The other way round: letter → its key on the US layout.
    static let usLetterKeyCodes: [String: UInt16] = {
        var codes: [String: UInt16] = [:]
        for (code, letter) in usLetters {
            codes[letter] = code
        }
        return codes
    }()

    /// The keys whose legend depends on the keyboard layout: the letters, digits and symbols
    /// of the main block (0…50 without Return, Tab and Space; 10 is the extra key of ISO
    /// keyboards) and the two extra keys of JIS keyboards. Every other key is named by
    /// `keyMap` on any layout.
    static let layoutDependentKeys: Set<UInt16> = Set(UInt16(0)...UInt16(50)).subtracting([36, 48, 49]).union([93, 94])

    /// What the key `code` is called. A letter, digit or symbol key is named by what it types
    /// on the keyboard layout in use (the US name was shown on every layout: on AZERTY the A
    /// key read "Q", on German Z read "Y"), with Command held when `modifiers` has Command,
    /// as an app sees a ⌘ shortcut. Every other key, and every key when the layout cannot be
    /// read, is named by `keyMap`; nil for a key that has no name there either.
    static func name(of code: UInt16, modifiers: UInt64 = 0) -> String? {
        if layoutDependentKeys.contains(code),
           let typed = KeyboardLayoutKeys.shared.label(
               of: code,
               withCommand: modifiers & CGEventFlags.maskCommand.rawValue != 0
           ) {
            return typed
        }
        return localizedName(of: code) ?? keyMap[code]
    }

    /// The keys whose legend is a word: called as the Mac calls them in the app's language.
    private static let wordKeys: [UInt16: String] = [
        57: "key-name-caps-lock", 116: "key-name-page-up", 121: "key-name-page-down",
        115: "key-name-home", 119: "key-name-end", 71: "key-name-keypad-clear",
        114: "main-menu-help",   // the Help key of a full-size keyboard: the same word as the menu
    ]

    private static func localizedName(of code: UInt16) -> String? {
        if let key = wordKeys[code] {
            return NSLocalizedString(key, comment: "")
        }
        let keypad = "Keypad "
        guard let name = keyMap[code], name.hasPrefix(keypad) else { return nil }
        return String(format: NSLocalizedString("key-name-keypad", comment: ""), String(name.dropFirst(keypad.count)))
    }

    /// What a mouse button is called on a key cap: its number, or a word for Back and Forward.
    static func mouseName(of code: UInt16) -> String? {
        switch code {
        case 3: return "🖱️ " + NSLocalizedString("buttons-default-effect-back", comment: "")
        case 4: return "🖱️ " + NSLocalizedString("buttons-default-effect-forward", comment: "")
        default: return mouseMap[code]
        }
    }

    /// 鼠标字符映射
    static let mouseMap: [UInt16: String] = [
        // 主要
        0: "🖱L", 1: "🖱R", 2: "🖱M",
        // 其他鼠标按键
        3: "🖱️ Back", 4: "🖱️ Forward", 5: "🖱5", 6: "🖱6", 7: "🖱7", 8: "🖱8",
        9: "🖱9", 10: "🖱10", 11: "🖱11", 12: "🖱12", 13: "🖱13",
        14: "🖱14", 15: "🖱15", 16: "🖱16", 17: "🖱17", 18: "🖱18",
        19: "🖱19", 20: "🖱20",
    ]
    static let mouseMainKeys: [UInt16] = [0,1]  // Only protect left/right clicks, allow middle button without modifiers
}
