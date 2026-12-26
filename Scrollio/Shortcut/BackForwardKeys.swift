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
//  German keyboard, ⌘Š and ⌘Đ on a Slovenian one. There is no call that says which, so a
//  menu of Scrollio's own, shown nowhere, is asked key by key (`MenuKeyProbe`).
//

import Cocoa

/// The apps whose menu goes back and forward with ⌘[ and ⌘], and that ⌘← and ⌘→ do not move.
/// Each was looked at on macOS 27.3. The browsers are not among them: they know both.
enum BackForwardApps {

    static let withMenuKeys: Set<String> = [
        "com.apple.finder",
        "com.apple.systempreferences",
        "com.apple.Preview",
        "com.apple.Dictionary",
        "com.apple.Music",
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
    init(layoutID: @escaping () -> String?, read: @escaping () -> Codes? = { MenuKeyProbe().codes() }) {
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

/// Asks macOS which keys choose a menu's ⌘[ and ⌘]: a menu that is shown nowhere gets every
/// key of the main block with ⌘, and notes which of its two items each one chooses. The key
/// events go to that menu only; none is posted.
private final class MenuKeyProbe: NSObject {

    /// The keys that type characters. Return, Tab and Space (36, 48, 49) are none.
    private static let keyCodes = (CGKeyCode(0)...50).filter { ![36, 48, 49].contains($0) }

    private var chosen: String?

    func codes() -> BackForwardKeys.Codes? {
        let items = NSMenu()
        for character in ["[", "]"] {
            let item = NSMenuItem(title: character, action: #selector(choose(_:)), keyEquivalent: character)
            item.target = self
            items.addItem(item)
        }
        let top = NSMenuItem()
        top.submenu = items
        let menu = NSMenu()
        menu.addItem(top)

        var back: CGKeyCode?
        var forward: CGKeyCode?
        for code in Self.keyCodes where back == nil || forward == nil {
            guard let key = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { continue }
            key.flags = .maskCommand
            guard let event = NSEvent(cgEvent: key) else { continue }
            chosen = nil
            guard menu.performKeyEquivalent(with: event) else { continue }
            if chosen == "[", back == nil { back = code }
            if chosen == "]", forward == nil { forward = code }
        }
        guard let back, let forward else { return nil }
        return BackForwardKeys.Codes(back: back, forward: forward)
    }

    @objc private func choose(_ sender: NSMenuItem) {
        chosen = sender.title
    }
}
