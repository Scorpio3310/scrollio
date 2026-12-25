//
//  ApplicationButtonsViewController.swift
//  Scrollio
//
//  The Buttons part of an app's page: only the buttons and keys that do something else
//  in the app (`ApplicationButtons`); every other button works as set in Buttons. Each row
//  is a row of the Buttons pane (where the button is, its name, the action pull-down with
//  "Default (Back)" for "does what it does by itself here"), with a second line that says
//  what it does in other apps ("In other apps: Mission Control"). Its menu starts with
//  "Same as Other Apps (Mission Control)", which does what "−" does. "+" offers the buttons of the
//  connected mouse, "Record a Button or Key…" (the Buttons pane's recorder) and the
//  buttons the Buttons pane has an action for; a new row starts with the action it has
//  everywhere, and its menu opens. "−" (or Delete) gives the button back to Buttons, and
//  the window's Undo takes it again; Undo also takes back a change of a row's action or of
//  the name or icon of its keys (`ButtonRowChange`). Nothing stays general: every button of Buttons is
//  offered, the one that opens the Shortcut Ring or runs Gesture Navigation there too, and
//  a row's menu is the Buttons pane's, its "Show in" items naming the app's parts ("Show
//  in Safari › Gestures" shows the app's Gestures part, "Show in Safari › Shortcut Ring"
//  its Shortcut Ring part). "Own Gestures…" gives a gesture button gestures of its own in
//  this app (`ButtonGestures`, in the app's binding); a button added with "+" starts with
//  those it has in Buttons.
//
//  A Logitech button that no binding of Buttons uses is the mouse's own in every other
//  app: Scrollio asks the mouse for it only while this app is in front
//  (`LogiUsageBootstrap.refreshButtonUsage`).
//
//  Only the app's own list is edited (`Application.setOwnButtonBindings`); Buttons is
//  never touched. "Set Up…" of the app's Gestures and Shortcut Ring parts records here too
//  (`beginAddingBinding`): the recorder hangs on that button, and what it catches gets
//  Gesture Navigation or the Shortcut Ring in this app only, with Undo in the page's
//  window (this part is out of the window then).
//
//  "Remove All Buttons" under the list removes every button of the app's own and its own
//  thumb wheel function at once: every button does what Buttons says again. The window's
//  Undo brings them all back, also after the page closed (as a row's removal).
//

import Cocoa

final class ApplicationButtonsViewController: NSViewController, ApplicationPagePartController {

    enum Identifier {
        static let list = NSUserInterfaceItemIdentifier("apps-buttons-list")
        static let note = NSUserInterfaceItemIdentifier("apps-buttons-note")
        static let reset = NSUserInterfaceItemIdentifier("apps-buttons-reset")
    }

    /// What a "+" item adds.
    enum AddChoice {
        /// A button of the connected mouse, or a binding of Buttons: this trigger.
        case trigger(RecordedEvent)
        /// "Record a Button or Key…".
        case record
    }

    let application: Application
    var onHeightChange: (() -> Void)?
    /// The app's own buttons changed (the list of apps shows a mark for them). An Undo of a
    /// removal keeps it and may run after the page is gone: it must not hold the page.
    var onOwnButtonsChange: (() -> Void)?
    /// The Buttons part that shows an app's entry now, if any (the pane's answer). An Undo
    /// or Redo of a removal asks it when it runs, maybe after this page closed and the
    /// app's page opened again: it must not hold the page. nil: this part, while it is there.
    var partShowing: ((Application) -> ApplicationButtonsViewController?)?

    /// Where a change of the rows or of the thumb wheel, its Undo and its Redo show: the
    /// part `partShowing` gives (this one, without it), on a page that shows its Buttons
    /// part (a page that shows another part shows Buttons again, where the row came back or
    /// went: every Undo shows where it acts); when no page of the app is open (it closed,
    /// another pane shows), Apps comes forward with the app's page on its Buttons part, as
    /// an Undo of a place of the ring shows itself. Holds neither the page nor the
    /// window's panes.
    var undoShowing: (Application) -> ApplicationButtonsViewController? {
        return undoShowing(madeOn: nil)
    }

    /// `home`: the part the change was made on when that is not Buttons ("Set Up…" of the
    /// Gestures or Shortcut Ring part, whose first row says what was set up): a page that
    /// shows that part stays on it, and a page that has to be shown, or shows neither,
    /// shows it.
    func undoShowing(madeOn home: ApplicationPagePart?) -> (Application) -> ApplicationButtonsViewController? {
        let showing = partShowing ?? { [weak self] entry in
            self?.application === entry ? self : nil
        }
        weak var split = PreferencesButtonsViewController.splitViewController(of: self)
        return { entry in
            guard let part = showing(entry) else {
                return split?.bringForward(pageOf: entry, part: home ?? .buttons)?.buttonsPart
            }
            if let page = part.parent as? ApplicationDetailViewController, page.shownPart != .buttons, page.shownPart != home {
                page.show(home ?? .buttons)
            }
            return part
        }
    }
    /// "Show in Safari › Gestures" was chosen in a row's menu: the page shows the app's
    /// Gestures part.
    var onGestureSettingsRequested: (() -> Void)?
    /// "Show in Safari › Shortcut Ring" was chosen in a row's menu: the page shows the
    /// app's Shortcut Ring part.
    var onRingSettingsRequested: (() -> Void)?
    /// "Show in Safari › Scrolling" of the thumb wheel's row: the page shows its Scrolling
    /// part.
    var onThumbWheelSettingsRequested: (() -> Void)?

    // MARK: - Seams (tests and screenshots replace them)

    /// The connected mouse and what it says about its buttons.
    var deviceSource: ButtonsDeviceSource = .live
    /// Shows the "+" menu at the button; tests catch the menu instead.
    var presentMenu: (NSMenu, NSView) -> Void = { menu, anchor in
        let below = anchor.isFlipped ? anchor.bounds.maxY + 4 : anchor.bounds.minY - 4
        menu.popUp(positioning: nil, at: NSPoint(x: anchor.bounds.minX, y: below), in: anchor)
    }
    /// Starts recording at "+". nil: the real recorder, which taps the system's events;
    /// tests never use it.
    var startRecording: ((NSView) -> Void)?
    /// Ends a recording that is still open. nil: the real recorder.
    var stopRecording: (() -> Void)?
    /// Opens a row's action menu. The menu runs until it closes, so tests replace it.
    var openActionMenu: (NSPopUpButton) -> Void = { $0.performClick(nil) }
    /// Every key of While you hold a key the mouse is asked for: a Logitech one keeps its
    /// button with Scrollio.
    var holdKeysThatCatch: () -> [ScrollHotkey] = { ButtonDefaultOutcome.holdKeysThatCatch() }
    /// Shows "Open App or File" at a row's pull-down. Tests replace it: nothing is shown.
    var presentOpenTarget: (OpenTargetConfigPopover, NSView, OpenTargetPayload?) -> Void = { popover, anchor, existing in
        popover.show(at: anchor, existing: existing)
    }
    /// Takes Undo and Redo of a removal; the window's when nil.
    var paneUndoManager: UndoManager?
    /// The page's window's undo manager (the page sets it): this part's view is out of the
    /// window while another part shows, and "Set Up…" of the Gestures and Shortcut Ring
    /// parts records here then.
    var pageUndoManager: (() -> UndoManager?)?

