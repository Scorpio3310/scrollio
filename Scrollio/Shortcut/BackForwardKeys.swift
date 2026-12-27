//
//  BackForwardKeys.swift
//  Scrollio
//
//  The keys of Back and Forward in the app in front.
//
//  The listed actions press ⌘← and ⌘→, which every browser knows, on every keyboard layout.
//  Finder does not: the Go menu has ⌘[ and ⌘] there, and in Music ⌘← is the previous song.
//  In the apps of `BackForwardApps` the two actions press the keys of the app's menu instead.
//
//  They are pressed only in apps known to go back and forward with them. Elsewhere ⌘[ can be
//  something else: Xcode and other editors move lines to the left with it, Figma sends a
//  layer back.
//
//  Which keys these are depends on the layout. macOS moves a menu's ⌘[ and ⌘] to keys every
//  layout can type with ⌘ alone (`allowsAutomaticKeyEquivalentLocalization`): ⌘Ö and ⌘Ä on a
//  German keyboard, ⌘Š and ⌘Đ on a Slovenian one. macOS is asked which
//  (`KeyboardLayoutLayers.menuKey(of:)`). Where it does not say, or the key is a letter's
//  shortcut there (⌘] is ⌘I on Turkish F, and Get Info stands before Forward in Finder's
//  menus), ⌘← and ⌘→ are pressed as everywhere else.
//

import Cocoa

/// The apps whose menu goes back and forward with ⌘[ and ⌘], and that ⌘← and ⌘→ do not move.
/// Each was looked at on macOS 27.3. The browsers are not among them: they know both. Music,
/// TV, Books and Font Book have a Back and no Forward, and nothing else on ⌘]; ⌘← and ⌘→ are
/// the previous and the next song, chapter or typeface there. Never an app that edits with
/// these keys (Notes, Mail, Reminders, Freeform, Xcode), or has another command on them
/// (Calendar, Contacts).
enum BackForwardApps {

    static let withMenuKeys: Set<String> = [
        "com.apple.finder",
        "com.apple.systempreferences",
        "com.apple.Preview",
        "com.apple.Dictionary",
        "com.apple.Music",
        "com.apple.TV",
        "com.apple.FontBook",
        "com.apple.iBooksX",
    ]
}

/// The keys of a menu's ⌘[ and ⌘] on the keyboard layout in use. Main thread.
struct BackForwardKeys {

    /// The app's. Under XCTest it has no layout, and the two actions keep their arrows.
    static let shared = BackForwardKeys(layers: AppRuntime.isRunningXCTest ? { nil } : { .inUse() })

    /// The layout in use (tests give one).
    let layers: () -> KeyboardLayoutLayers?

    /// The key a listed action is sent with in the app `bundleIdentifier`; nil for every
    /// other action, in every other app, and where the layout has none: the action keeps its
    /// own. The app is asked for only when the action is one of the two.
    func key(for shortcutName: String, inApp bundleIdentifier: @autoclosure () -> String?) -> MenuKey? {
        let isBack = shortcutName == SystemShortcut.navigateBack.identifier
        guard isBack || shortcutName == SystemShortcut.navigateForward.identifier,
              let app = bundleIdentifier(), BackForwardApps.withMenuKeys.contains(app) else { return nil }
        return layers()?.menuKey(of: isBack ? "[" : "]")
    }
}
