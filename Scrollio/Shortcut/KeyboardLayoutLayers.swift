//
//  KeyboardLayoutLayers.swift
//  Scrollio
//
//  What one keyboard layout types, layer by layer (no modifier, Shift, Command, Shift and
//  Command), and the key that types a character there. For the suggested shortcuts of an
//  app's Shortcut Ring (`ShortcutRingSuggestions`), which store a shortcut as the
//  characters of a US keyboard and become keys only when they fill a ring: on Slovenian
//  or German QWERTZ "z" is the US Y key, "-" the US "/" key, "=" is Shift-0 and "[" needs
//  Option.
//
//  A place filled from a suggestion keeps the shortcut's US form and finds its key again on
//  the layout in use whenever it runs or is shown (`ShortcutRingPlace.inUse`). The Option
//  layer is never asked (Option changes the character on a Mac, and a shortcut with an Option
//  it did not have is another shortcut).
//
//  `KeyboardLayoutInUse` is the one place that reads the layout in use, once per layout, and
//  every lookup goes through it: the ring, the listed actions and key names
//  (`KeyboardLayoutKeys`), Back and Forward (`BackForwardKeys`) and the thumb wheel's zoom
//  (`AppZoomKeys`). The keys of signs in a menu are here too (`menuKey(of:)`), with the one
//  rule of these lookups: a key found for a sign is never pressed when it is the shortcut of a
//  letter or a digit on the layout (`isLetterOrDigit`). (A suggested ring's key for an app
//  whose menu macOS is not asked about is the key that types the sign, as before.)
//

import Carbon.HIToolbox
import Cocoa

struct KeyboardLayoutLayers: Equatable {

    /// Key code → what the key types with no modifier.
    var plain: [CGKeyCode: String]
    /// … with Shift held.
    var shift: [CGKeyCode: String]
    /// … with Command held (what an app compares a ⌘ shortcut with; some layouts change
    /// under Command, "Dvorak - QWERTY ⌘" and the non-Latin ones).
    var command: [CGKeyCode: String]
    /// … with Shift and Command held.
    var commandShift: [CGKeyCode: String]
    /// The character of a menu's ⌘ shortcut → the key macOS gives it on this layout
    /// (`MenuKeyProbe`), for `menuCharacters`. Only the layout in use can be asked: empty for
    /// every other, and where macOS did not say.
    var menu: [String: MenuKey] = [:]
    /// ⌘ types with another layout than the letters do (`withCommand(typing:)`): what the
    /// other two layers type is not to be looked for with ⌘.
    var latinUnderCommand = false

    /// The characters macOS is asked for: those of the suggested shortcuts that are in their
    /// app's menu, Back and Forward, the zoom, and "`" ("Cycle Through Windows").
    static let menuCharacters = ["[", "]", "<", ">", "+", "-", "`"]

    // MARK: - Layouts

    /// The US layout's main block: the layout the suggestions are written for, and what a
    /// fill uses when no layout can be read (and under XCTest, so that the tests do not
    /// depend on the Mac's layout).
    static let us: KeyboardLayoutLayers = {
        let keys: [(CGKeyCode, String, String)] = [
            (0, "a", "A"), (1, "s", "S"), (2, "d", "D"), (3, "f", "F"), (4, "h", "H"), (5, "g", "G"),
            (6, "z", "Z"), (7, "x", "X"), (8, "c", "C"), (9, "v", "V"), (11, "b", "B"), (12, "q", "Q"),
            (13, "w", "W"), (14, "e", "E"), (15, "r", "R"), (16, "y", "Y"), (17, "t", "T"),
            (18, "1", "!"), (19, "2", "@"), (20, "3", "#"), (21, "4", "$"), (22, "6", "^"), (23, "5", "%"),
            (24, "=", "+"), (25, "9", "("), (26, "7", "&"), (27, "-", "_"), (28, "8", "*"), (29, "0", ")"),
            (30, "]", "}"), (31, "o", "O"), (32, "u", "U"), (33, "[", "{"), (34, "i", "I"), (35, "p", "P"),
            (37, "l", "L"), (38, "j", "J"), (39, "'", "\""), (40, "k", "K"), (41, ";", ":"), (42, "\\", "|"),
            (43, ",", "<"), (44, "/", "?"), (45, "n", "N"), (46, "m", "M"), (47, ".", ">"), (50, "`", "~"),
        ]
        var plain: [CGKeyCode: String] = [:]
        var shift: [CGKeyCode: String] = [:]
        for (code, unshifted, shifted) in keys {
            plain[code] = unshifted
            shift[code] = shifted
        }
        return KeyboardLayoutLayers(plain: plain, shift: shift, command: plain, commandShift: shift)
    }()