    // MARK: - Views and state (read access for tests)

    private(set) var list: PreferencesListBox!
    private(set) var noteLabel: NSTextField!
    /// "Reset to Defaults" under the list: on while the app has a button or the thumb
    /// wheel of its own.
    private(set) var resetToDefaults: PreferencesPaneReset!
    var resetToDefaultsButton: NSButton {
        return resetToDefaults.button
    }
    /// The rows, in the order of the app's list.
    private(set) var rows: [ButtonBindingRow] = []
    /// The drawing of the connected mouse, in every row's picture.
    private(set) var mouse: MouseArtworkModel = .generic
    private(set) var isRecorderOpen = false
    /// "Open App or File", while it is open.
    private(set) var openTargetPopover: OpenTargetConfigPopover?
    private var pendingRecorded: RecordedEvent?
    /// "Set Up…" of the app's Gestures or Shortcut Ring part: the action a button recorded
    /// now gets, and what is told once it has it. Nil for "Record a Button or Key…".
    private(set) var pendingAction: SystemShortcut.Shortcut?
    private var pendingActionAdded: (() -> Void)?
    private let recorder = KeyRecorder()
    private let resolver = ActionDisplayResolver()
    /// Hear of the mouse that connects or leaves while the part exists.
    private var mouseObservers: [NSObjectProtocol] = []

    init(application: Application) {
        self.application = application
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("ApplicationButtonsViewController is built in code")
    }

    deinit {
        openTargetPopover?.hide()
        for observer in mouseObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Lifecycle

    static var boxWidth: CGFloat {
        return PreferencesGroupedForm.boxWidth(paneWidth: ApplicationDetailViewController.paneWidth)
    }

    override func loadView() {
        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        let content = PreferencesGroupedForm.installContentStack(in: root, paneWidth: ApplicationDetailViewController.paneWidth)

        let list = PreferencesListBox(width: Self.boxWidth, emptyTitle: text("apps-buttons-empty"))
        list.identifier = Identifier.list
        list.rowsView.setAccessibilityLabel(text("apps-buttons-list-label"))
        list.onAdd = { [weak self] button in self?.showAddMenu(from: button) }
        list.onRemove = { [weak self] id in
            if id == ButtonsListLayout.thumbWheelRowID { self?.removeOwnThumbWheel(); return }  // (ApplicationThumbWheelRow.swift)
            guard let self, let id = id as? UUID else { return }
            self.removeOwnBinding(id: id)
        }
        list.onOpen = { [weak self] id in
            if id == ButtonsListLayout.thumbWheelRowID { self?.openThumbWheelMenu(); return }  // (ApplicationThumbWheelRow.swift)
            guard let self, let row = self.row(for: id) else { return }
            self.openActionMenu(row.pullDown)
        }
        self.list = list

        let note = NSTextField(wrappingLabelWithString: Self.note(for: application.getName(), isEmpty: application.ownButtonBindings.isEmpty))
        note.identifier = Identifier.note
        note.font = PreferencesGroupedForm.explanationFont
        note.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        note.isSelectable = false
        note.preferredMaxLayoutWidth = Self.boxWidth - 2 * PreferencesGroupedForm.rowHorizontalInset
        note.translatesAutoresizingMaskIntoConstraints = false
        noteLabel = note
        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(note)
        let inset = PreferencesGroupedForm.rowHorizontalInset
        NSLayoutConstraint.activate([
            note.topAnchor.constraint(equalTo: holder.topAnchor),
            note.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            note.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: inset),
            note.trailingAnchor.constraint(equalTo: holder.trailingAnchor, constant: -inset),
        ])

        let reset = PreferencesPaneReset(
            undoActionName: Self.resetActionName(for: application),
            title: text("apps-buttons-remove-all"),
            undoTitle: text("apps-part-undo"),
            hasSettingsToReset: { [weak self] in self?.hasSettingsToReset ?? false },
            undoManager: { [weak self] in self?.undoTarget },
            reset: { [weak self] undo in self?.resetOwnButtons(undoManager: undo) }
        )
        // The recorder, a row's recorder and "Open App or File" close first.
        reset.willReset = { [weak self] in self?.endEditing() }
        reset.button.identifier = Identifier.reset
        resetToDefaults = reset

        PreferencesGroupedForm.add([list, holder, PreferencesGroupFooter(trailing: [reset.button])], to: content)
        content.setCustomSpacing(PreferencesGroupedForm.noteSpacing, after: list)
        view = root
        recorder.delegate = self
        reloadRows()
        observeMouse()
    }

    /// The part follows the mouse as the Buttons pane does: one that connects or leaves
    /// while the part exists changes the rows' pictures and names and what "+" offers (the
    /// "Your Mouse" section, the thumb wheel) at once. The part read the mouse only when
    /// it was shown: "+" offered a mouse that had left, or none of the one that had come.
    private func observeMouse() {
        let center = NotificationCenter.default
        mouseObservers.append(center.addObserver(forName: LogiCenter.sessionChanged, object: nil, queue: .main) { [weak self] _ in
            self?.reloadRows()
        })
        // (Sent for every change of a mouse's state, its battery too: only another mouse.)
        mouseObservers.append(center.addObserver(forName: LogiCenter.mouseStateChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self, MouseArtworkModel.model(forDeviceName: self.deviceSource.deviceName()) != self.mouse else { return }
            self.reloadRows()
        })
    }

