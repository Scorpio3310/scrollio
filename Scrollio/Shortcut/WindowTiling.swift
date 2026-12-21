//
//  WindowTiling.swift
//  Scrollio
//
//  The four halves of Move & Resize (Left, Right, Top and Bottom Half). Their menu keys
//  are 🌐⌃ and an arrow, and macOS 26 takes no posted arrow for them (nor Home, End, Page
//  Up or Page Down), while it does take posted 🌐⌃F, C and R: Fill Screen, Center Window
//  and Return to Previous Size stay keys (`SystemShortcut`). A half is chosen in the
//  app's own menu instead: its item of Window › Move & Resize is found by its key (⌃ and
//  an arrow, with the other three arrows beside it in the same menu; never by its title,
//  which is in the app's language) and pressed through Accessibility. An app that has no
//  such item (no standard Window menu) gets its focused window set to that half of the
//  visible frame of its screen; so does one that has the item switched off, when the
//  window says that it can be moved and resized.
//
//  Accessibility to another app waits on that app: all of it runs on a serial queue of
//  its own, never on the main thread, each element with a short messaging timeout and all
//  of it within `WindowTiling.timeLimit` of the press. Under XCTest nothing reaches out
//  (`WindowTiling.shared` has no system, and the executor's seam does nothing). One line
//  per action in the `app` log: which way it went.
//

import Cocoa

/// A half of Move & Resize.
enum WindowHalf: CaseIterable, Equatable {
    case left, right, top, bottom

    /// The listed action's identifier (`SystemShortcut`).
    var identifier: String {
        switch self {
        case .left: return "windowLeftHalf"
        case .right: return "windowRightHalf"
        case .top: return "windowTopHalf"
        case .bottom: return "windowBottomHalf"
        }
    }

    init?(shortcutIdentifier: String) {
        guard let half = Self.allCases.first(where: { $0.identifier == shortcutIdentifier }) else { return nil }
        self = half
    }

    /// The arrow of its menu item's key, as Accessibility may give it: the virtual key
    /// code, the menu glyph (`kMenuLeftArrowGlyph` … of HIToolbox's Menus.h) or the
    /// character (`NSLeftArrowFunctionKey` …).
    var arrowKeyCode: Int {
        switch self {
        case .left: return 123
        case .right: return 124
        case .bottom: return 125
        case .top: return 126
        }
    }

    var arrowGlyph: Int {
        switch self {
        case .left: return 0x64
        case .right: return 0x65
        case .top: return 0x68
        case .bottom: return 0x6A
        }
    }

    var arrowCharacter: Int {
        switch self {
        case .left: return NSLeftArrowFunctionKey
        case .right: return NSRightArrowFunctionKey
        case .top: return NSUpArrowFunctionKey
        case .bottom: return NSDownArrowFunctionKey
        }
    }

    /// This half of `area`, in Accessibility's coordinates (origin at the top left, y
    /// down), in whole points: an odd width or height leaves its extra point to the right
    /// or the bottom half.
    func frame(in area: CGRect) -> CGRect {
        let halfWidth = (area.width / 2).rounded(.down)
        let halfHeight = (area.height / 2).rounded(.down)
        switch self {
        case .left: return CGRect(x: area.minX, y: area.minY, width: halfWidth, height: area.height)
        case .right: return CGRect(x: area.minX + halfWidth, y: area.minY, width: area.width - halfWidth, height: area.height)
        case .top: return CGRect(x: area.minX, y: area.minY, width: area.width, height: halfHeight)
        case .bottom: return CGRect(x: area.minX, y: area.minY + halfHeight, width: area.width, height: area.height - halfHeight)
        }
    }
}

/// A menu item's key as Accessibility gives it (`AXMenuItemCmd…`). Nil: not given.
struct MenuItemKey: Equatable {
    var virtualKey: Int?
    var character: String?
    var glyph: Int?
    /// `AXMenuItemCmdModifiers`: shift 1, option 2, control 4, "no command" 8; 0 (or none)
    /// is ⌘ alone (`kAXMenuItemModifier…`).
    var modifiers: Int?
    var isEnabled = true
}

/// One screen, in Cocoa's coordinates (origin at the bottom left of the primary screen).
struct ScreenArea: Equatable {
    let frame: CGRect
    let visibleFrame: CGRect
}

/// How a half was chosen.
enum WindowTilingWay: Equatable {
    /// The app's own menu item was pressed.
    case menu
    /// The app has no menu item for it: the focused window was set to the half's frame.
    case frame
    /// The same, for an app that has the menu item switched off.
    case frameAsItemIsOff
    /// Neither: why, in fixed words.
    case notPossible(String)

