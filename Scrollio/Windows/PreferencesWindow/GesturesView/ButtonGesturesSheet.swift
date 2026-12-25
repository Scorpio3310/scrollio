//
//  ButtonGesturesSheet.swift
//  Scrollio
//
//  "Own Gestures…" of a button that runs Gesture Navigation (the menu of its row in Buttons
//  and in an app's Buttons part, and "Own Gestures for Back button…" of the Gestures pane's
//  "Button to hold"): a sheet with "Use settings from Gestures" and the rows that make a
//  button's set (`ButtonGestures`), in the Gestures pane's words and order: "Mode", "Up and
//  Down follow the hand too" and the five directions. While the switch is on they show the
//  shared gestures, dimmed; turned off, they are the button's own and start as a copy.
//
//  The sheet edits a draft: "Done" hands the set to who opened it (nil: the shared
//  gestures), who stores it in the binding with one Undo; "Cancel" and Esc change nothing.
//  It is a sheet on the settings window, never modal for the app (AGENTS.md, "Module
//  boundaries").
//

import Cocoa

/// What the sheet shows until "Done".
final class ButtonGesturesDraft {
    /// The gestures the button uses without a set of its own.
    let shared: MouseGestureSettings
    /// "Use settings from Gestures".
    var usesShared: Bool
    /// The button's own set; kept while the switch is on, so that switching back and forth
    /// in the sheet loses nothing.
    var set: ButtonGestures

    init(gestures: ButtonGestures?, shared: MouseGestureSettings) {
        self.shared = shared
        usesShared = gestures == nil
        set = gestures ?? ButtonGestures(copying: shared)
    }

    /// What the rows show.
    var settings: MouseGestureSettings {
        return usesShared ? shared : set.settings(over: shared)
    }

    /// What "Done" stores.
    var result: ButtonGestures? {
        return usesShared ? nil : set
    }
}

final class ButtonGesturesSheetViewController: NSViewController {

    static let paneWidth: CGFloat = 500

    enum Identifier {
        static let usesShared = NSUserInterfaceItemIdentifier("button-gestures-uses-shared")
        static let cancel = NSUserInterfaceItemIdentifier("button-gestures-cancel")
        static let done = NSUserInterfaceItemIdentifier("button-gestures-done")
    }

    typealias Slot = MouseGestureSettingsControls.Slot

    let draft: ButtonGesturesDraft
    /// "Done": the button's own set, or nil for the shared gestures.
    var onDone: ((ButtonGestures?) -> Void)?

    private(set) var controls: MouseGestureSettingsControls!
    private(set) var titleLabel: NSTextField!
    private(set) var sharedRow: PreferencesSwitchRow!
    private(set) var modeRow: PreferencesGroupRow!
    private(set) var followRow: PreferencesGroupRow!
    private(set) var directionRows: [PreferencesGroupRow] = []
    private(set) var doneButton: NSButton!
    private(set) var cancelButton: NSButton!

    private let buttonTitle: String
    private let applicationName: String?
    private let appHasOwnGestures: Bool
    private let showsLogiActions: Bool
    private let isInteractiveAvailable: () -> Bool
    private let followAvailability: () -> DockFollowAvailability

    /// - Parameters:
    ///   - title: the button as Buttons names it.
    ///   - shared: the gestures the button uses without its own: the Gestures pane's, or
    ///     those that run in the app whose own button it is.
    ///   - application: that app's name.
    ///   - appHasOwnGestures: `shared` are that app's own ("Use settings from Figma ›
    ///     Gestures"), not the pane's ("Use settings from Gestures").
    init(
        binding: ButtonBinding, title: String, shared: MouseGestureSettings, application: String? = nil,
        appHasOwnGestures: Bool = false,
        isInteractiveAvailable: @escaping () -> Bool = { DockSwipeSynthesizer.shared.isAvailable },
        followAvailability: @escaping () -> DockFollowAvailability = { .live }
    ) {
        draft = ButtonGesturesDraft(gestures: binding.gestures, shared: shared)
        buttonTitle = title
        applicationName = application
        self.appHasOwnGestures = appHasOwnGestures
        showsLogiActions = LogiCenter.shared.isLogiCode(binding.triggerEvent.code)
        self.isInteractiveAvailable = isInteractiveAvailable
        self.followAvailability = followAvailability
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("ButtonGesturesSheetViewController is built in code")
    }