    /// The four layers of an input source (UCKeyTranslate, keys 0–127, no dead keys); nil
    /// for one without layout data.
    static func of(_ source: TISInputSource) -> KeyboardLayoutLayers? {
        let plain = SystemKeyboardLayoutSource.characters(of: source)
        guard !plain.isEmpty else { return nil }
        let shiftState = UInt32(shiftKey >> 8) & 0xFF
        let commandState = SystemKeyboardLayoutSource.commandKeyState
        return KeyboardLayoutLayers(
            plain: plain,
            shift: SystemKeyboardLayoutSource.characters(of: source, modifierKeyState: shiftState),
            command: SystemKeyboardLayoutSource.characters(of: source, modifierKeyState: commandState),
            commandShift: SystemKeyboardLayoutSource.characters(of: source, modifierKeyState: commandState | shiftState)
        )
    }

    /// The layout macOS types with now, without the menu's keys. Main thread (the input
    /// source functions want it). With Hebrew, Thai and some layouts of Indian scripts macOS
    /// types a ⌘ shortcut with the Latin layout beside them, whatever their own table says
    /// (`SystemKeyboardLayoutSource.commandCharacters`).
    static func current() -> KeyboardLayoutLayers? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(), let layers = of(source) else { return nil }
        guard SystemKeyboardLayoutSource.commandCharacters(of: source) != layers.command,
              let latin = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let beside = of(latin) else { return layers }
        return layers.withCommand(typing: beside)
    }

    /// These keys while no ⌘ is held, those of `latin` while it is. (Where `latin` drops Shift
    /// under Command, the key gets what it types with Shift alone, so that no sign is looked
    /// for in the other layout.)
    func withCommand(typing latin: KeyboardLayoutLayers) -> KeyboardLayoutLayers {
        var layers = self
        layers.command = latin.command
        layers.commandShift = latin.commandShift.merging(
            latin.shift.filter { latin.commandShift[$0.key] == latin.command[$0.key] }
        ) { $1 }
        layers.latinUnderCommand = true
        return layers
    }

    /// The layout in use, with the menu's keys (`KeyboardLayoutInUse`).
    static func inUse() -> KeyboardLayoutLayers? {
        return KeyboardLayoutInUse.shared.layers()
    }

    /// The id of the layout macOS types with now (`SystemKeyboardLayoutSource`, as for every
    /// other lookup): what tells one layout from another without translating a key. Nil when
    /// there is none, and off the main thread.
    static func idInUse() -> String? {
        guard Thread.isMainThread else { return nil }
        return SystemKeyboardLayoutSource.idInUse()
    }

    // MARK: - The keys of signs

    /// Whether ⌘ (⇧⌘) with this key is the shortcut of a letter or a digit on this layout: ⌘
    /// with the US "`" key is ⌘W on Turkish F. Such a key is never pressed for a sign.
    func isLetterOrDigit(_ key: MenuKey) -> Bool {
        let typed = key.withShift ? commandShift[key.code] ?? shift[key.code] : underCommand[key.code]
        guard let typed else { return false }
        return KeyCode.usLetterKeyCodes[typed.lowercased()] != nil || Self.usDigitKeyCodes[typed] != nil
    }

    private var underCommand: [CGKeyCode: String] { return command.isEmpty ? plain : command }

    /// The key that chooses a menu's ⌘ and `character` (one of `menuCharacters`); nil when
    /// macOS did not say, and for the key of a letter or a digit: ⌘] is on the I of Turkish F,
    /// where ⌘I comes first in Finder's menus. ⌘+ goes without Shift where its key types "="
    /// with ⌘, as people press it: macOS takes ⌘= for a menu's ⌘+ there, and an app that has
    /// ⌘= gets that. Not on a layout without Latin letters (Russian, Hebrew): there only ⇧⌘=
    /// is ⌘+.
    func menuKey(of character: String) -> MenuKey? {
        guard var key = menu[character] else { return nil }
        if character == "+", command[key.code] == "=", Self.key(typing: "a", in: plain) != nil { key.withShift = false }
        return isLetterOrDigit(key) ? nil : key
    }

    /// A sign without Shift on the key of a digit ("+" on the 1 of a Czech keyboard).
    func isSignOnADigitsKey(_ key: MenuKey) -> Bool {
        return !key.withShift && shift[key.code].map { Self.usDigitKeyCodes[$0] != nil } ?? false
    }

    /// The key that types `sign` with ⌘ alone, where macOS did not say which one a menu has.
    /// Not one that types a digit with Shift: macOS takes the digit there ("+" is on the 1 of
    /// a Czech keyboard, and ⌘ with it is ⌘1).
    func key(typingSign sign: String) -> MenuKey? {
        return underCommand
            .filter { code, typed in
                typed == sign && KeyCode.layoutDependentKeys.contains(code)
                    && !(shift[code].map { Self.usDigitKeyCodes[$0] != nil } ?? false)
            }
            .map(\.key)
            .min()
            .map { MenuKey(code: $0) }
    }

    // MARK: - Lookups

    /// The key that types `character` in `layer`: the lowest key code, the keypad left out
    /// (the apps' menus show the main keys). Nil when no key types it.
    static func key(typing character: String, in layer: [CGKeyCode: String]) -> CGKeyCode? {
        return layer
            .filter { $0.value == character && !AppZoomKeys.keypadKeyCodes.contains($0.key) }
            .map(\.key)
            .min()
    }

    /// The key a shortcut with `character` (a US key's unshifted character) and `modifiers`
    /// is sent with on this layout, and the modifiers it is sent with: the same ones, Shift
    /// added when the layout types the character only with Shift, Shift taken away when the
    /// layout types without Shift what the US shortcut typed with it (⇧⌘. is ⌘> on US, and
    /// ">" has a key of its own elsewhere). Nil when the layout types the character only
    /// with Option, or not at all: the shortcut cannot be sent as itself there.
    ///
    /// - A letter: the key that types it, with Command held when the shortcut has Command
    ///   (`KeyboardLayoutKeys`); the US key when the layout has none.
    /// - A digit: the key that types it without Shift (its US key where that types it;
    ///   Hungarian's "0" is left of 1); its US key where no key does (AZERTY types the
    ///   digits with Shift, and ⌘1 is the US key there, as for the listed shortcuts).
    /// - ⌘= and ⌘- (zoom): the keys `AppZoomKeys` finds, "+" before "=" without Shift,
    ///   where the layout has them under Command alone; else as any other sign.
    /// - Any other sign: the key that types it (with Shift as said).
    /// - Never ⌘ or ⇧⌘ with the key that is "`" on US (`windowSwitchingKeyCode`) unless
    ///   the shortcut is that key on US too: those are macOS's "Move focus to next window"
    ///   and back, and a sent shortcut goes through them. On ISO German or Slovenian that
    ///   key types "<" and ">", so ⇧⌘, and ⇧⌘. (zoom in Notes) would switch windows.
    func key(for character: String, modifiers: CGEventFlags) -> (code: CGKeyCode, modifiers: CGEventFlags)? {
        guard let key = resolvedKey(for: character, modifiers: modifiers),
              !Self.switchesWindows(key, insteadOf: character) else { return nil }
        return key
    }

    /// The key macOS gives a shortcut in an app's menu on this layout: `character` as the
    /// menu has it ("[", "+", or a US key's unshifted character with ⇧ in `modifiers`), with
    /// ⌘ or ⇧⌘. macOS moves many of them (⌘[ is ⌘Ö on German, ⇧⌘. stays the "." key although
    /// ">" is another there), and what a key types does not say where to. Nil for every
    /// other shortcut and when macOS did not say.
    func menuKey(for character: String, modifiers: CGEventFlags) -> (code: CGKeyCode, modifiers: CGEventFlags)? {
        let withShift = modifiers == [.maskShift, .maskCommand]
        guard withShift || modifiers == .maskCommand,
              let key = menuKey(of: withShift ? Self.usShifted[character] ?? character : character) else { return nil }
        let sent = (code: key.code, modifiers: key.modifiers)
        return Self.switchesWindows(sent, insteadOf: character) ? nil : sent
    }

    private static func switchesWindows(
        _ key: (code: CGKeyCode, modifiers: CGEventFlags), insteadOf character: String
    ) -> Bool {
        let switchesWindows: [CGEventFlags] = [.maskCommand, [.maskShift, .maskCommand]]
        return key.code == windowSwitchingKeyCode && switchesWindows.contains(key.modifiers)
            && us.plain[windowSwitchingKeyCode] != character
    }

    /// The key macOS's "Move focus to next window" is on (⌘ with it; ⇧⌘ goes back): "`"
    /// left of 1 on US, beside the left Shift on ISO keyboards.
    static let windowSwitchingKeyCode: CGKeyCode = 50

    private func resolvedKey(for character: String, modifiers: CGEventFlags) -> (code: CGKeyCode, modifiers: CGEventFlags)? {
        let withCommand = modifiers.contains(.maskCommand)
        let unshiftedLayer = withCommand && !command.isEmpty ? command : plain
        // (Under Command many layouts drop Shift's characters, US among them: ⇧⌘. reads
        // "." there. So the Shift layer without Command is asked too.)
        let shiftedLayers = withCommand ? [commandShift, shift] : [shift]

        if let usCode = KeyCode.usLetterKeyCodes[character] {
            let code = KeyboardLayoutKeys.letterKeys(typing: unshiftedLayer)[character]
                ?? KeyboardLayoutKeys.letterKeys(typing: plain)[character]
                ?? usCode
            return (code, modifiers)
        }
        if let digit = Self.usDigitKeyCodes[character] {
            guard unshiftedLayer[digit] != character, let code = Self.key(typing: character, in: unshiftedLayer) else {
                return (digit, modifiers)
            }
            return (code, modifiers)
        }
        if modifiers == .maskCommand, character == "=" || character == "-" {
            if let key = AppZoomKeys.typedKey(zoomingIn: character == "=", on: self) {
                return (key.code, modifiers)
            }
        }

        var wanted = character
        var sent = modifiers
        if modifiers.contains(.maskShift), let shifted = Self.usShifted[character] {
            wanted = shifted
            sent.remove(.maskShift)
        }
        if let code = Self.key(typing: wanted, in: unshiftedLayer) {
            return (code, sent)
        }
        for layer in shiftedLayers {
            if let code = Self.key(typing: wanted, in: layer) {
                return (code, sent.union(.maskShift))
            }
        }
        return nil
    }

    /// What a US sign key types with Shift ("=" → "+", "." → ">").
    static let usShifted: [String: String] = {
        var shifted: [String: String] = [:]
        for (code, character) in us.plain where us.shift[code] != nil && KeyCode.usLetterKeyCodes[character] == nil {
            shifted[character] = us.shift[code]
        }
        return shifted
    }()

    /// The digit keys of the main block.
    static let usDigitKeyCodes: [String: CGKeyCode] = [
        "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, "0": 29,
    ]
}

