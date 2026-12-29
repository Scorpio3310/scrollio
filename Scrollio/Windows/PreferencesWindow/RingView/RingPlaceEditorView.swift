//
//  RingPlaceEditorView.swift
//  Scrollio
//  The fields of one place of the Shortcut Ring, beside the ring in the same card: its name
//  ("Top right") with "Done", Action (the pull-down a row of Buttons has), and then only
//  what the action needs: the keys, their name and the icons of a key combination
//  (`ShortcutLabelEditorView`, always in sight), what an app or a file is ("Choose…"), the
//  address, the shortcut that runs; and the place's color. A place that holds nothing says
//  so. It is as large as its room whatever it shows. It stores nothing: the pane does.
//

import Cocoa

final class RingPlaceEditorView: NSView, NSTextFieldDelegate {

    enum Identifier {
        static let action = NSUserInterfaceItemIdentifier("ring-editor-action")
        static let done = NSUserInterfaceItemIdentifier("ring-editor-done")
        static let opens = NSUserInterfaceItemIdentifier("ring-editor-opens")
        static let address = NSUserInterfaceItemIdentifier("ring-editor-address")
        static let runs = NSUserInterfaceItemIdentifier("ring-editor-runs")
        static let color = NSUserInterfaceItemIdentifier("ring-editor-color")
    }

    /// Which fields stand under Action.
    enum Fields: Equatable {
        /// The place holds nothing: a line that says so.
        case empty
        /// A listed action: only the color.
        case listed
        case keys
        case file
        case address
        case shortcut
    }

    static let inset: CGFloat = 12
    static let rowSpacing = ShortcutLabelEditorView.rowSpacing
    private static let rowTitleKeys = [
        "ring-editor-action", "key-recorder-keys", "key-recorder-name", "ring-editor-opens", "ring-editor-address",
        "ring-editor-runs", "ring-color",
    ]

    let titleLabel = NSTextField(labelWithString: "")
    let doneButton: NSButton
    let pullDown: ButtonActionPullDown
    /// The keys, the name, the color and the icons of a key combination.
    let labelEditor: ShortcutLabelEditorView
    let opensField = ShortcutKeysField(titleKey: "ring-editor-opens", changeKey: "ring-editor-choose")
    let runsField = ShortcutKeysField(titleKey: "ring-editor-runs", changeKey: "ring-editor-choose")
    let addressField = NSTextField()
    /// Why what is typed is no address.
    let addressNote = NSTextField(wrappingLabelWithString: "")
    /// The place's color, among the keys' fields and under every other kind's.
    let keysColorRow: ShortcutRingColorRow
    let plainColorRow: ShortcutRingColorRow
    let emptyNote: NSTextField
    /// Everything but a key combination's fields.
    private let plainRows = NSStackView()
    private let opensRow: ShortcutFieldRow
    private let addressRow: ShortcutFieldRow
    private let runsRow: ShortcutFieldRow
    private let colorRow: ShortcutFieldRow

    private(set) var fields = Fields.empty

    var onDone: (() -> Void)?
    /// An address to open was typed, and confirmed (Return, "Done") or whole when it was left.
    var onAddress: ((URL) -> Void)?
    /// A color, or none, was chosen for the place.
    var onColor: ((ShortcutRingColor?) -> Void)?
    /// "Other Color…".
    var onOtherColor: ((ShortcutRingColor?) -> Void)?

