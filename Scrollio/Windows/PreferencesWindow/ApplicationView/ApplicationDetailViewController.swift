//
//  ApplicationDetailViewController.swift
//  Mos
//  The page of one app under Apps, opened from its row in the list (it replaces the old
//  per-app popover). The way back is the window's: a back button in its title bar, beside
//  the app's name (PreferencesWindowController), as in System Settings; Esc and ⌘[ go back
//  too. A box shows the app (icon, name, what it has of its own, "Show in Finder"; where
//  it is in the tooltip), with a muted line under it while
//  "Change scrolling only in these apps" is on and the app's scrolling is not left to macOS
//  (being on the list changes the app's scrolling, whatever it was added for); under it a
//  segmented control
//  chooses the part of the page that shows (`ApplicationPagePart`: Scrolling, Buttons,
//  Gestures, Shortcut Ring), one at a time, so the page stays short; a small dot on a
//  segment says that the app has settings of that kind of its own. The part shown last is shown
//  again, for every app alike (the UI state, beside Advanced of Scrolling); a part that
//  does not exist falls back to Scrolling, and a mark of the list opens its own part.
//
//  The page only edits the app it was opened for: `inherit` and its scroll options (with
//  its thumb wheel's speed and swap), its own buttons and thumb wheel action, its
//  `gestures` and its `ring`. The Apps pane puts the page in place of the list and takes
//  it away again; the page tells it when its height changed (the part, or the part's
//  content). An Undo or Redo of a change made in another pane that changes the bindings
//  of Buttons shows the part again (what its first row says follows them).
//

import Cocoa

final class ApplicationDetailViewController: NSViewController {

    /// Identifiers for the controls (tests and accessibility tooling).
    enum Identifier {
        static let header = NSUserInterfaceItemIdentifier("apps-detail-header")
        static let showInFinder = NSUserInterfaceItemIdentifier("apps-detail-show-in-finder")
        static let allowlistNote = NSUserInterfaceItemIdentifier("apps-detail-allowlist-note")
        static let parts = NSUserInterfaceItemIdentifier("apps-detail-parts")
        static let inherit = ApplicationScrollingPartViewController.Identifier.inherit
        static let generalRing = ApplicationRingPartViewController.Identifier.generalRing
        static let generalGestures = ApplicationGesturesPartViewController.Identifier.generalGestures
    }

    /// As wide as the Scrolling settings under the header.
    static let paneWidth: CGFloat = PreferencesScrollingViewController.paneWidth

    let application: Application
    private let uiStateDefaults: UserDefaults
    /// The parts of the page, in the order of the control.
    let parts: [ApplicationPagePart]

