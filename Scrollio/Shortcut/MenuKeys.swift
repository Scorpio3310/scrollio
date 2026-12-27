//
//  MenuKeys.swift
//  Scrollio
//
//  The key that chooses a menu item on the keyboard layout in use, asked of macOS.
//
//  A menu item is made with a character ("[", "+", "1"), and macOS decides which key that is
//  on each layout. It moves what a layout cannot type with ⌘ alone to another key
//  (`allowsAutomaticKeyEquivalentLocalization`): ⌘[ is ⌘Ö on a German keyboard, ⌘+ is ⇧⌘ and
//  the "]" key of a US keyboard on a Swiss one. What a key types does not say so
//  (`KeyboardLayoutKeys` finds the letters that way, which macOS does not move), and no call
//  does. So a menu of Scrollio's own, shown nowhere, is asked how its items are written, as
//  VoiceOver asks it, and the layout which key types that.
//
//  (Pressing key after key on that menu says the same, but each press that chooses an item
//  takes 80 to 200 ms, as long as a real menu flashes: too long for the button tap's
//  callback. Compared on 33 layouts of macOS 26, 18 characters each.)
//

import Cocoa

/// A key that chooses a menu item together with ⌘.
struct MenuKey: Equatable {
    var code: CGKeyCode
    /// Shift is held with it.
    var withShift = false

    var modifiers: CGEventFlags { return withShift ? [.maskShift, .maskCommand] : .maskCommand }
}

enum MenuKeyProbe {

    /// The keys that choose a menu's ⌘ and each of `characters` on `layers`, the layout in
    /// use; one that no key chooses is missing, and all of them are when macOS does not
    /// answer. About half a millisecond. Main thread; `KeyboardLayoutInUse` keeps the answer.
    static func keys(for characters: [String], on layers: KeyboardLayoutLayers) -> [String: MenuKey] {
        let menu = NSMenu()
        for character in characters {
            menu.addItem(NSMenuItem(title: character, action: nil, keyEquivalent: character))
        }
        // The first answer after a change of the layout can still be the old one.
        _ = menu.items.first.map { written($0) }
        var keys: [String: MenuKey] = [:]
        for item in menu.items {
            guard let written = written(item),
                  let key = key(typing: written.character, withShift: written.withShift, in: layers),
                  isTrusted(key, on: layers) else { continue }
            keys[item.title] = key
        }
        return keys
    }

    /// macOS 14 moves the keys of an app's own menu and does not tell: it answers with the
    /// character itself, on whichever key that is. With "+" that was the 1 of a Czech keyboard,
    /// where ⌘ is ⌘1, so a sign on a digit's key is no answer there. (macOS 15 and later do
    /// tell, and on a Lithuanian keyboard such a key is right.) Pure.
    static func isTrusted(_ key: MenuKey, on layers: KeyboardLayoutLayers, tellsMovedKeys: Bool = tellsMovedKeys) -> Bool {
        return tellsMovedKeys || !layers.isSignOnADigitsKey(key)
    }

    static let tellsMovedKeys = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0)
    )

    /// How macOS writes the item's key: "Ö" for "[" on a German layout. The two attributes are
    /// those VoiceOver reads of every menu item; asked by the method's name, because the
    /// newer accessibility methods of a menu item do not have them.
    private static func written(_ item: NSMenuItem) -> (character: String, withShift: Bool)? {
        let ask = NSSelectorFromString("accessibilityAttributeValue:")
        guard item.responds(to: ask) else { return nil }
        return written(character: item.perform(ask, with: kAXMenuItemCmdCharAttribute)?.takeUnretainedValue(),
                       modifiers: item.perform(ask, with: kAXMenuItemCmdModifiersAttribute)?.takeUnretainedValue())
    }

    /// The two answers, whatever they are: nil without a character, and without Shift when the
    /// modifiers are no number. Pure.
    static func written(character: Any?, modifiers: Any?) -> (character: String, withShift: Bool)? {
        guard let character = character as? String, !character.isEmpty else { return nil }
        let bits = (modifiers as? NSNumber).map { UInt32(truncatingIfNeeded: $0.int64Value) } ?? 0
        return (character, AXMenuItemModifiers(rawValue: bits).contains(.shift))
    }

    /// The key that types what is written, in upper or lower case ("SS" is ß): with ⌘ alone,
    /// and where it needs Shift for that, with Shift. Only the keys that type characters: not
    /// the keypad's, and no code without a key (some layouts type "+" on one). Where ⌘ types
    /// with another layout (Hebrew) only what it types counts. Pure.
    static func key(typing character: String, withShift: Bool, in layers: KeyboardLayoutLayers) -> MenuKey? {
        func code(in layer: [CGKeyCode: String]) -> CGKeyCode? {
            return layer
                .filter { $0.value.uppercased() == character.uppercased() && KeyCode.layoutDependentKeys.contains($0.key) }
                .map(\.key)
                .min()
        }
        if let code = code(in: layers.command) { return MenuKey(code: code, withShift: withShift) }
        if let code = code(in: layers.commandShift) { return MenuKey(code: code, withShift: true) }
        guard !layers.latinUnderCommand else { return nil }
        if let code = code(in: layers.shift) { return MenuKey(code: code, withShift: true) }
        return code(in: layers.plain).map { MenuKey(code: $0, withShift: withShift) }
    }
}
