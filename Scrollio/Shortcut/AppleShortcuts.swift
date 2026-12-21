//
//  AppleShortcuts.swift
//  Scrollio
//  The shortcuts of the Shortcuts app, for "Run Shortcut": their names as the Shortcuts
//  app's own tool lists them (`shortcuts list`, documented in `man shortcuts`), and the
//  submenu of the action menus that offers them.
//
//  The names are asked for off the main thread each time the submenu is about to show
//  (the tool answers in some 20 ms); the names of the last answer are shown at once
//  meanwhile, and "Loading Shortcuts…" only before the first. Nothing of the list is
//  stored and no name goes into a log: a binding stores only the name chosen. A shortcut
//  runs by its name (`ShortcutExecutor`, `shortcuts run`). Under XCTest the tool is never
//  started: the list is empty unless a test gives its own.
//

import Cocoa

/// The names of the user's shortcuts, as last listed. Main thread.
final class AppleShortcuts {

    static let shared = AppleShortcuts()

    /// What is known of the list.
    enum Listing: Equatable {
        /// Not listed yet.
        case unknown
        /// The names, in the order Finder sorts names in.
        case names([String])
        /// The tool could not list them (it failed, or took too long).
        case unavailable
    }

    private(set) var listing: Listing = .unknown

    /// The names of the last answer; nil before the first, and when it failed.
    var names: [String]? {
        guard case .names(let names) = listing else { return nil }
        return names
    }

    /// A listing has been asked for and has not answered yet.
    private(set) var isListing = false
    private var waiting: [() -> Void] = []

    /// Lists the names (nil: they could not be listed). Called off the main thread unless
    /// `runsInBackground` is false.
    private let lister: () -> [String]?
    private let runsInBackground: Bool

    private static let queue = DispatchQueue(label: "com.nikklemenc.Scrollio.shortcutsList", qos: .userInitiated)

    /// The tool in the app; under XCTest nothing is started and the list is empty.
    static let toolLister: () -> [String]? = AppRuntime.isRunningXCTest ? { [] } : { AppleShortcuts.listWithTheTool() }

    /// - Parameters:
    ///   - lister: what lists the names; the Shortcuts app's tool in the app.
    ///   - runsInBackground: false lists at once, inside `refresh` (tests).
    init(lister: @escaping () -> [String]? = AppleShortcuts.toolLister, runsInBackground: Bool = true) {
        self.lister = lister
        self.runsInBackground = runsInBackground
    }

    /// Asks for the list again; `then` is called on the main thread once it answered (with
    /// a listing already under way, when that one answers). The answer replaces `listing`.
    func refresh(then done: (() -> Void)? = nil) {
        if let done {
            waiting.append(done)
        }
        guard !isListing else { return }
        isListing = true
        guard runsInBackground else {
            finish(with: lister())
            return
        }
        let lister = self.lister
        Self.queue.async { [weak self] in
            let names = lister()
            DispatchQueue.main.async {
                self?.finish(with: names)
            }
        }
    }

    private func finish(with names: [String]?) {
        isListing = false
        listing = names.map { .names(Self.sorted($0)) } ?? .unavailable
        let callbacks = waiting
        waiting = []
        callbacks.forEach { $0() }
    }