    /// Esc or ⌘[ asked to go back to the list.
    var onBack: (() -> Void)?
    /// The app's own settings changed in a way the list shows (its line, its marks). The
    /// Buttons part gets it as it is (an Undo there outlives the page).
    var onInheritChange: (() -> Void)? {
        didSet {
            buttonsPart?.onOwnButtonsChange = onInheritChange
            scrollingPart?.onInheritChange = onInheritChange
            scrollingPart?.onOwnThumbWheelChange = ownThumbWheelChange()
        }
    }
    /// The pane's answer to which Buttons part shows an app's entry now; the Buttons part
    /// gets it as it is (an Undo there outlives the page).
    var buttonsPartShowing: ((Application) -> ApplicationButtonsViewController?)? {
        didSet { buttonsPart?.partShowing = buttonsPartShowing }
    }
    /// The same for the Shortcut Ring part and the Gestures part ("Reset to Defaults" has
    /// an Undo; so has the Buttons part's).
    var ringPartShowing: ((Application) -> ApplicationRingPartViewController?)? {
        didSet { ringPart?.partShowing = ringPartShowing }
    }
    var gesturesPartShowing: ((Application) -> ApplicationGesturesPartViewController?)? {
        didSet { gesturesPart?.partShowing = gesturesPartShowing }
    }
    /// The same for the Scrolling part (its "Reset to Defaults" takes the app's own thumb
    /// wheel action too, which the Buttons part and the list show).
    var scrollingPartShowing: ((Application) -> ApplicationScrollingPartViewController?)? {
        didSet { scrollingPart?.partShowing = scrollingPartShowing }
    }
    /// The page's height changed: another part, the settings loaded, "Advanced" opened or
    /// closed, a row came or went.
    var onHeightChange: (() -> Void)?
    /// "Show in Finder" of the app's box: selects the app in Finder. Inert under XCTest;
    /// tests replace it.
    var revealInFinder: (URL) -> Void = { url in
        guard !AppRuntime.isRunningXCTest else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - Views (read access for tests)

    private(set) var headerRow: ApplicationDetailHeaderRow!
    private(set) var headerSection: PreferencesGroupSection!
    /// Under the app's box while "Change scrolling only in these apps" is on and the app's
    /// scrolling is not Left to macOS: being on the list changes how the app scrolls, also
    /// for an app added only for its buttons, gestures or ring.
    private(set) var allowlistNote: NSTextField!
    private var controlUnderHeader: NSLayoutConstraint!
    private var controlUnderNote: NSLayoutConstraint!
    private(set) var partControl: NSSegmentedControl!
    /// Holds the view of the part shown.
    private(set) var partContainer: NSView!
    private(set) var shownPart: ApplicationPagePart
    /// Each part's controller, by the part's id: made with the page.
    private(set) var partControllers: [String: ApplicationPagePartController] = [:]
    /// The bindings of Buttons the part shown was last shown with: an Undo or Redo of a
    /// change made in another pane (Buttons, or the Gestures or Shortcut Ring pane's choice
    /// of the button) that changed them shows the part again.
    private var shownGeneralBindings: [ButtonBinding] = []

    var scrollingPart: ApplicationScrollingPartViewController! {
        return partControllers[ApplicationPagePart.scrolling.id] as? ApplicationScrollingPartViewController
    }
    var buttonsPart: ApplicationButtonsViewController! {
        return partControllers[ApplicationPagePart.buttons.id] as? ApplicationButtonsViewController
    }
    var ringPart: ApplicationRingPartViewController! {
        return partControllers[ApplicationPagePart.ring.id] as? ApplicationRingPartViewController
    }
    var gesturesPart: ApplicationGesturesPartViewController! {
        return partControllers[ApplicationPagePart.gestures.id] as? ApplicationGesturesPartViewController
    }
    /// "Scrolling in Safari" and its pop-up.
    var scrollingChoiceRow: PreferencesGroupRow! { return scrollingPart.choiceRow }
    var scrollingChoicePopUp: NSPopUpButton { return scrollingPart.choicePopUp }
    var scrollingController: PreferencesScrollingViewController! { return scrollingPart.scrollingController }
    var ringSection: PreferencesGroupSection! { return ringPart.ringSection }
    var generalRingRow: PreferencesSwitchRow! { return ringPart.generalRingRow }
    var generalRingSwitch: NSSwitch { return generalRingRow.toggle }
    var ringController: RingPreferencesViewController? { return ringPart.ringController }

    // MARK: - Lifecycle

    /// - Parameters:
    ///   - uiStateDefaults: where the part shown last and "Advanced" of the Scrolling
    ///     settings are remembered (shared with the Scrolling pane); tests and screenshots
    ///     give a store of their own.
    ///   - part: the part to open on (a mark of the list); nil: the one shown last.
    init(
        application: Application,
        uiStateDefaults: UserDefaults = .standard,
        part: ApplicationPagePart? = nil,
        parts: [ApplicationPagePart] = ApplicationPagePart.all
    ) {
        self.application = application
        self.uiStateDefaults = uiStateDefaults
        self.parts = parts
        let wanted = part ?? ApplicationPagePart.remembered(in: uiStateDefaults)
        shownPart = parts.contains(wanted) ? wanted : (parts.first ?? .scrolling)
        super.init(nibName: nil, bundle: nil)
        title = application.getName()
    }

    required init?(coder: NSCoder) {
        fatalError("ApplicationDetailViewController is built in code")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func loadView() {
        let root = ApplicationDetailView()
        root.translatesAutoresizingMaskIntoConstraints = false
        root.onBack = { [weak self] in self?.goBack() }

        let reveal = PreferencesGroupedForm.makePushButton(
            title: NSLocalizedString("apps-show-in-finder", comment: ""), target: self, action: #selector(showInFinderClick(_:))
        )
        reveal.identifier = Identifier.showInFinder
        headerRow = ApplicationDetailHeaderRow(
            name: application.getName(),
            summary: ApplicationPagePart.summary(of: application),
            path: application.currentPath,
            icon: application.getIcon(),
            button: reveal
        )
        headerRow.identifier = Identifier.header
        let header = PreferencesGroupSection(
            width: PreferencesGroupedForm.boxWidth(paneWidth: Self.paneWidth),
            rows: [headerRow]
        )
        headerSection = header

        let control = NSSegmentedControl(
            labels: parts.map(\.title), trackingMode: .selectOne, target: self, action: #selector(partClick(_:))
        )
        control.identifier = Identifier.parts
        control.segmentStyle = .automatic
        control.translatesAutoresizingMaskIntoConstraints = false
        control.setAccessibilityLabel(NSLocalizedString("apps-detail-parts", comment: ""))
        partControl = control

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        partContainer = container

        let note = NSTextField(wrappingLabelWithString: Self.allowlistNoteText(fitting: application.getName()))
        note.identifier = Identifier.allowlistNote
        note.font = PreferencesGroupedForm.explanationFont
        note.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        note.isSelectable = false
        let inset = PreferencesGroupedForm.rowHorizontalInset
        note.preferredMaxLayoutWidth = PreferencesGroupedForm.boxWidth(paneWidth: Self.paneWidth) - 2 * inset
        note.translatesAutoresizingMaskIntoConstraints = false
        allowlistNote = note

        for view in [header, note, control, container] {
            root.addSubview(view)
        }
        let margin = PreferencesGroupedForm.margin
        controlUnderHeader = control.topAnchor.constraint(equalTo: header.bottomAnchor, constant: PreferencesGroupedForm.boxSpacing)
        controlUnderNote = control.topAnchor.constraint(equalTo: note.bottomAnchor, constant: PreferencesGroupedForm.boxSpacing)
        let showsNote = Self.showsAllowlistNote(for: application)
        note.isHidden = !showsNote
        NSLayoutConstraint.activate([
            // The app's box begins where the first box of every pane does.
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: margin),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: margin),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -margin),
            // A muted line close under the box, inset like the texts of its row.
            note.topAnchor.constraint(equalTo: header.bottomAnchor, constant: PreferencesGroupedForm.noteSpacing),
            note.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: inset),
            note.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -inset),
            showsNote ? controlUnderNote : controlUnderHeader,
            control.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            control.leadingAnchor.constraint(greaterThanOrEqualTo: root.leadingAnchor, constant: margin),
            // The part brings its own margins: the space above its first box.
            container.topAnchor.constraint(equalTo: control.bottomAnchor),
            container.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])

        // Every part is made now (their controls answer at once), and one is shown.
        for part in parts {
            let controller = part.makeController(application, uiStateDefaults)
            // (A part out of sight changes nothing on screen; the pane only measures again.)
            controller.onHeightChange = { [weak self] in self?.onHeightChange?() }
            if let scrolling = controller as? ApplicationScrollingPartViewController {
                // The pane's own, as it is: an Undo of a pick after the page closed still
                // reaches the list.
                scrolling.onInheritChange = onInheritChange
                scrolling.onChoiceChange = { [weak self] in self?.syncAllowlistNote() }
                scrolling.onOwnThumbWheelChange = ownThumbWheelChange()
                scrolling.partShowing = scrollingPartShowing
            }
            if let buttons = controller as? ApplicationButtonsViewController {
                buttons.onOwnButtonsChange = onInheritChange
                buttons.partShowing = buttonsPartShowing
                // "Set Up…" of the Gestures and Ring parts records there while the part is
                // out of the window: its Undo goes to the page's window.
                buttons.pageUndoManager = { [weak self] in self?.viewIfLoaded?.window?.undoManager }
                // "Show in Safari › Gestures" (and › Shortcut Ring) of a row: the gestures
                // and the ring of this app, not the panes.
                buttons.onGestureSettingsRequested = { [weak self] in self?.show(.gestures) }
                buttons.onRingSettingsRequested = { [weak self] in self?.show(.ring) }
                buttons.onThumbWheelSettingsRequested = { [weak self] in self?.showThumbWheelSettings() }
            }
            if let ring = controller as? ApplicationRingPartViewController {
                ring.partShowing = ringPartShowing
                ring.showApplicationButtons = { [weak self] id in self?.showButtons(selecting: id) }
                ring.setUpButton = { [weak self] anchor in self?.setUpButton(SystemShortcut.shortcutRing, from: anchor) }
            }
            if let gestures = controller as? ApplicationGesturesPartViewController {
                gestures.partShowing = gesturesPartShowing
                gestures.showApplicationButtons = { [weak self] id in self?.showButtons(selecting: id) }
                gestures.setUpButton = { [weak self] anchor in self?.setUpButton(SystemShortcut.mouseGestureNavigation, from: anchor) }
            }
            addChild(controller)
            controller.view.translatesAutoresizingMaskIntoConstraints = false
            partControllers[part.id] = controller
        }
        // "Use the general ring" and "Use the general gestures" change the app's mark in
        // the list too.
        ringPart?.onHeightChange = { [weak self] in
            self?.onHeightChange?()
            self?.onInheritChange?()
        }
        gesturesPart?.onHeightChange = { [weak self] in
            self?.onHeightChange?()
            self?.onInheritChange?()
        }

        view = root
        put(shownPart)
        showOwnSettings()
        root.setFrameSize(root.fittingSize)
        // An Undo or Redo in another pane can change what the first rows of the Gestures
        // and Shortcut Ring parts say (and the Buttons part's lines): they follow.
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(undoManagerDidChange(_:)), name: name, object: nil)
        }
        // "Smooth Scrolling in …" of the menu bar changes an app's scrolling while its page
        // is open: the page shows it when its window becomes key again.
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowDidBecomeKey(_:)), name: NSWindow.didBecomeKeyNotification, object: nil
        )
    }

    /// The page's window became key (back from the menu bar or another app): the Scrolling
    /// part, the app's box and the line under it show what is stored now (as General shows
    /// the login item and the access). The other parts hold nothing that changes from
    /// outside the window.
    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard isViewLoaded, let window = notification.object as? NSWindow, window === view.window else { return }
        scrollingPart?.syncViewWithOptions()
        showOwnSettings()
        syncAllowlistNote()
    }

    /// An Undo or Redo ran: while the page is in a window and the bindings of Buttons are
    /// not the ones the part shown was shown with, the part shows them, and the app's box
    /// and dots follow. (Undo of the app's own buttons shows itself; see
    /// `ApplicationButtonsViewController.showUndoableChange`.)
    @objc private func undoManagerDidChange(_ notification: Notification) {
        guard isViewLoaded, view.window != nil else { return }
        let general = Options.shared.buttons.binding
        guard !Self.sameBindings(general, shownGeneralBindings) else { return }
        shownGeneralBindings = general
        shownController?.syncViewWithOptions()
        showOwnSettings()
    }

    /// The same bindings, stored the same way (also where a numbered button is said to be,
    /// which its name follows).
    private static func sameBindings(_ a: [ButtonBinding], _ b: [ButtonBinding]) -> Bool {
        return a.count == b.count && zip(a, b).allSatisfy { ButtonRowChange.isSame($0, $1) }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // The Scrolling pane may have changed what an inheriting app shows.
        syncViewWithOptions()
        // The page opens: the line under the app's box takes room only while it shows.
        syncAllowlistNote(decidingRoom: true)
    }

    /// The controller of the part shown.
    var shownController: ApplicationPagePartController? {
        return partControllers[shownPart.id]
    }

    /// What the Scrolling part calls when the app's own thumb wheel function changed there
    /// (its Thumb wheel › Action, a reset, the reset's Undo): the Buttons part shows its row
    /// again, and the list its mark through the pane's own `onInheritChange`, held here as
    /// it is, so that an Undo after the page closed still reaches the list.
    private func ownThumbWheelChange() -> () -> Void {
        let list = onInheritChange
        return { [weak self] in
            self?.buttonsPart?.syncViewWithOptions()
            list?()
        }
    }

    // MARK: - Parts

    /// "Show in Safari › Scrolling" of the Buttons part's thumb wheel row: the app's Scrolling
    /// part, with its Thumb wheel box in view while the app has its own settings (Own
    /// Settings or Left to macOS). With Same as Scrolling the part shows that choice and its
    /// line, and no box: the general Scrolling pane would show the general action's values,
    /// not this app's action, and another pick here shows the app's own, with its action.
    func showThumbWheelSettings() {
        show(.scrolling)
        guard let scrolling = scrollingPart else { return }
        scrolling.syncViewWithOptions()
        guard scrolling.showsSettings else { return }
        scrolling.scrollingController.revealThumbWheel()
    }

    /// "Show in Figma › Buttons" of the Gestures and Shortcut Ring parts' first rows: the Buttons part,
    /// with the row of the app's own binding `id` selected.
    func showButtons(selecting id: UUID) {
        show(.buttons)
        buttonsPart?.list.select(AnyHashable(id))
    }

    /// "Set Up…" of the Gestures and Shortcut Ring parts' first rows: the Buttons part's
    /// recorder, at `anchor`, takes a button (a mouse button for the gestures) or a key
    /// that does `action` only while the app is in front; the part stays, and its row says
    /// what was recorded at once.
    func setUpButton(_ action: SystemShortcut.Shortcut, from anchor: NSView) {
        buttonsPart?.beginAddingBinding(action: action, from: anchor) { [weak self] in
            self?.shownController?.syncViewWithOptions()
        }
    }

    /// Shows `part` in place of the one shown, remembers it for every app's page, and tells
    /// the pane the page's height changed.
    func show(_ part: ApplicationPagePart) {
        guard isViewLoaded, parts.contains(part) else { return }
        guard part != shownPart else {
            part.remember(in: uiStateDefaults)
            return
        }
        shownController?.partWillHide()
        shownPart = part
        part.remember(in: uiStateDefaults)
        put(part)
        // (The selected segment's dot takes the selection's colour.)
        showOwnSettings()
        // A part opens: the line under the app's box takes room only while it shows.
        syncAllowlistNote(decidingRoom: true)
        onHeightChange?()
    }

    /// Puts `part`'s view in the container (taking out the one there) and selects its
    /// segment.
    private func put(_ part: ApplicationPagePart) {
        guard let controller = partControllers[part.id] else { return }
        for subview in partContainer.subviews where subview !== controller.view {
            subview.removeFromSuperview()
        }
        partControl.selectedSegment = parts.firstIndex(of: part) ?? 0
        guard controller.view.superview !== partContainer else { return }
        shownGeneralBindings = Options.shared.buttons.binding
        controller.syncViewWithOptions()
        let partView = controller.view
        partContainer.addSubview(partView)
        NSLayoutConstraint.activate([
            partView.topAnchor.constraint(equalTo: partContainer.topAnchor),
            partView.leadingAnchor.constraint(equalTo: partContainer.leadingAnchor),
            partView.trailingAnchor.constraint(equalTo: partContainer.trailingAnchor),
            partView.bottomAnchor.constraint(equalTo: partContainer.bottomAnchor),
        ])
    }

    @objc func partClick(_ sender: NSSegmentedControl) {
        guard parts.indices.contains(sender.selectedSegment) else { return }
        show(parts[sender.selectedSegment])
    }

    /// The page goes away: what a part opened closes.
    func pageWillClose() {
        for controller in partControllers.values {
            controller.partWillHide()
        }
    }

    // MARK: - Refresh

    func syncViewWithOptions() {
        guard isViewLoaded else { return }
        // (Undo of a removal can bring back the name the app had.)
        let name = application.getName()
        if title != name {
            title = name
            headerRow.title = name
        }
        shownGeneralBindings = Options.shared.buttons.binding
        for controller in partControllers.values {
            controller.syncViewWithOptions()
        }
        showOwnSettings()
        syncAllowlistNote()
    }

    /// The line under the app's box: its words (the app's name may change with an Undo of
    /// its removal), and whether it shows. Its room is decided when the page or a part
    /// opens (`decidingRoom`: there only while the line shows); while the page stays open
    /// the room stays, and a pick in "Scrolling in Safari" only fades the line out or in,
    /// so the pop-up under it does not move. A line that must show and has no room gets it
    /// (the page opened while it did not show). The pane measures again when the room
    /// comes or goes.
    func syncAllowlistNote(decidingRoom: Bool = false) {
        guard isViewLoaded else { return }
        let text = Self.allowlistNoteText(fitting: application.getName())
        if allowlistNote.stringValue != text {
            allowlistNote.stringValue = text
        }
        let showsNote = Self.showsAllowlistNote(for: application)
        let alpha: CGFloat = showsNote ? 1 : 0
        if allowlistNote.alphaValue != alpha {
            allowlistNote.alphaValue = alpha
            // (A line faded out is not read out either.)
            allowlistNote.setAccessibilityElement(showsNote)
        }
        let hasRoom = showsNote || (!decidingRoom && !allowlistNote.isHidden)
        guard allowlistNote.isHidden == hasRoom else { return }
        allowlistNote.isHidden = !hasRoom
        NSLayoutConstraint.deactivate([hasRoom ? controlUnderHeader : controlUnderNote])
        NSLayoutConstraint.activate([hasRoom ? controlUnderNote : controlUnderHeader])
        onHeightChange?()
    }

    /// The line under the app's box shows (faded out, it may still keep its room).
    var allowlistNoteShows: Bool {
        return isViewLoaded && !allowlistNote.isHidden && allowlistNote.alphaValue > 0
    }

    /// What the app has of its own changed (a part, an Undo, the list's own refresh): the
    /// box's line and tooltip say it, and a dot marks each part's segment the app has
    /// settings of its own in.
    func showOwnSettings() {
        guard isViewLoaded else { return }
        let summary = ApplicationPagePart.summary(of: application)
        headerRow.explanation = summary
        headerRow.toolTip = Self.toolTip(name: application.getName(), summary: summary, path: application.currentPath)
        headerRow.explanationLabel.toolTip = headerRow.toolTip
        for (index, part) in parts.enumerated() {
            let own = part.hasOwnSettings(application)
            let selected = index == partControl.selectedSegment
            partControl.setImage(Self.segmentImage(own: own ? part.markLabel : nil, onSelection: selected), forSegment: index)
            partControl.setToolTip(own ? part.markLabel : nil, forSegment: index)
        }
    }

    /// The dot's diameter, and the room before it and after it, up to the segment's title.
    /// macOS 26 puts a segment's picture at the segment's edge, away from the title (macOS 27
    /// centres the two together): there the room is before the dot, so that it stands by the
    /// title and not by the edge.
    static let dotSide: CGFloat = 6
    static let dotRoom: (before: CGFloat, after: CGFloat) = {
        if #available(macOS 27.0, *) { return (0, 3) }
        if #available(macOS 26.0, *) { return (6, 0) }
        return (0, 3)
    }()

    /// The dot on a part's segment: a small circle in the accent colour, said as the mark of
    /// the list ("Own gestures"), with room after it before the title. On the selected
    /// segment, which can be that colour, a template the control tints as its title (white
    /// on the accent, dark in a window in the back).
    static func ownDot(label: String, onSelection: Bool = false) -> NSImage {
        return segmentImage(own: label, onSelection: onSelection)
    }

    /// What a segment shows before its title: the dot while the app has settings of that
    /// kind of its own (`own`: what it says), else the same room, clear. Every segment has
    /// it, so the control keeps its width and no segment moves when a switch below makes a
    /// part the app's own or takes it away.
    static func segmentImage(own label: String?, onSelection: Bool) -> NSImage {
        let size = NSSize(width: dotRoom.before + dotSide + dotRoom.after, height: dotSide)
        let image = NSImage(size: size, flipped: false) { _ in
            guard label != nil else { return true }
            (onSelection ? NSColor.black : NSColor.controlAccentColor).setFill()
            NSBezierPath(ovalIn: NSRect(x: dotRoom.before, y: 0, width: dotSide, height: dotSide)).fill()
            return true
        }
        image.isTemplate = onSelection
        image.accessibilityDescription = label
        return image
    }

    /// The line under the app's box shows while "Change scrolling only in these apps" is
    /// on (every app on the list then scrolls as its Scrolling part says, also one added
    /// only for its buttons, gestures or ring) and what the app really gets is not left to
    /// macOS (then it scrolls as an app off the list does): its own values, or with Same as
    /// Scrolling the Scrolling settings' (which may be not smoothed and not reversed too),
    /// whatever the pop-up shows (Own Settings held over values that say Left to macOS).
    static func showsAllowlistNote(for application: Application) -> Bool {
        guard Options.shared.application.allowlist else { return false }
        let scroll = application.inherit ? Options.shared.scroll : application.scroll
        return ApplicationScrollingChoice.of(inherit: false, scroll: scroll) != .leftToMacOS
    }

    /// "Safari is on the list, so Scrollio changes how it scrolls. To leave that to macOS,
    /// choose Left to macOS in Safari › Scrolling."
    static func allowlistNoteText(name: String) -> String {
        return String(format: NSLocalizedString("apps-detail-allowlist-note", comment: ""), name)
    }

    /// The same with `name` cut short where the line would take more than two lines (the
    /// whole name is in the app's box right above it).
    static func allowlistNoteText(fitting name: String) -> String {
        let width = PreferencesGroupedForm.boxWidth(paneWidth: paneWidth) - 2 * PreferencesGroupedForm.rowHorizontalInset
        return allowlistNoteText(name: ApplicationPagePart.name(name, fittingTwoLinesOf: width) { [allowlistNoteText(name: $0)] })
    }

    /// What opens the Shortcut Ring while an app is in front: whether the part folds the
    /// app's own ring.
    enum RingTrigger: Equatable {
        /// A button or key opens it there (Buttons', or one of the app's own).
        case opens
        /// Nothing opens it anywhere yet: neither Buttons nor any app's own buttons.
        case noTrigger
        /// Something opens it in other apps (a binding of Buttons, or another app's own),
        /// but nothing with this app in front.
        case replacedHere

        /// What opens the ring while `application` is in front, by the rule the Shortcut
        /// Ring pane counts by (`ApplicationTriggerRule`): Buttons' bindings with the app's
        /// own in them, as a press goes by them; and else whether anything opens it with
        /// another app in front.
        static func of(
            _ application: Application, general: [ButtonBinding],
            applications: [Application] = ApplicationTriggerRule.storedApplications
        ) -> RingTrigger {
            let rule = ApplicationTriggerRule.shortcutRing
            if !rule.bindings(general: general, own: application.ownButtonBindings).isEmpty { return .opens }
            let elsewhere = !rule.bindings(general: general).isEmpty
                || !rule.onlyInApps(general: general, applications: applications).isEmpty
            return elsewhere ? .replacedHere : .noTrigger
        }
    }

    /// "While Safari is in front, the general ring opens." / "While Safari is in front,
    /// the ring below opens." (The app in front decides, not the one under the pointer.)
    /// What opens it there is the part's first row ("Button or key").
    static func generalRingExplanation(on: Bool, name: String) -> String {
        let format = NSLocalizedString(on ? "apps-detail-ring-general-on" : "apps-detail-ring-general-off", comment: "")
        return String(format: format, name)
    }

    /// "While Safari is in front, the general gestures run." / "While Safari is in front,
    /// the gestures below run." (The app in front decides, not the one under the pointer.)
    /// The button that runs them there is the part's first row ("Button to hold").
    static func generalGesturesExplanation(on: Bool, name: String) -> String {
        let format = NSLocalizedString(on ? "apps-detail-gestures-general-on" : "apps-detail-gestures-general-off", comment: "")
        return String(format: format, name)
    }

    // MARK: - Actions

    /// "Show in Finder": the app's bundle (or its program, outside a bundle), selected,
    /// where the app is now.
    @objc func showInFinderClick(_ sender: NSButton) {
        revealInFinder(URL(fileURLWithPath: Self.bundlePath(for: application.currentPath)))
    }

    /// Esc, when a control of the page passes it on as a command.
    override func cancelOperation(_ sender: Any?) {
        goBack()
    }

    private func goBack() {
        onBack?()
    }

    // MARK: - Views

    /// The app bundle of an app stored as `path` (not the program inside it that running
    /// apps are stored by); `path` itself outside a bundle.
    static func bundlePath(for path: String) -> String {
        return ApplicationIdentity.bundlePath(ofStoredPath: path) ?? path
    }

    /// Where the app is, for its tooltip: the app bundle, with `~` for the home folder.
    static func displayPath(for path: String) -> String {
        return (bundlePath(for: path) as NSString).abbreviatingWithTildeInPath
    }

    /// The tooltip of an app's row and of its header: the name and what it has of its own,
    /// either of which may be cut off, then where the app is.
    static func toolTip(name: String, summary: String, path: String) -> String {
        return "\(name)\n\(summary)\n\(displayPath(for: path))"
    }
}

