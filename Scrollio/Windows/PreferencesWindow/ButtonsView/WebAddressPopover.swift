//
//  WebAddressPopover.swift
//  Scrollio
//  "Open Web Address…": a popover with a title, the field for the address, a line under it
//  and Cancel (Esc) / Done (Return). The line says what a press will open ("Opens
//  https://example.com"), or why the text is no address; Done is there only for an
//  address that can be opened (`OpenTargetPayload.reading(typedAddress:)`: "example.com" is
//  a web page, "mailto:" and other apps' addresses are taken as they are, a file's address
//  is not). A click outside it closes it as Cancel does.
//

import Cocoa

final class WebAddressPopover: NSObject, NSTextFieldDelegate, NSPopoverDelegate {

    /// Done: the address to open.
    var onCommit: ((URL) -> Void)?
    /// Cancel, Esc, a click outside, or `hide`.
    var onCancel: (() -> Void)?

    private var popover: NSPopover?
    /// Done or Cancel was chosen: closing says nothing more.
    private var isEnded = false

    /// The content, once made (`makeContent`).
    private(set) var content: NSView?
    private(set) weak var titleLabel: NSTextField?
    private(set) weak var field: NSTextField?
    private(set) weak var line: NSTextField?
    private(set) weak var doneButton: NSButton?

    /// What the field holds now.
    private(set) var reading: OpenTargetPayload.TypedAddress = .empty

    private static let contentWidth: CGFloat = 320
    private static let padding: CGFloat = 16
    private static let lineFont = NSFont.systemFont(ofSize: 11)
    /// The height of two lines of the line under the field, as the label draws them.
    private static let twoLinesHeight: CGFloat = {
        let sample = NSTextField(wrappingLabelWithString: "X\nX")
        sample.font = lineFont
        return ceil(sample.cell?.cellSize.height ?? 28)
    }()

    // MARK: Show

    /// Shows the popover at `anchor` with `existing` (the address the row opens now) in
    /// the field, the keyboard in the field.
    func show(at anchor: NSView, existing: String?) {
        hide()
        isEnded = false
        let controller = NSViewController()
        controller.view = makeContent(existing: existing)
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = controller
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        self.popover = popover
        DispatchQueue.main.async { [weak self] in
            guard let field = self?.field, let window = field.window else { return }
            window.makeFirstResponder(field)
        }
    }

    /// Closes it, as Cancel.
    func hide() {
        popover?.close()
        popover = nil
    }

    func popoverDidClose(_ notification: Notification) {
        popover = nil
        guard !isEnded else { return }
        isEnded = true
        withExtendedLifetime(self) { onCancel?() }
    }

    // MARK: The content

    /// The title, the field with `existing`, the line and the two buttons.
    @discardableResult
    func makeContent(existing: String?) -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: Self.text("open-target-address-title"))
        title.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        title.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(title)
        titleLabel = title

        let field = NSTextField()
        field.translatesAutoresizingMaskIntoConstraints = false
        field.bezelStyle = .roundedBezel
        field.placeholderString = Self.text("open-target-address-placeholder")
        field.stringValue = existing ?? ""
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = self
        field.setAccessibilityLabel(Self.text("open-target-address-title"))
        container.addSubview(field)
        self.field = field

        let line = NSTextField(wrappingLabelWithString: "")
        line.translatesAutoresizingMaskIntoConstraints = false
        line.font = Self.lineFont
        line.maximumNumberOfLines = 2
        line.cell?.truncatesLastVisibleLine = true
        line.preferredMaxLayoutWidth = Self.contentWidth
        container.addSubview(line)
        self.line = line

        let cancel = NSButton(title: Self.text("open-target-cancel"), target: self, action: #selector(cancelChosen))
        cancel.translatesAutoresizingMaskIntoConstraints = false
        cancel.bezelStyle = .rounded
        cancel.keyEquivalent = "\u{1b}"
        container.addSubview(cancel)

        let done = NSButton(title: Self.text("open-target-done"), target: self, action: #selector(doneChosen))
        done.translatesAutoresizingMaskIntoConstraints = false
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"
        container.addSubview(done)
        doneButton = done

        // Two lines of room under the field, whatever it says: the popover keeps its size.
        let lineHeight = Self.twoLinesHeight
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: Self.contentWidth + Self.padding * 2),

            title.topAnchor.constraint(equalTo: container.topAnchor, constant: Self.padding),
            title.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.padding),
            title.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -Self.padding),

            field.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10),
            field.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.padding),
            field.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Self.padding),

            line.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 6),
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.padding),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Self.padding),
            line.heightAnchor.constraint(equalToConstant: lineHeight),

            done.topAnchor.constraint(equalTo: line.bottomAnchor, constant: 12),
            done.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Self.padding),
            done.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Self.padding),

            cancel.topAnchor.constraint(equalTo: done.topAnchor),
            cancel.trailingAnchor.constraint(equalTo: done.leadingAnchor, constant: -8),
        ])
        content = container
        textDidChange(to: field.stringValue)
        return container
    }

    func controlTextDidChange(_ notification: Notification) {
        textDidChange(to: field?.stringValue ?? "")
    }

    /// Reads `text` (what the field holds): the line and Done follow it.
    func textDidChange(to text: String) {
        reading = OpenTargetPayload.reading(typedAddress: text)
        let said = Self.line(for: reading)
        line?.stringValue = said.text
        line?.textColor = said.isProblem ? .systemOrange : .secondaryLabelColor
        line?.lineBreakMode = said.breaksAnywhere ? .byCharWrapping : .byWordWrapping
        line?.toolTip = said.breaksAnywhere ? said.text : nil
        if case .address = reading {
            doneButton?.isEnabled = true
        } else {
            doneButton?.isEnabled = false
        }
    }

    /// What the line under the field says for what it holds: how to write an address, what
    /// will open, or why it is none. Pure.
    static func line(for reading: OpenTargetPayload.TypedAddress) -> (text: String, isProblem: Bool, breaksAnywhere: Bool) {
        switch reading {
        case .empty:
            return (text("open-target-address-hint"), false, false)
        case .address(let url):
            return (String(format: text("open-target-address-opens"), url.absoluteString), false, true)
        case .file:
            return (text("open-target-address-file"), true, false)
        case .invalid:
            return (text("open-target-address-invalid"), true, false)
        }
    }

    // MARK: Done and Cancel

    /// Done. (The owner may let go of the popover when it hears of it: it closes first,
    /// and stays alive until the call has returned.)
    @objc func doneChosen() {
        guard case .address(let url) = reading else { return }
        withExtendedLifetime(self) {
            isEnded = true
            hide()
            onCommit?(url)
        }
    }

    @objc func cancelChosen() {
        withExtendedLifetime(self) {
            isEnded = true
            hide()
            onCancel?()
        }
    }

    private static func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }
}
