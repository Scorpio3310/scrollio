//
//  AppZoomKeys.swift
//  Mos
//
//  The keys of an app's zoom (⌘+ or ⌘= zooms in, ⌘− zooms out) on the keyboard layout in use.
//  Apps match these by the character a key types, and on many layouts "-" and "+" are on other
//  keys than on the US one (Slovenian and German QWERTZ: "-" where US has "/"): the US key
//  codes would not zoom out there. Used by the thumb wheel's "zoom".
//
//  What a key types is not all: macOS moves a menu's ⌘+ where a layout has no key for it
//  (⇧⌘ and the "]" key of a US keyboard on a Swiss one). So the menu's keys count, and what
//  the keys type only where macOS does not say.
//
//  `SystemKeyboardLayoutSource` below reads a layout for every lookup.
//

import Carbon.HIToolbox
import Cocoa

/// The keyboard layout in use, for the lookups of `KeyboardLayoutKeys`. The seam: tests pass a
/// fake layout.
protocol KeyboardLayoutSource {
    /// Identifies the layout in use; nil when there is none. Asked at every use, so it must be
    /// cheap.
    func currentLayoutID() -> String?
    /// What its keys type, and with `askingTheMenu` which keys its menus have for signs
    /// (`KeyboardLayoutLayers.menu`).
    func currentLayers(askingTheMenu: Bool) -> KeyboardLayoutLayers?
}

/// The layout macOS types with now (Text Input Sources and UCKeyTranslate). Main thread: the
/// input source functions want it.
struct SystemKeyboardLayoutSource: KeyboardLayoutSource {

    func currentLayoutID() -> String? { return Self.idInUse() }
    func currentLayers(askingTheMenu: Bool) -> KeyboardLayoutLayers? {
        return KeyboardLayoutInUse.shared.layers(askingTheMenu: askingTheMenu)
    }

    /// The input source's id with what else changes its keys: the type of the keyboard (on a
    /// Japanese one the same layout has "[", "=" and other signs on other keys, and both can
    /// be connected), and for a layout without Latin letters the Latin one beside it
    /// (`commandCharacters`).
    static func idInUse() -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let id = id(of: source) else { return nil }
        let latin = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()
        return "\(id) \(latin.flatMap(Self.id(of:)) ?? "-") \(keyboardType)"
    }

    /// The type of keyboard a layout is read for. The keys Scrollio sends say the same type
    /// (`ShortcutExecutor.shortcutKeyEvent`): an app reads a key by the type its event has.
    static var keyboardType: UInt32 { return UInt32(LMGetKbdType()) }

    /// What the keys of `source`, the layout in use, type for an app with Command held. The
    /// layout's own table says it except for Hebrew, Thai and some layouts of Indian scripts:
    /// macOS types those with the Latin layout beside them, and where that is a French one the
    /// table's key of ⌘A is ⌘Q. So an event of each key that types characters is asked too
    /// (none is posted), and counts where it says something: for a dead key ("`" on French) it
    /// says nothing.
    static func commandCharacters(of source: TISInputSource) -> [CGKeyCode: String] {
        var typed = characters(of: source, modifierKeyState: commandKeyState)
        // (Not the modifier keys: their events have no characters, and asking raises.)
        for code in KeyCode.layoutDependentKeys {
            guard let key = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { continue }
            key.flags = .maskCommand
            guard let event = NSEvent(cgEvent: key), event.type == .keyDown,
                  let characters = event.characters, !characters.isEmpty else { continue }
            typed[code] = characters
        }
        return typed
    }

    /// UCKeyTranslate's modifier state for "Command held" (the Carbon modifier bits, shifted).
    static let commandKeyState = UInt32(cmdKey >> 8) & 0xFF

    static func id(of source: TISInputSource) -> String? {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    /// Keys 0–127 of a layout, each translated with no modifier (or with `modifierKeyState`,
    /// see `commandKeyState`) and no dead-key state. Empty for an input source without layout
    /// data.
    static func characters(of source: TISInputSource, modifierKeyState: UInt32 = 0) -> [CGKeyCode: String] {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return [:] }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return [:] }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let keyboardType = Self.keyboardType
        var result: [CGKeyCode: String] = [:]
        var characters = [UniChar](repeating: 0, count: 4)
        for code in CGKeyCode(0)..<CGKeyCode(128) {
            var deadKeyState: UInt32 = 0
            var length = 0
            let status = UCKeyTranslate(
                layout, code, UInt16(kUCKeyActionDown), modifierKeyState, keyboardType,
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState,
                characters.count, &length, &characters
            )
            guard status == noErr, length > 0 else { continue }
            result[code] = String(utf16CodeUnits: characters, count: length)
        }
        return result
    }
}

/// The keys of ⌘-zoom on the layout in use. Main thread.
struct AppZoomKeys {

    /// The keypad's keys type "+", "-" and "=" on every layout; the apps' menus show the main
    /// keys, so the keypad is left out.
    static let keypadKeyCodes: Set<CGKeyCode> = Set([
        kVK_ANSI_KeypadDecimal, kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadPlus, kVK_ANSI_KeypadClear,
        kVK_ANSI_KeypadDivide, kVK_ANSI_KeypadEnter, kVK_ANSI_KeypadMinus, kVK_ANSI_KeypadEquals,
        kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4,
        kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9,
    ].map { CGKeyCode($0) })

    /// The app's. Under XCTest there is no layout, so the tests do not depend on the Mac's.
    static let shared = AppZoomKeys(layers: AppRuntime.isRunningXCTest ? { nil } : { .inUse() })

    /// The layout in use (tests give one). Without any the keys are the US ones.
    let layers: () -> KeyboardLayoutLayers?

    /// The key that zooms in or out; nil when the layout has none.
    func key(zoomingIn: Bool) -> MenuKey? {
        let layers = layers() ?? .us
        return layers.menuKey(of: zoomingIn ? "+" : "-") ?? Self.typedKey(zoomingIn: zoomingIn, on: layers)
    }

    /// By what the keys type with Command: "+" before "=", or "-". Pure.
    static func typedKey(zoomingIn: Bool, on layers: KeyboardLayoutLayers) -> MenuKey? {
        guard zoomingIn else { return layers.key(typingSign: "-") }
        return layers.key(typingSign: "+") ?? layers.key(typingSign: "=")
    }
}