    /// - Parameter width: the room beside the ring.
    init(width: CGFloat) {
        let text = { (key: String) in NSLocalizedString(key, comment: "") }
        let titleWidth = min(ShortcutFieldRow.titleWidth(of: Self.rowTitleKeys), 84)
        let fieldWidth = width - 2 * Self.inset - titleWidth - ShortcutFieldRow.spacing
        pullDown = ButtonActionPullDown(binding: ShortcutRingPlace.empty.asBinding(), use: .ringPlace, width: fieldWidth)
        let dots = ShortcutRingColor.offered.count + 2
        let side = ShortcutRingColorRow.side(fitting: fieldWidth, count: dots, gap: 4, side: 15)
        keysColorRow = ShortcutRingColorRow(offersEach: false, side: side, gap: 4)
        plainColorRow = ShortcutRingColorRow(offersEach: false, side: side, gap: 4)
        labelEditor = ShortcutLabelEditorView(
            width: nil, titleWidth: titleWidth,
            accessoryRow: ShortcutFieldRow(title: text("ring-color"), field: keysColorRow, titleWidth: titleWidth),
            gridHeight: nil, hasDoneButton: false
        )
        opensRow = ShortcutFieldRow(title: text("ring-editor-opens"), field: opensField, titleWidth: titleWidth)
        runsRow = ShortcutFieldRow(title: text("ring-editor-runs"), field: runsField, titleWidth: titleWidth)
        addressRow = ShortcutFieldRow(title: text("ring-editor-address"), field: addressField, titleWidth: titleWidth)
        colorRow = ShortcutFieldRow(title: text("ring-color"), field: plainColorRow, titleWidth: titleWidth)
        emptyNote = NSTextField(wrappingLabelWithString: text("ring-editor-empty"))
        doneButton = NSButton(title: text("key-recorder-done"), target: nil, action: nil)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        build(text: text, titleWidth: titleWidth)
        show(.empty)
    }

    required init?(coder: NSCoder) {
        fatalError("RingPlaceEditorView is built in code")
    }

    override var isFlipped: Bool { return true }

    // MARK: Filling

    func show(_ fields: Fields) {
        self.fields = fields
        labelEditor.isHidden = fields != .keys
        plainRows.isHidden = fields == .keys
        opensRow.isHidden = fields != .file
        runsRow.isHidden = fields != .shortcut
        addressRow.isHidden = fields != .address
        if fields != .address { forgetAddress() }
        colorRow.isHidden = fields == .empty
        emptyNote.isHidden = fields != .empty
    }

    var color: ShortcutRingColor? {
        didSet {
            let paint = color.map { ShortcutRingPaint.one($0) } ?? .none
            keysColorRow.paint = paint
            plainColorRow.paint = paint
        }
    }

    private func sayAddress(_ problem: String?) {
        addressNote.stringValue = problem ?? ""
        addressNote.isHidden = problem == nil
    }

    // MARK: The address

    /// Something was typed that is not stored yet.
    private(set) var hasTypedAddress = false

    /// The field shows `text`, unless something typed waits in it. `afresh`: whatever is typed
    /// goes (another place was opened, or an address is asked for anew).
    func showAddress(_ text: String, afresh: Bool) {
        if afresh { forgetAddress() }
        guard !hasTypedAddress, addressField.stringValue != text else { return }
        addressField.stringValue = text
    }

    /// What is typed is not stored (Esc; half an address when the fields close).
    func forgetAddress() {
        hasTypedAddress = false
        addressField.abortEditing()
        sayAddress(nil)
    }

    func controlTextDidChange(_ notification: Notification) {
        guard notification.object as? NSTextField === addressField else { return }
        hasTypedAddress = true
        // (Said once the field is left: a half typed address is none yet.)
        sayAddress(nil)
    }

    /// The field was left (a click elsewhere, Tab): a whole address goes to the place, as a
    /// name does; half of one waits in the field, and what can be none is said.
    func controlTextDidEndEditing(_ notification: Notification) {
        guard notification.object as? NSTextField === addressField, hasTypedAddress else { return }
        if !storeWholeAddress() { sayWhatIsWrong() }
    }

    /// What is typed goes to the place when it is a whole address (`OpenTargetPayload.complete`).
    /// False: nothing was stored.
    @discardableResult
    func storeWholeAddress() -> Bool {
        guard fields == .address, hasTypedAddress,
              let url = OpenTargetPayload.complete(typedAddress: addressField.stringValue) else { return false }
        hasTypedAddress = false
        sayAddress(nil)
        onAddress?(url)
        return true
    }

    private var typedAddress: OpenTargetPayload.TypedAddress {
        return OpenTargetPayload.reading(typedAddress: addressField.stringValue)
    }

    private func sayWhatIsWrong() {
        let line = WebAddressPopover.line(for: typedAddress)
        sayAddress(line.isProblem ? line.text : nil)
    }

