//
//  TestSupport.swift
//  ScrollioTests
//
//  What several test classes share.
//

import XCTest
@testable import Scrollio_Debug

/// The app's own look-up of a text (`LocalizedText`), for the tests: Foundation's function of
/// the same name is in sight here too, and the compiler would not choose between them.
func NSLocalizedString(_ key: String, comment: String) -> String {
    return LocalizedText.string(forKey: key)
}

/// A `UserDefaults` store of a test's own, kept in a folder of the temporary directory that
/// is removed when the test ends.
///
/// Why not `UserDefaults(suiteName: "ScrollioTests.<area>.<UUID>")`: the preferences daemon
/// keeps a file for such a suite in ~/Library/Preferences also after
/// `removePersistentDomain(forName:)` emptied it. The suite left about 170 of them in the
/// home folder at every run. A suite named by an absolute path is stored at that path
/// (`<path>.plist`), so it goes with its folder.
///
///     let defaults = TestDefaults.make(for: self)          // in setUp or in a test
///
/// Without a test at hand (a helper object that outlives no test), keep the store itself:
/// it removes its folder when it is let go, or when `remove()` is called.
final class TestDefaults {

    let defaults: UserDefaults
    /// The suite's name (a path), for the calls that take one: `persistentDomain(forName:)`.
    let suiteName: String
    private var folder: URL?

    init() {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScrollioTests-defaults-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            XCTFail("could not make a folder for a test's settings: \(error)")
        }
        self.folder = folder
        suiteName = folder.appendingPathComponent("suite").path
        // Nil only for the app's own domain and the global one, which a path never is.
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        remove()
    }

    /// A new, empty store that is removed when `test` ends.
    static func make(for test: XCTestCase) -> UserDefaults {
        return makeStore(for: test).defaults
    }

    /// The same, with the suite's name.
    static func makeStore(for test: XCTestCase) -> TestDefaults {
        let store = TestDefaults()
        test.addTeardownBlock { store.remove() }
        return store
    }

    /// Empties the store and removes its folder. Safe to call twice.
    func remove() {
        guard let folder else { return }
        self.folder = nil
        defaults.removePersistentDomain(forName: suiteName)
        // The daemon has taken the removal before the folder goes: it writes nothing after.
        CFPreferencesAppSynchronize(suiteName as CFString)
        try? FileManager.default.removeItem(at: folder)
    }

    /// The file a suite of this store is kept in, for the tests of the helper itself.
    var fileURL: URL {
        return URL(fileURLWithPath: suiteName + ".plist")
    }
}

/// What `Options.readOptions()` replaces in the shared settings besides the scroll
/// options: taken before a test reads settings from a store of its own, put back after it,
/// so the test leaves the shared object as it found it.
struct OptionsSnapshot {
    private let hideStatusItem = Options.shared.general.hideStatusItem
    private let bindings = Options.shared.buttons.binding
    private let allowlist = Options.shared.application.allowlist
    private let applications = Options.shared.application.applications
    private let gesture = Options.shared.gesture
    private let logiWheel = Options.shared.logiWheel
    private let logiMouse = Options.shared.logiMouse
    private let thumbWheel = Options.shared.thumbWheel
    private let ring = Options.shared.ring
    private let reversesScreenZoom = Options.shared.reversesScreenZoom

    func restore() {
        let options = Options.shared
        if options.general.hideStatusItem != hideStatusItem {
            options.general.hideStatusItem = hideStatusItem
        }
        options.buttons.binding = bindings
        ButtonUtils.shared.invalidateCache()
        options.application.allowlist = allowlist
        options.application.applications = applications
        options.gesture = gesture
        options.logiWheel = logiWheel
        options.logiMouse = logiMouse
        options.thumbWheel = thumbWheel
        options.ring = ring
        options.reversesScreenZoom = reversesScreenZoom
    }
}

/// The helper itself: its store is a file in the temporary folder, never one in
/// ~/Library/Preferences, and nothing of it is left when it is removed.
final class TestDefaultsTests: XCTestCase {

