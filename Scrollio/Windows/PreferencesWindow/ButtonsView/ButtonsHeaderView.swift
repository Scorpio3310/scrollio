//
//  ButtonsHeaderView.swift
//  Mos
//  The card at the top of the Buttons pane, with the metrics and colours of the Mouse
//  pane's card (MouseHeaderView): on the left the connected mouse seen from above (its
//  model's drawing, MouseArtwork.swift), on the right what the pane is about. The button of the row under the pointer
//  (or the selected row, or the button just recorded) lights up in the accent colour, the
//  thumb wheel for the thumb wheel's row; a
//  button the drawing cannot show ("Button 5") gets its number on a badge by the mouse and
//  a line on how to find it. Idle, a second line says how to tell the buttons apart: "+"
//  and a press of a listed button makes the card answer "That's …".
//

import Cocoa

// MARK: - What the card says

/// The texts of the card and the part it lights. Pure: the pane and its tests share it.
struct ButtonsHeaderContent: Equatable {
    var title: String
    var subtitle: String?
    var part: ButtonsMousePart?
    /// A smaller line under the subtitle: how to find out which button is which.
    var hint: String? = nil
    /// The number of a button the drawing cannot show ("Button 5"), on a badge by the mouse.
    var number: Int? = nil
    /// The thumb wheel is lit (its row is pointed at or selected); `part` is then nil.
    var lightsThumbWheel = false

    /// A row the card is about: its title, its action and its picture.
    struct Focus: Equatable {
        var title: String
        /// The action's name, or what the row says without one ("Default (Back)"); nil: none
        /// ("Default").
        var action: String?
        var picture: ButtonTriggerPicture
        var reason: Reason = .row
        /// The row is the thumb wheel's, which is no button: the card lights the thumb
        /// wheel and says nothing about finding a button (`picture` is not used).
        var isThumbWheel = false

        /// The thumb wheel's row: its title and what it does ("Default" while it scrolls).
        static func thumbWheel(title: String, action: String) -> Focus {
            return Focus(title: title, action: action, picture: .mouse(part: nil, number: nil), isThumbWheel: true)
        }

        /// Why the card is about the button.
        enum Reason: Equatable {
            /// Its row is pointed at or selected.
            case row
            /// "+" caught it and the list does not have it yet.
            case recorded
            /// "+" caught a button the list has: the card says "That's …".
            case answer
        }

        var part: ButtonsMousePart? {
            return picture.part
        }
    }

    /// - Parameters:
    ///   - deviceName: the connected Logitech mouse, nil without one.
    ///   - boundCount: mouse buttons that have an action (keys are not counted).
    ///   - isRecording: "+" waits for a button.
    ///   - mouseButtonOnly: it waits for the gesture button (Gestures › Set Up…): a key
    ///     will not do.
    ///   - listIsEmpty: the list under the card has no row. The card then leaves out "Not
    ///     sure which is which?": there is nothing to tell apart, and the empty list says
    ///     what to do ("Click + and press a mouse button…").
    ///   - focus: the row pointed at (it wins), else the selected row or the one just
    ///     recorded; nil: none.
    static func make(
        deviceName: String?,
        boundCount: Int,
        isRecording: Bool,
        mouseButtonOnly: Bool = false,
        listIsEmpty: Bool = false,
        focus: Focus?
    ) -> ButtonsHeaderContent {
        if isRecording {
            return ButtonsHeaderContent(
                title: text("buttons-header-recording"),
                subtitle: text(mouseButtonOnly ? "buttons-header-recording-hint-gesture" : "buttons-header-recording-hint"),
                part: nil
            )
        }
        if let focus, focus.isThumbWheel {
            return ButtonsHeaderContent(
                title: focus.title,
                subtitle: focus.action ?? text("buttons-default"),
                part: nil,
                lightsThumbWheel: true
            )
        }
        if let focus {
            let title = focus.reason == .answer ? String(format: text("buttons-header-answer"), focus.title) : focus.title
            // A listed button whose place is not known: the mouse tells which one it is, and
            // a numbered one can be said to be a part ("Which button is this?" at its picture).
            // A known part the shown mouse does not have needs no finding.
            var hint: String?
            if focus.reason == .row && focus.picture.isUnplaced {
                hint = text(focus.picture.number == nil ? "buttons-header-find-this-one" : "buttons-header-place-this-one")
            } else if focus.reason == .row && focus.picture.notDrawn != nil {
                hint = text("buttons-header-not-on-this-mouse")
            }
            return ButtonsHeaderContent(
                title: title,
                subtitle: focus.action ?? text("buttons-default"),
                part: focus.part,
                hint: hint,
                number: focus.picture.number
            )
        }
        let subtitle = boundCount == 0
            ? text("buttons-header-none")
            : String(format: text("buttons-header-count"), boundCount)
        let name = deviceName.flatMap { $0.isEmpty ? nil : $0 } ?? text("buttons-header-your-mouse")
        return ButtonsHeaderContent(
            title: name, subtitle: subtitle, part: nil,
            hint: listIsEmpty ? nil : text("buttons-header-find-hint")
        )
    }

