//
//  ShortcutLabelEditor.swift
//  Scrollio
//
//  The fields of a recorded key combination: its keys (`ShortcutKeysField`: a press records
//  others, there), its name and its icon (`ShortcutLabel`), the icons always in sight under
//  them (`ShortcutIconChooserView`). One view for the popover of a button's or a gesture's
//  shortcut (`KeyPopover`) and for a place of the Shortcut Ring in Settings, where the row of
//  the place's color stands between the name and the icons (`accessoryRow`).
//
//  It has one size whatever it holds and while it records: then the name and the icons are
//  dimmed, since the recording takes every key, and what the recorder has to say (why a
//  press was refused) stands over the icons.
//
//  It only holds what is typed and chosen (`label`); whoever shows it stores it.
//

import Cocoa

/// A field with its word before it: "Name" and what is typed. The words of the rows under
/// each other end at the same place.
final class ShortcutFieldRow: NSView {

    static let spacing: CGFloat = 8

    let titleLabel: NSTextField
    let field: NSView

    init(title: String, field: NSView, titleWidth: CGFloat) {
        titleLabel = Self.makeTitle(title)
        self.field = field
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)
        addSubview(field)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.widthAnchor.constraint(equalToConstant: titleWidth),
            titleLabel.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: Self.spacing),
            field.trailingAnchor.constraint(equalTo: trailingAnchor),
            field.topAnchor.constraint(equalTo: topAnchor),
            field.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutFieldRow is built in code")
    }

    private static func makeTitle(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = PreferencesGroupedForm.explanationFont
        label.textColor = .secondaryLabelColor
        label.alignment = .right
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    /// The room the longest of these words needs.
    static func titleWidth(of keys: [String]) -> CGFloat {
        return keys.map { ceil(makeTitle(NSLocalizedString($0, comment: "")).fittingSize.width) }.max() ?? 40
    }
}

final class ShortcutLabelEditorView: NSView, NSTextFieldDelegate {

    enum Identifier {
        static let keys = NSUserInterfaceItemIdentifier("shortcut-label-keys")
        static let name = NSUserInterfaceItemIdentifier("shortcut-label-name")
        static let done = NSUserInterfaceItemIdentifier("shortcut-label-done")
    }

    /// In a popover.
    static let width: CGFloat = 272
    static let rowSpacing: CGFloat = 7
    static let rowTitleKeys = ["key-recorder-keys", "key-recorder-name"]

    let keysField = ShortcutKeysField()
    let nameField = NSTextField()
    let iconChooser = ShortcutIconChooserView()
    /// "Done", in a popover; nil where whoever shows the fields has one.
    private(set) var doneButton: NSButton?

    /// The name as the field held it after the last edit it kept: an edit that would make it
    /// too long is measured against it.
    private var keptName = ""

    /// A press on the keys: record others.
    var onChangeKeys: (() -> Void)?
    /// The keys field was pressed while it records: the recording ends.
    var onEndRecording: (() -> Void)?
    /// An icon was chosen, or none.
    var onIconChosen: (() -> Void)?
    /// The name was typed and the field left, or Return pressed.
    var onNameEnded: (() -> Void)?
    var onDone: (() -> Void)?
    /// Esc in the name or over the icons; nil: it goes on (a popover closes by itself).
    var onCancel: (() -> Void)? {
        didSet { iconChooser.onCancel = onCancel }
    }

    /// The icon as chosen now.
    var icon: ShortcutLabel.Icon? {
        return iconChooser.icon
    }

    /// What the name field and the icon hold, as it is stored; nil: neither.
    var label: ShortcutLabel? {
        return ShortcutLabel(name: nameField.stringValue, icon: icon)
    }

    /// Keys are being recorded into the field.
    var isRecording: Bool {
        return keysField.isRecording
    }