    /// The line under the list: with rows, that every other button works as set in Buttons
    /// (with the thumb wheel's row among them, said of "these" and "everything else": the
    /// wheel is no button); without (the list says that already), how to add one.
    static func note(for name: String, isEmpty: Bool = false, listsThumbWheel: Bool = false) -> String {
        let key = isEmpty ? "apps-buttons-note-empty" : listsThumbWheel ? "apps-buttons-note-thumb-wheel" : "apps-buttons-note"
        return String(format: NSLocalizedString(key, comment: ""), name)
    }

    func syncViewWithOptions() {
        reloadRows()
    }

    /// The page goes away or another part shows: the recorder, a row's recorder and "Open
    /// App or File" close, and "Undo Reset" is "Reset to Defaults" again.
    func partWillHide() {
        endEditing()
        resetToDefaults.endUndoOffer()
    }

    /// The recorder, a row's recorder and "Open App or File" close.
    func endEditing() {
        if let popover = openTargetPopover {
            openTargetPopover = nil
            popover.hide()
        }
        if isRecorderOpen {
            if let stopRecording {
                stopRecording()
            } else {
                recorder.stopRecording()
            }
        }
        withoutUndoRegistration {
            for row in rows {
                row.pullDown.cancelShortcutRecording()
            }
        }
    }

    /// Runs `body`, which stores a name still typed in a row's popover because something
    /// else ends the editing ("−", "Reset to Defaults", the page going away): that is no
    /// change of its own in Edit › Undo (a row removed or reset comes back with the name).
    private func withoutUndoRegistration(_ body: () -> Void) {
        guard isViewLoaded, let undo = undoTarget else { return body() }
        undo.disableUndoRegistration()
        defer { undo.enableUndoRegistration() }
        body()
    }

    // MARK: - Data

    /// The app's own bindings as stored.
    var ownBindings: [ButtonBinding] {
        return application.ownButtonBindings
    }

    /// The bindings of the Buttons pane.
    var generalBindings: [ButtonBinding] {
        return Options.shared.buttons.binding
    }

    func row(for id: AnyHashable) -> ButtonBindingRow? {
        return rows.first { $0.id == id }
    }

    /// One row per binding of the app's own; the rows still there keep their views (a
    /// pull-down keeps the keyboard focus).
    func reloadRows() {
        guard isViewLoaded, let list else { return }
        mouse = MouseArtworkModel.model(forDeviceName: deviceSource.deviceName())
        let own = ownBindings
        let general = generalBindings
        let titles = ButtonTriggerNaming.titles(for: own.map(\.triggerEvent))
        let old = rows
        var shown: [ButtonBindingRow] = []
        let holdKeys = holdKeysThatCatch()
        for (index, binding) in own.enumerated() {
            let title = titles[index]
            let elsewhere = otherApps(for: binding.triggerEvent, general: general, holdKeys: holdKeys)
            let line = binding.gestures == nil ? "apps-buttons-everywhere" : "apps-buttons-everywhere-own-gestures"
            let note = ButtonRowNote(kind: .everywhere, text: String(format: text(line), elsewhere.title))
            // What a press goes by while the app is in front, with this row at "Default".
            let asDefault = ButtonBinding(
                id: binding.id, triggerEvent: binding.triggerEvent, systemShortcutName: "", isEnabled: true, createdAt: binding.createdAt
            )
            let merged = ApplicationButtons.merged(general: general, own: own.map { $0.id == binding.id ? asDefault : $0 })
            let outcome = Self.ownDefaultOutcome(of: binding.triggerEvent, merged: merged, holdKeys: holdKeys)
            let row: ButtonBindingRow
            if let existing = old.first(where: { $0.id == AnyHashable(binding.id) }) {
                existing.update(binding: binding, title: title, note: note, mouse: mouse, isStored: false, defaultOutcome: outcome)
                row = existing
            } else {
                row = makeRow(for: binding, title: title, note: note, defaultOutcome: outcome)
            }
            row.pullDown.sameAsOtherAppsTitle = String(format: text("apps-buttons-same-as-other-apps"), elsewhere.bracket)
            shown.append(row)
        }
        rows = shown
        // The thumb wheel's row, first while the app has a function of its own (ApplicationThumbWheelRow.swift).
        let thumbWheel = makeThumbWheelRow()
        noteLabel.stringValue = Self.note(
            for: application.getName(), isEmpty: own.isEmpty && thumbWheel == nil, listsThumbWheel: thumbWheel != nil
        )
        let listed: [PreferencesListRow] = (thumbWheel.map { [$0] } ?? []) + shown
        // (Every change of the app's list passes here: "Reset to Defaults" follows.)
        resetToDefaults.settingsDidChange()
        if listed.count != list.rows.count || zip(listed, list.rows).contains(where: { $0 !== $1 }) {
            list.setRows(listed)
            onHeightChange?()
        }
    }

    /// What a press of `trigger` does in other apps, named as the Buttons pane names it
    /// ("Shortcut Ring" and "Gesture Navigation" too): the action of the binding of Buttons
    /// that runs on it (`ButtonDefaultOutcome`: its own, or one it matches), else "Default",
    /// with what that does where it is certain, or "No Action" where the press does nothing.
    struct OtherApps: Equatable {
        /// The action's name; nil: no action runs.
        let action: String?
        /// Without an action: what the press does there.
        let outcome: ButtonDefaultOutcome

        /// What "Default" does there, where that is certain.
        var effect: ButtonsMousePart? {
            return action == nil ? outcome.effect : nil
        }

        /// "Mission Control", "Default (Back)", "Default", "No Action": the row's line.
        /// "Default (Switch Wheel Mode)" is kept on one line (no-break spaces), as one name.
        var title: String {
            return action ?? outcome.title.replacingOccurrences(of: " ", with: "\u{A0}")
        }

        /// "Mission Control", "Back", "Default", "No Action": the parenthesis of "Same as
        /// Other Apps (…)".
        var bracket: String {
            return action ?? effect?.defaultEffectName ?? outcome.title
        }
    }

    func otherApps(for trigger: RecordedEvent, general: [ButtonBinding], holdKeys: [ScrollHotkey]? = nil) -> OtherApps {
        let outcome = ButtonDefaultOutcome.of(trigger, bindings: general, holdKeys: holdKeys ?? holdKeysThatCatch())
        if case .runs(let binding) = outcome, let action = resolver.actionName(of: binding) {
            return OtherApps(action: action, outcome: outcome)
        }
        return OtherApps(action: nil, outcome: outcome)
    }