    func testTheStoreIsKeptInATemporaryFolderAndGoesWithIt() throws {
        let store = TestDefaults()
        let folder = store.fileURL.deletingLastPathComponent()
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        XCTAssertTrue(folder.resolvingSymlinksInPath().path.hasPrefix(temporary), "in the temporary directory")
        XCTAssertFalse(store.suiteName.contains("/Library/Preferences/"))

        store.defaults.set(7, forKey: "value")
        XCTAssertTrue(CFPreferencesAppSynchronize(store.suiteName as CFString))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL.path), "the store is the file at the suite's path")
        XCTAssertEqual(store.defaults.persistentDomain(forName: store.suiteName)?["value"] as? Int, 7)

        store.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "the folder is gone")
        store.remove()   // a second time does nothing
    }

    func testAStoreMadeForATestIsEmptyAndItsOwn() {
        let first = TestDefaults.makeStore(for: self)
        let second = TestDefaults.makeStore(for: self)
        XCTAssertNotEqual(first.suiteName, second.suiteName)
        first.defaults.set("a", forKey: "key")
        XCTAssertNil(second.defaults.persistentDomain(forName: second.suiteName)?["key"])
        XCTAssertNil(UserDefaults.standard.persistentDomain(forName: first.suiteName)?["other"])
    }
}

/// The one switch of the render tests. They draw panes, the Welcome Guide and the two
/// demos off screen and write PNG files for a look at them (the windows of the README's
/// pictures are shown for a moment: `photograph`); they only run when asked to:
///
///     TEST_RUNNER_SCROLLIO_SHOTS_DIR=<folder> xcodebuild … test -only-testing:ScrollioTests/<Class>
///
/// xcodebuild hands a variable to the tests only when its name begins with `TEST_RUNNER_`,
/// and strips that prefix: inside the tests it is `SCROLLIO_SHOTS_DIR`. (There were four
/// different names, two of them documented without the prefix.)
enum RenderShots {

    /// The variable as the test process sees it.
    static let variable = "SCROLLIO_SHOTS_DIR"

    /// The appearances to draw, with what their pictures' names end in. Another language than
    /// English is looked at for its texts, which are the same in both: light alone, in half
    /// the time.
    static let appearances: [(String, NSAppearance.Name)] = Bundle.main.preferredLocalizations.first == "en"
        ? [("light", .aqua), ("dark", .darkAqua)] : [("light", .aqua)]

    /// The folder the pictures go to (made if needed), or a skip that says how to ask.
    /// - Parameters:
    ///   - what: what would be rendered, for the skip's text ("the Mouse tab").
    ///   - subfolder: a folder of its own inside it, for tests whose file names are plain
    ///     words that another test might use too.
    static func directory(for what: String, subfolder: String? = nil) throws -> URL {
        guard let folder = ProcessInfo.processInfo.environment[variable], !folder.isEmpty else {
            throw XCTSkip("set TEST_RUNNER_\(variable) to a folder to render \(what)")
        }
        var directory = URL(fileURLWithPath: folder, isDirectory: true)
        if let subfolder {
            directory.appendPathComponent(subfolder, isDirectory: true)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Shows a window for a moment, over a plain backdrop of its own (the sidebar's glass
    /// lets through what is behind it), and writes what the window server draws of it, at 2x
    /// with its shadow: the materials, the sidebar and the title bar too, which draw nothing
    /// off screen. The test host is not activated, so the app in use keeps the keyboard.
    static func photograph(_ window: NSWindow, to url: URL) throws {
        guard let screen = NSScreen.screens.first(where: { $0.backingScaleFactor == 2 }) else {
            throw XCTSkip("the pictures of whole windows need a Retina display that is awake")
        }
        // A process may capture its own windows without any permission. The SDK no longer
        // offers the function to Swift, so it is looked up by name.
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let anywhere = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        let capture = unsafeBitCast(try XCTUnwrap(dlsym(anywhere, "CGWindowListCreateImage")), to: Capture.self)

        window.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - window.frame.width / 2,
                                      y: screen.visibleFrame.midY - window.frame.height / 2))
        let dark = window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let backdrop = NSWindow(contentRect: window.frame.insetBy(dx: -60, dy: -60), styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.backgroundColor = dark
            ? NSColor(srgbRed: 0.10, green: 0.08, blue: 0.16, alpha: 1)
            : NSColor(srgbRed: 0.93, green: 0.91, blue: 0.98, alpha: 1)
        for shown in [backdrop, window] {
            shown.level = .floating
            shown.orderFrontRegardless()
        }
        defer {
            window.orderOut(nil)
            backdrop.orderOut(nil)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.8))

        let includingWindow: UInt32 = 1 << 3, bestResolution: UInt32 = 1 << 3
        let image = try XCTUnwrap(capture(.null, includingWindow, UInt32(window.windowNumber), bestResolution)).takeRetainedValue()
        let png = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: url)
    }
}

/// Finds text that does not fit where it stands, in the views a render test draws: a label or
/// a button narrower than its words, a wrapped text with a line too many for its height, and
/// text that lies over other text or past the edge of what holds it. A look at the pictures
/// is still needed for what a view draws by itself (key caps, the ring, the previews).
///
/// Each find is a line of `text-fit.tsv` beside the pictures: the picture, what is wrong, the
/// view's place in the tree, the points it needs and has, the text. Long names of the
/// fixtures are cut on purpose, in English too: `scripts/localize.py fit <folder> <folder of
/// the English run>` leaves those out.
enum TextFit {

