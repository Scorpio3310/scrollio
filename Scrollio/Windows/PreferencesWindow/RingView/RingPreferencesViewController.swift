//
//  RingPreferencesViewController.swift
//  Scrollio
//  "Shortcut Ring" preferences pane: what the ring holds, built in code on
//  PreferencesGroupedForm like the Gestures pane.
//
//  On top a box with what opens the ring: which button or key runs the Shortcut Ring is a
//  binding of the Buttons pane, and the row names it and chooses it in place, as the
//  Gestures pane does for its button: its pull-down (`TriggerChooser`) lists the connected
//  mouse's buttons with what each does now, "Record a Button or Key…" and "Show in Buttons"
//  (the Buttons pane with its row selected), and a choice writes the binding Buttons would,
//  with Undo; before the words stands the small drawing of the mouse a row of Buttons has,
//  the button lit. While only an app's own button or key opens the ring, the row says where
//  ("Only in Figma: Thumb panel.") and "Show in Figma › Buttons" shows that app's Buttons
//  part (`ApplicationTriggerRule`). With one button or key chosen the row says what to do
//  with it ("Hold it, move towards a shortcut and let go."); its explanation also says that
//  a key combination works, where that adds something (not when a key opens it).
//
//  Then the ring's card (`ShortcutRingCardView`), the one place where the ring is edited:
//  the ring as it opens at the pointer with the names beside its drops, and the row of
//  colors that paints all of it. A click on a drop opens that place beside the ring in the
//  same card (`RingPlaceEditorView`); another drop switches; "Done", Esc or the same drop
//  closes. Dragging a drop onto another swaps the two; a secondary click offers "Swap With"
//  and "Clear" (`RingPlaceMenu`), and "Swap With" also ends the place's own menu of
//  actions: the keyboard's way. What is changed is stored at once and Edit › Undo takes it
//  back. The card, and so the pane, has the same height in every state.
//
//  Under it the freeze switch and "Reset to Defaults", as in the Scrolling pane
//  (`PreferencesPaneReset`): the eight places, without colors, and the freeze switch of a
//  new ring; what opens the ring is a binding of Buttons and stays.
//
//  The pane only edits Options.shared.ring.
//
//  An app's page under Apps shows the same card and the same switch (`init(application:)`,
//  as the Scrolling settings there get a target application), for the app's own ring with
//  the app's icon faint in its middle, as the ring shows it on screen: then they edit only
//  that app's ring. While the app uses the general ring the card shows that one, not to be
//  edited, says so and leads there ("Show in Shortcut Ring"), and the switch is dimmed: the
//  page keeps its height either way. What opens the ring and "Reset to Defaults" are the
//  app's part's own.
//

import Cocoa

/// What the stored button bindings mean for the pane: what opens the ring.
struct ShortcutRingBindingSummary: Equatable {
    /// The names of the buttons and keys of the Buttons pane that open the ring, as that
    /// pane titles them ("Thumb panel", "⌃⌥ Space").
    var triggerTitles: [String]
    /// With none of those: the apps whose own buttons or keys open it while they are in
    /// front (nil: none does).
    var onlyInApps: ApplicationTriggers?
    /// The trigger the pane's picture shows: the first of the row's (`TriggerPictureSource`).
    var picture: TriggerPictureSource
    /// One of `triggerTitles` is a key combination: a line that names them does not add
    /// that one works too.
    var namesAKey: Bool

    /// A binding of the Buttons pane opens the ring.
    var hasTrigger: Bool {
        return !triggerTitles.isEmpty
    }

    init(
        triggerTitles: [String], onlyInApps: ApplicationTriggers? = nil, picture: TriggerPictureSource = .none,
        namesAKey: Bool = false
    ) {
        self.triggerTitles = triggerTitles
        self.onlyInApps = triggerTitles.isEmpty ? onlyInApps : nil
        self.picture = picture
        self.namesAKey = namesAKey
    }

    /// - Parameters:
    ///   - bindings: the Buttons pane's bindings (`Options.shared.buttons.binding`).
    ///   - applications: the apps on the list, whose own bindings count while they are in
    ///     front (`ApplicationTriggerRule`).
    ///   - titles: what the Buttons pane calls the triggers of `bindings`, in order.
    init(
        bindings: [ButtonBinding],
        applications: [Application] = [],
        titles: ([RecordedEvent]) -> [String] = { ButtonTriggerNaming.titles(for: $0) }
    ) {
        let rule = ApplicationTriggerRule.shortcutRing
        var names: [String] = []
        for (binding, name) in zip(bindings, titles(bindings.map(\.triggerEvent))) where rule.takes(binding) {
            if !names.contains(name) {
                names.append(name)
            }
        }
        triggerTitles = names
        namesAKey = bindings.contains { rule.takes($0) && $0.triggerEvent.type == .keyboard }
        let onlyInApps = ApplicationTriggers(rule.onlyInApps(general: bindings, applications: applications), titles: titles)
        self.onlyInApps = onlyInApps
        picture = TriggerPictureSource.make(rule: rule, general: bindings, onlyInApps: onlyInApps)
    }

    /// The explanation of the pane's first row: with one button or key (which the pull-down
    /// names), what to do with it, both ways; with more, the buttons and keys, joined as a list; or
    /// in which apps only and with what ("Only in Figma: Thumb panel."); or that there is
    /// none yet; and that a key combination works too (but for the apps' line, also one
    /// that Logi Options+ sends for a button), except while a key is among what the line
    /// names: then a key combination already opens the ring.
    var explanation: String {
        return explanation(fittingRowOf: nil)
    }

    /// The same for a line `width` wide (the row's, beside its pull-down as it is titled),
    /// which takes two lines, or three where it has more to say: beside a long name ("Gesture button (button 6)",
    /// "Pointer speed button") the line says what to do and leaves out that a key
    /// combination works too, and long names of apps are cut short
    /// (`ApplicationTriggers.text(fitting:linesOf:in:)`). nil: the width is not known,
    /// nothing is left out or cut.
    func explanation(fittingRowOf width: CGFloat?) -> String {
        if triggerTitles.count == 1 {
            let isKey = namesAKey || (picture.onlyInAppPath == nil && picture.event?.type == .keyboard)
            let whatToDo = NSLocalizedString("ring-trigger-one-key", comment: "")
            let withKeys = NSLocalizedString("ring-trigger-one", comment: "")
            // Both ways to use the ring, where they have room: nothing else in the pane says
            // the second.
            let bothWays = LocalizedText.joined([whatToDo, NSLocalizedString("ring-trigger-click-way", comment: "")])
            if Self.fitsTwoLines(bothWays, width: width) { return bothWays }
            return isKey || !Self.fits(withKeys, lines: 3, width: width) ? whatToDo : withKeys
        }
        if hasTrigger {
            let triggers = InterfaceList.joined(triggerTitles)
            let named = String(format: NSLocalizedString("ring-trigger-named", comment: ""), triggers)
            let withKeys = String(format: NSLocalizedString("ring-trigger-bound", comment: ""), triggers)
            return namesAKey || !Self.fits(withKeys, lines: 3, width: width) ? named : withKeys
        }
        if let onlyInApps {
            // (Shorter after it: the apps and their buttons take room of their own.)
            let format = NSLocalizedString(onlyInApps.namesAKey ? "ring-trigger-named" : "ring-trigger-apps", comment: "")
            let apps = width.map { onlyInApps.text(fitting: 3, linesOf: $0) { String(format: format, $0) } } ?? onlyInApps.text
            return String(format: format, apps)
        }
        let none = NSLocalizedString("ring-trigger-none", comment: "")
        return Self.fits(none, lines: 3, width: width) ? none : NSLocalizedString("ring-trigger-none-short", comment: "")
    }

