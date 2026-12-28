//
//  SystemVolumeKeys.swift
//  Mos
//
//  The special keys of an Apple keyboard (volume, media, brightness), pressed as the keys
//  themselves would be: macOS changes the volume by its own step and shows its volume
//  display, hands the media keys to the app that plays, and changes the brightness.
//  The thumb wheel's "volume" function presses the volume keys (`SystemVolumeKeys`); the
//  listed actions of the Media and Display groups press theirs through the executor
//  (`SystemKey`, posted by `ShortcutExecutor.post`).
//

import Cocoa

/// A system-defined event of the keyboard's special keys, as an Apple keyboard sends it.
enum SystemDefinedKeyEvent {
    /// The system-defined event subtype of the keyboard's special keys (`NX_SUBTYPE_AUX_CONTROL_BUTTONS`).
    static let auxControlButtonsSubtype: Int16 = 8
    /// The key state in `data1`: `NX_KEYDOWN` and `NX_KEYUP`.
    static let keyDownState = 0x0A
    static let keyUpState = 0x0B

    /// `data1` of the key's event: the key type, then the state (`keyType << 16 | state << 8`).
    static func data1(keyType: Int, down: Bool) -> Int {
        return (keyType << 16) | ((down ? keyDownState : keyUpState) << 8)
    }

    /// What macOS takes with a volume key for a quarter of its step.
    static let quarterStepModifiers: NSEvent.ModifierFlags = [.option, .shift]

    /// The key's down or up event, marked as Scrollio's own (`ScrollioEventMarker`) like
    /// every key it posts. `modifiers`: the modifier keys it is pressed with.
    static func event(keyType: Int, down: Bool, modifiers: NSEvent.ModifierFlags = []) -> CGEvent? {
        let state = down ? keyDownState : keyUpState
        guard let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)).union(modifiers),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: auxControlButtonsSubtype,
            data1: data1(keyType: keyType, down: down),
            data2: -1
        ), let cgEvent = event.cgEvent else {
            return nil
        }
        cgEvent.setIntegerValueField(.eventSourceUserData, value: ScrollioEventMarker.syntheticCustom)
        return cgEvent
    }
}

/// One volume key.
enum SystemVolumeKey: Equatable {
    case up
    case down

    /// `NX_KEYTYPE_SOUND_UP` and `NX_KEYTYPE_SOUND_DOWN` (IOKit/hidsystem/ev_keymap.h).
    var keyType: Int {
        switch self {
        case .up: return 0
        case .down: return 1
        }
    }

    static let auxControlButtonsSubtype = SystemDefinedKeyEvent.auxControlButtonsSubtype
    static let keyDownState = SystemDefinedKeyEvent.keyDownState
    static let keyUpState = SystemDefinedKeyEvent.keyUpState

    /// `data1` of the key's event: the key type, then the state (`keyType << 16 | state << 8`).
    func data1(down: Bool) -> Int {
        return SystemDefinedKeyEvent.data1(keyType: keyType, down: down)
    }

    /// The key's down or up event, as the keyboard sends it, marked as Scrollio's own
    /// (`ScrollioEventMarker`) like every key it posts.
    func event(down: Bool) -> CGEvent? {
        return SystemDefinedKeyEvent.event(keyType: keyType, down: down)
    }
}

/// Presses volume keys. Main thread.
struct SystemVolumeKeys {
    /// Where the events go: to the system. The seam: tests replace it. Under XCTest it
    /// does nothing, whatever a test forgets to replace: nothing is posted and the volume
    /// does not change.
    var post: (CGEvent) -> Void = AppRuntime.isRunningXCTest
        ? { _ in }
        : { $0.post(tap: .cghidEventTap) }

    /// One press: the key goes down and up.
    func press(_ key: SystemVolumeKey) {
        if let down = key.event(down: true) { post(down) }
        if let up = key.event(down: false) { post(up) }
    }
}

/// The special key a listed action of the Media or Display group presses: one press, down
/// and up, as the key of an Apple keyboard sends it. The values are the key types of
/// IOKit/hidsystem/ev_keymap.h.
///
/// - Next and Previous Track are the keyboard's ⏩ and ⏪ keys (`NX_KEYTYPE_FAST`,
///   `NX_KEYTYPE_REWIND`): what F9 and F7 of an Apple keyboard send, which macOS takes as
///   the next and the previous track when the key is not held. (`NX_KEYTYPE_NEXT` and
///   `NX_KEYTYPE_PREVIOUS` come from no Apple keyboard.)
/// - Brightness changes the brightness of the Mac's built-in display, as the keys do. An
///   external display may ignore it, an Apple one too: a pressed key reaches such a
///   display by other ways than a posted one (Keyboard Maestro's author saw the same with
///   its own simulated key on a Studio Display).
enum SystemKey: Int, CaseIterable, Equatable {
    case volumeUp = 0          // NX_KEYTYPE_SOUND_UP
    case volumeDown = 1        // NX_KEYTYPE_SOUND_DOWN
    case brightnessUp = 2      // NX_KEYTYPE_BRIGHTNESS_UP
    case brightnessDown = 3    // NX_KEYTYPE_BRIGHTNESS_DOWN
    case mute = 7              // NX_KEYTYPE_MUTE
    case playPause = 16        // NX_KEYTYPE_PLAY
    case nextTrack = 19        // NX_KEYTYPE_FAST
    case previousTrack = 20    // NX_KEYTYPE_REWIND

    var keyType: Int {
        return rawValue
    }

    /// The listed action that presses this key.
    var shortcut: SystemShortcut.Shortcut {
        switch self {
        case .volumeUp: return SystemShortcut.volumeUp
        case .volumeDown: return SystemShortcut.volumeDown
        case .brightnessUp: return SystemShortcut.brightnessUp
        case .brightnessDown: return SystemShortcut.brightnessDown
        case .mute: return SystemShortcut.volumeMute
        case .playPause: return SystemShortcut.mediaPlayPause
        case .nextTrack: return SystemShortcut.mediaNextTrack
        case .previousTrack: return SystemShortcut.mediaPreviousTrack
        }
    }

    /// The key a listed action presses; nil for every other action.
    init?(shortcutIdentifier: String) {
        guard let key = Self.allCases.first(where: { $0.shortcut.identifier == shortcutIdentifier }) else {
            return nil
        }
        self = key
    }

    /// The key's down or up event, as the keyboard sends it.
    func event(down: Bool, modifiers: NSEvent.ModifierFlags = []) -> CGEvent? {
        return SystemDefinedKeyEvent.event(keyType: keyType, down: down, modifiers: modifiers)
    }
}