    /// What a press of the app's own "Default" on `trigger` does in the app (`merged`: the
    /// bindings a press goes by while it is in front): "Default (Back)" where it passes
    /// through, also where Scrollio catches the control for another binding and the press
    /// reaches the app's "Default" (it goes on as the standard button); else "No Action".
    static func ownDefaultOutcome(
        of trigger: RecordedEvent, merged: [ButtonBinding], holdKeys: [ScrollHotkey] = []
    ) -> ButtonDefaultOutcome {
        return ButtonDefaultOutcome.of(
            trigger, bindings: merged, catching: merged.filter { CellActionState(binding: $0).hasBoundAction },
            holdKeys: holdKeys, isAppsOwn: true
        )
    }

    private func makeRow(
        for binding: ButtonBinding, title: String, note: ButtonRowNote, defaultOutcome: ButtonDefaultOutcome
    ) -> ButtonBindingRow {
        let id = binding.id
        let pullDown = ButtonActionPullDown(binding: binding)
        pullDown.onShortcutSelected = { [weak self] shortcut in
            self?.setAction(of: id, named: shortcut?.identifier ?? "")
        }
        pullDown.onCustomShortcutRecorded = { [weak self] name, label in
            self?.setAction(of: id, named: name, label: label)
        }
        pullDown.onOpenTargetSelectionRequested = { [weak self] in
            self?.presentOpenTargetPopover(forRow: id)
        }
        pullDown.onOpenTargetChosen = { [weak self] payload in
            self?.setAction(of: id, toOpen: payload)
        }
        // The gestures and the ring this app runs are on its own page: "Show in Safari ›
        // Gestures", "Show in Safari › Shortcut Ring".
        pullDown.showsInApplication = application.getName()
        pullDown.onGestureSettingsRequested = { [weak self] in
            self?.onGestureSettingsRequested?()
        }
        pullDown.onOwnGesturesRequested = { [weak self] in
            self?.showOwnGestures(of: id)
        }
        pullDown.onRingSettingsRequested = { [weak self] in
            self?.onRingSettingsRequested?()
        }
        // "Same as Other Apps (…)": what "−" does.
        pullDown.onSameAsOtherApps = { [weak self] in
            self?.removeOwnBinding(id: id, undoName: NSLocalizedString("buttons-undo-change-action", comment: ""))
        }
        pullDown.onPressKindChosen = { [weak self] kind in
            self?.setPressKind(of: id, to: kind)
        }
        // (No place menu here: where a numbered button is, the Buttons pane says.) Without
        // an action the button does what it does by itself here: "Default".
        return ButtonBindingRow(
            binding: binding, title: title, note: note, mouse: mouse, pullDown: pullDown, isStored: false,
            defaultOutcome: defaultOutcome
        )
    }

    /// Shows the sheet of "Own Gestures…". Tests replace it.
    var presentOwnGestures: (ButtonGesturesSheetViewController, NSViewController) -> Void = ButtonGesturesSheetViewController.present

    /// "Own Gestures…" of the app's binding `id`: the sheet over the gestures that run in
    /// the app (its own, else the general ones); "Done" stores what it shows, with Undo.
    func showOwnGestures(of id: UUID) {
        guard let binding = ownBindings.first(where: { $0.id == id }) else { return }
        let sheet = ButtonGesturesSheetViewController(
            binding: binding, title: ButtonTriggerNaming.title(for: binding.triggerEvent),
            shared: application.gesturesThatRun(general: Options.shared.gesture), application: application.getName(),
            appHasOwnGestures: application.ownGestures != nil
        )
        sheet.onDone = { [weak self] gestures in
            self?.change(id) { $0.withGestures(gestures) }
        }
        presentOwnGestures(sheet, self)
    }

    // MARK: - Changing

    /// Stores the app's own list, shows it, and tells the page.
    private func store(_ bindings: [ButtonBinding]) {
        application.setOwnButtonBindings(bindings)
        reloadRows()
        onOwnButtonsChange?()
    }

    /// The action of the app's binding `id`: a listed one (the Shortcut Ring and Gesture
    /// Navigation among them), a recorded key combination (with its name and icon), or ""
    /// ("Default": the button does what it does by itself here). `undoName`: what Edit ›
    /// Undo calls it ("Change Action" when nil); `home`: the part it was made on when that
    /// is not this one (`undoShowing(madeOn:)`).
    func setAction(
        of id: UUID, named name: String, label: ShortcutLabel? = nil, undoName: String? = nil, madeOn home: ApplicationPagePart? = nil
    ) {
        change(id, undoName: undoName, madeOn: home) { old in
            ButtonBinding(
                id: old.id, triggerEvent: old.triggerEvent, systemShortcutName: name, isEnabled: true,
                createdAt: old.createdAt, label: label, gestures: old.gestures
            )
        }
    }

    func setAction(of id: UUID, toOpen payload: OpenTargetPayload) {
        change(id) { old in
            ButtonBinding(id: old.id, triggerEvent: old.triggerEvent, openTarget: payload, isEnabled: true, createdAt: old.createdAt)
        }
    }

    /// "Click", "Double Click" or "Hold" for the app's binding `id`: its trigger is that
    /// kind of press from now on. Another binding of the app with that trigger goes (this
    /// one keeps its action); Undo ("Undo Change Press") puts both back.
    func setPressKind(of id: UUID, to kind: ButtonPressKind) {
        var own = ownBindings
        guard let index = own.firstIndex(where: { $0.id == id }) else { return }
        let old = own[index]
        guard old.triggerEvent.pressKind != kind, ButtonPressKind.isOffered(for: old.triggerEvent) else { return }
        let new = old.replacingTriggerEvent(old.triggerEvent.pressed(as: kind))
        var states: [ButtonRowChange.State] = [.init(id: id, binding: old, index: index)]
        for (otherIndex, other) in own.enumerated() where other.id != id && other.identity == new.identity {
            states.append(.init(id: other.id, binding: other, index: otherIndex))
        }
        own[index] = new
        own.removeAll { $0.id != id && $0.identity == new.identity }
        store(own)
        registerOwnRowUndo(ButtonRowChange(kind: .action, states: states), name: text("buttons-undo-press-kind"))
    }

    /// Changes the app's binding `id`; the window's Undo ("Undo Change Action", or "Undo
    /// Rename" when only the name or icon of its keys changed; `undoName` when given) puts
    /// the one before back, with an undo target that outlives the page, as a removal's
    /// (`registerOwnRowUndo`).
    private func change(
        _ id: UUID, undoName: String? = nil, madeOn home: ApplicationPagePart? = nil, _ transform: (ButtonBinding) -> ButtonBinding
    ) {
        var own = ownBindings
        guard let index = own.firstIndex(where: { $0.id == id }) else { return }
        let old = own[index]
        let new = transform(old)
        own[index] = new
        store(own)
        guard !ButtonRowChange.isSame(old, new) else { return }
        registerOwnRowUndo(
            ButtonRowChange(kind: .of(old, to: new), states: [.init(id: id, binding: old, index: index)]), name: undoName, madeOn: home
        )
    }

