//
//  PreferencesApplicationViewController.swift
//  Mos
//  "Apps" preferences pane: apps with scrolling settings of their own. Built in code on
//  PreferencesGroupedForm and its PreferencesListBox, in the boxes of System Settings;
//  the storyboard scene is a shell.
//
//  On top "Limit scrolling to these apps" (the allowlist: it only gates smoothing and
//  reversing, so it says so; buttons and gestures work everywhere). While it is on and no
//  app is on the list, a muted line under it says that every app then scrolls the way
//  macOS does. Then the list of apps, each with its icon, its name, what it has of its own
//  in words ("Own scrolling and 2 buttons", `ApplicationPagePart.summary`; cut off
//  in a narrow window, whole in the tooltip with where the app is), and a small mark per
//  kind of settings it has of its own (a click on one opens the page on that part). Empty,
//  the list says how to give an app settings of its own. "+" offers the
//  running apps and "Choose in Finder…" and opens the
//  page of the app it added; "−" and Delete remove (Edit › Undo brings the
//  app back with its settings; when it was added again meanwhile, its settings go onto
//  that entry, and Redo takes them off again). Double-click, Return or the chevron open the
//  app's page (ApplicationDetailViewController) in place of the list; the back button of
//  the window's title bar, Esc and ⌘[ come back (`PreferencesPaneWithSubpage`), and leaving
//  the pane always comes back to the list.
//
//  "Settings for Safari…" of the menu bar brings the window to the front on this pane: the
//  app's page when it is on the list (on the part shown last), else the list with one line
//  at its top, "Safari isn't on the list." with "Add Safari"; only that button adds it (as
//  "+" adds a running app) and opens its page. The line goes when the pane is left or the
//  app is on the list.
//
//  The pane edits Options.shared.application: the allowlist switch and the list of apps.
//  Running apps are stored by their program's path, apps chosen in Finder by their bundle's,
//  as before; both with the app's identifier, by which an app that an update put into
//  another folder is still the one on the list (ApplicationIdentity): "+" shows it ticked,
//  and the menu bar's items open its page. "Choose in Finder…" adds the very app chosen, so
//  a second copy of an app can have settings of its own.
//
//  Created by Caldis on 2017/1/29.
//  Copyright © 2017年 Caldis. All rights reserved.
//

import Cocoa
import UniformTypeIdentifiers

/// A running app that "+" offers.
struct ApplicationCandidate {
    /// What is stored for it when it is added: the program's path, as running apps always were.
    let path: String
    /// Every path under which the list may hold it already (the bundle's and the program's).
    let knownPaths: [String]
    let name: String
    let icon: NSImage?
    /// The app's bundle identifier, for its suggested shortcuts (`ShortcutRingSuggestions`).
    var bundleIdentifier: String? = nil

    /// The running apps with a Dock icon, Scrollio itself left out, by name.
    static func running() -> [ApplicationCandidate] {
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        var seen = Set<String>()
        var candidates: [ApplicationCandidate] = []
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular, app.processIdentifier != ownProcess,
                  let program = app.executableURL?.path, seen.insert(program).inserted else { continue }
            let bundle = app.bundleURL?.path
            candidates.append(ApplicationCandidate(
                path: program,
                knownPaths: [bundle, program].compactMap { $0 },
                name: app.localizedName ?? Utils.getApplicationName(fromPath: program),
                icon: app.icon ?? Utils.getApplicationIcon(fromPath: bundle ?? program),
                bundleIdentifier: app.bundleIdentifier
            ))
        }
        return candidates.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

class PreferencesApplicationViewController: NSViewController {

    /// The column of the Preferences window.
    static let paneWidth: CGFloat = PreferencesWindowLayout.contentWidth
    static var boxWidth: CGFloat {
        return PreferencesGroupedForm.boxWidth(paneWidth: paneWidth)
    }
    /// The app icons in the "+" menu.
    static let menuIconSize: CGFloat = 16

    /// Identifiers for the controls (tests and accessibility tooling).
    enum Identifier {
        static let allowlist = NSUserInterfaceItemIdentifier("apps-limit")
        static let list = NSUserInterfaceItemIdentifier("apps-list")
        static let chooseInFinder = NSUserInterfaceItemIdentifier("apps-choose-in-finder")
        static let allowlistEmpty = NSUserInterfaceItemIdentifier("apps-limit-empty")
        static let offerAdd = NSUserInterfaceItemIdentifier("apps-offer-add")
    }

    /// The id of the line that offers to add an app ("Safari isn't on the list."): never a
    /// stored path, which always begins with "/".
    static let offerRowID = "apps-offer"

    // MARK: - Seams

    /// The running apps "+" offers; tests give fixed ones.
    var runningApplications: () -> [ApplicationCandidate] = { ApplicationCandidate.running() }
    /// The suggested shortcuts "+" marks apps by ("Suggested ring"); tests give their own.
    var ringSuggestions: ShortcutRingSuggestions.Catalog = ShortcutRingSuggestions.shipped

