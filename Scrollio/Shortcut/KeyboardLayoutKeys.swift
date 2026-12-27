//
//  KeyboardLayoutKeys.swift
//  Scrollio
//
//  The letter keys of the keyboard layout in use, for the listed shortcuts and for key names.
//
//  Apps match a ⌘ shortcut by the character its key types, not by where the key is. The
//  listed actions used to be sent as the key codes of the US layout: on a French keyboard
//  (AZERTY) "Select All" pressed ⌘Q and quit the app in front, "Undo" closed the window, and
//  on German "Undo" pressed ⌘Y. So a letter shortcut is sent with the key that types its
//  letter on the layout in use, looked up with Command held (some layouts change under
//  Command: "Dvorak - QWERTY ⌘", and the Cyrillic, Greek or Arabic ones type Latin letters
//  then), and the US key only when the layout has no such key.
//
//  The same lookup names the keys (`KeyCode.name(of:modifiers:)`: on AZERTY the A key read
//  "Q") and tells which listed action a recorded shortcut is (`SystemShortcut.displayShortcut`).
//
//  The layout is read once (`KeyboardLayoutInUse`), and its letters are found once per
//  layout: the id is compared at each use, which is cheap enough for the button tap's
//  callback, and `warmUp()` at launch keeps the first translation out of it. Main thread only.
//

import Carbon.HIToolbox
import Cocoa

final class KeyboardLayoutKeys {

    /// The app's instance. Under XCTest it has no layout (every answer is the US one), so the
    /// tests do not depend on the keyboard layout of the Mac they run on; a test that is
    /// about a layout sets one (`setTestingLayout`).
    static let shared = KeyboardLayoutKeys(
        layout: AppRuntime.isRunningXCTest ? nil : SystemKeyboardLayoutSource()
    )

    /// What one layout types, with its letters' keys.
    private struct Keys {
        let layers: KeyboardLayoutLayers
        /// Letter ("a"…"z") → the key that types it with no modifier.
        let plainKeyByLetter: [String: CGKeyCode]
        /// Letter → the key that types it with Command held.
        let commandKeyByLetter: [String: CGKeyCode]

        init(layers: KeyboardLayoutLayers) {
            self.layers = layers
            plainKeyByLetter = KeyboardLayoutKeys.letterKeys(typing: layers.plain)
            commandKeyByLetter = KeyboardLayoutKeys.letterKeys(typing: layers.command)
        }
    }

    private var layout: KeyboardLayoutSource?
    private var cached: (layoutID: String, keys: Keys)?

    init(layout: KeyboardLayoutSource?) {
        self.layout = layout
    }

    // MARK: - Lookups

    /// The key that types `letter` ("a"…"z") on the layout in use, with Command held when
    /// the shortcut has Command; `usKeyCode` when the layout has no such key or there is no
    /// layout. A layout that types the letter only without Command (none of macOS's own does)
    /// is asked without it.
    func keyCode(typing letter: String, withCommand: Bool, usKeyCode: CGKeyCode) -> CGKeyCode {
        guard let keys = currentKeys() else { return usKeyCode }
        if withCommand, let code = keys.commandKeyByLetter[letter] { return code }
        return keys.plainKeyByLetter[letter] ?? usKeyCode
    }

    /// A key and what is held with it.
    typealias Combination = (code: CGKeyCode, modifiers: CGEventFlags)

    /// What a listed shortcut is sent with on the layout in use: for a letter shortcut (⌘A,
    /// ⇧⌘Z) the key that types its letter; for ⌘ with a digit or a sign (⌘1, ⇧⌘3, ⌘`) what
    /// `combination(typing:)` finds, nil when that is nothing; for every other its own key.
    /// Arrows, Tab, Space, Esc, Delete and the F-keys are the same keys on every layout.
    func combination(for shortcut: SystemShortcut.Shortcut) -> Combination? {
        let modifiers = CGEventFlags(rawValue: UInt64(shortcut.modifiers.rawValue))
        let withCommand = modifiers.contains(.maskCommand)
        if let letter = shortcut.letter {
            return (keyCode(typing: letter, withCommand: withCommand, usKeyCode: shortcut.code), modifiers)
        }
        guard withCommand, !Self.recordedOnly.contains(shortcut.identifier),
              let character = KeyboardLayoutLayers.us.plain[shortcut.code] else { return (shortcut.code, modifiers) }
        return combination(typing: character, modifiers: modifiers, usual: shortcut.code,
                           cyclesWindows: shortcut.identifier == SystemShortcut.nextWindow.identifier)
    }