    /// `names` once each, in the order Finder sorts names in ("Shortcut 2" before
    /// "Shortcut 10"), without those no binding can store (`OpenTargetPayload.isShortcutName`).
    /// Pure.
    static func sorted(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names
            .filter { OpenTargetPayload.isShortcutName($0) && seen.insert($0).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: The Shortcuts app's tool

    /// The tool (macOS 12 and later).
    static let toolPath = "/usr/bin/shortcuts"
    /// A listing that has not answered by then is ended.
    static let listingTimeLimit: TimeInterval = 10

    /// The names in what `shortcuts list` writes: one per line, as they are. Pure.
    static func names(inListing output: String) -> [String] {
        return output.split(whereSeparator: \.isNewline).map(String.init)
    }

    /// Lists the shortcuts with `shortcuts list`. Off the main thread: it waits for the
    /// tool. Nil when the tool could not be started, failed or took too long (the log says
    /// which, never a name).
    static func listWithTheTool() -> [String]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: toolPath)
        process.arguments = ["list"]
        process.environment = ShortcutExecutor.sanitizedSubprocessEnvironment()
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            AppSystemLog.problem("Run Shortcut: the Shortcuts tool could not be started to list the shortcuts "
                + "(\(ShortcutExecutor.logText(of: error)))")
            return nil
        }
        let limit = DispatchWorkItem { [weak process] in
            guard let process, process.isRunning else { return }
            AppSystemLog.problem("Run Shortcut: the Shortcuts tool did not list the shortcuts within "
                + "\(Int(listingTimeLimit)) s; ended it")
            process.terminate()
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + listingTimeLimit, execute: limit)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        limit.cancel()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            AppSystemLog.problem("Run Shortcut: the Shortcuts tool could not list the shortcuts "
                + "(\(process.terminationReason == .exit ? "exit code" : "signal") \(process.terminationStatus))")
            return nil
        }
        return names(inListing: String(decoding: data, as: UTF8.self))
    }
}

// MARK: - The submenu

/// What an item of "Run Shortcut" carries: the shortcut's name.
final class RunShortcutChoice: NSObject {
    let name: String

    init(name: String) {
        self.name = name
    }
}

/// The submenu of "Run Shortcut": the user's shortcuts, one item each. Its items are made
/// each time it is about to show (`menuNeedsUpdate`) from the names of the last answer,
/// and made again when the list asked for then answers while it is open. Every item sends
/// the menu's action to its target with a `RunShortcutChoice`; the shortcut the row runs
/// is ticked. Without names one item says why (disabled). It has no key equivalents, and
/// says so, so that a key press in the window never fills it.
final class RunShortcutMenu: NSMenu, NSMenuDelegate {

    /// Where the names come from.
    var library: AppleShortcuts = .shared
    /// The name of the shortcut the row runs now (nil: none): its item is ticked.
    var chosenName: () -> String? = { nil }

    private weak var choiceTarget: AnyObject?
    private let choiceAction: Selector
    /// Between `menuWillOpen` and `menuDidClose`.
    private(set) var isOpen = false

    init(target: AnyObject, action: Selector) {
        choiceTarget = target
        choiceAction = action
        super.init(title: NSLocalizedString("open-target-shortcut-action", comment: ""))
        autoenablesItems = false
        delegate = self
    }

    required init(coder: NSCoder) {
        fatalError("RunShortcutMenu is built in code")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        // (An answer that comes inside `refresh`, as in tests, is shown by `fill` below.)
        library.refresh { [weak self] in
            guard let self, self.isOpen else { return }
            self.fill()
        }
        fill()
    }

    func menuWillOpen(_ menu: NSMenu) {
        isOpen = true
    }

    func menuDidClose(_ menu: NSMenu) {
        isOpen = false
    }

    /// The items for the names of the last answer.
    func fill() {
        removeAllItems()
        switch library.listing {
        case .unknown:
            addItem(Self.note("open-target-shortcut-loading"))
        case .unavailable:
            addItem(Self.note("open-target-shortcut-unavailable"))
        case .names(let names) where names.isEmpty:
            addItem(Self.note("open-target-shortcut-none"))
        case .names(let names):
            let chosen = chosenName()
            for name in names {
                let item = NSMenuItem(title: name, action: choiceAction, keyEquivalent: "")
                item.target = choiceTarget
                item.representedObject = RunShortcutChoice(name: name)
                item.state = name == chosen ? .on : .off
                addItem(item)
            }
        }
    }

    private static func note(_ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: NSLocalizedString(key, comment: ""), action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    func menuHasKeyEquivalent(
        _ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
        action: UnsafeMutablePointer<Selector?>
    ) -> Bool {
        return false
    }
}