    /// Shows the "+" menu under the + button; tests take the menu instead.
    var presentMenu: (NSMenu, NSButton) -> Void = { menu, button in
        let below = button.isFlipped ? button.bounds.maxY + 4 : button.bounds.minY - 4
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: below), in: button)
    }

    /// Asks for apps in Finder and hands over the chosen ones (none when cancelled); tests
    /// answer themselves.
    var chooseApplications: (NSWindow?, @escaping ([URL]) -> Void) -> Void = { window, completion in
        let panel = PreferencesApplicationViewController.makeOpenPanel()
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            completion(response == .OK ? panel.urls : [])
        }
        if let window {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }

    /// Where "Advanced" of an app's Scrolling settings is remembered (shared with the
    /// Scrolling pane); tests and screenshots give a store of their own.
    var uiStateDefaults: UserDefaults = .standard

    // MARK: - Views (read access for tests)

    private(set) var allowlistRow: PreferencesSwitchRow!
    private(set) var allowlistSection: PreferencesGroupSection!
    /// "No apps on the list yet: …", under the switch while it is on and the list is empty.
    private(set) var allowlistEmptyLabel: NSTextField!
    /// The label, inset like the texts of the rows; hidden while it does not apply.
    private(set) var allowlistEmptyNote: NSView!
    private(set) var listSection: PreferencesListSection!
    /// The list and the switch above it.
    private(set) var listPage: NSView!
    /// The page of the app that is open; nil while the list shows.
    private(set) var detailController: ApplicationDetailViewController?
    /// An app's page was opened or left: the window's title and its back button follow.
    var onSubpageChange: (() -> Void)?
    /// The app of each row, by the row's id: the app's stored path. An app stored twice
    /// under one path (earlier builds let Finder add it again) gets "#2" after the path.
    private(set) var rowApplications: [String: Application] = [:]
    /// What the pane shows: `listPage` or the open app's page.
    private(set) var currentPage: NSView?
    /// The app "Settings for …" of the menu bar asked for while it is not on the list: the
    /// list offers to add it, in one line at its top. nil: no such line.
    private(set) var offeredApplication: AppSmoothing.App?
    /// The stack of the list page: the switch's box, the muted line, the list.
    private var listContent: NSStackView!

    var list: PreferencesListBox { return listSection.list }
    var allowlistSwitch: NSSwitch { return allowlistRow.toggle }

    // MARK: - Lifecycle

    override func loadView() {
        let root = PreferencesForm.makeBackground()

        let page = NSView()
        let content = PreferencesGroupedForm.installContentStack(in: page, paneWidth: Self.paneWidth)
        // As tall as its rows: the column shrinks again when an app is removed.
        content.setHuggingPriority(.defaultHigh, for: .vertical)

        let allowlist = PreferencesSwitchRow(
            title: text("apps-limit"),
            explanation: text("apps-limit-hint"),
            target: self,
            action: #selector(allowlistClick(_:))
        )
        allowlist.toggle.identifier = Identifier.allowlist
        allowlistRow = allowlist
        let allowlistSection = PreferencesGroupSection(width: Self.boxWidth, rows: [allowlist])
        self.allowlistSection = allowlistSection
        let emptyNote = makeAllowlistEmptyNote()
        // Shown as it should be from the start: loading changes no height.
        emptyNote.isHidden = !Self.showsAllowlistEmptyNote(
            allowlist: Options.shared.application.allowlist,
            applicationCount: Options.shared.application.applications.count
        )
        allowlistEmptyNote = emptyNote

        let list = PreferencesListBox(width: Self.boxWidth, emptyTitle: text("apps-empty"))
        list.identifier = Identifier.list
        list.onAdd = { [weak self] button in self?.showAddMenu(from: button) }
        list.onRemove = { [weak self] id in
            guard let id = id as? String else { return }
            self?.removeApplication(withID: id)
        }
        list.onOpen = { [weak self] id in
            guard let id = id as? String else { return }
            self?.openApplication(withID: id)
        }
        listSection = PreferencesListSection(title: text("apps-list-header"), list: list)

        PreferencesGroupedForm.add([allowlistSection, emptyNote, listSection], to: content)
        listContent = content
        listPage = page

        view = root
        show(page: page)
        reloadRows()
        syncViewWithOptions()
        root.setFrameSize(root.fittingSize)
        // "Smooth Scrolling in …" of the menu bar can put the app of the line on the list
        // while the pane shows: the list follows when its window becomes key again.
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowDidBecomeKey(_:)), name: NSWindow.didBecomeKeyNotification, object: nil
        )
    }

    /// The pane's window became key (back from the menu bar or another app): the list shows
    /// what is stored now, the line that offers an app goes once the app is on it, and the
    /// muted line under the switch follows (`reloadRows`), as an app's page shows its
    /// settings again.
    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard isViewLoaded, let window = notification.object as? NSWindow, window === view.window else { return }
        reloadRows()
        if currentPage === listPage {
            contentHeightDidChange()
        }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // The options may have changed while the pane was not showing.
        syncViewWithOptions()
        reloadRows()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        // Coming back to the pane always shows the list, without the offer of an app.
        showList(focusList: false)
        if offeredApplication != nil {
            offeredApplication = nil
            reloadRows()
        }
    }

    // MARK: - Data

    /// The apps, in their stored order.
    var applications: [Application] {
        let stored = Options.shared.application.applications
        return (0..<stored.count).compactMap { stored.get(by: $0) }
    }

    private func index(of application: Application) -> Int? {
        return applications.firstIndex { $0 === application }
    }

    /// The app of the row `id`.
    func application(forRowID id: String) -> Application? {
        return rowApplications[id]
    }

    /// The id of the row that shows `application`.
    func rowID(for application: Application) -> String? {
        return rowApplications.first { $0.value === application }?.key
    }

    /// The paths under which the list may hold the app stored as `path`: the path itself,
    /// and the app's bundle for a program inside one, or the bundle's program for a bundle.
    static func knownPaths(forStoredPath path: String) -> [String] {
        var paths = [path]
        if let range = path.range(of: ".app/Contents/", options: .backwards) {
            paths.append(String(path[..<path.index(range.lowerBound, offsetBy: 4)]))
        } else if path.hasSuffix(".app"), let program = Bundle(path: path)?.executablePath {
            paths.append(program)
        }
        return paths
    }

    /// The app the list holds under one of `paths`, if any.
    static func existingApplication(forPaths paths: [String]) -> Application? {
        let stored = Options.shared.application.applications
        for path in paths {
            if let application = stored.get(by: path) {
                return application
            }
        }
        return nil
    }

    /// The entry a running app that "+" offers goes by, if any: under one of its paths, else
    /// by its identifier, as the scroll engine finds it.
    static func listedApplication(for candidate: ApplicationCandidate) -> Application? {
        if let application = existingApplication(forPaths: candidate.knownPaths + [candidate.path]) {
            return application
        }
        let stored = Options.shared.application.applications
        for path in candidate.knownPaths {
            if let application = stored.get(byBundleID: candidate.bundleIdentifier, ofAppAt: path) {
                return application
            }
        }
        return nil
    }

    /// The entry that stands for an app chosen in Finder although it is stored under another
    /// path: the app was moved (nothing is left at the stored path), or one of the two only
    /// starts the app that runs (`ApplicationIdentity.launchers`). Nil for a second copy of
    /// an app whose first is still there: it gets an entry of its own.
    static func applicationListedElsewhere(bundlePath: String, bundleID: String?) -> Application? {
        guard let bundleID = ApplicationIdentity.bundleIDToStore(bundleID, forStoredPath: bundlePath) else { return nil }
        for id in ApplicationIdentity.runningIDs(of: bundleID) {
            guard let application = Options.shared.application.applications.get(byBundleID: id, ofAppAt: bundlePath) else { continue }
            if ApplicationIdentity.isLauncher(bundleID) || ApplicationIdentity.isLauncher(application.bundleID)
                || !ApplicationLocation.isAtStoredPath(application.path) {
                return application
            }
        }
        return nil
    }

    /// The entry the list finds for `application`'s app by its identifier, itself left out:
    /// another copy of it, or the app added anew under another path.
    private static func otherEntry(ofAppOf application: Application) -> Application? {
        guard let bundleID = application.bundleID else { return nil }
        let bundle = ApplicationIdentity.bundlePath(ofStoredPath: application.path)
        for id in ApplicationIdentity.runningIDs(of: bundleID) {
            if let other = Options.shared.application.applications.get(byBundleID: id, ofAppAt: bundle), other !== application {
                return other
            }
        }
        return nil
    }

    // MARK: - Refresh

    func syncViewWithOptions() {
        guard isViewLoaded else { return }
        allowlistRow.isOn = Options.shared.application.allowlist
        updateAllowlistEmptyNote()
        detailController?.syncViewWithOptions()
    }

    /// The limit is on and no app is on the list: smoothing and reversing are off in every
    /// app. The muted line under the switch says so.
    static func showsAllowlistEmptyNote(allowlist: Bool, applicationCount: Int) -> Bool {
        return allowlist && applicationCount == 0
    }

    private func updateAllowlistEmptyNote() {
        let shows = Self.showsAllowlistEmptyNote(
            allowlist: Options.shared.application.allowlist,
            applicationCount: applications.count
        )
        // Close under the switch's box while it shows, as the muted lines of the other panes.
        listContent.setCustomSpacing(
            shows ? PreferencesGroupedForm.noteSpacing : PreferencesGroupedForm.sectionSpacing,
            after: allowlistSection
        )
        guard allowlistEmptyNote.isHidden == shows else { return }
        allowlistEmptyNote.isHidden = !shows
        if currentPage === listPage {
            contentHeightDidChange()
        }
    }

    /// Shows the stored apps in the list (the selection stays on the same app), under the
    /// line that offers to add an app, while that app is not on the list.
    func reloadRows() {
        guard isViewLoaded else { return }
        if let offered = offeredApplication, Self.listedApplication(for: offered) != nil {
            offeredApplication = nil
        }
        var occurrences: [String: Int] = [:]
        var targets: [String: Application] = [:]
        var rows: [PreferencesListRow] = offeredApplication.map { [makeOfferRow(for: $0)] } ?? []
        for application in applications {
            let count = occurrences[application.path, default: 0] + 1
            occurrences[application.path] = count
            let id = count == 1 ? application.path : "\(application.path)#\(count)"
            targets[id] = application
            rows.append(makeRow(application, id: id))
        }
        rowApplications = targets
        list.setRows(rows)
        updateAllowlistEmptyNote()
        // The open app is no longer on the list (a removal was redone): back to the list.
        if let detail = detailController, index(of: detail.application) == nil {
            showList(focusList: true)
        }
    }

    /// What a row of the list says about an app: what it has of its own.
    static func explanation(for application: Application) -> String {
        return ApplicationPagePart.summary(of: application)
    }

    private func makeRow(_ application: Application, id: String) -> PreferencesListRow {
        let name = application.getName()
        let summary = Self.explanation(for: application)
        let row = ApplicationListRow(
            id: id,
            title: name,
            explanation: summary,
            icon: .image(application.getIcon()),
            showsChevron: true
        )
        // One line, cut off at its end in a narrow window; the tooltip has all of it.
        row.explanationLabel.usesSingleLineMode = true
        row.explanationLabel.cell?.wraps = false
        row.explanationLabel.lineBreakMode = .byTruncatingTail
        row.explanationLabel.maximumNumberOfLines = 1
        row.toolTip = ApplicationDetailViewController.toolTip(name: name, summary: summary, path: application.currentPath)
        row.onChevronClick = { [weak self] in self?.openApplication(withID: id) }
        // A mark per kind of settings the app has of its own; a click opens that part.
        row.showMarks(ApplicationPagePart.ownSettings(of: application))
        row.onMarkClick = { [weak self] part in self?.openApplication(withID: id, part: part) }
        return row
    }

    /// "Safari isn't on the list." with "Add Safari": the app's icon, the line, the button.
    /// A name too long for both says "Add" on the button and has the line's room, cut short
    /// there only when even that is too little: read once. Whole in the tooltips and for
    /// VoiceOver. Nothing to remove or open.
    private func makeOfferRow(for app: AppSmoothing.App) -> PreferencesListRow {
        let (name, title) = Self.offerTitles(app.name)
        let add = Self.makeOfferButton(title: title)
        add.target = self
        add.action = #selector(addOfferedApplication(_:))
        add.identifier = Identifier.offerAdd
        add.lineBreakMode = .byTruncatingTail
        // Never more than half the box, whatever the name.
        add.widthAnchor.constraint(lessThanOrEqualToConstant: Self.boxWidth / 2).isActive = true
        let row = PreferencesListRow(
            id: Self.offerRowID,
            title: String(format: text("apps-not-on-list"), name),
            icon: .image(Utils.getApplicationIcon(fromPath: app.bundlePath ?? app.executablePath)),
            accessory: add
        )
        row.isRemovable = false
        row.toolTip = String(format: text("apps-not-on-list"), app.name)
        let whole = String(format: text("apps-add-named"), app.name)
        if title != whole {
            add.toolTip = whole
            add.setAccessibilityLabel(whole)
        }
        return row
    }

    private static func makeOfferButton(title: String) -> NSButton {
        return PreferencesGroupedForm.makePushButton(title: title, target: nil, action: nil)
    }

    /// The name the line shows for `name`; see `offerTitles`.
    static func offerName(_ name: String) -> String {
        return offerTitles(name).name
    }

    /// What the line and its button say, side by side on one line of the list: the name
    /// whole in both ("Add Safari", the button in half the box at most) while it fits;
    /// else the button says "Add" and the line has the room it frees, with the name whole,
    /// or cut short at its end with "…" when even that is too little.
    static func offerTitles(_ name: String) -> (name: String, button: String) {
        let inset = PreferencesGroupedForm.rowHorizontalInset
        let room = boxWidth - 2 * inset - PreferencesListRow.imageIconSize - PreferencesListRow.iconSpacing
        let font = PreferencesGroupedForm.titleFont
        func fits(_ candidate: String, beside title: String) -> Bool {
            let button = makeOfferButton(title: title).fittingSize.width
            let line = String(format: NSLocalizedString("apps-not-on-list", comment: ""), candidate)
            // A label keeps 2 pt free at each side of its line.
            let lineWidth = ceil((line as NSString).size(withAttributes: [.font: font]).width) + 4
            return button <= boxWidth / 2 && lineWidth + PreferencesGroupedForm.controlSpacing + button <= room
        }
        let named = String(format: NSLocalizedString("apps-add-named", comment: ""), name)
        guard !fits(name, beside: named) else { return (name, named) }
        let add = NSLocalizedString("apps-open-panel-prompt", comment: "")
        guard !fits(name, beside: add) else { return (name, add) }
        // The longest beginning of the name that fits, by halves.
        let characters = Array(name)
        var shortest = 1, longest = characters.count - 1
        var fitting = String(characters.prefix(1)) + "…"
        while shortest <= longest {
            let length = (shortest + longest) / 2
            let candidate = String(characters.prefix(length)).trimmingCharacters(in: .whitespaces) + "…"
            if fits(candidate, beside: add) {
                fitting = candidate
                shortest = length + 1
            } else {
                longest = length - 1
            }
        }
        return (fitting, add)
    }

    // MARK: - Allowlist

    @objc func allowlistClick(_ sender: NSSwitch) {
        let limit = sender.state == .on
        if Options.shared.application.allowlist != limit {
            Options.shared.application.allowlist = limit
        }
        syncViewWithOptions()
    }

    // MARK: - Adding

    func showAddMenu(from button: NSButton) {
        presentMenu(makeAddMenu(), button)
    }

    /// The running apps with their icons (those on the list already off, with a checkmark;
    /// those with suggested shortcuts marked "Suggested ring" in grey, a badge), then
    /// "Choose in Finder…". Choosing one adds it with nothing of its own, as always.
    func makeAddMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for candidate in runningApplications() {
            let item = NSMenuItem(title: candidate.name, action: #selector(addRunningApplication(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = candidate
            if let icon = candidate.icon?.copy() as? NSImage {
                icon.size = NSSize(width: Self.menuIconSize, height: Self.menuIconSize)
                item.image = icon
            }
            if let identifier = candidate.bundleIdentifier, ringSuggestions.suggestion(forBundleIdentifier: identifier) != nil {
                item.badge = NSMenuItemBadge(string: text("apps-add-suggested-ring"))
            }
            if Self.listedApplication(for: candidate) != nil {
                item.isEnabled = false
                item.state = .on
            }
            menu.addItem(item)
        }
        if !menu.items.isEmpty {
            menu.addItem(.separator())
        }
        let finder = NSMenuItem(title: text("apps-choose-in-finder"), action: #selector(chooseInFinderClick(_:)), keyEquivalent: "")
        finder.target = self
        finder.identifier = Identifier.chooseInFinder
        menu.addItem(finder)
        return menu
    }

    @objc func addRunningApplication(_ sender: NSMenuItem) {
        guard let candidate = sender.representedObject as? ApplicationCandidate else { return }
        addApplication(
            path: candidate.path, knownPaths: candidate.knownPaths,
            bundleID: candidate.bundleIdentifier, listed: Self.listedApplication(for: candidate)
        )
    }

    @objc func chooseInFinderClick(_ sender: Any?) {
        chooseApplications(view.window) { [weak self] urls in
            self?.addApplications(at: urls)
        }
    }

    /// Choosing apps in Finder: only apps, from /Applications, several at once.
    static func makeOpenPanel() -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.prompt = NSLocalizedString("apps-open-panel-prompt", comment: "")
        return panel
    }

    /// Adds the apps chosen in Finder (by their bundle's path) and opens the page of the last
    /// new one (a new app uses the Scrolling settings until it is changed there); when every
    /// one was on the list already, the first of them blinks.
    func addApplications(at urls: [URL]) {
        var added: Application?
        var existing: Application?
        for url in urls {
            let bundle = url.path
            let chosen = Bundle(url: url)
            let program = chosen?.executablePath
            let bundleID = chosen?.bundleIdentifier
            let (application, isNew) = insertApplication(
                path: bundle, knownPaths: [bundle, program].compactMap { $0 }, bundleID: bundleID,
                listed: Self.applicationListedElsewhere(bundlePath: bundle, bundleID: bundleID)
            )
            if isNew {
                added = application
            } else {
                // (An entry from before that has no identifier yet gets it here too.)
                ApplicationIdentity.remember([.init(bundlePath: bundle, executablePath: program, bundleID: bundleID)])
                existing = existing ?? application
            }
        }
        reloadRows()
        if let id = added.flatMap(rowID(for:)) {
            openApplication(withID: id)
            return
        }
        if let id = existing.flatMap(rowID(for:)) {
            list.flash(id)
        }
        focusList()
    }

    /// Adds the app stored as `path` and opens its page, where its settings are; an app the
    /// list holds already (under any of `knownPaths`, or `listed`) is selected and blinks
    /// instead.
    @discardableResult
    func addApplication(path: String, knownPaths: [String], bundleID: String? = nil, listed: Application? = nil) -> Application {
        let (application, isNew) = insertApplication(path: path, knownPaths: knownPaths, bundleID: bundleID, listed: listed)
        reloadRows()
        if let id = rowID(for: application) {
            if isNew {
                openApplication(withID: id)
                return application
            }
            list.flash(id)
        }
        focusList()
        return application
    }

    /// "Add Safari" of the line: adds the app as "+" adds a running app (by its program's
    /// path; never a second entry for it) and opens its page.
    @objc func addOfferedApplication(_ sender: Any?) {
        guard let app = offeredApplication, let path = app.pathToStore else { return }
        offeredApplication = nil
        let (application, _) = insertApplication(
            path: path, knownPaths: [app.bundlePath, app.executablePath].compactMap { $0 },
            bundleID: app.bundleID, listed: Self.listedApplication(for: app)
        )
        reloadRows()
        if let id = rowID(for: application) {
            openApplication(withID: id)
        }
    }

    /// `listed`: the entry the list has for the app under another path.
    private func insertApplication(
        path: String, knownPaths: [String], bundleID: String?, listed: Application?
    ) -> (Application, isNew: Bool) {
        if let existing = Self.existingApplication(forPaths: knownPaths + [path]) ?? listed {
            return (existing, false)
        }
        let application = Application(path: path)
        application.bundleID = ApplicationIdentity.bundleIDToStore(bundleID, forStoredPath: path)
        Options.shared.application.applications.append(application)
        return (application, true)
    }

    // MARK: - Removing

    /// Where a removal registers its Undo: the window's undo manager while the pane is in
    /// the window. Undo and Redo stay with the manager the removal used, also when they
    /// run while another pane is shown (this pane is then out of the window).
    var undoTarget: UndoManager? {
        return view.window?.undoManager
    }

    /// Removes the app of the row `id` with its settings; Undo puts it back where it was.
    func removeApplication(withID id: String) {
        guard let application = application(forRowID: id) else { return }
        remove(application, undoManager: undoTarget)
    }

    private func remove(_ application: Application, undoManager undo: UndoManager?) {
        guard let position = index(of: application) else { return }
        Options.shared.application.applications.remove(at: position)
        reloadRows()
        guard let undo else { return }
        // (With another copy of the app on the list, only the app's own path tells it apart.)
        let hasCopy = Self.otherEntry(ofAppOf: application) != nil
        undo.registerUndo(withTarget: self) { [weak undo] controller in
            controller.restoreApplication(application, at: position, hasCopy: hasCopy, undoManager: undo)
        }
        undo.setActionName(text("apps-undo-remove"))
    }

    /// An Undo or Redo of a removal shows where it acts, as one of a place of the ring
    /// does: Apps comes forward while another pane shows, with the list, unless the page
    /// open is `application`'s (an app that was added again: its page shows the settings).
    private func comeForward(showing application: Application?) {
        PreferencesButtonsViewController.splitViewController(of: self)?.bringForward(pane: PANEL_IDENTIFIER.application)
        if let detail = detailController, detail.application !== application {
            showList(focusList: false)
        }
    }

    /// Undo of a removal: the same app, with all its settings, in its old place, selected,
    /// and the list has the keyboard; Apps comes forward while another pane shows. Redo
    /// removes it again, in sight too.
    ///
    /// The app may be on the list again (added anew after the removal, also from the folder
    /// an update put it into): then no second entry is made for it. The removed entry's
    /// settings go onto the entry that is there, which stays where it is, and Redo gives
    /// that entry back the settings it had. `hasCopy`: a copy of the app with an entry of
    /// its own was on the list when this one was removed; its settings are never touched.
    private func restoreApplication(_ application: Application, at position: Int, hasCopy: Bool, undoManager undo: UndoManager?) {
        if index(of: application) == nil {
            if let existing = Self.existingApplication(forPaths: Self.knownPaths(forStoredPath: application.path))
                ?? (hasCopy ? nil : Self.otherEntry(ofAppOf: application)) {
                comeForward(showing: existing)
                apply(ApplicationSettings(of: application), to: existing, undoManager: undo)
                return
            }
            Options.shared.application.applications.insert(application, at: position)
        }
        comeForward(showing: application)
        reloadRows()
        list.select(rowID(for: application))
        focusList()
        guard let undo else { return }
        undo.registerUndo(withTarget: self) { [weak undo] controller in
            controller.comeForward(showing: nil)
            controller.remove(application, undoManager: undo)
        }
        undo.setActionName(text("apps-undo-remove"))
    }

    /// Gives `application` `settings` (Undo of a removal of an app that was added again);
    /// Undo and Redo swap them back and forth under the name of the removal.
    private func apply(_ settings: ApplicationSettings, to application: Application, undoManager undo: UndoManager?) {
        let previous = ApplicationSettings(of: application)
        settings.apply(to: application)
        reloadRows()
        if let detail = detailController, detail.application === application {
            // The app's page is open: its parts may grow or shrink (an own ring or set of
            // gestures comes or goes) and its name may change; the pane and the window's
            // title follow.
            detail.syncViewWithOptions()
            contentHeightDidChange()
            onSubpageChange?()
        }
        list.select(rowID(for: application))
        focusList()
        guard let undo else { return }
        undo.registerUndo(withTarget: self) { [weak undo] controller in
            controller.comeForward(showing: application)
            controller.apply(previous, to: application, undoManager: undo)
        }
        undo.setActionName(text("apps-undo-remove"))
    }

    // MARK: - App page

    /// Opens the page of the app of the row `id` in place of the list, on `part` (a mark
    /// of the row), or on the part shown last.
    func openApplication(withID id: String, part: ApplicationPagePart? = nil) {
        guard isViewLoaded, let application = application(forRowID: id) else { return }
        list.select(id)
        if let detail = detailController {
            guard detail.application !== application else {
                if let part { detail.show(part) }
                return
            }
            closeDetail(detail)
        }
        let detail = ApplicationDetailViewController(application: application, uiStateDefaults: uiStateDefaults, part: part)
        part?.remember(in: uiStateDefaults)
        detail.onBack = { [weak self] in self?.showList(focusList: true) }
        // (Also after this page closed: the page open then says it.)
        detail.onInheritChange = { [weak self] in
            self?.reloadRows()
            self?.detailController?.showOwnSettings()
        }
        // An Undo of a removed button row, or of a part's "Reset to Defaults", shows on the
        // page of its app that is open when it runs (the page that made it may be gone);
        // the page then tells its new height.
        detail.buttonsPartShowing = { [weak self] entry in
            guard let open = self?.detailController, open.application === entry else { return nil }
            return open.buttonsPart
        }
        detail.ringPartShowing = { [weak self] entry in
            guard let open = self?.detailController, open.application === entry else { return nil }
            return open.ringPart
        }
        detail.gesturesPartShowing = { [weak self] entry in
            guard let open = self?.detailController, open.application === entry else { return nil }
            return open.gesturesPart
        }
        detail.scrollingPartShowing = { [weak self] entry in
            guard let open = self?.detailController, open.application === entry else { return nil }
            return open.scrollingPart
        }
        detail.onHeightChange = { [weak self] in self?.contentHeightDidChange() }
        addChild(detail)
        detailController = detail
        show(page: detail.view)
        contentHeightDidChange()
        scrollToTop()
        view.window?.makeFirstResponder(detail.view)
        onSubpageChange?()
    }

    /// "Change" of the Shortcut Ring or Gestures pane while only an app's own button or key
    /// opens the ring or runs the gestures: the Apps pane, that app's page on its Buttons
    /// part, with that binding's row selected.
    static func showButtons(of triggers: ApplicationTriggers, from controller: NSViewController) {
        guard let split = PreferencesButtonsViewController.splitViewController(of: controller),
              split.selectPane(withIdentifier: PANEL_IDENTIFIER.application),
              let apps = split.controller(for: PANEL_IDENTIFIER.application) as? PreferencesApplicationViewController,
              let application = apps.applications.first(where: { $0.path == triggers.path }),
              let id = apps.rowID(for: application) else { return }
        apps.openApplication(withID: id, part: .buttons)
        if let binding = triggers.bindingID {
            apps.detailController?.buttonsPart?.list.select(AnyHashable(binding))
        }
    }

    // MARK: - From the menu bar

    /// The entry the menu bar's items use for `app` (by its bundle's path, by its program's,
    /// else by its identifier, as the scroll engine finds it), if the list has one.
    static func listedApplication(for app: AppSmoothing.App) -> Application? {
        return AppSmoothing.entry(for: app, in: Options.shared.application.applications)
    }

    /// "Settings for Safari…" of the menu bar: the Settings window in front, on this pane,
    /// with the app's page or the line that offers to add it.
    static func showSettingsWindow(for app: AppSmoothing.App) {
        MainMenuManager.showPreferencesWindow(paneIdentifier: PANEL_IDENTIFIER.application)
        guard let split = WindowManager.shared.refs[WINDOW_IDENTIFIER.preferencesWindowController]?.contentViewController
                as? PreferencesSplitViewController else { return }
        showSettings(for: app, in: split)
    }

    /// The same in the window of `split`: this pane selected, then `showSettings(for:)`.
    static func showSettings(for app: AppSmoothing.App, in split: PreferencesSplitViewController) {
        guard split.selectPane(withIdentifier: PANEL_IDENTIFIER.application),
              let apps = split.controller(for: PANEL_IDENTIFIER.application) as? PreferencesApplicationViewController
        else { return }
        apps.showSettings(for: app)
    }

    /// The app's page when it is on the list (on the part shown last; a page of it that is
    /// open stays as it is, showing what is stored now); else the list, scrolled to its top,
    /// with one line that offers to add the app (the line of an earlier ask goes). Nothing
    /// is added here.
    func showSettings(for app: AppSmoothing.App) {
        _ = view
        offeredApplication = nil
        // What the menu bar changed meanwhile ("Smooth Scrolling in …" may have added the
        // app or changed its settings), as when the pane appears.
        syncViewWithOptions()
        reloadRows()
        if let entry = Self.listedApplication(for: app), let id = rowID(for: entry) {
            openApplication(withID: id)
            return
        }
        showList(focusList: false)
        offeredApplication = app
        reloadRows()
        list.select(nil)
        contentHeightDidChange()
        scrollToTop()
        focusList()
    }

    /// Back from an app's page to the list, with that app selected.
    func showList(focusList shouldFocus: Bool) {
        guard isViewLoaded, let detail = detailController else { return }
        let application = detail.application
        closeDetail(detail)
        show(page: listPage)
        reloadRows()
        list.select(rowID(for: application))
        contentHeightDidChange()
        if shouldFocus {
            focusList()
        }
        onSubpageChange?()
    }

    private func closeDetail(_ detail: ApplicationDetailViewController) {
        detail.pageWillClose()
        detail.view.removeFromSuperview()
        detail.removeFromParent()
        detailController = nil
    }

    /// Puts `page` (the list, or an app's page) in the pane instead of the other.
    private func show(page: NSView) {
        guard page !== currentPage else { return }
        currentPage?.removeFromSuperview()
        currentPage = page
        page.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(page)
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: view.topAnchor),
            page.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            page.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func contentHeightDidChange() {
        PreferencesForm.fitToContent(self)
    }

    private func scrollToTop() {
        guard let scrollView = view.enclosingScrollView else { return }
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func focusList() {
        guard let window = view.window, list.window === window else { return }
        window.makeFirstResponder(list)
    }

    /// One muted line, inset like the texts of the rows above it.
    private func makeAllowlistEmptyNote() -> NSView {
        let label = NSTextField(wrappingLabelWithString: text("apps-limit-empty"))
        label.identifier = Identifier.allowlistEmpty
        label.font = PreferencesGroupedForm.explanationFont
        label.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        label.isSelectable = false
        let inset = PreferencesGroupedForm.rowHorizontalInset
        label.preferredMaxLayoutWidth = Self.boxWidth - 2 * inset
        label.translatesAutoresizingMaskIntoConstraints = false
        allowlistEmptyLabel = label
        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: holder.topAnchor),
            label.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            label.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: inset),
            label.trailingAnchor.constraint(lessThanOrEqualTo: holder.trailingAnchor, constant: -inset),
        ])
        return holder
    }

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }
}