    /// The actions no menu offers: a stored one is ⌥⌘ and a key that was recorded, and that
    /// key it stays. By the sign of its US key ⌥⌘+ was ⌥⌘− on a Danish keyboard and nothing on
    /// a Slovenian one.
    static let recordedOnly: Set<String> = ["zoomIn", "zoomOut"]

    /// The key of a listed shortcut with its own modifiers, to tell a recorded shortcut
    /// (`SystemShortcut.displayShortcut`); nil when it is sent in another way on this layout,
    /// or not at all: a recorded key is then no listed shortcut, and stays what it is.
    func keyCode(for shortcut: SystemShortcut.Shortcut) -> CGKeyCode? {
        guard let sent = combination(for: shortcut), sent.modifiers.rawValue == UInt64(shortcut.modifiers.rawValue) else {
            return nil
        }
        return sent.code
    }

    /// What presses a shortcut that is found by the character its key types: one of macOS
    /// itself (`SystemShortcut.characterOfSystemShortcut`), or Finder's ⌘1.
    ///
    /// - A letter or a digit: the key that types it ("Dvorak - Left-Handed" has "[" on the US
    ///   1, and "as Icons" went back), else `usual`, the key it has where it was set (AZERTY
    ///   and Czech type the digits with Shift, and macOS takes ⌘1 without).
    /// - A sign: the key that types it with `modifiers`' ⌘ alone. For ⌘` also ⇧ with the key
    ///   that types it with Shift: ⇧⌘` is macOS's too, for the window before. On some layouts
    ///   that key types "`" with ⇧⌘ as well, and there it works only where the menus have ⌘`
    ///   on it (Czech, not German).
    /// - `cyclesWindows` (Next Window), when none of these is found: the key the menus have
    ///   for ⌘`, "Cycle Through Windows" in Finder, Terminal and others. German, Italian,
    ///   Slovenian, Hungarian and Turkish keyboards have no key for macOS's own ⌘`.
    ///
    /// (Next Window was pressed key by key on eighteen layouts of macOS 27.) Nil when no key
    /// is found, or only one that is the shortcut of a letter or a digit there
    /// (`KeyboardLayoutLayers.isLetterOrDigit`): nothing is to be pressed then. Without any
    /// layout: `usual`.
    func combination(typing character: String, modifiers: CGEventFlags, usual: CGKeyCode, cyclesWindows: Bool = false) -> Combination? {
        guard let layers = currentKeys()?.layers else { return (usual, modifiers) }
        let withCommand = modifiers.contains(.maskCommand)
        let layer = withCommand ? layers.command : layers.plain
        if KeyCode.usLetterKeyCodes[character.lowercased()] != nil || KeyboardLayoutLayers.usDigitKeyCodes[character] != nil {
            if layer[usual]?.lowercased() == character.lowercased() { return (usual, modifiers) }
            return (KeyboardLayoutLayers.key(typing: character, in: layer) ?? usual, modifiers)
        }
        // The key it has where it was set types it here too. (On AZERTY and Czech keyboards what
        // the number row types is no digit, and macOS stores that for a shortcut of the user's.)
        if layer[usual] == character || layers.plain[usual] == character { return (usual, modifiers) }
        if withCommand {
            if let key = layers.key(typingSign: character) { return (key.code, modifiers) }
        } else if let code = KeyboardLayoutLayers.key(typing: character, in: layer) {
            return (code, modifiers)
        }
        let isCommandAlone = modifiers.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand]) == .maskCommand
        let inMenus = cyclesWindows || character == "`" ? cycleWindowsKey() : nil
        if character == "`", isCommandAlone, let code = KeyboardLayoutLayers.key(typing: character, in: layers.shift),
           layers.commandShift[code] != character || inMenus?.code == code,
           !layers.isLetterOrDigit(MenuKey(code: code, withShift: true)) {
            return (code, modifiers.union(.maskShift))
        }
        guard cyclesWindows, let inMenus else { return nil }
        return (inMenus.code, inMenus.modifiers)
    }

    /// The menus' key for ⌘`; where macOS does not say, the US one, which most layouts have it
    /// on, unless it is a letter's there.
    private func cycleWindowsKey() -> MenuKey? {
        guard let layers = layout?.currentLayers(askingTheMenu: true) else { return nil }
        guard layers.menu.isEmpty else { return layers.menuKey(of: "`") }
        let usKey = MenuKey(code: SystemShortcut.nextWindow.code)
        return layers.isLetterOrDigit(usKey) ? nil : usKey
    }

    /// What the key `code` is called on the layout in use: what it types (with Command held
    /// when the shortcut has Command), a letter in upper case. nil when there is no layout or
    /// the key types nothing that can be shown; the caller then uses the US name.
    func label(of code: CGKeyCode, withCommand: Bool) -> String? {
        guard let keys = currentKeys() else { return nil }
        if withCommand, let typed = keys.layers.command[code], let label = Self.label(from: typed) { return label }
        return keys.layers.plain[code].flatMap(Self.label(from:))
    }

    /// Reads the layout in use now, so the first shortcut does not translate its keys inside
    /// the button tap's callback. Called at launch.
    func warmUp() {
        _ = currentKeys()
    }

    // MARK: - The layout in use

    /// The keys of the layout in use: translated once per layout, again when its id changes.
    private func currentKeys() -> Keys? {
        guard let layout, let id = layout.currentLayoutID() else { return nil }
        if let cached, cached.layoutID == id { return cached.keys }
        guard let layers = layout.currentLayers(askingTheMenu: false) else { return nil }
        let keys = Keys(layers: layers)
        cached = (id, keys)
        return keys
    }

    // MARK: - Pure parts

    /// For each letter a…z the key that types it in `characters`: the US key when that is
    /// one of them (some layouts type a letter on two keys), else the lowest key code. The
    /// keypad is left out, as for the zoom keys.
    static func letterKeys(typing characters: [CGKeyCode: String]) -> [String: CGKeyCode] {
        var candidates: [String: [CGKeyCode]] = [:]
        for (code, typed) in characters where !AppZoomKeys.keypadKeyCodes.contains(code) {
            let letter = typed.lowercased()
            guard KeyCode.usLetterKeyCodes[letter] != nil else { continue }
            candidates[letter, default: []].append(code)
        }
        var result: [String: CGKeyCode] = [:]
        for (letter, codes) in candidates {
            if let usCode = KeyCode.usLetterKeyCodes[letter], codes.contains(usCode) {
                result[letter] = usCode
            } else {
                result[letter] = codes.min()
            }
        }
        return result
    }

    /// What a key types as its name: trimmed, a letter in upper case ("ß" stays: its upper
    /// case is two letters). nil for nothing, white space, control characters, the private
    /// codes of function keys, and for a mark alone, which needs a letter to sit on (Hebrew
    /// types one with the "\\" key).
    static func label(from typed: String) -> String? {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        for scalar in trimmed.unicodeScalars {
            if CharacterSet.controlCharacters.contains(scalar) { return nil }
            if (0xF700...0xF8FF).contains(scalar.value) { return nil }
        }
        if trimmed.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .nonspacingMark }) { return nil }
        let upper = trimmed.uppercased()
        return upper.count == trimmed.count ? upper : trimmed
    }

    // MARK: - Tests

    #if DEBUG
    /// The layout the lookups read; nil: none (US answers). Forgets what was translated.
    func setTestingLayout(_ layout: KeyboardLayoutSource?) {
        self.layout = layout
        cached = nil
    }
    #endif
}