/// The keyboard layout in use: read once per layout and kept for every lookup. A read takes
/// about a millisecond; asking for the id, which is done at each call, is cheap enough for
/// the callback of an event tap.
final class KeyboardLayoutInUse {

    static let shared = KeyboardLayoutInUse(
        id: { SystemKeyboardLayoutSource.idInUse() },
        read: { KeyboardLayoutLayers.current() },
        menuKeys: { MenuKeyProbe.keys(for: KeyboardLayoutLayers.menuCharacters, on: $0) }
    )

    private let id: () -> String?
    private let read: () -> KeyboardLayoutLayers?
    private let menuKeys: (KeyboardLayoutLayers) -> [String: MenuKey]
    /// The layout that was read last (under `lock`: it is written on the main thread and may
    /// be asked for from another).
    private var last: (id: String, layers: KeyboardLayoutLayers)?
    private let lock = NSLock()

    init(id: @escaping () -> String?, read: @escaping () -> KeyboardLayoutLayers?,
         menuKeys: @escaping (KeyboardLayoutLayers) -> [String: MenuKey]) {
        self.id = id
        self.read = read
        self.menuKeys = menuKeys
    }

    /// The layout macOS types with now; nil when there is none. With the keys of its menus,
    /// unless `askingTheMenu` is false; a call without an answer is made again at the next
    /// use. Off the main thread nothing is asked (the input source functions want the main
    /// thread): the layout read last, if any.
    func layers(askingTheMenu: Bool = true) -> KeyboardLayoutLayers? {
        lock.lock()
        var known = last
        lock.unlock()
        guard Thread.isMainThread else { return known?.layers }
        guard let id = id() else { return nil }
        if known?.id != id {
            guard let layers = read() else { return nil }
            known = (id, layers)
        } else if !askingTheMenu || known?.layers.menu.isEmpty == false {
            return known?.layers
        }
        if askingTheMenu, let layers = known?.layers { known?.layers.menu = menuKeys(layers) }
        lock.lock()
        last = known
        lock.unlock()
        return known?.layers
    }
}