    var logText: String {
        switch self {
        case .menu: return "pressed the app's menu item"
        case .frame: return "set the window's frame (the app has no menu item for it)"
        case .frameAsItemIsOff: return "set the window's frame (the app's menu item is switched off)"
        case .notPossible(let why): return "not possible: \(why)"
        }
    }
}

/// What came of the half's item in the app's menu bar.
enum WindowMenuPress: Equatable {
    /// It was pressed. An app that did not say so in time has the press all the same and
    /// may still do it: the window's frame is not set as well.
    case pressed
    /// The app has it switched off. That is so for a window of a fixed size, and it is not
    /// known whether an app says it too until its menu was opened once: the window decides
    /// (`focusedWindowCanMoveAndResize`), not the item.
    case switchedOff
    /// The app has no such item, or it could not be pressed.
    case notFound

    /// What the app's answer to the press says. Pure.
    init(answer: AXError) {
        self = answer == .success || answer == .cannotComplete ? .pressed : .notFound
    }
}

/// What the halves need of the system. The real one is `AXWindowTilingSystem`; tests give
/// their own. Called on the tiling queue only.
protocol WindowTilingSystem: AnyObject {
    /// Presses the item of the app's menu bar for `half`. Looks no further (not found) once
    /// `isTooLate`.
    func pressMenuItem(for half: WindowHalf, ofProcess pid: pid_t, isTooLate: () -> Bool) -> WindowMenuPress
    /// Whether the app lets the size and the position of its focused window be set. False
    /// for a window of a fixed size, and when the app does not say so before `isTooLate`.
    func focusedWindowCanMoveAndResize(ofProcess pid: pid_t, isTooLate: () -> Bool) -> Bool
    /// The frame of the app's focused window, in Accessibility's coordinates; nil when it
    /// has none that can move (none, minimized, full screen).
    func focusedWindowFrame(ofProcess pid: pid_t) -> CGRect?
    /// Sets the frame of the app's focused window; false when it did not take it.
    func setFocusedWindowFrame(_ frame: CGRect, ofProcess pid: pid_t) -> Bool
}

final class WindowTiling {

    /// The one the executor uses (`ShortcutExecutor.tileWindow`). No system under XCTest.
    static let shared = WindowTiling(system: AppRuntime.isRunningXCTest ? nil : AXWindowTilingSystem())

    /// Nil: does nothing at all (under XCTest).
    let system: WindowTilingSystem?
    /// Where the Accessibility work runs, one action after the other.
    let queue: DispatchQueue
    private let frontAppPID: () -> pid_t?
    private let screens: () -> [ScreenArea]
    /// Seconds, monotonic. Tests give their own.
    private let clock: () -> TimeInterval
    private let log: (String) -> Void