    /// Return in the address field, or "Done": a typed address goes to the place and the
    /// fields close. What is none stays in its field and is said; an empty field changes
    /// nothing.
    func confirm() {
        if fields == .address, hasTypedAddress {
            switch typedAddress {
            case .address(let url):
                hasTypedAddress = false
                sayAddress(nil)
                onAddress?(url)
            case .empty:
                break
            case .file, .invalid:
                return sayWhatIsWrong()
            }
        }
        onDone?()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === addressField else { return false }
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            confirm()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            forgetAddress()
            onDone?()
            return true
        default:
            return false
        }
    }

    // MARK: Building

    @objc private func donePressed(_ sender: Any?) {
        confirm()
    }

    private func build(text: (String) -> String, titleWidth: CGFloat) {
        titleLabel.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        doneButton.bezelStyle = .push
        doneButton.controlSize = .small
        doneButton.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        doneButton.target = self
        doneButton.action = #selector(donePressed(_:))
        doneButton.identifier = Identifier.done
        pullDown.identifier = Identifier.action
        opensField.identifier = Identifier.opens
        runsField.identifier = Identifier.runs
        keysColorRow.identifier = Identifier.color
        plainColorRow.identifier = Identifier.color
        for row in [keysColorRow, plainColorRow] {
            row.onChoose = { [weak self] paint in
                if case .one(let color) = paint { self?.onColor?(color) } else { self?.onColor?(nil) }
            }
            row.onOther = { [weak self] in self?.onOtherColor?($0) }
        }

        addressField.placeholderString = "example.com"
        addressField.delegate = self
        addressField.identifier = Identifier.address
        addressField.cell?.usesSingleLineMode = true
        addressField.lineBreakMode = .byTruncatingTail
        addressField.setAccessibilityLabel(text("ring-editor-address"))
        addressField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for note in [addressNote, emptyNote] {
            note.font = PreferencesGroupedForm.explanationFont
            note.textColor = .secondaryLabelColor
            note.isSelectable = false
        }
        addressNote.isHidden = true

        plainRows.orientation = .vertical
        plainRows.alignment = .leading
        plainRows.spacing = Self.rowSpacing
        plainRows.detachesHiddenViews = true
        plainRows.setViews([opensRow, runsRow, addressRow, addressNote, colorRow, emptyNote], in: .top)

        let actionRow = ShortcutFieldRow(title: text("ring-editor-action"), field: pullDown, titleWidth: titleWidth)
        for view in [titleLabel, doneButton, actionRow, labelEditor, plainRows] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let inset = Self.inset
        var constraints = [
            doneButton.topAnchor.constraint(equalTo: topAnchor, constant: inset - 2),
            doneButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            titleLabel.centerYAnchor.constraint(equalTo: doneButton.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: doneButton.leadingAnchor, constant: -8),
            actionRow.topAnchor.constraint(equalTo: doneButton.bottomAnchor, constant: Self.rowSpacing),
            actionRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            actionRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            labelEditor.topAnchor.constraint(equalTo: actionRow.bottomAnchor, constant: Self.rowSpacing),
            labelEditor.leadingAnchor.constraint(equalTo: actionRow.leadingAnchor),
            labelEditor.trailingAnchor.constraint(equalTo: actionRow.trailingAnchor),
            labelEditor.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            plainRows.topAnchor.constraint(equalTo: actionRow.bottomAnchor, constant: Self.rowSpacing),
            plainRows.leadingAnchor.constraint(equalTo: actionRow.leadingAnchor),
            plainRows.trailingAnchor.constraint(equalTo: actionRow.trailingAnchor),
            plainRows.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -inset),
            addressNote.widthAnchor.constraint(lessThanOrEqualTo: plainRows.widthAnchor),
            emptyNote.widthAnchor.constraint(lessThanOrEqualTo: plainRows.widthAnchor),
        ]
        constraints += [opensRow, runsRow, addressRow, colorRow].map { $0.widthAnchor.constraint(equalTo: plainRows.widthAnchor) }
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate(constraints)

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        pullDown.setAccessibilityLabel(text("ring-editor-action"))
    }
}