    /// What is wrong with a text, and by how much.
    struct Find: Equatable {
        enum Kind: String { case cut, lines, over, outside }
        let kind: Kind
        let path: String
        let needs: CGFloat
        let has: CGFloat
        let text: String
    }

    private static let slack: CGFloat = 1.01
    private static let unnamed = NSButton(frame: .zero).title

    static func finds(in root: NSView) -> [Find] {
        var finds: [Find] = []
        var texts: [(path: String, rect: NSRect, text: String, view: NSView)] = []
        // `clip`: the width there is; `visible`: what can be seen of it, for what lies over what.
        func walk(_ view: NSView, _ path: String, clip: NSRect, visible: NSRect) {
            guard !view.isHidden, view.alphaValue > 0, view.bounds.width > 0, view.bounds.height > 0 else { return }
            let frame = root.convert(view.bounds, from: view)
            var clip = clip, visible = visible
            if view is NSClipView {
                visible = visible.intersection(frame)
                // What a scroll view hides can be scrolled to: only its width holds.
                clip = NSRect(x: frame.minX, y: -100_000, width: frame.width, height: 200_000)
            }
            if let (text, needed) = need(of: view), !text.isEmpty {
                let has = view.alignmentRect(forFrame: view.bounds)
                if needed.width > max(has.width, view.bounds.width) + slack {
                    finds.append(Find(kind: .cut, path: path, needs: needed.width, has: view.bounds.width, text: text))
                } else if needed.height > view.bounds.height + slack {
                    finds.append(Find(kind: .lines, path: path, needs: needed.height, has: view.bounds.height, text: text))
                }
                let drawn = root.convert(textRect(of: view, needed: needed), from: view)
                if drawn.minX < clip.minX - 2 || drawn.maxX > clip.maxX + 2 {
                    finds.append(Find(kind: .outside, path: path, needs: drawn.maxX, has: clip.maxX, text: text))
                }
                texts.append((path, drawn.intersection(visible), text, view))
            }
            guard !(view is NSTextField), !(view is NSButton), !(view is NSSegmentedControl) else { return }
            for (index, child) in view.subviews.enumerated() {
                walk(child, "\(path).\(index)", clip: clip, visible: visible)
            }
        }
        walk(root, "0", clip: root.bounds, visible: root.bounds)
        for (index, one) in texts.enumerated() {
            for other in texts[(index + 1)...] where !one.view.isDescendant(of: other.view) && !other.view.isDescendant(of: one.view) {
                let shared = one.rect.intersection(other.rect)
                if !shared.isNull, shared.width > 3, shared.height > 4 {
                    finds.append(Find(kind: .over, path: one.path + "/" + other.path, needs: shared.width, has: 0, text: one.text + " | " + other.text))
                }
            }
        }
        return finds
    }