    init(
        system: WindowTilingSystem?,
        queue: DispatchQueue = DispatchQueue(label: "com.nikklemenc.Scrollio.window-tiling", qos: .userInitiated),
        frontAppPID: @escaping () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier },
        screens: @escaping () -> [ScreenArea] = { NSScreen.screens.map { ScreenArea(frame: $0.frame, visibleFrame: $0.visibleFrame) } },
        clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        log: @escaping (String) -> Void = { AppSystemLog.note($0) }
    ) {
        self.system = system
        self.queue = queue
        self.frontAppPID = frontAppPID
        self.screens = screens
        self.clock = clock
        self.log = log
    }

    /// How long after its press a half may still happen. An app that answers slowly, or not
    /// at all, costs a messaging timeout per element: with a menu of many items the window
    /// jumped long after the press, and every half pressed meanwhile waited behind it.
    static let timeLimit: TimeInterval = 2

    /// Moves the window of the app in front to `half`. Main thread: what it reads of the app
    /// and the screens is read here; the Accessibility work goes to `queue`.
    func tile(_ half: WindowHalf) {
        guard let system else { return }
        let pid = frontAppPID()
        let screens = self.screens()
        let log = self.log
        let clock = self.clock
        let end = clock() + Self.timeLimit
        queue.async {
            let way: WindowTilingWay
            if let pid, pid != getpid() {
                way = Self.run(half, ofProcess: pid, screens: screens, system: system, isTooLate: { clock() > end })
            } else {
                // Scrollio's own windows are not moved: its menus answer on the main thread.
                way = .notPossible(pid == nil ? "no app in front" : "Scrollio is in front")
            }
            log(Self.logLine(half, way))
        }
    }

    /// The app's menu item; the window's frame when the app has none, or has it switched off
    /// for a window that can be moved and resized all the same. Nothing once `isTooLate`.
    static func run(
        _ half: WindowHalf, ofProcess pid: pid_t, screens: [ScreenArea], system: WindowTilingSystem,
        isTooLate: () -> Bool = { false }
    ) -> WindowTilingWay {
        let tooLate = WindowTilingWay.notPossible("the app took too long to answer")
        guard !isTooLate() else { return tooLate }
        let set: WindowTilingWay
        switch system.pressMenuItem(for: half, ofProcess: pid, isTooLate: isTooLate) {
        case .pressed:
            return .menu
        case .switchedOff:
            guard !isTooLate() else { return tooLate }
            guard system.focusedWindowCanMoveAndResize(ofProcess: pid, isTooLate: isTooLate) else {
                return isTooLate() ? tooLate : .notPossible("the app's menu item is switched off, and the window can't be moved and resized")
            }
            set = .frameAsItemIsOff
        case .notFound:
            set = .frame
        }
        guard !isTooLate() else { return tooLate }
        guard let window = system.focusedWindowFrame(ofProcess: pid) else {
            return .notPossible("no window that can move")
        }
        guard let area = visibleArea(for: window, screens: screens) else {
            return .notPossible("no screen")
        }
        guard !isTooLate() else { return tooLate }
        return system.setFocusedWindowFrame(half.frame(in: area), ofProcess: pid)
            ? set
            : .notPossible("the window did not take the frame")
    }

    static func logLine(_ half: WindowHalf, _ way: WindowTilingWay) -> String {
        return "Move & Resize: \(half.identifier) \(way.logText)"
    }

    // MARK: Pure logic

    /// The half a menu item's key stands for: Control and an arrow, and no other modifier
    /// (not ⌘, which is there unless "no command" is set; not ⇧, which the Arrange items
    /// add; not ⌥). 🌐 is not among the modifiers Accessibility gives.
    static func half(for key: MenuItemKey) -> WindowHalf? {
        let modifiers = key.modifiers ?? 0
        let control = 1 << 2, noCommand = 1 << 3, shift = 1 << 0, option = 1 << 1
        guard modifiers & control != 0, modifiers & noCommand != 0,
              modifiers & (shift | option) == 0 else { return nil }
        return WindowHalf.allCases.first { half in
            if let code = key.virtualKey, code == half.arrowKeyCode { return true }
            if let glyph = key.glyph, glyph == half.arrowGlyph { return true }
            if let character = key.character?.unicodeScalars.first, key.character?.unicodeScalars.count == 1,
               Int(character.value) == half.arrowCharacter { return true }
            return false
        }
    }

    /// The items of the halves in one menu's items: their indices, when all four are in
    /// it (the mark of Move & Resize, whatever its language); nil otherwise. The first of
    /// each wins.
    static func tilingItems(_ keys: [MenuItemKey]) -> [WindowHalf: Int]? {
        var found: [WindowHalf: Int] = [:]
        for (index, key) in keys.enumerated() {
            if let half = half(for: key), found[half] == nil {
                found[half] = index
            }
        }
        return found.count == WindowHalf.allCases.count ? found : nil
    }

    /// The visible frame (without the menu bar and the Dock) of the screen that holds the
    /// most of `window`, in Accessibility's coordinates; the first screen's when `window`
    /// is on none. `screens` in Cocoa's coordinates, the primary screen first (as
    /// `NSScreen.screens`).
    static func visibleArea(for window: CGRect, screens: [ScreenArea]) -> CGRect? {
        guard let primary = screens.first else { return nil }
        let top = primary.frame.maxY
        func flipped(_ rect: CGRect) -> CGRect {
            return CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
        }
        var best = primary
        var bestArea: CGFloat = 0
        for screen in screens {
            let overlap = flipped(screen.frame).intersection(window)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            if area > bestArea {
                best = screen
                bestArea = area
            }
        }
        return flipped(best.visibleFrame)
    }
}

/// The halves through Accessibility. Every call on the tiling queue.
final class AXWindowTilingSystem: WindowTilingSystem {

    /// How long one message to the app may take: an app that does not answer is left.
    static let messagingTimeout: Float = 0.5

    private static let itemAttributes = [
        kAXMenuItemCmdVirtualKeyAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdGlyphAttribute,
        kAXMenuItemCmdModifiersAttribute, kAXEnabledAttribute, kAXChildrenAttribute,
    ] as CFArray

    func pressMenuItem(for half: WindowHalf, ofProcess pid: pid_t, isTooLate: () -> Bool) -> WindowMenuPress {
        let app = AXUIElementCreateApplication(pid)
        guard let bar = element(kAXMenuBarAttribute, of: app) else { return .notFound }
        // The Window menu is near the end; the first is the Apple menu.
        for barItem in children(of: bar).dropFirst().reversed() {
            guard !isTooLate() else { return .notFound }
            for menu in children(of: barItem) {
                if let found = tilingItem(for: half, in: menu, depth: 0, isTooLate: isTooLate) {
                    guard found.isEnabled else { return .switchedOff }
                    guard !isTooLate() else { return .notFound }
                    AXUIElementSetMessagingTimeout(found.item, Self.messagingTimeout)
                    return WindowMenuPress(answer: AXUIElementPerformAction(found.item, kAXPressAction as CFString))
                }
            }
        }
        return .notFound
    }

