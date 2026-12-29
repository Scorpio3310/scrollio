//
//  ShortcutKeysField.swift
//  Scrollio
//
//  The field with the keys of a recorded shortcut ("⇧⌘H   Change"): a press records other
//  keys, in the field itself. While it records it says "Press a shortcut" and shows the keys
//  that are held, and what was caught for a moment: green when it is taken, orange when it
//  is not. The recorder (`KeyRecorder`) draws into a key slot (`KeyPreview`); here that slot
//  is `ShortcutKeysSlot`, which shows nothing itself and tells the field.
//

import Cocoa

/// The key slot of a recording that shows in a field.
final class ShortcutKeysSlot: KeyPreview {

    var onUpdate: (([String], Status) -> Void)?
    var onRefusal: (() -> Void)?

    override func update(from components: [String], status: Status = .normal) {
        onUpdate?(components, status)
    }

    override func shakeWarning() {
        onRefusal?()
    }
}

/// (Beside the ring in Settings it also shows what a place opens or runs, with "Choose…".)
final class ShortcutKeysField: NSView {

    enum Content: Equatable {
        /// The keys as they are written ("⇧⌘H"); empty: none are recorded.
        case keys(String)
        /// Keys are being recorded; `held` are the modifiers that are down.
        case recording(held: String)
        /// What a recording caught, for the moment of its feedback.
        case caught(String, isRefused: Bool)
    }

    static let height: CGFloat = 24

    /// A press on the field at rest: other keys.
    var onPress: (() -> Void)?
    /// A press while it records: none after all.
    var onEndRecording: (() -> Void)?

    var content = Content.keys("") {
        didSet {
            guard content != oldValue else { return }
            if !isRecording {
                recordingEnded = ProcessInfo.processInfo.systemUptime
            }
            show()
        }
    }
    /// When the field came to rest again, on the clock of events; the start: never.
    private var recordingEnded: TimeInterval = 0

    var isRecording: Bool {
        if case .keys = content { return false }
        return true
    }

    /// What the recorder writes to.
    let slot = ShortcutKeysSlot()
    let keysLabel = NSTextField(labelWithString: "")
    /// "(unavailable)" behind the name of an app or file that is gone: never cut.
    let markLabel = NSTextField(labelWithString: "")
    let hintLabel = NSTextField(labelWithString: "")

    /// What stands at the end of the field at rest: "Change", or "Choose…".
    private let changeTitle: String