    /// The text of a view and the size it needs: the width of one line for a label that does
    /// not wrap, the height at the view's width for one that does.
    private static func need(of view: NSView) -> (String, NSSize)? {
        if let label = view as? NSTextField, let cell = label.cell {
            let text = label.stringValue
            guard !text.isEmpty else { return nil }
            let huge = CGFloat(100_000)
            if cell.wraps, !label.usesSingleLineMode, label.maximumNumberOfLines != 1 {
                let whole = cell.copy() as? NSTextFieldCell
                let height = whole?.cellSize(forBounds: NSRect(x: 0, y: 0, width: label.bounds.width, height: huge)).height ?? 0
                // As many lines as it may have, and as many as it would take.
                let words = label.attributedStringValue.boundingRect(
                    with: NSSize(width: label.bounds.width - 4, height: huge), options: [.usesLineFragmentOrigin, .usesFontLeading]
                )
                return (text, NSSize(width: 0, height: max(height, label.maximumNumberOfLines > 0 ? floor(words.height) : 0)))
            }
            return (text, NSSize(width: ceil(cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: huge, height: huge)).width), height: 0))
        }
        if let segments = view as? NSSegmentedControl {
            let titles = (0..<segments.segmentCount).compactMap { segments.label(forSegment: $0) }
            guard !titles.isEmpty else { return nil }
            // (Segments of one width: AppKit asks for more room around the longest word than it
            // needs to show it whole.)
            let font = segments.font ?? .systemFont(ofSize: NSFont.systemFontSize)
            let widest = titles.map { NSAttributedString(string: $0, attributes: [.font: font]).size().width }.max() ?? 0
            let needed = segments.segmentDistribution == .fillEqually
                ? CGFloat(segments.segmentCount) * (widest + 14) : segments.intrinsicContentSize.width
            return (titles.joined(separator: " / "), NSSize(width: needed, height: 0))
        }
        if let button = view as? NSButton {
            let title = (button as? NSPopUpButton)?.titleOfSelectedItem ?? button.title
            // (AppKit gives a button nobody named the title "Button", in its own language.)
            guard !title.isEmpty, title != unnamed, button.imagePosition != .imageOnly else { return nil }
            guard let cell = button.cell as? NSButtonCell else { return nil }
            let words = NSAttributedString(string: title, attributes: [.font: button.font ?? .systemFont(ofSize: 13)]).size().width
            let room = cell.titleRect(forBounds: button.bounds).width
            return (title, NSSize(width: words > room + slack ? button.bounds.width + words - room : 0, height: 0))
        }
        return nil
    }

    /// Where the words of a view are, inside it.
    private static func textRect(of view: NSView, needed: NSSize) -> NSRect {
        var rect = view.bounds
        guard let label = view as? NSTextField else { return rect.insetBy(dx: 2, dy: 2) }
        let words = label.attributedStringValue.boundingRect(
            with: NSSize(width: needed.width == 0 ? rect.width - 4 : CGFloat(100_000), height: 100_000), options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).size
        let width = min(ceil(words.width) + 4, max(rect.width, needed.width))
        switch label.alignment {
        case .right: rect.origin.x = rect.maxX - width
        case .center: rect.origin.x = rect.midX - width / 2
        default: break
        }
        rect.size.width = width
        return rect.insetBy(dx: 2, dy: 1)
    }

    private static var written = Set<String>()

    /// Writes what does not fit in `view`, drawn as `picture`, into the folder of the pictures.
    static func write(_ view: NSView, picture url: URL) throws {
        let folder = url.deletingLastPathComponent()
        let picture = url.deletingPathExtension().lastPathComponent
        guard !picture.hasSuffix("-dark") else { return }
        let lines = finds(in: view).map { find in
            [picture, find.kind.rawValue, find.path, String(format: "%.0f", find.needs), String(format: "%.0f", find.has),
             find.text.replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\t", with: " ")].joined(separator: "\t")
        }.filter { written.insert($0).inserted }
        let file = folder.appendingPathComponent("text-fit.tsv")
        let before = try? String(contentsOf: file, encoding: .utf8)
        guard before == nil || !lines.isEmpty else { return }
        // The first line says which language was drawn.
        let start = before ?? "language\t\(Bundle.main.preferredLocalizations.first ?? "?")\n"
        try (start + lines.map { $0 + "\n" }.joined()).write(to: file, atomically: true, encoding: .utf8)
    }
}

/// The check itself: what it calls cut is cut, and what fits is left alone.
final class TextFitTests: XCTestCase {

    private func label(_ text: String, x: CGFloat, y: CGFloat = 0, width: CGFloat, wraps: Bool = false, height: CGFloat = 16) -> NSTextField {
        let label = wraps ? NSTextField(wrappingLabelWithString: text) : NSTextField(labelWithString: text)
        label.frame = NSRect(x: x, y: y, width: width, height: height)
        return label
    }

    private func kinds(_ views: [NSView]) -> [TextFit.Find.Kind] {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        views.forEach(root.addSubview)
        return TextFit.finds(in: root).map(\.kind)
    }

    func testItFindsWhatDoesNotFitAndNothingElse() {
        let text = "A label with some words"
        XCTAssertEqual(kinds([label(text, x: 0, width: 200)]), [])
        XCTAssertEqual(kinds([label(text, x: 0, width: 60)]), [.cut])
        XCTAssertEqual(kinds([label(text, x: 0, width: 60, wraps: true, height: 80)]), [])
        XCTAssertEqual(kinds([label(text, x: 0, width: 60, wraps: true, height: 16)]), [.lines])
        XCTAssertEqual(kinds([label(text, x: 0, width: 200), label(text, x: 100, width: 200)]), [.over])
        XCTAssertEqual(kinds([label(text, x: 0, width: 200), label(text, x: 0, y: 40, width: 200)]), [])
        XCTAssertEqual(kinds([label(text, x: 350, width: 200)]), [.outside])
        let hidden = label(text, x: 0, width: 60)
        hidden.isHidden = true
        XCTAssertEqual(kinds([hidden]), [])

        let button = NSButton(title: "A button with a long title", target: nil, action: nil)
        button.frame = NSRect(x: 0, y: 0, width: 300, height: 24)
        XCTAssertEqual(kinds([button]), [])
        button.frame.size.width = 80
        XCTAssertEqual(kinds([button]), [.cut])
    }
}