    /// Registers Undo of `change` on the undo target, for this part's app. `home`: the part
    /// the change was made on when that is not this one (`undoShowing(madeOn:)`).
    private func registerOwnRowUndo(_ change: ButtonRowChange, name: String?, madeOn home: ApplicationPagePart? = nil) {
        let showing = undoShowing(madeOn: home)
        Self.registerOwnRowUndo(
            change, name: name, of: application, undoManager: undoTarget, showing: showing, listDidChange: onOwnButtonsChange
        )
    }

    /// As a removal's (`removeOwnBinding`): the undo target is the settings, not the page;
    /// Undo and Redo find the app's entry by its path when they run, show the change on
    /// the part `showing` gives for it, with the changed row selected, and tell the list
    /// of apps (its marks). `name`: what Edit › Undo calls it, the change's kind's name
    /// when nil.
    private static func registerOwnRowUndo(
        _ change: ButtonRowChange, name: String? = nil, of application: Application, undoManager undo: UndoManager?,
        showing: @escaping (Application) -> ApplicationButtonsViewController?, listDidChange: (() -> Void)?
    ) {
        guard let undo, !change.states.isEmpty else { return }
        let path = application.path
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            guard let entry = Self.entry(storedAs: path),
                  let result = change.applied(to: entry.ownButtonBindings, sameTrigger: { $0.identity == $1.identity })
            else { return }
            entry.setOwnButtonBindings(result.bindings)
            showing(entry)?.showUndoableChange(selecting: change.states.first?.id)
            listDidChange?()
            Self.registerOwnRowUndo(
                ButtonRowChange(kind: change.kind, states: result.replaced), name: name,
                of: entry, undoManager: undo, showing: showing, listDidChange: listDidChange
            )
        }
        undo.setActionName(name ?? change.kind.actionName)
    }

    private func presentOpenTargetPopover(forRow id: UUID) {
        guard let row = row(for: id) else { return }
        openTargetPopover?.hide()
        let popover = OpenTargetConfigPopover()
        openTargetPopover = popover
        popover.onCommit = { [weak self] payload in
            self?.setAction(of: id, toOpen: payload)
            self?.openTargetPopover = nil
        }
        popover.onCancel = { [weak self] in
            self?.openTargetPopover = nil
        }
        presentOpenTarget(popover, row.pullDown, ownBindings.first { $0.id == id }?.openTarget)
    }

    // MARK: - Adding

    /// Whether the app has a binding of its own for `trigger` already.
    func ownBinding(for trigger: RecordedEvent) -> ButtonBinding? {
        let identity = ButtonBindingIdentity(trigger)
        return ownBindings.first { $0.identity == identity }
    }

    /// What a button of the connected mouse stores: the trigger of its binding in Buttons,
    /// else what "+" of Buttons records for it on this mouse.
    func trigger(for part: ButtonsMousePart) -> RecordedEvent {
        let layout = ButtonsListLayout.make(bindings: generalBindings, mouse: mouse)
        if let binding = layout.row(of: part)?.binding {
            return binding.triggerEvent
        }
        return deviceSource.recordedTrigger(part)
    }

    /// The "+" menu: the buttons of the connected mouse the app has no binding of its own
    /// for, "Record a Button or Key…", then the bindings of Buttons not yet in the list
    /// (also what opens the ring or runs Gesture Navigation there).
    func makeAddMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        var offered: [ButtonBindingIdentity] = []
        let parts = ButtonsMousePart.listed(on: mouse).compactMap { part -> (ButtonsMousePart, RecordedEvent)? in
            let trigger = trigger(for: part)
            guard ownBinding(for: trigger) == nil, ButtonUtils.isRunnable(trigger) else { return nil }
            return (part, trigger)
        }
        if !parts.isEmpty {
            menu.addItem(NSMenuItem.sectionHeader(title: text("apps-buttons-add-mouse")))
            for (_, trigger) in parts {
                menu.addItem(item(ButtonTriggerNaming.title(for: trigger), .trigger(trigger)))
                offered.append(ButtonBindingIdentity(trigger))
            }
            menu.addItem(.separator())
        }
        menu.addItem(item(text("apps-buttons-add-record"), .record))
        let general = generalBindings.filter { binding in
            let trigger = binding.triggerEvent
            return !offered.contains(binding.identity) && ownBinding(for: trigger) == nil
                && ButtonUtils.isRunnable(trigger) && CellActionState(binding: binding).hasBoundAction
        }
        if !general.isEmpty {
            menu.addItem(.separator())
            menu.addItem(NSMenuItem.sectionHeader(title: text("apps-buttons-add-general")))
            let titles = ButtonTriggerNaming.titles(for: generalBindings.map(\.triggerEvent))
            for binding in general {
                let index = generalBindings.firstIndex { $0.id == binding.id } ?? 0
                let action = resolver.actionName(of: binding) ?? text("buttons-default")
                let title = String(format: text("apps-buttons-add-general-item"), titles[index], action)
                menu.addItem(item(title, .trigger(binding.triggerEvent)))
            }
        }
        addThumbWheelItem(to: menu)  // "Thumb wheel" in the mouse's section (ApplicationThumbWheelRow.swift)
        return menu
    }

    private func item(_ title: String, _ choice: AddChoice) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(addChosen(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = choice
        return item
    }

    func showAddMenu(from button: NSButton) {
        presentMenu(makeAddMenu(), button)
    }

    @objc func addChosen(_ sender: NSMenuItem) {
        switch sender.representedObject as? AddChoice {
        case .trigger(let trigger)?:
            addOwnBinding(for: trigger)
        case .record?:
            beginRecording(action: nil)
        case nil:
            break
        }
    }

    /// Adds a binding of the app's own for `trigger` with the action the button has
    /// everywhere (so nothing changes until another one is chosen), selects it, gives the
    /// list the keyboard and opens its menu. A trigger the app has already is selected and
    /// flashes. With `action` ("Set Up…" of the Gestures or Shortcut Ring part) the new
    /// binding has that action and no menu opens; a row of the trigger takes it too, in
    /// place of what it had ("Default" or an action, as the panes' choice of the button
    /// replaces one). Every one of these has its Undo: "Undo Add Button" for "+" (without
    /// it ⌘Z right after "+" took back an older change somewhere else), and for "Set Up…"
    /// the name of the panes' choice of the button ("Undo Change Button to Hold"), shown
    /// on the part it was set up on.
    @discardableResult
    func addOwnBinding(for trigger: RecordedEvent, action: SystemShortcut.Shortcut? = nil) -> UUID? {
        defer { focusList() }
        let undoName = action.map(Self.setUpUndoName(for:))
        let home = action.map(Self.setUpPart(for:))
        if let existing = ownBinding(for: trigger) {
            if let action, Self.takesAction(existing, action) {
                setAction(of: existing.id, named: action.identifier, undoName: undoName, madeOn: home)
                list.select(AnyHashable(existing.id))
            } else {
                list.flash(AnyHashable(existing.id))
            }
            return existing.id
        }
        guard ButtonUtils.isRunnable(trigger) else { return nil }
        let added = action.map { ButtonBinding(triggerEvent: trigger, systemShortcutName: $0.identifier, isEnabled: true) }
            ?? Self.newBinding(for: trigger, general: generalBindings, holdKeys: holdKeysThatCatch())
        let own = ownBindings
        store(own + [added])
        list.select(AnyHashable(added.id))
        if trigger.type == .mouse, deviceSource.captureStatus(trigger.code) == .bleHIDPPUnstable {
            deviceSource.warnBluetoothButton(trigger.code)
        }
        // (Undo takes the new row away again; Redo puts it back.)
        registerOwnRowUndo(
            ButtonRowChange(kind: .action, states: [.init(id: added.id, binding: nil, index: own.count)]),
            name: undoName ?? text("buttons-undo-add"), madeOn: home
        )
        guard action == nil else { return added.id }
        // The new row's menu opens by itself, once the "+" menu or the recorder is gone.
        // From the run loop, never from a block of the main queue: a menu runs until it
        // closes, and a run loop that starts inside such a block does not serve the queue
        // (gesture actions, the thumb wheel's steps; AGENTS.md, "Module boundaries").
        UpdateWindows.fromTheRunLoop { [weak self] in
            guard let self, self.view.window != nil, let row = self.row(for: added.id),
                  self.list.selectedID == AnyHashable(added.id) else { return }
            self.openActionMenu(row.pullDown)
        }
        return added.id
    }

    /// The list takes the keyboard (after "+", an Undo or a Redo), while the part is in the
    /// window: Delete and Return then act on the row that was selected.
    func focusList() {
        guard isViewLoaded, let window = view.window, list.window === window else { return }
        window.makeFirstResponder(list)
    }

    /// A new binding of the app's own for `trigger`, with the action a press of it has
    /// everywhere, the one its "In other apps" line names (`otherApps`,
    /// `ButtonDefaultOutcome`): the general binding of that trigger while it has an action,
    /// else the one such a press runs (a button bound without modifier keys runs with them
    /// too), the Shortcut Ring and Gesture Navigation too (with the button's own gestures:
    /// a new row changes nothing until it is edited); "Default" when none runs.
    static func newBinding(
        for trigger: RecordedEvent, general: [ButtonBinding], holdKeys: [ScrollHotkey] = []
    ) -> ButtonBinding {
        if case .runs(let model) = ButtonDefaultOutcome.of(trigger, bindings: general, holdKeys: holdKeys) {
            if let payload = model.openTarget {
                return ButtonBinding(triggerEvent: trigger, openTarget: payload)
            }
            return ButtonBinding(
                triggerEvent: trigger, systemShortcutName: model.systemShortcutName, label: model.label, gestures: model.gestures
            )
        }
        return ButtonBinding(triggerEvent: trigger, systemShortcutName: "", isEnabled: true)
    }

    // MARK: - Removing, with Undo

    /// The window's while the part is in it, else the page's window's (another part shows).
    var undoTarget: UndoManager? {
        return paneUndoManager ?? view.window?.undoManager ?? pageUndoManager?()
    }

    /// Gives the button back to Buttons; the window's Undo takes it again. `undoName`:
    /// what Edit › Undo calls it ("Remove Button" when nil; "Change Action" for "Same as
    /// Other Apps").
    func removeOwnBinding(id: UUID, undoName: String? = nil) {
        let showing = undoShowing
        // A name still typed in the row's popover goes into the binding first, so that Undo
        // brings it back with the row.
        withoutUndoRegistration { row(for: id)?.pullDown.cancelShortcutRecording() }
        Self.removeOwnBinding(
            id: id, of: application, undoManager: undoTarget, showing: showing, listDidChange: onOwnButtonsChange,
            undoName: undoName ?? NSLocalizedString("buttons-undo-remove", comment: "")
        )
    }

    /// The undo target is the settings, not this controller (as the Scrolling reset's): the
    /// page and its parts are gone once the list shows again, and its Undo still works.
    /// Undo and Redo find the app's entry by its path when they run (an app removed and
    /// added again is a new entry), and show the change on the part `showing` gives for it;
    /// `listDidChange` tells the list of apps (its marks). Neither holds the page.
    private static func removeOwnBinding(
        id: UUID, of application: Application, undoManager undo: UndoManager?,
        showing: @escaping (Application) -> ApplicationButtonsViewController?, listDidChange: (() -> Void)?,
        undoName: String
    ) {
        var own = application.ownButtonBindings
        guard let index = own.firstIndex(where: { $0.id == id }) else { return }
        let removed = own.remove(at: index)
        application.setOwnButtonBindings(own)
        showing(application)?.showUndoableChange(selecting: nil)
        listDidChange?()
        guard let undo else { return }
        let path = application.path
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            guard let entry = Self.entry(storedAs: path) else { return }
            Self.restoreOwnBinding(
                removed, at: index, of: entry, undoManager: undo, showing: showing, listDidChange: listDidChange, undoName: undoName
            )
        }
        undo.setActionName(undoName)
    }

    private static func restoreOwnBinding(
        _ binding: ButtonBinding, at index: Int, of application: Application, undoManager undo: UndoManager?,
        showing: @escaping (Application) -> ApplicationButtonsViewController?, listDidChange: (() -> Void)?,
        undoName: String
    ) {
        var own = application.ownButtonBindings
        if let existing = own.first(where: { $0.identity == binding.identity }) {
            // Added again meanwhile: that one stays.
            showing(application)?.showUndoableChange(selecting: existing.id)
            return
        }
        own.insert(binding, at: min(max(0, index), own.count))
        application.setOwnButtonBindings(own)
        showing(application)?.showUndoableChange(selecting: binding.id)
        listDidChange?()
        guard let undo else { return }
        let path = application.path
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            guard let entry = Self.entry(storedAs: path) else { return }
            Self.removeOwnBinding(
                id: binding.id, of: entry, undoManager: undo, showing: showing, listDidChange: listDidChange, undoName: undoName
            )
        }
        undo.setActionName(undoName)
    }

    // MARK: - Reset to Defaults, with Undo

    /// The undo action's name, with the app's: "Remove All Buttons in Calculator" (Edit ›
    /// Undo says which app's removal it takes back, as the Ring and Gestures parts' do).
    static let resetActionNameKey = "apps-undo-remove-buttons"

    static func resetActionName(for application: Application) -> String {
        return String(format: NSLocalizedString(resetActionNameKey, comment: ""), application.getName())
    }

    /// The app has a button or key, or the thumb wheel, of its own.
    var hasSettingsToReset: Bool {
        return application.hasOwnButtonsPart
    }

    /// "Remove All Buttons": every button of the app's own and its own thumb wheel function
    /// go; every button does what Buttons says again. Edit › Undo brings them all back.
    private func resetOwnButtons(undoManager undo: UndoManager?) {
        guard hasSettingsToReset else { return }
        let showing = undoShowing
        Self.resetOwnButtons(of: application, undoManager: undo, showing: showing, listDidChange: onOwnButtonsChange)
    }

    /// As a row's removal (`removeOwnBinding`): the undo target is the settings, not the
    /// page; Undo and Redo find the app's entry by its path when they run, show the change
    /// on the part `showing` gives for it and tell the list of apps (its marks).
    private static func resetOwnButtons(
        of application: Application, undoManager undo: UndoManager?,
        showing: @escaping (Application) -> ApplicationButtonsViewController?, listDidChange: (() -> Void)?
    ) {
        let bindings = application.ownButtonBindings
        let thumbWheel = application.ownThumbWheelFunction
        guard !bindings.isEmpty || thumbWheel != nil else { return }
        application.setOwnButtonBindings([])
        application.setOwnThumbWheelFunction(nil)
        showing(application)?.showUndoableChange(selecting: nil)
        listDidChange?()
        guard let undo else { return }
        let path = application.path
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            guard let entry = Self.entry(storedAs: path) else { return }
            Self.restoreOwnButtons(
                bindings, thumbWheel: thumbWheel, of: entry, undoManager: undo, showing: showing, listDidChange: listDidChange
            )
        }
        undo.setActionName(resetActionName(for: application))
    }

    /// Undo of a reset: the buttons and the thumb wheel function from before it, in their
    /// order. One added again meanwhile stays, in the place of the one of its trigger; a
    /// thumb wheel function chosen meanwhile stays too. Redo resets again.
    private static func restoreOwnButtons(
        _ bindings: [ButtonBinding], thumbWheel: ThumbWheelFunction?, of application: Application,
        undoManager undo: UndoManager?,
        showing: @escaping (Application) -> ApplicationButtonsViewController?, listDidChange: (() -> Void)?
    ) {
        let current = application.ownButtonBindings
        var restored = bindings.map { binding in current.first { $0.identity == binding.identity } ?? binding }
        restored += current.filter { binding in !restored.contains { $0.identity == binding.identity } }
        application.setOwnButtonBindings(restored)
        if application.ownThumbWheelFunction == nil {
            application.setOwnThumbWheelFunction(thumbWheel)
        }
        showing(application)?.showUndoableChange(selecting: nil)
        listDidChange?()
        guard let undo else { return }
        let path = application.path
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            guard let entry = Self.entry(storedAs: path) else { return }
            Self.resetOwnButtons(of: entry, undoManager: undo, showing: showing, listDidChange: listDidChange)
        }
        undo.setActionName(resetActionName(for: application))
    }

    /// The entry the list holds now for the app stored as `path`, as the Undo of an app's
    /// removal finds it (`PreferencesApplicationViewController.restoreApplication`).
    private static func entry(storedAs path: String) -> Application? {
        return PreferencesApplicationViewController.existingApplication(
            forPaths: PreferencesApplicationViewController.knownPaths(forStoredPath: path)
        )
    }

    /// A removal, its Undo or its Redo changed the app's list: the rows again, with `id`
    /// selected and the keyboard in the list (while the part is in the window); and the
    /// part of the page shown now, if another one ("Set Up…" of the Gestures or Shortcut
    /// Ring part, whose Undo stays there): those parts say what this app's buttons make of
    /// the gestures and the ring.
    private func showUndoableChange(selecting id: UUID?) {
        guard isViewLoaded else { return }
        reloadRows()
        if let id {
            list.select(AnyHashable(id))
        }
        focusList()
        if let shown = (parent as? ApplicationDetailViewController)?.shownController, shown !== self {
            shown.syncViewWithOptions()
        }
    }

    // MARK: - Recording

    /// A row of the app's own that "Set Up…" gives `action`: every one that does not do it
    /// already, in place of its "Default" or of the action it has, as the panes' choice of
    /// the button replaces what the chosen button did (the recorder says what is replaced,
    /// `replacedNote`, and Edit › Undo gives it back).
    static func takesAction(_ binding: ButtonBinding, _ action: SystemShortcut.Shortcut) -> Bool {
        return !(binding.isEnabled && binding.systemShortcutName == action.identifier)
    }

    /// The part of the page whose "Set Up…" gives a button `action`.
    static func setUpPart(for action: SystemShortcut.Shortcut) -> ApplicationPagePart {
        return action.identifier == SystemShortcut.shortcutRing.identifier ? .ring : .gestures
    }

    /// "Replaces: Copy": what a button or key that "Set Up…" caught loses in this app when
    /// it gets `action`, in the words of the panes' "Record a Button…"
    /// (`TriggerChoiceMenu.replaced`): the action of the app's own row, else the action a
    /// press of it runs in other apps, or what "Default" certainly does ("Default
    /// (Back)"). Nil when it does `action` already and when nothing certain is lost.
    func replacedNote(for trigger: RecordedEvent, by action: SystemShortcut.Shortcut) -> String? {
        let holdKeys = holdKeysThatCatch()
        let outcome: ButtonDefaultOutcome
        if let existing = ownBinding(for: trigger) {
            if CellActionState(binding: existing).hasBoundAction {
                return Self.takesAction(existing, action) ? resolver.actionName(of: existing).map(Self.replaces) : nil
            }
            let merged = ApplicationButtons.merged(general: generalBindings, own: ownBindings)
            outcome = Self.ownDefaultOutcome(of: trigger, merged: merged, holdKeys: holdKeys)
        } else {
            outcome = ButtonDefaultOutcome.of(trigger, bindings: generalBindings, holdKeys: holdKeys)
        }
        switch outcome {
        case .runs(let other):
            return Self.takesAction(other, action) ? resolver.actionName(of: other).map(Self.replaces) : nil
        case .passes(let effect):
            return effect.map { Self.replaces(ButtonsMousePart.defaultTitle(effect: $0)) }
        case .caught:
            return nil
        }
    }

    private static func replaces(_ name: String) -> String {
        return String(format: NSLocalizedString("buttons-trigger-choice-recorded-replaces", comment: ""), name)
    }

    /// What Edit › Undo calls what "Set Up…" recorded: as the Gestures and Shortcut Ring
    /// panes call their choice of the button ("Change Button to Hold", "Change What Opens
    /// the Ring").
    static func setUpUndoName(for action: SystemShortcut.Shortcut) -> String {
        let key = action.identifier == SystemShortcut.shortcutRing.identifier ? "ring-undo-choose-trigger" : "gestures-undo-choose-button"
        return NSLocalizedString(key, comment: "")
    }

    /// "Set Up…" of the app's Gestures or Shortcut Ring part: the recorder, at `anchor`,
    /// takes a button (only a mouse button for Gesture Navigation) or a key that does
    /// `action` while the app is in front; `added` runs once the app has it.
    func beginAddingBinding(action: SystemShortcut.Shortcut, from anchor: NSView, added: @escaping () -> Void) {
        guard !isRecorderOpen else { return }
        beginRecording(action: action, from: anchor)
        pendingActionAdded = added
    }

    /// "Record a Button or Key…": the Buttons pane's recorder, at "+" (or at `anchor`), for
    /// a new row; with `action`, one that gets it.
    func beginRecording(action: SystemShortcut.Shortcut? = nil, from anchor: NSView? = nil) {
        guard !isRecorderOpen else { return }
        pendingRecorded = nil
        pendingAction = action
        pendingActionAdded = nil
        let anchor = anchor ?? list.addButton
        if let startRecording {
            startRecording(anchor)
        } else {
            recorder.startRecording(from: anchor, mode: .combination)
        }
    }

    /// The trigger of a recorded event, as the Buttons pane stores it.
    func normalizedTrigger(for event: InputEvent) -> RecordedEvent {
        let recorded = RecordedEvent(from: event)
        let diagnosis = LogiCenter.shared.buttonCaptureDiagnosis(forScrollioCode: event.code)
        return recorded.normalizedForButtonBinding(diagnosis: diagnosis)
    }

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }
}