    /// - Parameters:
    ///   - width: how wide the fields are; nil: as wide as whoever holds them makes them.
    ///   - titleWidth: the room of the words before the fields.
    ///   - accessoryRow: a row between the name and the icons.
    ///   - gridHeight: how high the icons under the search are; nil: what is left.
    init(
        width: CGFloat? = ShortcutLabelEditorView.width,
        titleWidth: CGFloat = ShortcutFieldRow.titleWidth(of: ShortcutLabelEditorView.rowTitleKeys),
        accessoryRow: NSView? = nil, gridHeight: CGFloat? = ShortcutIconChooserLayout.popoverGridHeight,
        hasDoneButton: Bool = true
    ) {
        super.init(frame: NSRect(x: 0, y: 0, width: width ?? Self.width, height: 10))
        translatesAutoresizingMaskIntoConstraints = false
        build(width: width, titleWidth: titleWidth, accessoryRow: accessoryRow, gridHeight: gridHeight, hasDoneButton: hasDoneButton)
        show(nil)
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutLabelEditorView is built in code")
    }

    private static func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    // MARK: Filling

    /// Shows `label` (nil: an empty name, no icon). What is typed at the moment stays, and
    /// so do the icons when the icon is the one they show.
    func show(_ label: ShortcutLabel?) {
        if nameField.currentEditor() == nil {
            nameField.stringValue = label?.name ?? ""
            keptName = nameField.stringValue
        }
        if label?.icon != icon {
            iconChooser.show(label?.icon)
        }
    }

    /// The same from the start: another shortcut stands in the fields.
    func reset(keys: String, label: ShortcutLabel?) {
        endRecording(keys: keys)
        nameField.abortEditing()
        nameField.stringValue = label?.name ?? ""
        keptName = nameField.stringValue
        iconChooser.show(label?.icon)
    }

    /// `icon` (nil: none) is the icon now.
    func choose(_ newIcon: ShortcutLabel.Icon?) {
        iconChooser.show(newIcon.flatMap(ShortcutLabel.cleaned))
    }

    /// The symbol `name` is the icon.
    func chooseSymbol(_ name: String) {
        choose(.symbol(name))
    }

    // MARK: Recording

    /// The keys field asks for keys; the rest is dimmed.
    func beginRecording() {
        window?.makeFirstResponder(nil)
        keysField.content = .recording(held: "")
        nameField.isEnabled = false
        iconChooser.isEnabled = false
        iconChooser.say(nil)
    }

    /// `keys` stand in the field (nil: what stands there stays), and the name and the icons
    /// can be used, as soon as there are keys they can belong to.
    func endRecording(keys: String?) {
        if let keys {
            keysField.content = .keys(keys)
        }
        nameField.isEnabled = true
        iconChooser.isEnabled = true
        iconChooser.say(nil)
    }

    /// What the recorder has to say, over the icons; nil: nothing.
    func say(_ text: String?) {
        iconChooser.say(text)
    }

    /// The name field takes the keyboard. (While keys were recorded nothing in the window
    /// could take it, so a popover's window may not be the key window yet.)
    func focusName() {
        guard let window else { return }
        window.makeFirstResponder(nameField)
        if !window.isKeyWindow, window.canBecomeKey {
            window.makeKey()
        }
    }

    // MARK: Actions

    @objc private func done(_ sender: Any?) {
        onDone?()
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field === nameField else { return }
        let editor = field.currentEditor() as? NSTextView
        // (A composition under way is measured once it is committed.)
        if editor?.hasMarkedText() == true { return }
        // Never longer than a name is stored, in characters and in what they are made of.
        // What was typed or pasted is what gives way, not the end of the name.
        let text = field.stringValue
        if ShortcutLabel.cut(text).unicodeScalars.count != text.unicodeScalars.count {
            let (kept, caret) = Self.fitted(text, after: keptName)
            field.stringValue = kept
            editor?.selectedRange = NSRange(location: caret, length: 0)
        }
        keptName = field.stringValue
    }

