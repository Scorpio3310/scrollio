//
//  OptionsPlusRingRow.swift
//  Scrollio
//
//  A ring that can come over from Logi Options+, for the sheet before the import
//  (`SettingsImportSheet.swift`) and the Welcome Guide's step: the ring drawn small as it will
//  be here, and in the sheet a line for it with a check box, its name and what it brings.
//

import Cocoa

/// The ring as it will be, drawn by the code that draws it in Settings. To VoiceOver it is an
/// image that says what the places hold.
final class OptionsPlusRingPicture: NSView {

    private let offer: OptionsPlusRingOffer
    private let scale: CGFloat
    /// Made when the ring is first drawn, so a long list looks up only the icons that are in
    /// sight. An app's or a file's icon is looked up on disk only where macOS asks nobody.
    private lazy var face = ShortcutRingFace(places: offer.places.map { place in
        ShortcutRingFace.place(place, looksOnDisk: place.openTarget.map { OptionsPlusApplicationFinder.mayLook(at: $0.path) } ?? true)
    })
    /// An app's own ring has the app's icon in its middle.
    private lazy var appIcon = offer.application.flatMap {
        OptionsPlusApplicationFinder.mayLook(at: $0.path) ? ShortcutRingAppMark.make(forPath: $0.path).icon : nil
    }

    init(_ offer: OptionsPlusRingOffer, scale: CGFloat) {
        self.offer = offer
        self.scale = scale
        let side = Self.side(at: scale)
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side))
        let places = OptionsPlusRingText.places(of: offer)
        toolTip = places.joined(separator: "\n")
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(places.joined(separator: ", "))
    }

    required init?(coder: NSCoder) {
        fatalError("OptionsPlusRingPicture is built in code")
    }

    static func side(at scale: CGFloat) -> CGFloat {
        return ceil(2 * ShortcutRingGeometry.outerRadius * scale) + 2
    }

    override var intrinsicContentSize: NSSize {
        return NSSize(width: Self.side(at: scale), height: Self.side(at: scale))
    }

    override func draw(_ dirtyRect: NSRect) {
        drawRing()
    }

    /// The one call of the ring's drawing.
    private func drawRing() {
        var style = ShortcutRingArtwork.Style()
        style.backdrop = .drawn
        style.scale = scale
        style.increasesContrast = PreferencesGroupedForm.isHighContrast(effectiveAppearance)
        ShortcutRingArtwork.draw(face, lit: nil, centre: CGPoint(x: bounds.midX, y: bounds.midY), style: style, appIcon: appIcon)
    }
}

/// What the sheet and the guide say about a ring. Pure.
enum OptionsPlusRingText {

    private static func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    /// "Top: Play/Pause", for each place that comes over with something in it.
    static func places(of offer: OptionsPlusRingOffer) -> [String] {
        return offer.places.enumerated().compactMap { index, place in
            guard !place.isEmpty else { return nil }
            return String(format: text("general-options-plus-item"), ShortcutRingPlaceName.localized(index), name(of: place))
        }
    }

    /// As the lists of the sheet name an action. Keys without a name are said as keys: ⌘N is
    /// "New Finder Window" there, and something else in the app the ring is for.
    private static func name(of place: ShortcutRingPlace) -> String {
        if place.label == nil, case .keyCombination(let code, let modifiers) = place.content {
            return ButtonTriggerNaming.shortcutText(type: .keyboard, code: code, modifiers: modifiers)
        }
        return SettingsFileText.actionName(of: place.asBinding())
    }

    /// "7 shortcuts", and what that does to the ring that is here.
    static func note(for offer: OptionsPlusRingOffer) -> String {
        let count = String(format: text("general-options-plus-ring-count"), offer.count)
        let more: String
        switch offer.here {
        case .nothingSet where offer.application != nil: return count
        case .nothingSet: more = "general-options-plus-ring-default"
        case .inUse: more = "general-options-plus-ring-in-use"
        case .theSame: more = "general-options-plus-ring-same"
        case .another: more = "general-options-plus-ring-another"
        }
        return LocalizedText.joined([count + LocalizedText.fullStop, text(more)])
    }
}

/// A check box in the scrolling part of the sheet: with the keyboard on it, its line is in sight.
final class OptionsPlusRingCheckBox: NSButton {
    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        if let line = superview { line.scrollToVisible(line.bounds) }
        return true
    }
}

/// The line of the sheet: a click anywhere on it changes the check box.
final class OptionsPlusRingRow: NSView {

    static let scale: CGFloat = 0.32

    let offer: OptionsPlusRingOffer
    let checkBox = OptionsPlusRingCheckBox(checkboxWithTitle: "", target: nil, action: nil)
    let picture: OptionsPlusRingPicture
    let titleLabel: NSTextField
    let noteLabel: NSTextField
    /// The check box was changed.
    var onChange: (() -> Void)?

    var isChosen: Bool {
        return checkBox.state == .on
    }

    init(_ offer: OptionsPlusRingOffer, width: CGFloat) {
        self.offer = offer
        picture = OptionsPlusRingPicture(offer, scale: Self.scale)
        titleLabel = NSTextField(wrappingLabelWithString: offer.name)
        noteLabel = NSTextField(wrappingLabelWithString: OptionsPlusRingText.note(for: offer))
        super.init(frame: .zero)
        checkBox.state = offer.isChosen ? .on : .off
        checkBox.target = self
        checkBox.action = #selector(checkBoxClicked(_:))
        checkBox.setAccessibilityLabel([offer.name, noteLabel.stringValue].joined(separator: ", "))

        let textWidth = width - 18 - 8 - picture.frame.width - 12
        titleLabel.font = PreferencesGroupedForm.titleFont
        titleLabel.textColor = .labelColor
        noteLabel.font = PreferencesGroupedForm.explanationFont
        noteLabel.textColor = .secondaryLabelColor
        for label in [titleLabel, noteLabel] {
            label.isSelectable = false
            label.preferredMaxLayoutWidth = textWidth
        }
        let texts = NSStackView(views: [titleLabel, noteLabel])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2
        for part in [checkBox, picture, texts] {
            part.translatesAutoresizingMaskIntoConstraints = false
            addSubview(part)
        }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            checkBox.leadingAnchor.constraint(equalTo: leadingAnchor),
            checkBox.widthAnchor.constraint(equalToConstant: 18),
            checkBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            picture.leadingAnchor.constraint(equalTo: checkBox.trailingAnchor, constant: 8),
            picture.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            picture.centerYAnchor.constraint(equalTo: centerYAnchor),
            picture.widthAnchor.constraint(equalToConstant: picture.frame.width),
            picture.heightAnchor.constraint(equalToConstant: picture.frame.height),
            heightAnchor.constraint(greaterThanOrEqualTo: picture.heightAnchor),
            texts.leadingAnchor.constraint(equalTo: picture.trailingAnchor, constant: 12),
            texts.widthAnchor.constraint(equalToConstant: textWidth),
            texts.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(greaterThanOrEqualTo: texts.heightAnchor),
        ])
        let height = heightAnchor.constraint(equalToConstant: 0)
        height.priority = .fittingSizeCompression
        height.isActive = true
    }

    required init?(coder: NSCoder) {
        fatalError("OptionsPlusRingRow is built in code")
    }

    @objc private func checkBoxClicked(_ sender: Any?) {
        onChange?()
    }

    override func mouseDown(with event: NSEvent) {
        checkBox.performClick(nil)
    }
}
