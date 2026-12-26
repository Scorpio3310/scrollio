//
//  OtherLogitechAppsLine.swift
//  Scrollio
//
//  The line under the mouse's card of the Mouse and the Buttons pane while one of
//  Logitech's own apps runs (Logi Options+, Logitech Options, G HUB: their app or their
//  agent) and a Logitech mouse is connected: "Logi Options+ is running. It takes over the
//  same buttons and settings, so they may not work as set here. Quit it, or leave the
//  mouse to macOS under Mouse › Mice."
//  With an orange sign before it, as a row's problem has (`ButtonBindingRow.noteText`).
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