// MARK: - Settings of an app

/// What an app's entry holds besides its path, as stored: moved from one entry to another
/// by Undo (the stored format does not change).
struct ApplicationSettings {
    let displayName: String?
    let inherit: Bool
    let scroll: OPTIONS_SCROLL_DEFAULT
    let buttons: OPTIONS_BUTTONS_DEFAULT?
    let ring: ApplicationRing?
    let gestures: ApplicationGestures?
    let thumbWheel: ApplicationThumbWheel?

    init(of application: Application) {
        displayName = application.displayName
        inherit = application.inherit
        scroll = application.scroll
        buttons = application.buttons
        ring = application.ring
        gestures = application.gestures
        thumbWheel = application.thumbWheel
    }

    func apply(to application: Application) {
        application.displayName = displayName
        application.inherit = inherit
        application.scroll = scroll
        application.buttons = buttons
        application.ring = ring
        application.gestures = gestures
        application.thumbWheel = thumbWheel
    }
}

// MARK: - List row

/// A row of the apps list: a click on its chevron opens the app's page, as a double click
/// on the row does. Before the chevron a small mark per kind of settings the app has of
/// its own (`ApplicationPagePart`); a click on one opens the page on that part.
final class ApplicationListRow: PreferencesListRow {

    var onChevronClick: (() -> Void)?
    var onMarkClick: ((ApplicationPagePart) -> Void)?