    /// `text`, an edit of `before` that makes the name too long, made to fit by keeping
    /// only as much of what the edit put in as there is room for (none: the name stays as
    /// it was); and where the caret goes, in UTF-16 units: after what was kept of it.
    static func fitted(_ text: String, after before: String) -> (text: String, caret: Int) {
        let new = Array(text), old = Array(before)
        var head = 0
        while head < min(new.count, old.count), new[head] == old[head] {
            head += 1
        }
        var tail = 0
        while tail < min(new.count, old.count) - head, new[new.count - 1 - tail] == old[old.count - 1 - tail] {
            tail += 1
        }
        let prefix = String(new[..<head]), suffix = String(new[(new.count - tail)...])
        // (What was put in, each character as long as a name keeps it.)
        let inserted = Array(ShortcutLabel.cut(String(new[head..<(new.count - tail)])))
        for count in stride(from: inserted.count, through: 0, by: -1) {
            let candidate = prefix + String(inserted[..<count]) + suffix
            if ShortcutLabel.cut(candidate) == candidate {
                return (candidate, (prefix + String(inserted[..<count])).utf16.count)
            }
        }
        let cut = ShortcutLabel.cut(text)
        return (cut, cut.utf16.count)
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard notification.object as? NSTextField === nameField else { return }
        onNameEnded?()
    }

    /// Return in the name field is "Done"; Esc is `onCancel`.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === nameField else { return false }
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            done(control)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            guard let onCancel else { return false }
            onCancel()
            return true
        default:
            return false
        }
    }

    // MARK: Building

    private func build(width: CGFloat?, titleWidth: CGFloat, accessoryRow: NSView?, gridHeight: CGFloat?, hasDoneButton: Bool) {
        let text = Self.text

        keysField.identifier = Identifier.keys
        keysField.onPress = { [weak self] in self?.onChangeKeys?() }
        keysField.onEndRecording = { [weak self] in self?.onEndRecording?() }

        nameField.placeholderString = text("key-recorder-name-placeholder")
        nameField.delegate = self
        nameField.identifier = Identifier.name
        nameField.lineBreakMode = .byTruncatingTail
        nameField.cell?.usesSingleLineMode = true
        nameField.setAccessibilityLabel(text("key-recorder-name"))
        nameField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        iconChooser.onChoose = { [weak self] _ in self?.onIconChosen?() }

        var rows: [NSView] = [
            ShortcutFieldRow(title: text("key-recorder-keys"), field: keysField, titleWidth: titleWidth),
            ShortcutFieldRow(title: text("key-recorder-name"), field: nameField, titleWidth: titleWidth),
        ]
        if let accessoryRow { rows.append(accessoryRow) }
        rows.append(iconChooser)
        var constraints: [NSLayoutConstraint] = []
        var above = topAnchor
        for (index, row) in rows.enumerated() {
            addSubview(row)
            constraints += [
                row.topAnchor.constraint(equalTo: above, constant: index == 0 ? 0 : Self.rowSpacing),
                row.leadingAnchor.constraint(equalTo: leadingAnchor),
                row.trailingAnchor.constraint(equalTo: trailingAnchor),
            ]
            above = row.bottomAnchor
        }
        if let width { constraints.append(widthAnchor.constraint(equalToConstant: width)) }
        if let gridHeight {
            constraints.append(iconChooser.heightAnchor.constraint(
                equalToConstant: ShortcutIconChooserLayout.searchHeight + gridHeight
            ))
        }
        if hasDoneButton {
            let done = NSButton(title: text("key-recorder-done"), target: self, action: #selector(done(_:)))
            done.bezelStyle = .push
            done.keyEquivalent = "\r"
            done.identifier = Identifier.done
            done.translatesAutoresizingMaskIntoConstraints = false
            addSubview(done)
            constraints += [
                done.topAnchor.constraint(equalTo: above, constant: 10),
                done.trailingAnchor.constraint(equalTo: trailingAnchor),
                done.bottomAnchor.constraint(equalTo: bottomAnchor),
            ]
            doneButton = done
        } else {
            constraints.append(above.constraint(equalTo: bottomAnchor))
        }
        NSLayoutConstraint.activate(constraints)
        // Tab: the name, the search, "Your Picture…", the icons, "Done".
        nameField.nextKeyView = iconChooser.searchField
        iconChooser.grid.nextKeyView = doneButton ?? keysField
        doneButton?.nextKeyView = keysField
        keysField.nextKeyView = nameField
    }
}