// MARK: - Header row

/// The app's row at the top of its page: its 32 pt icon, its name, what it has of its own
/// (two lines at most, shortened at the end; the whole of it and where the app is in the tooltip)
/// and "Show in Finder".
final class ApplicationDetailHeaderRow: PreferencesGroupRow {

    static let iconSize: CGFloat = 32
    /// Between the icon and the texts.
    static let iconSpacing: CGFloat = 10

    let iconView: NSImageView
    let path: String

    init(name: String, summary: String, path: String, icon: NSImage, button: NSButton? = nil) {
        let view = PreferencesListImageView()
        view.image = icon
        view.imageScaling = .scaleProportionallyUpOrDown
        view.translatesAutoresizingMaskIntoConstraints = false
        view.setAccessibilityElement(false)
        iconView = view
        self.path = path
        let inset = PreferencesGroupedForm.rowHorizontalInset
        super.init(
            title: name,
            explanation: summary,
            accessory: button,
            leadingInset: inset + Self.iconSize + Self.iconSpacing
        )
        titleLabel.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        // One line mostly; a long list, and other languages, get a second one.
        explanationLabel.maximumNumberOfLines = 2
        explanationLabel.cell?.truncatesLastVisibleLine = true
        toolTip = ApplicationDetailViewController.toolTip(name: name, summary: summary, path: path)
        explanationLabel.toolTip = toolTip

        addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            view.centerYAnchor.constraint(equalTo: centerYAnchor),
            view.widthAnchor.constraint(equalToConstant: Self.iconSize),
            view.heightAnchor.constraint(equalToConstant: Self.iconSize),
            view.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: PreferencesGroupedForm.controlMinimumInset),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("ApplicationDetailHeaderRow is built in code")
    }

    override func isAccessibilityElement() -> Bool {
        return true
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        return .group
    }

    /// The name, then what the app has of its own.
    override func accessibilityLabel() -> String? {
        guard let explanation, !explanation.isEmpty else { return title }
        return "\(title), \(explanation)"
    }
}

