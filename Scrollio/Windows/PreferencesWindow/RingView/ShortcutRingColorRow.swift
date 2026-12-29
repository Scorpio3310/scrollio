//
//  ShortcutRingColorRow.swift
//  Scrollio
//  The row of colors of the Shortcut Ring's card: "No Color", the eight colors, for the
//  whole ring "A Color for Each", and "Other Color…" (the colors of macOS). Under the ring
//  it paints every place, beside it the one that is open. What the ring or the place has is
//  the chosen one; a color of "Other Color…" shows in that dot itself. To VoiceOver it is a
//  group of radio buttons.
//

import Cocoa

/// One dot of the row.
final class ShortcutRingColorDot: NSButton {

    enum Kind: Equatable {
        case none
        case color(ShortcutRingColor)
        case each
        case other
    }

    let kind: Kind
    var isChosen = false {
        didSet {
            guard isChosen != oldValue else { return }
            setAccessibilityValue(isChosen ? 1 : 0)
            needsDisplay = true
        }
    }
    /// The color "Other Color…" stands for now.
    var otherColor: ShortcutRingColor? {
        didSet { needsDisplay = true }
    }
    private let side: CGFloat

    init(_ kind: Kind, name: String, side: CGFloat) {
        self.kind = kind
        self.side = side
        super.init(frame: NSRect(x: 0, y: 0, width: side + 8, height: side + 8))
        title = ""
        isBordered = false
        setButtonType(.momentaryChange)
        toolTip = name
        setAccessibilityLabel(name)
        setAccessibilityRole(.radioButton)
        setAccessibilityValue(0)
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutRingColorDot is built in code")
    }

    private var dot: NSRect {
        return NSRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
    }

    override func drawFocusRingMask() {
        NSBezierPath(ovalIn: dot).fill()
    }

    override var focusRingMaskBounds: NSRect { return dot }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: dot)
        NSGraphicsContext.saveGraphicsState()
        if !isEnabled { NSGraphicsContext.current?.cgContext.setAlpha(0.4) }
        switch kind {
        case .none:
            NSColor.controlBackgroundColor.setFill()
            circle.fill()
            NSGraphicsContext.saveGraphicsState()
            circle.addClip()
            let slash = NSBezierPath()
            slash.move(to: NSPoint(x: dot.minX, y: isFlipped ? dot.maxY : dot.minY))
            slash.line(to: NSPoint(x: dot.maxX, y: isFlipped ? dot.minY : dot.maxY))
            slash.lineWidth = 1.5
            NSColor.secondaryLabelColor.setStroke()
            slash.stroke()
            NSGraphicsContext.restoreGraphicsState()
        case .color(let color):
            color.nsColor.setFill()
            circle.fill()
        case .each:
            drawEach()
        case .other:
            if let otherColor {
                otherColor.nsColor.setFill()
            } else {
                NSColor.quaternaryLabelColor.setFill()
            }
            circle.fill()
            let ink = otherColor.map { ShortcutRingArtwork.litInk(on: $0.nsColor) } ?? .labelColor
            ink.setFill()
            let point = max(1.5, side / 9)
            for step in -1...1 {
                let x = dot.midX + CGFloat(step) * side * 0.24
                NSBezierPath(ovalIn: NSRect(x: x - point / 2, y: dot.midY - point / 2, width: point, height: point)).fill()
            }
        }
        let edge = NSBezierPath(ovalIn: dot.insetBy(dx: 0.5, dy: 0.5))
        (kind == .none ? NSColor.secondaryLabelColor : NSColor(white: 0.5, alpha: 0.45)).setStroke()
        edge.lineWidth = 1
        edge.stroke()
        NSGraphicsContext.restoreGraphicsState()
        if isChosen {
            let around = NSBezierPath(ovalIn: dot.insetBy(dx: -3, dy: -3))
            around.lineWidth = 2
            NSColor.controlAccentColor.setStroke()
            around.stroke()
        }
    }

    /// The eight colors round the dot.
    private func drawEach() {
        let colors = ShortcutRingColor.offered
        let centre = NSPoint(x: dot.midX, y: dot.midY)
        for (index, offered) in colors.enumerated() {
            let step = 360 / CGFloat(colors.count)
            let slice = NSBezierPath()
            slice.move(to: centre)
            slice.appendArc(
                withCenter: centre, radius: side / 2, startAngle: 90 - step * (CGFloat(index) - 0.5),
                endAngle: 90 - step * (CGFloat(index) + 0.5), clockwise: true
            )
            slice.close()
            offered.color.nsColor.setFill()
            slice.fill()
        }
    }
}