    func focusedWindowCanMoveAndResize(ofProcess pid: pid_t, isTooLate: () -> Bool) -> Bool {
        guard let window = focusedWindow(ofProcess: pid) else { return false }
        AXUIElementSetMessagingTimeout(window, Self.messagingTimeout)
        for attribute in [kAXSizeAttribute, kAXPositionAttribute] {
            var isSettable = DarwinBoolean(false)
            guard !isTooLate(),
                  AXUIElementIsAttributeSettable(window, attribute as CFString, &isSettable) == .success,
                  isSettable.boolValue else { return false }
        }
        return true
    }

    func focusedWindowFrame(ofProcess pid: pid_t) -> CGRect? {
        guard let window = focusedWindow(ofProcess: pid),
              (value(kAXMinimizedAttribute, of: window) as? Bool) != true,
              (value("AXFullScreen", of: window) as? Bool) != true,
              let position = point(kAXPositionAttribute, of: window),
              let size = size(kAXSizeAttribute, of: window) else { return nil }
        return CGRect(origin: position, size: size)
    }

    func setFocusedWindowFrame(_ frame: CGRect, ofProcess pid: pid_t) -> Bool {
        guard let window = focusedWindow(ofProcess: pid) else { return false }
        var size = frame.size
        var origin = frame.origin
        guard let sizeValue = AXValueCreate(.cgSize, &size), let originValue = AXValueCreate(.cgPoint, &origin) else {
            return false
        }
        AXUIElementSetMessagingTimeout(window, Self.messagingTimeout)
        // Size, place, size again: a window may refuse a size that does not fit where it
        // still is.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        let placed = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, originValue) == .success
        let sized = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue) == .success
        return placed && sized
    }

    // MARK: Reading

    /// The half's item in `menu`, or in one of its submenus (one level down), and whether
    /// the app has it switched on. Nil: not there, or `isTooLate` before it was found.
    private func tilingItem(
        for half: WindowHalf, in menu: AXUIElement, depth: Int, isTooLate: () -> Bool
    ) -> (item: AXUIElement, isEnabled: Bool)? {
        let items = children(of: menu)
        var read: [(key: MenuItemKey, children: [AXUIElement])] = []
        for item in items {
            guard !isTooLate() else { return nil }
            read.append(itemValues(item))
        }
        if let found = WindowTiling.tilingItems(read.map(\.key)), let index = found[half] {
            return (items[index], read[index].key.isEnabled)
        }
        guard depth == 0 else { return nil }
        for entry in read {
            for submenu in entry.children {
                if let found = tilingItem(for: half, in: submenu, depth: depth + 1, isTooLate: isTooLate) {
                    return found
                }
            }
        }
        return nil
    }

    /// A menu item's key and children, in one message.
    private func itemValues(_ item: AXUIElement) -> (key: MenuItemKey, children: [AXUIElement]) {
        AXUIElementSetMessagingTimeout(item, Self.messagingTimeout)
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(item, Self.itemAttributes, AXCopyMultipleAttributeOptions(rawValue: 0), &values) == .success,
              let list = values as? [AnyObject], list.count == 6 else {
            return (MenuItemKey(), [])
        }
        // A missing attribute is an AXValue holding the error, which none of these casts takes.
        let key = MenuItemKey(
            virtualKey: list[0] as? Int,
            character: list[1] as? String,
            glyph: list[2] as? Int,
            modifiers: list[3] as? Int,
            isEnabled: (list[4] as? Bool) ?? true
        )
        return (key, Self.elements(list[5]))
    }

    private func focusedWindow(ofProcess pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        return element(kAXFocusedWindowAttribute, of: app) ?? element(kAXMainWindowAttribute, of: app)
    }

    private func value(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    private func element(_ attribute: String, of parent: AXUIElement) -> AXUIElement? {
        guard let value = value(attribute, of: parent), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        return Self.elements(value(kAXChildrenAttribute, of: element))
    }

    private static func elements(_ value: AnyObject?) -> [AXUIElement] {
        guard let list = value as? [AnyObject] else { return [] }
        return list.compactMap { item in
            CFGetTypeID(item) == AXUIElementGetTypeID() ? (item as! AXUIElement) : nil
        }
    }

    private func point(_ attribute: String, of element: AXUIElement) -> CGPoint? {
        guard let value = value(attribute, of: element), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private func size(_ attribute: String, of element: AXUIElement) -> CGSize? {
        guard let value = value(attribute, of: element), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }
}