// MARK: - Page view

/// The page's view. Esc (passed up from whatever has the focus on the page) and ⌘[ go back.
///
/// A click on a row's chevron or mark opens the page at once, and may be the first click
/// of a double-click (a double-click on a row opens it too): the next mouse-down then
/// lands on the page, where the part's first switch can sit right under the pointer. Such
/// a continued click (one that began before the page opened) reaches nothing on the page;
/// a click that begins on the page goes through as always.
final class ApplicationDetailView: NSView {

    var onBack: (() -> Void)?
    /// The event being handled. Tests give theirs.
    var currentEvent: () -> NSEvent? = { NSApp.currentEvent }
    /// When the page opened, on the clock of the events' timestamps.
    private let openedAt = ProcessInfo.processInfo.systemUptime
    /// Until a click begins on the page, a continued click is held back.
    private var holdsBackContinuedClicks = true

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        guard holdsBackContinuedClicks, hit != nil, let event = currentEvent(),
              event.type == .leftMouseDown, event.timestamp > openedAt else { return hit }
        guard event.clickCount > 1 else {
            holdsBackContinuedClicks = false
            return hit
        }
        return self
    }

    /// A continued click held back (`hitTest`) ends here.
    override func mouseDown(with event: NSEvent) {}

    /// The focus lands here when the page opens, so Esc works straight away.
    override var acceptsFirstResponder: Bool { return true }

    /// Not a stop of Tab: only the page's controls are.
    override var canBecomeKeyView: Bool { return false }

    override func keyDown(with event: NSEvent) {
        if Self.isEscape(event) {
            onBack?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if Self.isBackShortcut(event) {
            onBack?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    private static func modifiers(of event: NSEvent) -> NSEvent.ModifierFlags {
        return event.modifierFlags.intersection([.command, .option, .control, .shift])
    }

    /// Esc without modifiers.
    static func isEscape(_ event: NSEvent) -> Bool {
        return event.type == .keyDown && event.keyCode == KeyCode.escape && modifiers(of: event).isEmpty
    }

    /// ⌘[, as "Back" in Finder and Safari.
    static func isBackShortcut(_ event: NSEvent) -> Bool {
        return event.type == .keyDown && modifiers(of: event) == .command && event.charactersIgnoringModifiers == "["
    }
}
