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
//  German keyboard, ⌘Š and ⌘Đ on a Slovenian one. `MenuKeyProbe` (MenuKeys.swift) asks which.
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

/// The key codes of a menu's ⌘[ and ⌘] on the keyboard layout in use: found once per layout,
/// again when the layout changes (its id is compared at each use). Main thread.
final class BackForwardKeys {

    struct Codes: Equatable {
        var back: CGKeyCode
        var forward: CGKeyCode
    }

    /// The US keys "[" and "]".
    static let usCodes = Codes(back: 33, forward: 30)

    /// The app's instance. Under XCTest it has no layout and answers with the US keys.
    static let shared = BackForwardKeys(
        layoutID: AppRuntime.isRunningXCTest ? { nil } : { SystemKeyboardLayoutSource().currentLayoutID() }
    )

    private let layoutID: () -> String?
    private let read: () -> Codes?
    private var cached: (layoutID: String, codes: Codes)?

    /// - Parameters:
    ///   - layoutID: identifies the layout in use; nil when there is none.
    ///   - read: the keys on the layout in use; nil when macOS did not say.
    init(layoutID: @escaping () -> String?, read: @escaping () -> Codes? = { BackForwardKeys.menuCodes() }) {
        self.layoutID = layoutID
        self.read = read
    }

    /// The codes for the layout in use. Without an answer the US ones, and the next use asks
    /// again: right after a change of the layout macOS may not have moved the keys yet.
    func codes() -> Codes {
        guard let id = layoutID() else { return Self.usCodes }
        if let cached, cached.layoutID == id { return cached.codes }
        guard let codes = read() else { return Self.usCodes }
        cached = (id, codes)
        return codes
    }

    /// What macOS says; nil when a key is missing or needs Shift.
    private static func menuCodes() -> Codes? {
        let keys = MenuKeyProbe.keys(for: ["[", "]"])
        guard let back = keys["["], let forward = keys["]"], !back.withShift, !forward.withShift else { return nil }
        return Codes(back: back.code, forward: forward.code)
    }

    /// Reads the layout in use now, so the first Back does not do it inside the button tap's
    /// callback. Called at launch.
    func warmUp() {
        _ = codes()
    }

    /// The key a listed action is sent with in the app `bundleIdentifier`; nil for every
    /// other action and in every other app, where the action keeps its own. The app is asked
    /// for only when the action is one of the two.
    func keyCode(for shortcutName: String, inApp bundleIdentifier: @autoclosure () -> String?) -> CGKeyCode? {
        let isBack = shortcutName == SystemShortcut.navigateBack.identifier
        guard isBack || shortcutName == SystemShortcut.navigateForward.identifier,
              let app = bundleIdentifier(), BackForwardApps.withMenuKeys.contains(app) else { return nil }
        return isBack ? codes().back : codes().forward
    }
}
