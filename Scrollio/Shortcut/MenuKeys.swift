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
}

enum MenuKeyProbe {

    /// The keys that choose a menu's ⌘ and each of `characters` on the layout in use; one
    /// that no key chooses is missing. About a millisecond. Main thread; for each layout
    /// once (its callers keep the answer).
    static func keys(for characters: [String]) -> [String: MenuKey] {
        guard let layers = KeyboardLayoutLayers.current() else { return [:] }
        let menu = NSMenu()
        for character in characters {
            menu.addItem(NSMenuItem(title: character, action: nil, keyEquivalent: character))
        }
        // The first answer after a change of the layout can still be the old one.
        _ = menu.items.first.map(written)
        var keys: [String: MenuKey] = [:]
        for item in menu.items {
            guard let written = written(item) else { continue }
            keys[item.title] = key(typing: written.character, withShift: written.withShift, in: layers)
        }
        return keys
    }

    /// How macOS writes the item's key: "Ö" for "[" on a German layout.
    private static func written(_ item: NSMenuItem) -> (character: String, withShift: Bool)? {
        let ask = NSSelectorFromString("accessibilityAttributeValue:")
        guard item.responds(to: ask) else { return nil }
        func value(_ name: String) -> Any? { return item.perform(ask, with: name)?.takeUnretainedValue() }
        guard let character = value(kAXMenuItemCmdCharAttribute) as? String, !character.isEmpty else { return nil }
        let modifiers = AXMenuItemModifiers(rawValue: UInt32(value(kAXMenuItemCmdModifiersAttribute) as? Int ?? 0))
        return (character, modifiers.contains(.shift))
    }

    /// The key that types what is written, in upper or lower case ("SS" is ß): with ⌘ alone,
    /// and where it needs Shift for that, with Shift. Only the keys that type characters: not
    /// the keypad's, and no code without a key (some layouts type "+" on one). Pure.
    static func key(typing character: String, withShift: Bool, in layers: KeyboardLayoutLayers) -> MenuKey? {
        func code(in layer: [CGKeyCode: String]) -> CGKeyCode? {
            return layer
                .filter { $0.value.uppercased() == character.uppercased() && KeyCode.layoutDependentKeys.contains($0.key) }
                .map(\.key)
                .min()
        }
        if let code = code(in: layers.command) { return MenuKey(code: code, withShift: withShift) }
        if let code = code(in: layers.commandShift) ?? code(in: layers.shift) { return MenuKey(code: code, withShift: true) }
        return code(in: layers.plain).map { MenuKey(code: $0, withShift: withShift) }
    }
}