    /// Whether `text` takes `lines` lines at most `width` wide in the explanations' font, as
    /// the row lays it out (true while the width is not known).
    static func fits(_ text: String, lines: Int, width: CGFloat?) -> Bool {
        guard let width, width > 0 else { return true }
        return ApplicationPagePart.LineCount(width: width, font: PreferencesGroupedForm.explanationFont).of(text) <= lines
    }

    static func fitsTwoLines(_ text: String, width: CGFloat?) -> Bool {
        return fits(text, lines: 2, width: width)
    }

    static var current: ShortcutRingBindingSummary {
        return ShortcutRingBindingSummary(
            bindings: Options.shared.buttons.binding, applications: ApplicationTriggerRule.storedApplications
        )
    }
}

final class RingPreferencesViewController: NSViewController {

    static let tabIdentifier = "ring"

    /// As wide as the other panes.
    static let paneWidth: CGFloat = 520
    static var boxWidth: CGFloat {
        return PreferencesGroupedForm.boxWidth(paneWidth: paneWidth)
    }

    /// Identifiers for the views of the pane (tests and accessibility tooling).
    enum Identifier {
        static let card = NSUserInterfaceItemIdentifier("ring-card")
        static let triggerButton = NSUserInterfaceItemIdentifier("ring-trigger-button")
        static let triggerPicture = NSUserInterfaceItemIdentifier("ring-trigger-picture")
        static let freezePointer = NSUserInterfaceItemIdentifier("ring-freeze-pointer")
        static let reset = NSUserInterfaceItemIdentifier("ring-reset")
    }

    // MARK: - State

    /// The app whose own ring the card edits, on that app's page under Apps; nil in the
    /// pane, which edits the general ring.
    let application: Application?

    /// The ring the card shows: the general one, or the app's as it opens (its own places
    /// and freeze switch, or while it has none the general ring's).
    private var shownRing: ShortcutRingSettings {
        let general = Options.shared.ring
        return application?.ringThatOpens(general: general) ?? general
    }

    /// False on the page of an app that uses the general ring.
    var isEditable: Bool {
        return application.map { $0.ownRingPlaces != nil } ?? true
    }