    /// Shows the sheet on the pane's window.
    static func present(_ sheet: ButtonGesturesSheetViewController, on pane: NSViewController) {
        guard pane.view.window != nil else { return }
        pane.presentAsSheet(sheet)
    }

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    /// Where the shared gestures are set: "Gestures", or an app's own "Figma › Gestures".
    private var place: String {
        let gestures = text("gestures-tab-title")
        guard let applicationName, appHasOwnGestures else { return gestures }
        return String(format: text("gestures-own-place-app"), applicationName, gestures)
    }

    override func loadView() {
        let root = NSView()
        let content = PreferencesGroupedForm.installContentStack(in: root, paneWidth: Self.paneWidth)
        let width = PreferencesGroupedForm.boxWidth(paneWidth: Self.paneWidth)
        controls = MouseGestureSettingsControls(
            showLogiActions: showsLogiActions, edits: .button(draft),
            isInteractiveAvailable: isInteractiveAvailable, followAvailability: followAvailability
        )
        controls.onChange = { [weak self] in self?.show() }

        let title = NSTextField(wrappingLabelWithString: applicationName.map {
            String(format: text("gestures-own-title-app"), buttonTitle, $0)
        } ?? String(format: text("gestures-own-title"), buttonTitle))
        title.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        title.isSelectable = false
        titleLabel = title

        let shared = PreferencesSwitchRow(
            title: String(format: text("gestures-own-shared"), place), explanation: "",
            target: self, action: #selector(sharedToggled(_:))
        )
        shared.toggle.identifier = Identifier.usesShared
        shared.reservedExplanations = [sharedLine(on: true), sharedLine(on: false)]
        sharedRow = shared
        modeRow = MouseGestureRows.mode(controls.modeControl)
        followRow = MouseGestureRows.followActions(controls.followToggle, reserving: controls.followHints)
        directionRows = Slot.allCases.map { PreferencesGroupRow(title: text($0.labelKey), accessory: controls.actionPopUp(for: $0)) }

        let note = NSTextField(wrappingLabelWithString: String(format: text("gestures-own-note"), place))
        note.font = PreferencesGroupedForm.explanationFont
        note.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        note.isSelectable = false
        let cancel = PreferencesGroupedForm.makePushButton(title: text("gestures-own-cancel"), target: self, action: #selector(cancelClicked(_:)))
        cancel.identifier = Identifier.cancel
        cancel.keyEquivalent = "\u{1b}"
        cancelButton = cancel
        let done = PreferencesGroupedForm.makePushButton(title: text("gestures-own-done"), target: self, action: #selector(doneClicked(_:)))
        done.identifier = Identifier.done
        done.keyEquivalent = "\r"
        doneButton = done

        PreferencesGroupedForm.add([
            title,
            PreferencesGroupSection(width: width, rows: [shared]),
            PreferencesGroupSection(width: width, rows: [modeRow, followRow]),
            PreferencesGroupSection(title: text("gestures-directions-header"), width: width, rows: directionRows),
            note,
            PreferencesGroupFooter(trailing: [cancel, done]),
        ], to: content)
        view = root
        show()
        preferredContentSize = root.fittingSize
    }

    private func sharedLine(on: Bool) -> String {
        return on ? String(format: text("gestures-own-shared-on"), place) : text("gestures-own-shared-off")
    }

    /// Puts the draft into the rows; while the switch is on they are dimmed.
    private func show() {
        controls.sync()
        let own = !draft.usesShared
        let presentation = controls.modePresentation
        sharedRow.isOn = draft.usesShared
        sharedRow.explanation = sharedLine(on: draft.usesShared)
        modeRow.explanation = text(presentation.descriptionKey)
        MouseGestureRows.show(controls.followPresentation, in: followRow, toggle: controls.followToggle)
        modeRow.isEnabled = own
        followRow.isEnabled = own && controls.followPresentation.isEditable
        for slot in Slot.allCases {
            directionRows[slot.rawValue].isEnabled = own && (!slot.isHorizontal || presentation.areHorizontalActionsEditable)
        }
    }

    @objc func sharedToggled(_ sender: NSSwitch) {
        controls.endEditing()
        draft.usesShared = sender.state == .on
        show()
    }

    @objc func doneClicked(_ sender: Any?) {
        // (A name typed in a row's popover and not confirmed goes into the set.)
        controls.endEditing()
        onDone?(draft.result)
        close()
    }

    @objc func cancelClicked(_ sender: Any?) {
        controls.endEditing()
        close()
    }

    override func cancelOperation(_ sender: Any?) {
        cancelClicked(sender)
    }

    private func close() {
        presentingViewController?.dismiss(self)
    }
}