    private static func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }
}

// MARK: - The card

final class ButtonsHeaderView: NSView {

    static let preferredHeight = MouseHeaderView.preferredHeight
    static let cornerRadius = MouseHeaderView.cornerRadius
    static let artworkColumnWidth = MouseHeaderView.artworkColumnWidth
    static let textTrailingInset = MouseHeaderView.textTrailingInset

    var content = ButtonsHeaderContent(title: "", subtitle: nil, part: nil) {
        didSet {
            guard content != oldValue else { return }
            applyContent(animated: window != nil && !prefersReducedMotion())
        }
    }

    /// Reduce Motion in System Settings › Accessibility: the light then switches without fading.
    var prefersReducedMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    let artwork = ButtonsMouseArtworkView()
    let titleLabel = NSTextField(labelWithString: "")

    /// The mouse drawn: the connected one's model.
    var mouse: MouseArtworkModel {
        get { return artwork.model }
        set { artwork.model = newValue }
    }
    let subtitleLabel = NSTextField(wrappingLabelWithString: "")
    /// How to find out which button is which, under the subtitle.
    let hintLabel = NSTextField(wrappingLabelWithString: "")

    static var hintFont: NSFont {
        return NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        translatesAutoresizingMaskIntoConstraints = false
        artwork.translatesAutoresizingMaskIntoConstraints = false
        addSubview(artwork)

        titleLabel.font = MouseHeaderView.nameFont
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        if !LocalizedText.isEnglish {
            // "That's Gesture button (button 6)" takes a second line where it needs one.
            titleLabel.cell?.wraps = true
            titleLabel.cell?.truncatesLastVisibleLine = true
            titleLabel.lineBreakMode = .byWordWrapping
            titleLabel.maximumNumberOfLines = 2
        }
        subtitleLabel.font = MouseHeaderView.detailFont
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.isSelectable = false
        subtitleLabel.maximumNumberOfLines = 3
        hintLabel.font = Self.hintFont
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.isSelectable = false
        hintLabel.maximumNumberOfLines = 4
        // The column right of the mouse in the pane's box width; `layout` follows the card.
        let textWidth = PreferencesGroupedForm.boxWidth(paneWidth: PreferencesWindowLayout.contentWidth)
            - Self.artworkColumnWidth - Self.textTrailingInset
        titleLabel.preferredMaxLayoutWidth = LocalizedText.isEnglish ? 0 : textWidth
        subtitleLabel.preferredMaxLayoutWidth = textWidth
        hintLabel.preferredMaxLayoutWidth = textWidth
        for label in [titleLabel, subtitleLabel, hintLabel] {
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        let text = NSStackView(views: [titleLabel, subtitleLabel, hintLabel])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 4
        text.setCustomSpacing(8, after: subtitleLabel)
        text.detachesHiddenViews = true
        text.translatesAutoresizingMaskIntoConstraints = false
        addSubview(text)

        let size = ButtonsMouseArtworkView.size
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.preferredHeight),
            artwork.widthAnchor.constraint(equalToConstant: size.width),
            artwork.heightAnchor.constraint(equalToConstant: size.height),
            artwork.centerXAnchor.constraint(equalTo: leadingAnchor, constant: Self.artworkColumnWidth / 2),
            artwork.centerYAnchor.constraint(equalTo: centerYAnchor),
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.artworkColumnWidth),
            text.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Self.textTrailingInset),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        applyContent(animated: false)
    }

    override var isFlipped: Bool { return true }

    override var intrinsicContentSize: NSSize {
        return NSSize(width: NSView.noIntrinsicMetric, height: Self.preferredHeight)
    }

    override func layout() {
        super.layout()
        // The subtitle and the hint wrap in the column right of the mouse.
        let width = max(0, bounds.width - Self.artworkColumnWidth - Self.textTrailingInset)
        for label in [subtitleLabel, hintLabel] where width > 0 && abs(label.preferredMaxLayoutWidth - width) > 0.5 {
            label.preferredMaxLayoutWidth = width
        }
    }

    private func applyContent(animated: Bool) {
        titleLabel.stringValue = content.title
        subtitleLabel.stringValue = content.subtitle ?? ""
        subtitleLabel.isHidden = content.subtitle == nil
        hintLabel.stringValue = content.hint ?? ""
        hintLabel.isHidden = content.hint == nil
        if content.lightsThumbWheel {
            artwork.setThumbWheelEmphasis(animated: animated)
        } else {
            artwork.setEmphasis(content.part, animated: animated)
        }
        artwork.setNumber(content.number, animated: animated)
        setAccessibilityLabel([content.title, content.subtitle, content.hint].compactMap { $0 }.joined(separator: ", "))
    }

    override func draw(_ dirtyRect: NSRect) {
        let card = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: Self.cornerRadius, yRadius: Self.cornerRadius
        )
        ScrollPreviewPalette.cardFill.setFill()
        card.fill()
        ScrollPreviewPalette.cardEdge.setStroke()
        card.lineWidth = 1
        card.stroke()
    }

    // MARK: Accessibility

    /// One element: what the card says.
    override func isAccessibilityElement() -> Bool {
        return true
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        return .group
    }

    override func accessibilityChildren() -> [Any]? {
        return []
    }
}