// MARK: - Recording a button

extension ApplicationButtonsViewController: KeyRecorderDelegate {

    func onRecordingStarted(_ recorder: KeyRecorder) {
        isRecorderOpen = true
    }

    /// A button the app has already counts as a duplicate (the recorder says so), unless
    /// "Set Up…" waits and its row does not do that already (`takesAction`); every other
    /// button or key is taken, also one that opens the ring or runs Gesture Navigation in
    /// Buttons. A key is never the button to hold for the gestures.
    func validateRecordedEvent(_ recorder: KeyRecorder, event: InputEvent) -> Bool {
        let trigger = normalizedTrigger(for: event)
        if PreferencesButtonsViewController.needsMouseButton(pendingAction), trigger.type == .keyboard { return false }
        guard let existing = ownBinding(for: trigger) else { return true }
        return pendingAction.map { Self.takesAction(existing, $0) } ?? false
    }

    /// While "Set Up…" shows the button or key it caught: what that loses in this app
    /// ("Replaces: Copy"), as the panes' "Record a Button…" says it. "Record a Button or
    /// Key…" of this part adds a row with what the button does everywhere: nothing is
    /// lost, nothing is said.
    func recordedNote(_ recorder: KeyRecorder, event: InputEvent) -> String? {
        guard let action = pendingAction else { return nil }
        return replacedNote(for: normalizedTrigger(for: event), by: action)
    }