    /// Around the chevron, where a click counts as a click on it.
    static let chevronHitOutset: CGFloat = 8
    /// The marks' symbols, in points, and the room between two.
    static let markPointSize: CGFloat = 12
    static let markSpacing: CGFloat = 5

    /// The kinds the marks are of, in the order of the page's parts; empty: no marks.
    private(set) var marks: [ApplicationPagePart] = []
    private(set) var markViews: [NSImageView] = []
    private var marksStack: NSStackView?

    /// Shows a mark per part of `parts` (once, after the row is made).
    func showMarks(_ parts: [ApplicationPagePart]) {
        guard marksStack == nil, !parts.isEmpty else { return }
        marks = parts
        let configuration = NSImage.SymbolConfiguration(pointSize: Self.markPointSize, weight: .regular)
        markViews = parts.map { part in
            let view = PreferencesListImageView()
            view.image = NSImage(systemSymbolName: part.markSymbol, accessibilityDescription: part.markLabel)?
                .withSymbolConfiguration(configuration)
            view.imageScaling = .scaleNone
            view.toolTip = part.markLabel
            view.setAccessibilityElement(false)
            return view
        }
        let stack = NSStackView(views: markViews)
        stack.orientation = .horizontal
        stack.spacing = Self.markSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let inset = PreferencesGroupedForm.rowHorizontalInset
        let spacing = PreferencesListRow.chevronSpacing
        var constraints = [
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: stack.leadingAnchor, constant: -spacing),
            explanationLabel.trailingAnchor.constraint(lessThanOrEqualTo: stack.leadingAnchor, constant: -spacing),
        ]
        if let chevronView {
            constraints.append(stack.trailingAnchor.constraint(equalTo: chevronView.leadingAnchor, constant: -spacing))
        } else {
            constraints.append(stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset))
        }
        NSLayoutConstraint.activate(constraints)
        marksStack = stack
        applyEnabled()
    }

    /// The marks in the tertiary colour, white on the accent-coloured selection.
    override func applyEnabled() {
        super.applyEnabled()
        for view in markViews {
            view.contentTintColor = isHighlighted ? .alternateSelectedControlTextColor : .tertiaryLabelColor
        }
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        guard event.clickCount == 1 else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let part = mark(at: point) {
            onMarkClick?(part)
        } else if isChevronHit(at: point) {
            onChevronClick?()
        }
    }

    /// `point` in the row's coordinates is on (or close around) the chevron.
    func isChevronHit(at point: NSPoint) -> Bool {
        guard let chevronView else { return false }
        let outset = Self.chevronHitOutset
        return chevronView.frame.insetBy(dx: -outset, dy: -outset).contains(point)
    }

    /// The part of the mark at `point` in the row's coordinates (or close around it).
    func mark(at point: NSPoint) -> ApplicationPagePart? {
        for (index, view) in markViews.enumerated() {
            let frame = convert(view.bounds, from: view).insetBy(dx: -2, dy: -4)
            if frame.contains(point) { return marks[index] }
        }
        return nil
    }

    /// The title and the line under it, then what the marks say ("Own button settings").
    override func accessibilityLabel() -> String? {
        let base = super.accessibilityLabel() ?? title
        guard !marks.isEmpty else { return base }
        return ([base] + marks.map(\.markLabel)).joined(separator: ", ")
    }
}

// MARK: - The app's page as the window sees it

extension PreferencesApplicationViewController: PreferencesPaneWithSubpage {
    /// The open app's name; nil while the list shows.
    var subpageTitle: String? {
        return detailController?.title
    }

    func leaveSubpage() {
        showList(focusList: true)
    }

    /// The open app's stored path, for the window's history (in memory only).
    var subpageToken: String? {
        return detailController?.application.path
    }

    func hasSubpage(_ token: String) -> Bool {
        return applications.contains { $0.path == token }
    }

    /// The page of the app stored under `token`, on the part shown last (nothing is
    /// remembered: no part is asked for).
    func showSubpage(_ token: String) {
        _ = view
        guard let application = applications.first(where: { $0.path == token }) else { return }
        // (The list has the app's row once the pane appeared; a pane that was never shown
        // since the app came back does not.)
        if rowID(for: application) == nil {
            reloadRows()
        }
        guard let id = rowID(for: application) else { return }
        openApplication(withID: id)
    }
}