// MARK: - The mouse

/// The Mouse pane's drawing of the shown mouse (MouseArtworkView) with the buttons the
/// Buttons pane names lit: the two buttons, the wheel, the small button behind it, the side
/// buttons, the gesture button and the thumb panel, each where the model has it. A button it
/// cannot show gets its number on a badge by the mouse.
final class ButtonsMouseArtworkView: NSView {

    static let size = MouseArtworkView.size
    static let fadeDuration = MouseArtworkView.fadeDuration

    private(set) var emphasis: ButtonsMousePart?
    let base = MouseArtworkView()
    /// The number of a button the drawing cannot show, as the row's picture has it.
    let badge = ButtonsMouseNumberBadge()

    /// Which mouse is drawn.
    var model: MouseArtworkModel {
        get { return base.model }
        set {
            base.model = newValue
            placeBadge()
        }
    }

    /// The layer of each part, faded in while it is lit (the base drawing's layers).
    var highlights: [ButtonsMousePart: MouseArtworkHighlight] {
        var layers: [ButtonsMousePart: MouseArtworkHighlight] = [:]
        for part in ButtonsMousePart.allCases {
            layers[part] = base.highlights[part.artworkPart]
        }
        return layers
    }

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        base.frame = bounds
        base.autoresizingMask = [.width, .height]
        addSubview(base)
        badge.alphaValue = 0
        addSubview(badge)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) {
        fatalError("ButtonsMouseArtworkView is built in code")
    }

    /// Where the badge's middle is: on the body's right edge, low, where the row's picture
    /// has it.
    var badgeCentre: NSPoint {
        return MouseArtworkView.point(MouseArtworkShapes(model: model).badgeCentre)
    }

    /// Shows `number` on the badge, or fades the badge out (nil).
    func setNumber(_ number: Int?, animated: Bool) {
        if let number {
            badge.number = number
            placeBadge()
        }
        let alpha: CGFloat = number == nil ? 0 : 1
        guard animated else {
            badge.alphaValue = alpha
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            badge.animator().alphaValue = alpha
        }
    }

    private func placeBadge() {
        guard let number = badge.number else { return }
        let size = ButtonsMouseMiniature.badgeSize(
            for: number, font: ButtonsMouseNumberBadge.font, height: ButtonsMouseNumberBadge.height
        )
        let centre = badgeCentre
        badge.frame = NSRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height)
    }

    override var isFlipped: Bool { return true }

    override var intrinsicContentSize: NSSize { return Self.size }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    /// Lights `part` up and puts out the others.
    func setEmphasis(_ part: ButtonsMousePart?, animated: Bool) {
        emphasis = part
        emphasizesThumbWheel = false
        base.setEmphasis(part?.artworkPart, animated: animated)
    }

    /// The thumb wheel is lit (it is no button: `emphasis` is nil).
    private(set) var emphasizesThumbWheel = false

    /// Lights the thumb wheel up and puts out the buttons.
    func setThumbWheelEmphasis(animated: Bool) {
        emphasis = nil
        emphasizesThumbWheel = true
        base.setEmphasis(.thumbWheel, animated: animated)
    }
}

/// A button's number in the accent colour, by the mouse: the card is about a button the
/// drawing cannot show.
final class ButtonsMouseNumberBadge: NSView {

    static let height: CGFloat = 20
    static var font: NSFont {
        return NSFont.systemFont(ofSize: 12, weight: .bold)
    }

    /// The number shown; kept while the badge fades out.
    var number: Int? {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { return true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let number else { return }
        ButtonsMouseMiniature.drawBadge(number, in: bounds, font: Self.font, fill: .controlAccentColor, text: .white)
    }
}
