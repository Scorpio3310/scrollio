//
//  OtherLogitechAppsLine.swift
//  Scrollio
//
//  The line under the mouse's card of the Mouse and the Buttons pane while one of
//  Logitech's own apps runs (Logi Options+, Logitech Options, G HUB: their app or their
//  agent) and a Logitech mouse is connected: "Logi Options+ keeps running after you quit it,
//  so a Logitech mouse may not work as set. Turn it off in System Settings › General ›
//  Login Items & Extensions, then restart your Mac."
//  With an orange sign before it, as a row's problem has (`ButtonBindingRow.noteText`).
//  "Connected" is what macOS lists (`MiceCenter.hasLogitechMouse`), not only what answered
//  over HID++: the card names a mouse once some twenty questions are answered, and never a
//  wired one, and until then the line was missing just when a button did nothing. A
//  receiver that surely serves only a keyboard, say, is no mouse. "After
//  you quit it": quitting the app leaves its agent running, and macOS starts it again when
//  it is ended by force.
//  The key recorder says it too, after a silence (`recorderHint`), wherever it opens.
//  The same line says first of all that Input Monitoring is off for Scrollio
//  (`InputMonitoringAccess`), with or without a mouse: then none is recognized.
//  Scrollio never quits or changes that app; the line only says it. Which apps run comes
//  from LogiCenter (`otherLogitechAppNames()`, `otherAppsChanged`); nothing is stored.
//
//  `OtherLogitechApps` is the pure part (when the line shows, its sentence);
//  `OtherLogitechAppsLine` the view both panes put under their card. The view is hidden
//  while it has nothing to say, so the stack leaves it out; each pane keeps the gap above
//  it a note's (`PreferencesGroupedForm.noteSpacing`).
//

import Cocoa

enum OtherLogitechApps {

    /// What the line names: the apps that run, while a Logitech mouse is connected (without
    /// one they take nothing Scrollio sets); nothing otherwise.
    /// - Parameter logitechMouseConnected: one the card names, or one macOS lists.
    static func shownNames(running: [String], logitechMouseConnected: Bool) -> [String] {
        return logitechMouseConnected ? running : []
    }

    /// "Logi Options+ is running. …", "Logi Options+ and Logitech G HUB are running. …";
    /// nil for no app.
    static func sentence(names: [String], locale: Locale = InterfaceList.locale) -> String? {
        guard let first = names.first else { return nil }
        if names.count == 1 {
            return String(format: NSLocalizedString("logi-other-app-running", comment: ""), first)
        }
        return String(format: NSLocalizedString("logi-other-apps-running", comment: ""), InterfaceList.joined(names, locale: locale))
    }

    /// The recorder's small line when no press arrives while such an app runs: "Nothing
    /// happens? Logi Options+ may be taking this button in the background."; nil for no app.
    static func recorderHint(names: [String], locale: Locale = InterfaceList.locale) -> String? {
        guard !names.isEmpty else { return nil }
        return String(format: NSLocalizedString("logi-other-app-takes-button", comment: ""), InterfaceList.joined(names, locale: locale))
    }

    /// `shownNames` as it is now, for the recorder. Main thread.
    static func shownNamesNow() -> [String] {
        let running = LogiCenter.shared.otherLogitechAppNames()
        guard !running.isEmpty else { return [] }
        return shownNames(
            running: running,
            logitechMouseConnected: MiceCenter.shared.hasLogitechMouse || MousePaneModel.shownMouse() != nil
        )
    }
}

/// The line itself. See the file's header.
final class OtherLogitechAppsLine: NSView {

    static let identifier = NSUserInterfaceItemIdentifier("otherLogitechAppsLine")
    static let symbolName = "exclamationmark.triangle.fill"

    let label: NSTextField
    /// What the line says; nil while it is hidden.
    private(set) var sentence: String?

    /// - Parameter width: the width of the pane's boxes; the text wraps inside it at the
    ///   rows' inset, as a muted note under a box does.
    init(width: CGFloat) {
        label = NSTextField(wrappingLabelWithString: "")
        super.init(frame: .zero)
        identifier = Self.identifier
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        label.font = PreferencesGroupedForm.explanationFont
        label.isSelectable = false
        label.translatesAutoresizingMaskIntoConstraints = false
        let inset = PreferencesGroupedForm.rowHorizontalInset
        label.preferredMaxLayoutWidth = max(0, width - 2 * inset)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -inset),
            label.topAnchor.constraint(equalTo: topAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        // VoiceOver reads the sentence; the sign is decoration.
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) {
        fatalError("OtherLogitechAppsLine is built in code")
    }

    /// Shows the line for the apps `names` (none: hidden); while Input Monitoring is off,
    /// that instead.
    /// - Returns: whether what the line shows changed (the pane then fits its height).
    @discardableResult
    func show(names: [String], inputMonitoringIsOff: Bool = false) -> Bool {
        let sentence = inputMonitoringIsOff ? InputMonitoringAccess.sentence : OtherLogitechApps.sentence(names: names)
        guard sentence != self.sentence else { return false }
        self.sentence = sentence
        isHidden = sentence == nil
        applyText()
        return true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyText()
    }

    private func applyText() {
        guard let sentence else {
            label.stringValue = ""
            label.setAccessibilityLabel(nil)
            return
        }
        label.attributedStringValue = ButtonBindingRow.noteText(
            sentence,
            symbol: Self.symbolName,
            symbolColor: ButtonBindingRow.symbolColor(for: .problem),
            textColor: PreferencesGroupedForm.explanationColor(enabled: true),
            font: label.font
        )
        label.setAccessibilityLabel(sentence)
    }
}