/// The rule of the tests (AGENTS.md, "Verification"): under XCTest every real effect is
/// inert unless a test asks for it. Running the tests never presses a key, moves or clicks
/// the pointer, installs an event tap, shows a toast, opens an app or writes the app's
/// preferences on the Mac they run on, whatever a single test forgets to replace.
///
/// These tests keep it so. The first reads the app's sources: a call that reaches out of
/// the process may only stand in a file that is known here, behind a seam that does
/// nothing under XCTest. The others look at the test host as it is at this moment.
/// (A count of real posts at the end of the run, as first proposed, would need "the last
/// test", which a shuffled run does not have.)
final class TestIsolationTests: XCTestCase {

    /// A call that reaches out of the process, and where it may stand: a file, or a folder
    /// (ends in "/") for the scroll engine, whose files come and go.
    private struct Effect {
        let name: String
        let pattern: String
        let allowed: [String]
    }

    private static let effects: [Effect] = [
        // Posting events. ShortcutExecutor.post and SystemVolumeKeys.post do nothing under
        // XCTest; the dock swipe's driver is inert and its post refuses under XCTest.
        Effect(name: "posts an event", pattern: #"\.post\(tap:"#, allowed: [
            "Scrollio/Shortcut/ShortcutExecutor.swift",
            "Scrollio/Shortcut/SystemVolumeKeys.swift",
            "Scrollio/InputEvent/DockSwipeSynthesizer.swift",
            // Drag to Scroll and Auto Scroll: PointerScrollEnvironment.system posts
            // nothing under XCTest.
            "Scrollio/PointerScroll/PointerScrollSystem.swift",
            // The Zoom key's pinch: PinchZoomController.Environment.system posts nothing
            // under XCTest.
            "Scrollio/ScrollCore/PinchZoom.swift",
        ]),
        // The scroll frames. A test gives the scroll tap an observer
        // (ScrollCore.posterInputObserverForTests) or a poster of its own.
        Effect(name: "posts a scroll event to an app", pattern: #"\.postToPid\("#, allowed: ["Scrollio/ScrollCore/"]),
        Effect(name: "makes a display link", pattern: #"CVDisplayLinkCreateWithActiveCGDisplays\("#, allowed: ["Scrollio/ScrollCore/"]),
        // Event taps: only Interceptor makes one, and under XCTest nothing makes an
        // Interceptor (the cores do not start; the pointer-movement tap, the keys tap, the
        // buttons tap and the recorder's tap have seams).
        Effect(name: "makes an event tap", pattern: #"CGEvent\.tapCreate\(|CGEventTapCreate\("#, allowed: ["Scrollio/Utils/Interceptor.swift"]),
        // Clicks in other apps: the Shortcut Ring hears of them while a ring stands open
        // (ShortcutRingController.Environment.system starts no monitor under XCTest).
        // And "Up and Down follow the hand too" hears that the main button was pressed
        // (DockViewWatch starts nothing under XCTest: DockViewWatchTests holds that line).
        Effect(name: "listens to events of other apps", pattern: #"addGlobalMonitorForEvents\("#, allowed: [
            "Scrollio/Ring/ShortcutRingController.swift",
            "Scrollio/InputEvent/DockViewWatch.swift",
        ]),
        // The Dock's and the window manager's word about the Dock's views: the same watch,
        // which makes no observer under XCTest.
        Effect(name: "listens to another app's accessibility notifications", pattern: #"AXObserverCreate\("#, allowed: [
            "Scrollio/InputEvent/DockViewWatch.swift",
        ]),
        // The halves of Move & Resize press another app's menu item or move its window:
        // WindowTiling.shared has no system under XCTest, and ShortcutExecutor.tileWindow
        // does nothing.
        Effect(name: "acts on another app through Accessibility", pattern: #"AXUIElementPerformAction\(|AXUIElementSetAttributeValue\("#, allowed: [
            "Scrollio/Shortcut/WindowTiling.swift",
        ]),
        // The pointer: MouseGesturePointerDriver.inert under XCTest.
        Effect(name: "moves or detaches the pointer", pattern: #"CGWarpMouseCursorPosition\(|CGAssociateMouseAndMouseCursorPosition\("#, allowed: [
            "Scrollio/InputEvent/MouseGesturePointerLock.swift",
        ]),
        // HID: LogiCenter.start() does not run under XCTest.
        Effect(name: "opens or writes a HID device", pattern: #"IOHIDManagerOpen\(|IOHIDDeviceOpen\(|IOHIDDeviceSetReport\("#, allowed: [
            "Scrollio/Logi/Core/LogiSessionManager.swift",
            "Scrollio/Logi/Core/LogiDeviceSession.swift",
        ]),
        // The IO registry's HID event services coming and going (Mouse › Mice): the shared
        // MiceCenter has no source under XCTest, so nothing watches the registry.
        Effect(name: "watches the IO registry", pattern: #"IOServiceAddMatchingNotification\("#, allowed: [
            "Scrollio/Mice/HIDEventServiceRegistry.swift",
        ]),
        // Apps, files, scripts: ShortcutExecutor.opensTargets is off under XCTest; the
        // guide and the General pane open their links through closures the tests replace.
        Effect(name: "opens an app, a file or a link", pattern: #"NSWorkspace\.shared\.open\(|\.openApplication\(at:"#, allowed: [
            "Scrollio/Shortcut/ShortcutExecutor.swift",
            "Scrollio/Windows/IntroductionWindow/IntroductionViewController.swift",
            "Scrollio/Windows/PreferencesWindow/GeneralView/PreferencesGeneralViewController.swift",
        ]),
        // Finder, brought forward with a file selected ("Show in Finder", the guide's
        // "Show Scrollio in Finder"): each through a closure that does nothing under XCTest.
        Effect(name: "shows a file in Finder", pattern: #"\.activateFileViewerSelecting\("#, allowed: [
            "Scrollio/Windows/IntroductionWindow/IntroductionViewController.swift",
            "Scrollio/Windows/PreferencesWindow/GeneralView/PreferencesGeneralViewController.swift",
            "Scrollio/Windows/PreferencesWindow/ApplicationView/ApplicationDetailViewController.swift",
        ]),
        // The system's Emoji & Symbols viewer, a panel on the screen: the button beside the
        // search of the icons opens it through a closure that does nothing under XCTest.
        Effect(name: "opens the Emoji & Symbols viewer", pattern: #"orderFrontCharacterPalette\("#, allowed: [
            "Scrollio/Keys/ShortcutIconChooser.swift",
        ]),
        // The colors of macOS, another panel: the ring's "Other Color…" opens it through a
        // closure that does nothing under XCTest (ShortcutRingColorPanel).
        Effect(name: "opens the colors of macOS", pattern: #"NSColorPanel\.shared"#, allowed: [
            "Scrollio/Windows/PreferencesWindow/RingView/ShortcutRingColorRow.swift",
        ]),
        // Scripts and shortcuts: ShortcutExecutor.opensTargets is off under XCTest. The
        // list of "Run Shortcut" (`shortcuts list`): AppleShortcuts.toolLister starts
        // nothing under XCTest.
        Effect(name: "starts a process", pattern: #"posix_spawn\(|Process\(\)"#, allowed: [
            "Scrollio/Shortcut/ShortcutExecutor.swift",
            "Scrollio/Shortcut/AppleShortcuts.swift",
        ]),
        // The login item: InertLoginItemService under XCTest.
        Effect(name: "registers a login item", pattern: #"SMAppService\.mainApp\.(register|unregister)\("#, allowed: ["Scrollio/Utils/LoginItem.swift"]),
        // The permission prompt: the guide asks through a closure the tests replace.
        Effect(name: "asks for the Accessibility permission", pattern: #"AXIsProcessTrustedWithOptions\("#, allowed: ["Scrollio/Utils/Utils.swift"]),
        // The right to post events: read without a prompt by ScrollPoster.postEventAccess,
        // which says yes without asking under XCTest. Asking for it would prompt: nowhere.
        Effect(name: "reads the right to post events", pattern: #"CGPreflightPostEventAccess\("#, allowed: ["Scrollio/ScrollCore/ScrollPoster.swift"]),
        Effect(name: "asks for the right to post events", pattern: #"CGRequestPostEventAccess\("#, allowed: []),
        // The right to listen (Input Monitoring): the same, behind EventTapSystem.canListen.
        Effect(name: "reads the right to listen to events", pattern: #"CGPreflightListenEventAccess\("#, allowed: ["Scrollio/Utils/Interceptor.swift"]),
        Effect(name: "asks for the right to listen to events", pattern: #"CGRequestListenEventAccess\("#, allowed: []),
        // Another app's settings: the Dock's switches for its trackpad gestures, three
        // values read by name. DockGestureSwitches.systemValue reads nothing under XCTest
        // (DockGestureSwitchesTests holds that line).
        Effect(name: "reads the Dock's or the system's settings", pattern: #"CFPreferencesCopyAppValue\("#, allowed: [
            "Scrollio/InputEvent/DockFollow.swift",
            // "Scrolling speed": FineWheelReader.systemScaling reads nothing under XCTest.
            "Scrollio/ScrollCore/FineWheel.swift",
        ]),
        // The app's folder in Application Support (the settings from before an import):
        // SettingsBackups.live has no folder under XCTest, so nothing is written there.
        Effect(name: "uses the app's folder in Application Support", pattern: #"\.applicationSupportDirectory"#, allowed: [
            "Scrollio/Options/SettingsFileCenter.swift",
            // Logi Options+'s folder there, read once its row's "Import…" is clicked:
            // LogiOptionsPlusStore.live has no folder under XCTest either, nor has the store of
            // its rings.
            "Scrollio/Logi/OptionsPlus/LogiOptionsPlusStore.swift",
            "Scrollio/Logi/OptionsPlus/LogiOptionsPlusRingStore.swift",
        ]),
        // A database of another app's: only a copy of Logi Options+'s settings, and under
        // XCTest only one a test made (OptionsPlusStoreTests).
        Effect(name: "opens another app's database", pattern: #"sqlite3_open"#, allowed: [
            "Scrollio/Logi/OptionsPlus/LogiOptionsPlusStore.swift",
        ]),
    ]

    func testACallThatReachesOutOfTheProcessStandsOnlyInAKnownFile() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let sources = root.appendingPathComponent("Scrollio", isDirectory: true)
        // Paths relative to the app's folder (the folder itself may be reached by a link).
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(atPath: sources.path))
        var files = 0
        for case let relative as String in enumerator where relative.hasSuffix(".swift") {
            files += 1
            let url = sources.appendingPathComponent(relative)
            let path = "Scrollio/" + relative
            // Comments may name an API; only code counts.
            let code = try String(contentsOf: url, encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .filter { !$0.drop(while: { $0 == " " || $0 == "\t" }).hasPrefix("//") }
                .joined(separator: "\n")
            for effect in Self.effects where code.range(of: effect.pattern, options: .regularExpression) != nil {
                let known = effect.allowed.contains { $0.hasSuffix("/") ? path.hasPrefix($0) : path == $0 }
                XCTAssertTrue(
                    known,
                    "\(path) \(effect.name). Under XCTest every real effect is inert unless a test asks for it "
                        + "(AGENTS.md, Verification): put the call behind a seam whose default does nothing while "
                        + "AppRuntime.isRunningXCTest, then add the file to TestIsolationTests.effects."
                )
            }
        }
        XCTAssertGreaterThan(files, 100, "the app's sources were found")
    }

    /// The Welcome Guide's three ways out of the process (the system's prompt for the
    /// Accessibility permission, System Settings, Finder) and every "Show in Finder" were
    /// seams whose default did the real thing: a test that forgot to replace one showed the
    /// prompt or opened another app on the Mac it ran on. Each call now stands right under
    /// the line that leaves under XCTest. (Read from the sources: calling a default to see
    /// that nothing happens would be the very effect if the line were ever lost.)
    func testAskingForAccessOpeningSystemSettingsAndShowingInFinderAreInertUnderXCTest() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let inert = "guard !AppRuntime.isRunningXCTest else { return }"
        let calls: [(call: String, files: [String])] = [
            ("Utils.requireAccessibilityPermissions()", ["Scrollio/Windows/IntroductionWindow/IntroductionViewController.swift"]),
            ("NSWorkspace.shared.open(accessibilityPaneURL)", ["Scrollio/Windows/IntroductionWindow/IntroductionViewController.swift"]),
            (".activateFileViewerSelecting(", [
                "Scrollio/Windows/IntroductionWindow/IntroductionViewController.swift",
                "Scrollio/Windows/PreferencesWindow/GeneralView/PreferencesGeneralViewController.swift",
                "Scrollio/Windows/PreferencesWindow/ApplicationView/ApplicationDetailViewController.swift",
            ]),
        ]
        for (call, files) in calls {
            for file in files {
                let lines = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
                    .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                let uses = lines.indices.filter { lines[$0].contains(call) && !lines[$0].hasPrefix("//") }
                XCTAssertEqual(uses.count, 1, "\(file): \(call)")
                for use in uses where use > 0 {
                    XCTAssertEqual(lines[use - 1], inert, "\(file):\(use + 1) \(call) runs under XCTest too")
                }
            }
        }
    }

    /// The right to post events is read in one place, `ScrollPoster.postEventAccess`, which
    /// says yes without asking macOS under XCTest, and the right to listen in
    /// `EventTapSystem.live`. A test host that has the right reads yes either way, so calling
    /// the default proves nothing: the guard is read from the source.
    func testTheRightToPostEventsIsReadOnlyBehindTheXCTestGuard() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for (file, call, use) in [
            ("Scrollio/ScrollCore/ScrollPoster.swift", "CGPreflightPostEventAccess()",
             "AppRuntime.isRunningXCTest ? true : CGPreflightPostEventAccess()"),
            ("Scrollio/Utils/Interceptor.swift", "CGPreflightListenEventAccess()",
             "canListen: { AppRuntime.isRunningXCTest ? true : CGPreflightListenEventAccess() }"),
        ] {
            let uses = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
                .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.contains(call) && !$0.hasPrefix("//") }
            XCTAssertEqual(uses, [use], file)
        }
    }

    /// The test host as the tests find it: nothing of the app was started, and what would
    /// reach out of the process is switched off or replaced by something inert.
    func testNothingOfTheAppRunsAndItsRealEffectsAreOff() {
        XCTAssertTrue(AppRuntime.isRunningXCTest)
        XCTAssertFalse(AppRuntime.shouldRunAppStartupSideEffects)
        XCTAssertFalse(AppRunController.shared.coresActive)
        XCTAssertFalse(ButtonCore.shared.isActive)
        XCTAssertFalse(ScrollCore.shared.isActive)
        XCTAssertNil(ButtonCore.shared.dispatchInterceptor)
        XCTAssertFalse(ButtonCore.shared.keyTap.hasTap)
        XCTAssertNil(ScreenZoomTap.shared.tap)
        XCTAssertTrue(LoginItem.defaultService is InertLoginItemService)
        XCTAssertFalse(ShortcutExecutor.shared.opensTargets)
        XCTAssertFalse(LogiTerminationSignal.shared.isInstalled)
    }

    /// No event tap of this process is installed. Tests run one after another, so at any
    /// moment between two tests this must hold: a tap that an earlier test left behind
    /// would sit in the path of the Mac's input for the rest of the run. (Without
    /// Accessibility access for the debug app no tap can be made at all, and this passes
    /// trivially; with it, this is the check.)
    func testNoEventTapOfThisProcessIsInstalled() throws {
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success else {
            throw XCTSkip("the list of event taps cannot be read here")
        }
        var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count) + 16)
        var actual: UInt32 = 0
        guard CGGetEventTapList(UInt32(taps.count), &taps, &actual) == .success else {
            throw XCTSkip("the list of event taps cannot be read here")
        }
        let own = taps.prefix(Int(actual)).filter { $0.tappingProcess == getpid() }
        XCTAssertEqual(own.count, 0, "an earlier test left \(own.count) event tap(s) of this process installed")
    }

    /// A toast shown by a manager nobody prepared puts no window on screen.
    func testAToastPutsNoWindowOnScreen() throws {
        let manager = ToastManager()
        manager.announce = { _, _ in }
        addTeardownBlock { manager.testingRemoveAll() }
        manager.present(message: "A toast in a test", style: .info, duration: 3, icon: nil, showsIcon: true)
        let toast = try XCTUnwrap(manager.testingToasts.first)
        XCTAssertFalse(toast.panel.isVisible)
    }

    /// "Open App or File…" pressed in a test opens nothing. The target here is a file that
    /// is not there, so even with the switch on nothing would open: the executor would only
    /// say so with a toast, and that toast is what must not come.
    func testOpenAppOrFileDoesNothingUnlessATestAsks() throws {
        XCTAssertFalse(ShortcutExecutor.shared.opensTargets)
        let name = "ScrollioTests-\(UUID().uuidString).txt"
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let payload = OpenTargetPayload(path: missing.path, bundleID: nil, arguments: "", kind: .file)
        addTeardownBlock { ToastManager.shared.testingRemoveAll() }

        _ = ShortcutExecutor.shared.execute(action: .openTarget(payload: payload), phase: .down)
        // The opening would run on a queue of its own and come back to the main queue.
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))

        XCTAssertFalse(ToastManager.shared.testingToasts.contains { $0.message.contains(name) }, "the executor went on to open the file")
    }
}

// MARK: - The Shortcut Ring's card

extension RingPreferencesViewController {

    /// The pull-down of `place`: the place is opened beside the ring for it, at once.
    func pullDown(ofPlace place: Int) -> ButtonActionPullDown {
        if editedPlace != place { open(place, animated: false) }
        return editor.pullDown
    }

    /// The face the card shows.
    var face: ShortcutRingFace { return cardView.content.face }

    /// The place that is open, or whose drop has the keyboard.
    var shownPlace: Int? {
        return editedPlace ?? (view.window?.firstResponder as? RingDropView)?.place
    }
}