    /// The recorder's hint for a refused event, as the Buttons pane's: a key while the
    /// button to hold is set up; a button or key the app has already whose row reads
    /// "Default" ("Already in the list": the popover's own "Already has an action" is not
    /// true of it); nil otherwise (a row with an action: the popover's own line).
    func refusalHint(_ recorder: KeyRecorder, event: InputEvent) -> String? {
        let trigger = normalizedTrigger(for: event)
        if PreferencesButtonsViewController.needsMouseButton(pendingAction), trigger.type == .keyboard {
            return NSLocalizedString("buttons-gesture-needs-mouse-button", comment: "")
        }
        guard let existing = ownBinding(for: trigger), !CellActionState(binding: existing).hasBoundAction else { return nil }
        return NSLocalizedString("buttons-recorder-in-list", comment: "")
    }

    /// What the recorder asks for while the button to hold is set up: a mouse button.
    func waitingHint(_ recorder: KeyRecorder, mode: KeyRecordingMode) -> String? {
        guard PreferencesButtonsViewController.needsMouseButton(pendingAction) else { return nil }
        return NSLocalizedString("buttons-recorder-waiting-gesture", comment: "")
    }

    func onEventRecorded(_ recorder: KeyRecorder, didRecordEvent event: InputEvent, isDuplicate: Bool) {
        let trigger = normalizedTrigger(for: event)
        if PreferencesButtonsViewController.needsMouseButton(pendingAction), trigger.type == .keyboard {
            pendingRecorded = nil
            return
        }
        if let existing = ownBinding(for: trigger), !(pendingAction.map { Self.takesAction(existing, $0) } ?? false) {
            pendingRecorded = nil
            list.flash(AnyHashable(existing.id))
            return
        }
        pendingRecorded = isDuplicate ? nil : trigger
    }

    /// The recorder closed, however: what it caught is added now.
    func onRecordingStopped(_ recorder: KeyRecorder, didRecord: Bool) {
        isRecorderOpen = false
        let action = pendingAction
        let added = pendingActionAdded
        pendingAction = nil
        pendingActionAdded = nil
        guard didRecord, let trigger = pendingRecorded else { return }
        pendingRecorded = nil
        addOwnBinding(for: trigger, action: action)
        added?()
    }
}