final class ShortcutRingColorRow: NSView {

    /// A color was chosen (`.none`, `.one` or `.each`).
    var onChoose: ((ShortcutRingPaint) -> Void)?
    /// "Other Color…": the color to start from.
    var onOther: ((ShortcutRingColor?) -> Void)?

    let dots: [ShortcutRingColorDot]
    private let side: CGFloat

    /// What the ring or the place has.
    var paint = ShortcutRingPaint.none {
        didSet { show() }
    }

    var isEnabled = true {
        didSet { dots.forEach { $0.isEnabled = isEnabled } }
    }

    /// - Parameters:
    ///   - offersEach: "A Color for Each" (the whole ring's row).
    ///   - side: how large a dot is.
    ///   - gap: between two.
    init(offersEach: Bool, side: CGFloat, gap: CGFloat) {
        self.side = side
        let text = { (key: String) in NSLocalizedString(key, comment: "") }
        var dots = [ShortcutRingColorDot(.none, name: text("ring-color-none"), side: side)]
        dots += ShortcutRingColor.offered.map { ShortcutRingColorDot(.color($0.color), name: text($0.nameKey), side: side) }
        if offersEach { dots.append(ShortcutRingColorDot(.each, name: text("ring-color-each"), side: side)) }
        dots.append(ShortcutRingColorDot(.other, name: text("ring-color-other"), side: side))
        self.dots = dots
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let step = side + gap
        for (index, dot) in dots.enumerated() {
            // (A dot's view is 4 pt larger on each side: room for the ring of the chosen one.)
            dot.frame.origin = NSPoint(x: CGFloat(index) * step - 1, y: 0)
            dot.target = self
            dot.action = #selector(pressed(_:))
            addSubview(dot)
        }
        let width = CGFloat(dots.count) * side + CGFloat(dots.count - 1) * gap + 6
        NSLayoutConstraint.activate([
            widthAnchor.constraint(greaterThanOrEqualToConstant: width),
            heightAnchor.constraint(equalToConstant: side + 8),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel(text("ring-color"))
        show()
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutRingColorRow is built in code")
    }

    /// The largest dots, `gap` apart, that `width` has room for, at most `side`.
    static func side(fitting width: CGFloat, count: Int, gap: CGFloat, side: CGFloat) -> CGFloat {
        return min(side, floor((width - 6 - CGFloat(count - 1) * gap) / CGFloat(count)))
    }

    private func show() {
        let offered = ShortcutRingColor.offered.map(\.color)
        for dot in dots {
            switch dot.kind {
            case .none:
                dot.isChosen = paint == .none
            case .color(let color):
                dot.isChosen = paint == .one(color)
            case .each:
                dot.isChosen = paint == .each
            case .other:
                if case .one(let color) = paint, !offered.contains(color) {
                    dot.otherColor = color
                    dot.isChosen = true
                } else {
                    dot.otherColor = nil
                    dot.isChosen = false
                }
            }
        }
    }

    @objc private func pressed(_ sender: ShortcutRingColorDot) {
        switch sender.kind {
        case .none: onChoose?(.none)
        case .color(let color): onChoose?(.one(color))
        case .each: onChoose?(.each)
        case .other:
            if case .one(let color) = paint { onOther?(color) } else { onOther?(nil) }
        }
    }
}

/// The colors of macOS (`NSColorPanel`) for "Other Color…": one place or one ring at a time.
/// Nothing opens under XCTest.
final class ShortcutRingColorPanel: NSObject, NSWindowDelegate {

    /// Opens the panel at a color. Tests replace it.
    var open: (NSColor?, ShortcutRingColorPanel) -> Void = { color, owner in
        guard !AppRuntime.isRunningXCTest else { return }
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.showsAlpha = false
        panel.isContinuous = true
        if let color { panel.color = color }
        panel.setTarget(owner)
        panel.setAction(#selector(ShortcutRingColorPanel.panelChanged(_:)))
        panel.delegate = owner
        owner.place(panel)
        panel.orderFront(nil)
    }

    /// The window whose colors are chosen: the panel opens beside it.
    weak var window: NSWindow?

    /// The panel's first place, and its place whenever it would open on another screen than
    /// the window: beside the window. Where the user moved it on that screen it stays.
    private static var wasPlaced = false

    private func place(_ panel: NSColorPanel) {
        guard !panel.isVisible, let window, let screen = window.screen else { return }
        guard !Self.wasPlaced || panel.screen !== screen else { return }
        Self.wasPlaced = true
        panel.setFrameOrigin(Self.origin(of: panel.frame.size, beside: window.frame, in: screen.visibleFrame))
    }

    /// Right of `window`, its top at the window's; left of it where there is no room; else
    /// over the edge of the window that is nearer to the screen's. Always wholly on the screen.
    static func origin(of size: NSSize, beside window: NSRect, in screen: NSRect) -> NSPoint {
        let gap: CGFloat = 12
        let right = window.maxX + gap, left = window.minX - gap - size.width
        let x = right + size.width <= screen.maxX ? right : left >= screen.minX ? left : screen.maxX - size.width - gap
        let y = min(max(window.maxY - size.height, screen.minY), screen.maxY - size.height)
        return NSPoint(x: max(x, screen.minX), y: y)
    }

    private(set) var onColor: ((ShortcutRingColor) -> Void)?
    private var onPass: ((ShortcutRingColor) -> Void)?
    /// Whose steps Edit › Undo takes back while the panel has the keyboard.
    var undoManager: () -> UndoManager? = { nil }

    /// How long after a color was handed to `onColor` the next one is: a drag brings one at
    /// every step of the pointer.
    static let storeInterval: TimeInterval = 0.25
    /// Runs a block later, also while the pointer is dragged. Tests replace it.
    var after: (TimeInterval, @escaping () -> Void) -> Void = { delay, block in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: block)
    }
    /// The last color of the panel, while it waits for its turn.
    private var waiting: ShortcutRingColor?
    /// A color was handed on less than `storeInterval` ago.
    private var isResting = false
    /// Counts `begin` and `end`: a turn of one before does nothing.
    private var use = 0

    /// The colors chosen in the panel go to `onColor` until `end` or the next `begin`: the
    /// first at once, then the newest every `storeInterval`, and always the last. Those in
    /// between only go to `onPass`, at once.
    func begin(
        at color: ShortcutRingColor?, onColor: @escaping (ShortcutRingColor) -> Void,
        onPass: @escaping (ShortcutRingColor) -> Void = { _ in }
    ) {
        startAnew()
        self.onColor = onColor
        self.onPass = onPass
        open(color?.nsColor, self)
    }

    private func startAnew() {
        use += 1
        isResting = false
        waiting = nil
    }

    @objc func panelChanged(_ sender: NSColorPanel) {
        take(sender.color)
    }

    func take(_ color: NSColor) {
        guard let onColor, let color = ShortcutRingColor(color) else { return }
        guard !isResting else {
            waiting = color
            onPass?(color)
            return
        }
        rest()
        onColor(color)
    }

    private func rest() {
        isResting = true
        let use = self.use
        after(Self.storeInterval) { [weak self] in
            guard let self, self.use == use else { return }
            self.isResting = false
            guard let color = self.waiting else { return }
            self.waiting = nil
            self.rest()
            self.onColor?(color)
        }
    }

    /// The color that waits is handed on now.
    func flush() {
        guard let color = waiting else { return }
        waiting = nil
        onColor?(color)
    }

    /// The color that waits is not handed on any more. True: there was one.
    @discardableResult
    func dropWaiting() -> Bool {
        defer { waiting = nil }
        return waiting != nil
    }

    /// ⌘Z after a click in the panel takes the color back, as in the window it paints: the
    /// panel is a window of its own and would have nothing to undo.
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        return undoManager()
    }

    /// What it was opened for ends: the last color is handed on, the panel closes and changes
    /// nothing more.
    func end() {
        guard onColor != nil else { return }
        flush()
        startAnew()
        onColor = nil
        onPass = nil
        guard !AppRuntime.isRunningXCTest else { return }
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
        if NSColorPanel.shared.delegate === self { NSColorPanel.shared.delegate = nil }
        NSColorPanel.shared.orderOut(nil)
    }
}