    /// - Parameters:
    ///   - titleKey: what VoiceOver calls the field.
    ///   - changeKey: the catalog key of what a press does.
    init(titleKey: String = "key-recorder-keys", changeKey: String = "key-recorder-keys-change") {
        changeTitle = NSLocalizedString(changeKey, comment: "")
        super.init(frame: NSRect(x: 0, y: 0, width: 190, height: Self.height))
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        keysLabel.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        keysLabel.lineBreakMode = .byTruncatingTail
        keysLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        hintLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        hintLabel.setContentHuggingPriority(.required, for: .horizontal)
        slot.isHidden = true
        markLabel.font = keysLabel.font
        markLabel.setContentHuggingPriority(.required, for: .horizontal)
        for view in [keysLabel, markLabel, hintLabel, slot] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            keysLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            keysLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            markLabel.leadingAnchor.constraint(equalTo: keysLabel.trailingAnchor),
            markLabel.firstBaselineAnchor.constraint(equalTo: keysLabel.firstBaselineAnchor),
            hintLabel.leadingAnchor.constraint(greaterThanOrEqualTo: markLabel.trailingAnchor, constant: 6),
            hintLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            hintLabel.firstBaselineAnchor.constraint(equalTo: keysLabel.firstBaselineAnchor),
            slot.topAnchor.constraint(equalTo: topAnchor),
            slot.leadingAnchor.constraint(equalTo: leadingAnchor),
        ])
        slot.onUpdate = { [weak self] components, status in self?.recorderShows(components, status) }
        slot.onRefusal = { [weak self] in self?.shake() }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(NSLocalizedString(titleKey, comment: ""))
        show()
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutKeysField is built in code")
    }

    /// Shows what a place opens or runs, by its name; all of it is the tool tip.
    func show(_ name: String) {
        let parts = OpenTargetMark.parts(of: name)
        content = .keys(parts.name)
        markLabel.stringValue = parts.mark
        toolTip = name.isEmpty ? nil : name
        setAccessibilityValue(name.isEmpty ? keysLabel.stringValue : name)
    }

    private func recorderShows(_ components: [String], _ status: KeyPreview.Status) {
        // ("⇧ ⌘" is one piece of the key slot: written as in the menus, without the space. The
        // name of a key keeps its own, "Page Down".)
        let text = components.filter { $0 != KeyPreview.WAITING_WORDING }.map { piece in
            piece.contains { "⇧⌃⌥⌘".contains($0) } ? piece.replacingOccurrences(of: " ", with: "") : piece
        }.joined()
        switch status {
        case .recording: content = .recording(held: text)
        case .recorded: content = .caught(text, isRefused: false)
        case .duplicate: content = .caught(text, isRefused: true)
        case .normal: content = .keys(text)
        }
    }

    private func show() {
        let text = { (key: String) in NSLocalizedString(key, comment: "") }
        keysLabel.textColor = .labelColor
        hintLabel.textColor = Self.hintColour
        switch content {
        case .keys(let keys):
            keysLabel.stringValue = keys.isEmpty ? text("key-recorder-keys-none") : keys
            if keys.isEmpty { keysLabel.textColor = .placeholderTextColor }
            hintLabel.stringValue = changeTitle
        case .recording(let held):
            keysLabel.stringValue = held.isEmpty ? text("key-recorder-keys-press") : held
            hintLabel.stringValue = "Esc"
        case .caught(let keys, _):
            keysLabel.stringValue = keys
            hintLabel.stringValue = ""
        }
        setAccessibilityValue(keysLabel.stringValue)
        setAccessibilityHelp(hintLabel.stringValue)
        needsDisplay = true
    }

    /// "Change" and "Choose…": the accent colour, as light or as dark as small text on the field
    /// needs (4.5:1), whichever colour the user chose and whatever the field stands on (a card,
    /// a popover).
    static let hintColour = NSColor(name: "ShortcutKeysFieldHint") { appearance in
        var colour = NSColor.controlAccentColor
        appearance.performAsCurrentDrawingAppearance {
            colour = legible(.controlAccentColor, dark: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        }
        return colour
    }

    /// The lightest ground a dark field has, and the darkest a light one.
    static func farthestGround(dark: Bool) -> NSColor {
        return NSColor(srgbRed: dark ? 0.24 : 0.92, green: dark ? 0.24 : 0.92, blue: dark ? 0.25 : 0.92, alpha: 1)
    }

    /// `colour` moved towards white (`dark`) or black as far as small text needs.
    static func legible(_ colour: NSColor, dark: Bool) -> NSColor {
        guard let start = colour.usingColorSpace(.sRGB) else { return colour }
        let ground = farthestGround(dark: dark)
        for step in 0...20 {
            let moved = ShortcutRingArtwork.blend(start, dark ? .white : .black, CGFloat(step) / 20)
            if ShortcutRingArtwork.contrast(moved, ground) >= 4.5 { return moved }
        }
        return dark ? .white : .black
    }

    /// The colour of the outline while a recording runs; nil: a field's hairline.
    private var statusColour: NSColor? {
        switch content {
        case .keys: return nil
        case .recording: return .systemRed
        case .caught(_, let isRefused): return isRefused ? .systemOrange : .systemGreen
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        NSColor.textBackgroundColor.withAlphaComponent(0.6).setFill()
        outline.fill()
        if let statusColour {
            statusColour.withAlphaComponent(0.12).setFill()
            outline.fill()
            statusColour.setStroke()
            outline.lineWidth = 1.5
        } else {
            NSColor.separatorColor.setStroke()
            outline.lineWidth = PreferencesGroupedForm.isHighContrast(effectiveAppearance) ? 1.5 : 1
        }
        outline.stroke()
    }

    private func shake() {
        guard window != nil, !KeyPreview.prefersReducedMotion(), let layer else { return }
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -4, 4, -3, 3, 0]
        shake.duration = 0.3
        layer.add(shake, forKey: "shake")
    }

    // MARK: Pressing it

    /// A click goes to the recorder's tap before it comes here, and one on the field ends the
    /// recording there: the same click must not start the next one.
    override func mouseDown(with event: NSEvent) {
        guard event.timestamp > recordingEnded else { return }
        press()
    }

    private func press() {
        switch content {
        case .keys: onPress?()
        case .recording: onEndRecording?()
        // (Green or orange for a moment: it ends by itself.)
        case .caught: break
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override var acceptsFirstResponder: Bool { return true }

    override var canBecomeKeyView: Bool {
        return NSApp.isFullKeyboardAccessEnabled && !isHiddenOrHasHiddenAncestor
    }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }

    override var focusRingMaskBounds: NSRect { return bounds }

    override func keyDown(with event: NSEvent) {
        // Space and Return, as a button.
        guard [49, 36, 76].contains(event.keyCode) else { return super.keyDown(with: event) }
        press()
    }

    /// One element: its texts are its value and its help.
    override func accessibilityChildren() -> [Any]? { return [] }

    override func accessibilityPerformPress() -> Bool {
        press()
        return onPress != nil
    }
}