    /// What opens the ring; tests and pictures replace it with fixtures.
    var bindingSummary: () -> ShortcutRingBindingSummary = { .current }
    /// What the pane shows of it now: "Show in Buttons" goes where the row says.
    private var shownSummary: ShortcutRingBindingSummary?
    /// The ring the card shows now (an Undo reloads it when it differs).
    private var shownStoredRing: ShortcutRingSettings?
    /// "Show in Buttons": shows the Buttons pane, with the row of what opens the ring
    /// selected when something does. Tests replace it.
    var openButtonsPane: (() -> Void)?
    /// "Show in Buttons" while only an app's own button or key opens the ring: shows that
    /// app's Buttons part, its row selected. Tests replace it.
    var openApplicationButtons: ((ApplicationTriggers) -> Void)?
    /// "Show in Shortcut Ring" of an app's page. Tests replace it.
    var openRingPane: (() -> Void)?
    /// Shows "Open App or File" at the fields of a place, as the Buttons pane does. Tests
    /// replace it: nothing is shown.
    var presentOpenTarget: (OpenTargetConfigPopover, NSView, OpenTargetPayload?) -> Void = { popover, anchor, existing in
        popover.show(at: anchor, existing: existing)
    }
    /// Starts the recorder of "Keyboard Shortcut…". Tests replace it: a real recorder taps
    /// the system's events.
    var startShortcutRecorder: ((ButtonActionPullDown) -> Void)? {
        didSet { cardView?.editor.pullDown.startShortcutRecorder = startShortcutRecorder }
    }
    /// Shows the shortcuts of the Shortcuts app at the field that says which one runs. The
    /// menu runs until it closes, so tests replace it.
    var presentRunMenu: (NSMenu, NSView) -> Void = { menu, field in
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: field.isFlipped ? field.bounds.maxY + 4 : -4), in: field)
    }
    /// Takes Undo and Redo of "Reset to Defaults"; the window's when nil.
    var paneUndoManager: UndoManager?
    /// On an app's page: the app's mark (its icon for the ring's middle) with its look on
    /// disk, when the ring on screen has none made yet. Tests replace it.
    var makeAppMark: (String) -> ShortcutRingAppMark = { ShortcutRingAppMark.make(forPath: $0) }
    /// One place of the ring's face, with its look on disk (an app's name and icon, the
    /// icon drawn). Tests replace it.
    var makePlace: (ShortcutRingPlace) -> ShortcutRingFace.Place = { ShortcutRingFace.place($0) }
    /// The mouse the small picture draws: the connected one. Tests and pictures replace it.
    var mouseSource: () -> MouseArtworkModel = {
        MouseArtworkModel.model(forDeviceName: MousePaneModel.shownMouse()?.deviceName)
    }
    /// "Open App or File" while it is open for a place.
    private(set) var openTargetPopover: OpenTargetConfigPopover?
    /// The colors of macOS, for "Other Color…".
    let colorPanel = ShortcutRingColorPanel()

    /// The place that is open beside the ring; nil: none.
    private(set) var editedPlace: Int?
    /// An address was asked for ("Open Web Address…") for the open place, which holds
    /// something else until one is typed.
    private var asksForAddress = false
    /// Keys are being recorded into the fields.
    private var recording: InlineKeyPopover?
    /// While `endEditing` ends the editing for a change of the whole ring: what is stored (a
    /// name typed and not confirmed) takes no Undo of its own. The change ("Reset to
    /// Defaults") brings it back with the rest.
    private var isPartOfAChange = false
    /// The pane is on its way out: nothing in it takes the keyboard.
    private var isLeaving = false

    // MARK: - Views (read access for tests)

    private(set) var cardView: ShortcutRingCardView!
    /// The fields of the open place.
    var editor: RingPlaceEditorView { return cardView.editor }
    private(set) var triggerRow: PreferencesGroupRow!
    /// The mouse before "Button or key", as before a row of Buttons; nil on an app's page.
    private(set) var triggerPicture: NSImageView?
    /// "Button or key"'s pull-down, and what it does; nil on an app's page.
    private(set) var triggerChooser: TriggerChooser?
    var triggerButton: TriggerChoicePullDown! {
        return triggerChooser?.pullDown
    }
    /// "Freeze pointer while the ring is held open" and its switch (the app's own on its page).
    private(set) var freezeRow: PreferencesGroupRow!
    private(set) var freezeToggle: NSControl!
    /// "Reset to Defaults" under the boxes: the places and the freeze switch of a new ring.
    /// Not what opens the ring.
    private(set) var resetToDefaults: PreferencesPaneReset!
    var resetToDefaultsButton: NSButton {
        return resetToDefaults.button
    }
    /// Everything in the content stack, top to bottom.
    private(set) var sections: [NSView] = []

    // MARK: - Lifecycle

    /// - Parameter application: an app, for its page; nil for the pane.
    init(application: Application? = nil) {
        self.application = application
        super.init(nibName: nil, bundle: nil)
        title = NSLocalizedString("ring-tab-title", comment: "")
    }

    required init?(coder: NSCoder) {
        application = nil
        super.init(coder: coder)
        title = NSLocalizedString("ring-tab-title", comment: "")
    }

    override func loadView() {
        let root = PreferencesForm.makeBackground()
        let content = PreferencesGroupedForm.installContentStack(in: root, paneWidth: Self.paneWidth)
        content.setHuggingPriority(.defaultHigh, for: .vertical)
        let width = Self.boxWidth
        let card = makeCard(width: width)
        cardView = card
        if application != nil {
            sections = [card, PreferencesGroupBox(width: width, rows: [makeFreezeRow()])]
        } else {
            resetToDefaults = makeReset()
            sections = [
                PreferencesGroupBox(width: width, rows: [makeTriggerRow()]), card,
                PreferencesGroupBox(width: width, rows: [makeFreezeRow()]),
                PreferencesGroupFooter(trailing: [resetToDefaults.button]),
            ]
        }
        PreferencesGroupedForm.add(sections, to: content)
        view = root
        reload()
        if application == nil { DifferentInAppsLine.add(to: content, part: .ring, pane: self, showsIcons: true) }
        root.setFrameSize(root.fittingSize)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard application == nil else { return }
        // Edit › Undo or Redo of a change in Buttons or an app's Buttons part can change
        // what opens the ring while the pane shows.
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(undoDidRun(_:)), name: name, object: nil)
        }
        // The picture is the connected mouse's.
        for name in [LogiCenter.sessionChanged, LogiCenter.mouseStateChanged] {
            NotificationCenter.default.addObserver(self, selector: #selector(mouseDidChange(_:)), name: name, object: nil)
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // A button may have been bound under Buttons meanwhile, or a file imported.
        reload()
    }

    /// An Undo or Redo ran: the pane on screen shows what opens the ring now and its
    /// places, when either changed (an Undo of typing elsewhere changes nothing here).
    @objc private func undoDidRun(_ notification: Notification) {
        // (A color of macOS's panel that is shown and still waits to be stored goes too.)
        let droppedColor = colorPanel.dropWaiting()
        guard isViewLoaded, view.window != nil,
              droppedColor || bindingSummary() != shownSummary || shownRing != shownStoredRing else { return }
        reload()
    }

    @objc private func mouseDidChange(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.showTriggerPicture() }
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        // A recording that still waits for a key, and the fields, go with the pane: while it
        // is in the window, so that a name that is stored now has its Undo there.
        isLeaving = true
        endEditing()
        isLeaving = false
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        endEditing()
        triggerChooser?.endEditing()
        resetToDefaults?.endUndoOffer()
    }

    /// Closes the open place: a recording that still waits for a key ends, a typed name and
    /// a whole address are kept, "Open App or File" and the colors
    /// of macOS close (the pane is left, or an app's page takes its ring away).
    /// - Parameter isPartOfAChange: a change of the whole ring follows, whose Undo brings back
    ///   the ring as it is after this: a name stored now takes no step of its own.
    func endEditing(isPartOfAChange: Bool = false) {
        self.isPartOfAChange = isPartOfAChange
        defer { self.isPartOfAChange = false }
        close(animated: false)
        // (Also those that paint the whole ring, for which no place is open.)
        colorPanel.end()
    }

    // MARK: - Refresh

    /// Puts the stored ring and what opens it into the card and the rows.
    func reload() {
        guard isViewLoaded, let cardView else { return }
        let ring = shownRing
        shownStoredRing = ring
        if application == nil {
            let summary = bindingSummary()
            shownSummary = summary
            showTriggerPicture()
            // The pull-down names what the row names first, and offers the mouse's buttons;
            // "Show in Buttons" says where it goes (`showInButtons`).
            triggerChooser?.update(
                triggerTitles: summary.triggerTitles,
                showsInApplication: summary.hasTrigger ? nil : summary.onlyInApps?.applicationNames.first
            )
            // (After the pull-down has its title: the line is as wide as that leaves it.)
            triggerRow.explanation = summary.explanation(fittingRowOf: triggerLineWidth)
        }
        (freezeToggle as? NSSwitch)?.state = ring.freezePointer ? .on : .off
        freezeRow.isEnabled = isEditable
        if !isEditable, editedPlace != nil { endEditing() }
        let face = self.face(of: ring)
        shownFace = face
        // The ring on screen shows this face too: it is made here, not at a press.
        ShortcutRingController.prepare(face, for: ring)
        cardView.show(ShortcutRingCardView.Content(
            face: face, names: ring.places.map { RingPlaceMenuModel.shownName(of: $0) },
            paint: ShortcutRingPaint(of: ring.places), isEditable: isEditable, note: note
        ))
        cardView.stage.appIcon = appMarkOfOwnRing()?.icon
        showFields()
        resetToDefaults?.settingsDidChange()
    }

    /// A line under the ring in place of what can be done with it (an app's part: how many
    /// places its suggested shortcuts leave empty).
    var note: String? {
        didSet {
            guard note != oldValue else { return }
            reload()
        }
    }

    /// The face the card shows, and what it was made for: the places, and the keyboard
    /// layout that names their keys.
    private var shownFace = ShortcutRingFace(places: [])
    private var drawn: (places: [ShortcutRingPlace], layout: String?)?

    /// The face of `ring` for the card. A place that holds what it held keeps what the face
    /// has of it (the one drawn; for a pane that has none yet, the one the ring on screen
    /// shows), in the color it has now: an app's icon takes up to a tenth of a second to
    /// look up and draw, the event taps wait on this thread, and the pane reloads at every
    /// change, Undo and each time it appears. Made anew is what changed: another action,
    /// another keyboard layout, an app that was updated, moved or deleted since.
    private func face(of ring: ShortcutRingSettings) -> ShortcutRingFace {
        let layout = ShortcutRingSuggestions.layoutID()
        var known: (places: [ShortcutRingPlace], face: ShortcutRingFace)?
        if let drawn, drawn.layout == layout {
            known = (drawn.places, shownFace)
        } else if let prepared = ShortcutRingController.preparedFace(for: ring) {
            known = (ring.places, prepared)
        }
        drawn = (ring.places, layout)
        return ShortcutRingFace(places: ring.places.enumerated().map { index, place in
            guard let known, known.places.indices.contains(index), known.places[index].holdsTheSame(as: place),
                  known.face.places[index].file?.isOutdated != true else { return makePlace(place) }
            var shown = known.face.places[index]
            shown.color = place.color?.nsColor
            return shown
        })
    }

    /// The room of the first row's line: the box's width without the row's margins and the
    /// picture, the pull-down as it is titled now and the space before it
    /// (`PreferencesGroupRow.titleColumnWidth`, which follows only at the next layout).
    private var triggerLineWidth: CGFloat {
        let row = Self.boxWidth - Self.triggerTextInset - PreferencesGroupedForm.rowHorizontalInset
        guard let pullDown = triggerChooser?.pullDown else { return row }
        return row - pullDown.intrinsicContentSize.width - PreferencesGroupedForm.controlSpacing
    }

    /// The app's mark while the card shows the app's own ring; nil for the general ring,
    /// whose middle stays empty. The one the ring on screen has, else made here, once, and
    /// handed on to the ring on screen when that app's own ring can open (a page that is
    /// only browsed pushes out no other app's mark).
    private func appMarkOfOwnRing() -> ShortcutRingAppMark? {
        guard let application, application.ownRingPlaces != nil else { return nil }
        let path = application.path
        if let prepared = ShortcutRingController.preparedAppMark(forPath: path) {
            madeAppMark = prepared
            return prepared
        }
        if madeAppMark == nil {
            madeAppMark = makeAppMark(path)
        }
        if let made = madeAppMark, ShortcutRingController.appMarksToPrepare().contains(path) {
            ShortcutRingController.prepare(made, forAppAt: path)
        }
        return madeAppMark
    }

    /// The app's mark this page made or found (`appMarkOfOwnRing`).
    private var madeAppMark: ShortcutRingAppMark?

    /// The mouse before "Button or key", with what opens the ring lit; a keyboard for a key;
    /// nothing lit while nothing opens it.
    private func showTriggerPicture() {
        guard let triggerPicture else { return }
        let mouse = mouseSource()
        let picture = shownSummary?.picture.event.map { ButtonTriggerPicture.make(for: $0, mouse: mouse) }
        triggerPicture.image = ButtonsMouseMiniature.largeImage(for: picture ?? .mouse(part: nil, number: nil), mouse: mouse)
    }

    // MARK: - The open place

    /// Opens `place` beside the ring; the one that is open closes, another one switches.
    func placePressed(_ place: Int) {
        if editedPlace == place {
            close()
        } else {
            open(place)
        }
    }

    /// `place` stands beside the ring with its fields.
    func open(_ place: Int, animated: Bool = true) {
        guard isEditable, ShortcutRingPlaceName.keys.indices.contains(place) else { return }
        if editedPlace != nil { leaveFields() }
        colorPanel.end()
        editedPlace = place
        showFields(afresh: true)
        cardView.edit(place, animated: animated)
    }

    /// The fields go, the ring is back in the middle; a typed name is kept, and so is a whole
    /// address (`cancels`, Esc: not that one).
    func close(animated: Bool = true, cancels: Bool = false) {
        guard let place = editedPlace else { return }
        let hasKeyboard = { [unowned self] in
            (self.view.window?.firstResponder as? NSView)?.isDescendant(of: self.cardView.editor) ?? false
        }
        var hadKeyboard = hasKeyboard()
        leaveFields(cancels: cancels)
        editedPlace = nil
        if hasKeyboard() { hadKeyboard = true }
        cardView.edit(nil, animated: animated)
        // The keyboard goes back to the drop it came from.
        if hadKeyboard, !isLeaving { cardView.stage.focus(place, showsFocus: NSApp.isFullKeyboardAccessEnabled) }
    }

    /// Whatever is under way in the fields ends: a recording, a name, an address, a picture
    /// that is still read, "Open App or File", a color.
    private func leaveFields(cancels: Bool = false) {
        let editor = cardView.editor
        editor.pullDown.cancelShortcutRecording()
        storeLabel()
        if !cancels { editor.storeWholeAddress() }
        editor.forgetAddress()
        asksForAddress = false
        editor.labelEditor.iconChooser.forgetFile()
        openTargetPopover?.hide()
        openTargetPopover = nil
        colorPanel.end()
    }

    override func cancelOperation(_ sender: Any?) {
        guard editedPlace != nil else {
            nextResponder?.tryToPerform(#selector(NSResponder.cancelOperation(_:)), with: sender)
            return
        }
        close(cancels: true)
    }

    /// The open place's fields, as it is stored now. `afresh`: another place was opened; else
    /// what is typed at the moment stays.
    private func showFields(afresh: Bool = false) {
        guard let place = editedPlace else { return }
        let editor = cardView.editor
        let held = shownRing[place].inUse
        editor.titleLabel.stringValue = ShortcutRingPlaceName.localized(place)
        editor.setAccessibilityLabel(ShortcutRingPlaceName.localized(place))
        let fields = Self.fields(of: held, isRecording: recording?.isRecording == true, asksForAddress: asksForAddress)
        editor.pullDown.tag = place
        editor.pullDown.face = Self.face(of: fields, pullDown: editor.pullDown)
        // (A place that runs nothing shows "No Action", as the ring shows a dot.)
        editor.pullDown.configure(with: shownRing[place].asBinding())
        editor.show(fields)
        editor.color = held.color
        switch fields {
        case .keys:
            guard recording?.isRecording != true else {
                // (The name and the icon of this place, dimmed: none before its first keys, not
                // those of the place that was open before.)
                editor.labelEditor.show(held.label)
                break
            }
            let keys = Self.keysText(of: held)
            if afresh {
                editor.labelEditor.reset(keys: keys, label: held.label)
            } else {
                editor.labelEditor.endRecording(keys: keys)
                editor.labelEditor.show(held.label)
            }
        case .file:
            editor.opensField.show(RingPlaceMenuModel.shownName(of: held) ?? "")
        case .shortcut:
            editor.runsField.show(held.openTarget?.plainName ?? "")
        case .address:
            editor.showAddress(asksForAddress ? "" : held.openTarget?.path ?? "", afresh: afresh)
        case .empty, .listed:
            break
        }
    }

    /// Which fields a place needs.
    static func fields(
        of place: ShortcutRingPlace, isRecording: Bool = false, asksForAddress: Bool = false
    ) -> RingPlaceEditorView.Fields {
        if isRecording { return .keys }
        if asksForAddress { return .address }
        switch place.content {
        case .nothing: return .empty
        case .shortcut: return .listed
        case .keyCombination: return .keys
        case .open(let target):
            switch target.kind {
            case .url: return .address
            case .shortcut: return .shortcut
            case .application, .script, .file: return .file
            }
        }
    }

    /// The kind of action as the pull-down's title, where a field under it says the rest
    /// ("Keyboard Shortcut", without the menu's "…"); nil: the action itself.
    private static func face(of fields: RingPlaceEditorView.Fields, pullDown: ButtonActionPullDown) -> String? {
        let marker: String
        switch fields {
        case .empty, .listed: return nil
        case .keys: marker = ShortcutManager.MenuMarker.keyboardShortcut
        case .file: marker = ShortcutManager.MenuMarker.openTarget
        case .address: marker = ShortcutManager.MenuMarker.openAddress
        case .shortcut: marker = ShortcutManager.MenuMarker.runShortcut
        }
        let title = pullDown.menu?.items.first { $0.representedObject as? String == marker }?.title ?? ""
        return title.trimmingCharacters(in: CharacterSet(charactersIn: "…⋯. \u{00A0}"))
    }

    private static func keysText(of place: ShortcutRingPlace) -> String {
        guard case .keyCombination(let code, let modifiers) = place.content else { return "" }
        return ButtonTriggerNaming.shortcutText(type: .keyboard, code: code, modifiers: modifiers)
    }

    /// The name and the icon in the fields go to the open place, when they are others.
    private func storeLabel() {
        guard let place = editedPlace, isEditable, recording?.isRecording != true, cardView.editor.fields == .keys else { return }
        let held = shownRing[place]
        // (Not the place the fields show: the settings were replaced meanwhile, by an import in
        // the Welcome Guide. What stands in the fields belongs to the ring before it.)
        guard held == shownStoredRing?[place], case .keyCombination = held.content else { return }
        let label = cardView.editor.labelEditor.label
        guard label != held.inUse.label else { return }
        // (A suggested shortcut that only got another name goes on following the layout.)
        setPlace(held.taking(action: held.inUse.action, label: label), at: place)
    }

    /// Edit › Undo or Redo changed `place`: it is the open one when one is open, else its
    /// drop has the keyboard.
    func selectPlace(_ place: Int) {
        guard isEditable, ShortcutRingPlaceName.keys.indices.contains(place) else { return }
        if editedPlace != nil {
            if editedPlace != place { open(place) }
        } else {
            cardView.scrollToVisible(cardView.bounds)
            cardView.stage.focus(place)
        }
    }

    // MARK: - The secondary click

    /// What "Swap With" and "Clear" offer for `place` of the ring as it is stored now.
    private func placeMenuModel(for place: Int) -> RingPlaceMenuModel {
        return RingPlaceMenuModel.make(for: place, in: shownRing)
    }

    /// The menu of a secondary click on a drop: "Swap With" and "Clear".
    func contextMenu(forPlace place: Int) -> NSMenu? {
        guard isEditable, ShortcutRingPlaceName.keys.indices.contains(place) else { return nil }
        return RingPlaceMenu.make(
            placeMenuModel(for: place), target: self, swap: #selector(swapChosen(_:)), clear: #selector(clearChosen(_:))
        )
    }

    @objc func swapChosen(_ sender: NSMenuItem) {
        guard let swap = sender.representedObject as? RingPlaceSwap else { return }
        swapPlace(swap.place, with: swap.other)
    }

    /// "Clear": the place is emptied as "No Action" of its menu empties it. Its color stays.
    @objc func clearChosen(_ sender: NSMenuItem) {
        setPlace(.empty.colored(shownRing[sender.tag].color), at: sender.tag)
    }

    /// Exchanges `place` and `other` as they are stored, whole: the action, what it opens,
    /// the name, the icon and the color (an action this version does not run moves as it
    /// is). One write, and one step for Edit › Undo ("Undo Swap"). Nothing happens when the
    /// two hold the same or neither holds anything that runs. A place that is open stays
    /// open where it went, with what is under way in its fields (an address half typed).
    func swapPlace(_ place: Int, with other: Int) {
        let names = ShortcutRingPlaceName.keys.indices
        guard isEditable, names.contains(place), names.contains(other), place != other else { return }
        storeLabel()
        colorPanel.flush()
        let ring = shownRing
        guard ring[place] != ring[other], ring[place].runs || ring[other].runs else { return reload() }
        var places = ring.places
        places.swapAt(place, other)
        if let open = editedPlace, open == place || open == other {
            editedPlace = open == place ? other : place
            cardView.edit(editedPlace)
        }
        replacePlaces(places, changed: [place, other], actionNameKey: "ring-undo-swap")
        showFields()
    }

    // MARK: - Actions

    /// "Show in Buttons": the Buttons pane with the row of what opens the ring selected;
    /// while only an app's own button or key opens it, that app's Buttons part (the item
    /// then says "Show in Figma › Buttons").
    func showInButtons() {
        // (What the row says, which an Undo keeps up to date.)
        let summary = shownSummary ?? bindingSummary()
        if !summary.hasTrigger, let apps = summary.onlyInApps {
            if let openApplicationButtons {
                openApplicationButtons(apps)
            } else {
                PreferencesApplicationViewController.showButtons(of: apps, from: self)
            }
            return
        }
        if let openButtonsPane {
            openButtonsPane()
            return
        }
        guard let split = PreferencesButtonsViewController.splitViewController(of: self),
              split.selectPane(withIdentifier: PANEL_IDENTIFIER.buttons) else { return }
        guard summary.hasTrigger,
              let buttons = split.controller(for: PANEL_IDENTIFIER.buttons) as? PreferencesButtonsViewController else { return }
        buttons.selectRingTrigger()
    }

    /// "Show in Shortcut Ring" on the page of an app that uses the general ring.
    private func showSharedRing() {
        if let openRingPane {
            openRingPane()
            return
        }
        PreferencesButtonsViewController.splitViewController(of: self)?.selectPane(withIdentifier: Self.tabIdentifier)
    }

    @objc func freezeToggled(_ sender: NSControl) {
        let freezes = (sender as? NSSwitch)?.state == .on
        guard isEditable, shownRing.freezePointer != freezes else { return }
        if let application {
            // The app's own ring's switch from now on; the general ring's stays as it is.
            application.setOwnRingFreezePointer(freezes)
        } else {
            Options.shared.ring.freezePointer = freezes
        }
        // The face made for the ring on screen is kept for the ring as it is stored now.
        reload()
        onPlaceChange?()
    }

    /// Puts `new` into `place`. What a place cannot hold (a recorded mouse button, a
    /// modifier key by itself) is not stored: the fields show again what was there.
    /// Edit › Undo puts back what was there.
    func setPlace(_ new: ShortcutRingPlace, at place: Int) {
        guard isEditable, ShortcutRingPlaceName.keys.indices.contains(place) else { return }
        let old = shownRing[place]
        guard new.isEmpty || new.runs, old != new else { return reload() }
        var places = shownRing.places
        places[place] = new
        let actionNameKey: String
        if !old.holdsTheSame(as: new) {
            let renames = old.action == new.action && old.openTarget == new.openTarget && old.label != new.label
            actionNameKey = (renames ? ButtonRowChange.Kind.rename : .action).rawValue
        } else {
            actionNameKey = "ring-undo-color"
        }
        replacePlaces(places, changed: [place], actionNameKey: actionNameKey)
    }

    /// The card or its fields changed a place, or the freeze switch was used (the app's page:
    /// its button under the ring follows).
    var onPlaceChange: (() -> Void)?

    // MARK: - Colors

    /// Paints the whole ring: every place, the empty ones too. One step for Edit › Undo,
    /// which brings back each place's own color.
    func paint(_ paint: ShortcutRingPaint) {
        colorPanel.end()
        let places = paint.painted(shownRing.places)
        guard isEditable, places != shownRing.places else { return }
        replacePlaces(places, changed: Array(places.indices), actionNameKey: "ring-undo-color")
    }

    /// Paints the open place.
    func paintPlace(_ color: ShortcutRingColor?) {
        colorPanel.end()
        guard let place = editedPlace else { return }
        setPlace(shownRing[place].colored(color), at: place)
    }

    /// "Other Color…": every color of the panel shows at once, on the whole ring or the open
    /// place, wherever that was dragged meanwhile, and is stored a few times a second and at
    /// the end (`ShortcutRingColorPanel`); all of them until the panel is done with
    /// are one step for Edit › Undo (another one after an Undo, or any other change, in
    /// between).
    private func chooseOtherColor(from color: ShortcutRingColor?, ofOpenPlace: Bool) {
        colorPanel.end()
        colorPanel.undoManager = { [weak self] in self?.undoTarget }
        colorPanel.window = view.window
        var painted: [ShortcutRingPlace]?
        // The places with `color` where it paints, and which those are; nil: nothing can be
        // painted.
        let paint: (ShortcutRingColor) -> (places: [ShortcutRingPlace], changed: [Int])? = { [weak self] color in
            guard let self, self.isEditable, !ofOpenPlace || self.editedPlace != nil else { return nil }
            var places = self.shownRing.places
            let changed = ofOpenPlace ? [self.editedPlace].compactMap { $0 } : Array(places.indices)
            for index in changed { places[index] = places[index].colored(color) }
            return (places, changed)
        }
        colorPanel.begin(at: color, onColor: { [weak self] color in
            guard let self, let (places, changed) = paint(color) else { return }
            // (Back at the stored color, after others that were only shown.)
            guard places != self.shownRing.places else { return self.reload() }
            let goesOn = self.shownRing.places == painted
            self.replacePlaces(places, changed: changed, actionNameKey: "ring-undo-color", registersUndo: !goesOn)
            painted = places
        }, onPass: { [weak self] color in
            guard let (places, _) = paint(color) else { return }
            self?.showColors(of: places)
        })
    }

    /// The card and the open place in the colors of `places`, which are not stored yet: only
    /// what is drawn, nothing looked up and nothing kept for the ring on screen.
    private func showColors(of places: [ShortcutRingPlace]) {
        var content = cardView.content
        content.face = content.face.colored(as: places)
        content.paint = ShortcutRingPaint(of: places)
        cardView.show(content)
        if let editedPlace { cardView.editor.color = places[editedPlace].color }
    }

    // MARK: - Writing, and Undo

    /// Whose ring an Undo of a place changes: the general one, or an app's own, found by
    /// the path it is stored with when the Undo runs (an app removed and added again is a
    /// new entry; an own ring kept for later takes it too, as "Reset to Defaults" does).
    private enum PlaceOwner {
        case general
        case application(path: String)
    }

    /// Where an Undo of a place shows what it did: the window's panes; without them (the
    /// pane in no split view) the pane that made the change. Neither is held.
    private struct PlaceShowing {
        weak var split: PreferencesSplitViewController?
        weak var controller: RingPreferencesViewController?
    }

    /// Whose ring the card edits.
    private var placeOwner: PlaceOwner {
        return application.map { PlaceOwner.application(path: $0.path) } ?? .general
    }

    /// Writes `places`, of which `changed` are others now, in one go, shows them and
    /// registers the step back: "Undo Change Action", "Undo Rename" when only the name or
    /// the icon of a key combination changed (as Buttons calls them), "Undo Swap", "Undo
    /// Change Color". Its target is the settings, not this pane: an Undo after an app's page
    /// closed still works. `registersUndo` false: the step before takes this one back too.
    private func replacePlaces(
        _ places: [ShortcutRingPlace], changed: [Int], actionNameKey: String, registersUndo: Bool = true
    ) {
        let old = changed.map { shownRing[$0] }
        guard Self.put(changed.map { places[$0] }, at: changed, of: application, or: placeOwner) != nil else { return }
        reload()
        onPlaceChange?()
        // (A manager that groups only by hand, as a test's, takes a step only inside a group.)
        guard registersUndo, !isPartOfAChange, let undo = undoTarget, undo.groupsByEvent || undo.groupingLevel > 0 else { return }
        let split = PreferencesButtonsViewController.splitViewController(of: self)
        Self.registerUndo(
            back: old, at: changed, of: placeOwner, actionNameKey: actionNameKey, undoManager: undo,
            showing: PlaceShowing(split: split, controller: self)
        )
    }

    /// Registers the step that puts `old` back into `places` (as they were, whatever
    /// happened to the ring since) and shows the first of them; all eight show themselves.
    private static func registerUndo(
        back old: [ShortcutRingPlace], at places: [Int], of owner: PlaceOwner, actionNameKey: String,
        undoManager undo: UndoManager, showing: PlaceShowing
    ) {
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            guard let result = put(old, at: places, of: nil, or: owner) else { return }
            show(places.count == ShortcutRingSettings.placeCount ? nil : places.first, of: result.entry, in: showing)
            guard let undo, result.was != old else { return }
            registerUndo(
                back: result.was, at: places, of: owner, actionNameKey: actionNameKey, undoManager: undo, showing: showing
            )
        }
        undo.setActionName(NSLocalizedString(actionNameKey, comment: ""))
    }

    /// Puts `values` into `places` of the owner's ring, in one write. What was there, and
    /// the app's entry (nil: the general ring); nil when the app is no longer on the list
    /// or has no ring of its own. `application`: the entry itself, where it is known.
    private static func put(
        _ values: [ShortcutRingPlace], at places: [Int], of application: Application?, or owner: PlaceOwner
    ) -> (was: [ShortcutRingPlace], entry: Application?)? {
        switch owner {
        case .general:
            var ring = Options.shared.ring
            let was = places.map { ring[$0] }
            for (place, value) in zip(places, values) {
                ring[place] = value
            }
            if ring != Options.shared.ring {
                Options.shared.ring = ring
            }
            return (was, nil)
        case .application(let path):
            guard let entry = application ?? PreferencesApplicationViewController.existingApplication(
                forPaths: PreferencesApplicationViewController.knownPaths(forStoredPath: path)
            ), var ring = entry.ring else { return nil }
            let was = places.map { ring[$0] }
            for (place, value) in zip(places, values) {
                ring[place] = value
            }
            if ring != entry.ring {
                entry.ring = ring
            }
            return (was, entry)
        }
    }

    /// Shows the place an Undo or Redo changed where it is (nil: the whole ring): the
    /// Shortcut Ring pane, or the app's page under Apps on its Shortcut Ring part, comes
    /// forward and shows the ring as stored, with the place selected (`selectPlace`). Not for
    /// an app's ring kept for later (the app uses the general ring again): nothing there
    /// would show the change (the place is back all the same).
    private static func show(_ place: Int?, of entry: Application?, in showing: PlaceShowing) {
        if let entry, entry.ownRingPlaces == nil { return }
        if let split = showing.split {
            if let entry {
                let part = split.bringForward(pageOf: entry, part: .ring)?.ringPart
                part?.syncViewWithOptions()
                place.map { part?.ringController?.selectPlace($0) }
            } else {
                let pane = split.bringForward(pane: tabIdentifier) as? RingPreferencesViewController
                pane?.reload()
                place.map { pane?.selectPlace($0) }
            }
        } else if let controller = showing.controller, controller.application === entry {
            controller.reload()
            controller.onPlaceChange?()
            place.map { controller.selectPlace($0) }
        }
    }

    /// "Open App or File…" of the open place: the Buttons pane's popover at `anchor`, with
    /// what the place opens now.
    private func presentOpenTargetPopover(at anchor: NSView) {
        guard let place = editedPlace else { return }
        openTargetPopover?.hide()
        let popover = OpenTargetConfigPopover()
        openTargetPopover = popover
        popover.onCommit = { [weak self] payload in
            // (The place that is open now: it may have been dragged elsewhere.)
            guard let self, let place = self.editedPlace else { return }
            self.openTargetPopover = nil
            self.setPlace(ShortcutRingPlace(openTarget: payload).colored(self.shownRing[place].color), at: place)
        }
        popover.onCancel = { [weak self] in
            self?.openTargetPopover = nil
        }
        presentOpenTarget(popover, anchor, shownRing[place].openTarget)
    }

    // MARK: - Reset

    /// Where a reset registers its Undo: the window's undo manager while the pane is in
    /// the window.
    var undoTarget: UndoManager? {
        return paneUndoManager ?? view.window?.undoManager
    }

    /// "Reset to Defaults": the ring of a new installation, its eight places without colors
    /// and "Freeze pointer while the ring is held open" off. The button or key that opens
    /// the ring is a binding of the Buttons pane and is not touched. Edit › Undo ("Undo
    /// Reset Shortcut Ring") brings back the ring that was there.
    private func makeReset() -> PreferencesPaneReset {
        let reset = PreferencesPaneReset(
            store: PreferencesPaneReset.Store(
                defaults: ShortcutRingSettings.default,
                read: { Options.shared.ring },
                write: { Options.shared.ring = $0 },
                undoActionNameKey: "ring-undo-reset"
            ),
            undoManager: { [weak self] in self?.undoTarget },
            comeForward: { [weak self] in self?.comeForward() },
            didChange: { [weak self] in self?.reload() }
        )
        reset.willReset = { [weak self] in self?.endEditing(isPartOfAChange: true) }
        reset.button.identifier = Identifier.reset
        return reset
    }

    /// An Undo or Redo of a step of the whole pane (its reset, the choice of what opens the
    /// ring) shows where it acts, as one of a place does: the pane comes forward while
    /// another one shows.
    private func comeForward() {
        PreferencesUndoPlace(of: self).bringForward(pane: Self.tabIdentifier)
    }

    // MARK: - Building

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    /// The row's words begin after the mouse.
    private static let triggerTextInset = PreferencesGroupedForm.rowHorizontalInset
        + ButtonsMouseMiniature.largeSize.width + 12
    /// The first row's, for the mouse with some room around it; three lines of text fit too: the
    /// same whatever the row says, so naming a button does not move the rows. No more than
    /// this, and the pane fits the window at its first height.
    static let triggerRowHeight: CGFloat = 72

    /// "Button or key": the mouse with what opens the ring lit, what opens it, or nothing
    /// yet, and the pull-down that chooses it (`TriggerChooser`): a choice shows at once in
    /// the row.
    private func makeTriggerRow() -> PreferencesGroupRow {
        let chooser = TriggerChooser(rule: .shortcutRing)
        chooser.undoManager = { [weak self] in self?.undoTarget }
        chooser.showInButtons = { [weak self] in self?.showInButtons() }
        chooser.didChange = { [weak self] in self?.reload() }
        chooser.comeForward = { [weak self] in self?.comeForward() }
        chooser.pullDown.identifier = Identifier.triggerButton
        triggerChooser = chooser
        let row = PreferencesGroupRow(
            title: text("ring-trigger"),
            explanation: text("ring-trigger-none"),
            accessory: chooser.pullDown,
            centersInRow: true,
            leadingInset: Self.triggerTextInset
        )
        let picture = NSImageView()
        picture.identifier = Identifier.triggerPicture
        picture.translatesAutoresizingMaskIntoConstraints = false
        // (A picture only: the row names the trigger.)
        picture.setAccessibilityElement(false)
        row.addSubview(picture)
        NSLayoutConstraint.activate([
            picture.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: PreferencesGroupedForm.rowHorizontalInset),
            picture.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            picture.widthAnchor.constraint(equalToConstant: ButtonsMouseMiniature.largeSize.width),
            picture.heightAnchor.constraint(equalToConstant: ButtonsMouseMiniature.largeSize.height),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.triggerRowHeight),
        ])
        triggerPicture = picture
        triggerRow = row
        return row
    }

    /// "Freeze pointer while the ring is held open": the ring's own switch, as Gestures has one
    /// for a gesture. Off for a new ring; an app's own ring starts with the general one's.
    private func makeFreezeRow() -> PreferencesGroupRow {
        let toggle = PreferencesGroupedForm.makeSwitch(target: self, action: #selector(freezeToggled(_:)))
        toggle.identifier = Identifier.freezePointer
        freezeToggle = toggle
        let row = PreferencesGroupRow(
            title: text("ring-freeze-pointer"),
            explanation: text("ring-freeze-pointer-hint"),
            accessory: toggle
        )
        freezeRow = row
        return row
    }

    private func makeCard(width: CGFloat) -> ShortcutRingCardView {
        let card = ShortcutRingCardView(width: width)
        card.identifier = Identifier.card
        card.stage.onPress = { [weak self] in self?.placePressed($0) }
        card.stage.onStep = { [weak self] in self?.open($0) }
        card.stage.onSwap = { [weak self] in self?.swapPlace($0, with: $1) }
        card.stage.menuForPlace = { [weak self] in self?.contextMenu(forPlace: $0) }
        card.stage.reducesTransparency = { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
        card.colorRow.onChoose = { [weak self] in self?.paint($0) }
        card.colorRow.onOther = { [weak self] in self?.chooseOtherColor(from: $0, ofOpenPlace: false) }
        card.onShowSharedRing = { [weak self] in self?.showSharedRing() }

        let editor = card.editor
        editor.onDone = { [weak self] in self?.close() }
        editor.onColor = { [weak self] in self?.paintPlace($0) }
        editor.onOtherColor = { [weak self] in self?.chooseOtherColor(from: $0, ofOpenPlace: true) }
        editor.onAddress = { [weak self] url in
            guard let self, let place = self.editedPlace else { return }
            self.asksForAddress = false
            let opened = ShortcutRingPlace(openTarget: .address(url)).colored(self.shownRing[place].color)
            if opened != self.shownRing[place] { self.setPlace(opened, at: place) }
        }
        editor.opensField.onPress = { [weak self, weak editor] in
            guard let editor else { return }
            self?.presentOpenTargetPopover(at: editor.opensField)
        }
        editor.runsField.onPress = { [weak self, weak editor] in
            guard let editor, let menu = editor.pullDown.runShortcutMenu else { return }
            self?.presentRunMenu(menu, editor.runsField)
        }
        let fields = editor.labelEditor
        fields.onIconChosen = { [weak self] in self?.storeLabel() }
        fields.onNameEnded = { [weak self] in self?.storeLabel() }
        fields.onDone = { [weak self] in self?.close() }
        fields.onCancel = { [weak self] in self?.close(cancels: true) }
        card.onCancel = { [weak self] in self?.close(cancels: true) }

        let recording = InlineKeyPopover(editor: fields)
        recording.onRecordingChange = { [weak self] isRecording in
            guard let self else { return }
            self.showFields()
            guard !isRecording, let window = self.view.window else { return }
            if self.cardView.editor.fields == .keys, fields.nameField.stringValue.isEmpty {
                // The keys are there: what they do comes next.
                fields.focusName()
            } else if window.firstResponder === window, let place = self.editedPlace {
                // (The recording took the keyboard from the fields: Esc and the arrows go to
                // the drop again.)
                self.cardView.stage.focus(place, showsFocus: false)
            }
        }
        self.recording = recording
        fields.onChangeKeys = { [weak self, weak recording, weak editor] in
            guard let recording, let editor, !recording.isRecording else { return }
            // (A name that is still typed: the recording dims its field.)
            self?.storeLabel()
            editor.pullDown.beginCustomShortcutSelection()
        }
        connect(editor.pullDown, to: recording)
        return card
    }

    /// The pull-down of the open place. What a listed action, keys or something to open
    /// takes the place of is gone, but for the place's color.
    private func connect(_ pullDown: ButtonActionPullDown, to recording: InlineKeyPopover) {
        pullDown.inlineKeys = recording
        pullDown.startShortcutRecorder = startShortcutRecorder
        let set: (@escaping (ShortcutRingPlace) -> ShortcutRingPlace) -> Void = { [weak self] make in
            guard let self, let place = self.editedPlace else { return }
            self.asksForAddress = false
            let held = self.shownRing[place]
            self.setPlace(make(held).colored(held.color), at: place)
        }
        // "Swap With" ends the place's menu: the keyboard's way to it.
        pullDown.trailingItem = RingPlaceMenu.swapItem(
            model: { [weak self] in self.flatMap { pane in pane.editedPlace.map { pane.placeMenuModel(for: $0) } } },
            target: self, action: #selector(swapChosen(_:))
        )
        pullDown.onShortcutSelected = { shortcut in
            set { _ in ShortcutRingPlace(action: shortcut?.identifier ?? "") }
        }
        pullDown.onCustomShortcutRecorded = { name, label in
            // (A suggested shortcut that only got another name goes on following the layout.)
            set { $0.taking(action: name, label: label) }
        }
        pullDown.onOpenTargetSelectionRequested = { [weak self, weak pullDown] in
            guard let pullDown else { return }
            self?.presentOpenTargetPopover(at: pullDown)
        }
        pullDown.onOpenTargetChosen = { payload in
            set { _ in ShortcutRingPlace(openTarget: payload) }
        }
        pullDown.onWebAddressRequested = { [weak self] in
            guard let self, let place = self.editedPlace else { return }
            // The field for it stands under Action; the place holds what it held until an
            // address is typed.
            self.asksForAddress = Self.fields(of: self.shownRing[place]) != .address
            // (Asked for once more: what is typed already stays.)
            self.showFields(afresh: !self.cardView.editor.hasTypedAddress)
            self.view.window?.makeFirstResponder(self.cardView.editor.addressField)
        }
    }
}

// MARK: - Where an Undo shows itself

/// An Undo or Redo of a place of the ring (`RingPreferencesViewController`), of a
/// direction of Gesture Navigation (`MouseGestureSettingsControls`) or of a row of Buttons
/// (`PreferencesButtonsViewController.takeBack`) shows where it acts: its pane, or the
/// app's page on its part, comes forward.
extension PreferencesSplitViewController {

    /// The pane `identifier` comes forward, unless it is on show (`selectPane` would take
    /// it back to its top); its controller.
    @discardableResult
    func bringForward(pane identifier: String) -> NSViewController? {
        if selectedPaneIdentifier != identifier {
            selectPane(withIdentifier: identifier)
        }
        return controller(for: identifier)
    }

    /// Apps comes forward with the page of `application` on `part`; nil when the list has
    /// no row for it.
    func bringForward(pageOf application: Application, part: ApplicationPagePart) -> ApplicationDetailViewController? {
        guard let apps = bringForward(pane: PANEL_IDENTIFIER.application) as? PreferencesApplicationViewController,
              let id = apps.rowID(for: application) else { return nil }
        apps.openApplication(withID: id, part: part)
        return apps.detailController
    }
}

/// Where a step of a whole pane or of a whole part of an app's page shows itself when it
/// is undone or redone: a reset, a copy, the choice of the button to hold or of what opens
/// the ring, a pick of "Scrolling in Safari". The pane, or the app's page on that part,
/// comes forward, as for a row's Undo; the step itself, made where it is in sight, moves
/// nothing. Made when the step is registered, from the controller that makes it. The
/// window's panes are not held, and without them (a pane in a window of its own) nothing
/// comes forward.
struct PreferencesUndoPlace {

    private weak var split: PreferencesSplitViewController?

    init(of controller: NSViewController?) {
        split = controller.flatMap { PreferencesButtonsViewController.splitViewController(of: $0) }
    }

    /// The pane `identifier` comes forward, unless it is on show.
    func bringForward(pane identifier: String) {
        split?.bringForward(pane: identifier)
    }

    /// Apps comes forward with the page of `application` on `part`. Not for an entry the
    /// list no longer holds: there is no page to show.
    func bringForward(pageOf application: Application, part: ApplicationPagePart) {
        guard let split, Options.shared.application.applications.get(by: application.path) === application else { return }
        _ = split.bringForward(pageOf: application, part: part)
    }
}
