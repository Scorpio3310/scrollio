//
//  WelcomeGuideOptionsPlusStep.swift
//  Scrollio
//  The step of the Welcome Guide for people who come from Logi Options+: only on a Mac with
//  settings of that app, between the Accessibility step and the feel step (WelcomeGuideFlow).
//  General's row "Settings from Logi Options+" with its "Import…", which goes General's way
//  (SettingsImportFlow): the sheet with everything that comes over, on the guide's window.
//  Continue goes on without it. After an import the step says so, and where the settings
//  from before are.
//
//  The picture: the connected mouse lights a part, and the place its settings come to
//  (Buttons, Gestures, Mouse, with the sidebar's tiles) comes over to a list beside it, one
//  after the other. With Reduce Motion, and once the settings are imported, the list is
//  simply there; imported, each place that got something has a check mark.
//
//  When rings can come over too, the text says so and the picture shows them instead, up to
//  three, small and as they will be here (WelcomeGuideOptionsPlusRings): the one for every app
//  first. Imported, each one that came over has a check mark.
//

import Cocoa

final class WelcomeGuideOptionsPlusStep: WelcomeGuideStepView {

    let step = WelcomeGuideStep.optionsPlus
    let picture: NSView
    let content: NSView

    let artwork: WelcomeGuideOptionsPlusPicture
    /// In the place of `artwork` while there are rings.
    let ringArtwork: WelcomeGuideOptionsPlusRings
    private(set) var titleLabel: NSTextField!
    private(set) var textLabel: NSTextField!
    /// "Settings from Logi Options+", General's row, in a box of its own.
    private(set) var importRow: PreferencesGroupRow!
    private(set) var importBox: PreferencesGroupBox!
    private(set) var importButton: NSButton!
    /// In the place of the box once the settings are imported.
    private(set) var doneBox: WelcomeGuideStatusBox!

    /// The drawing for the connected mouse.
    var mouseSource: () -> MouseArtworkModel
    private var isShown = false

    /// The settings that were imported in this run of the guide; nil: none yet.
    var imported: Set<OptionsGroup>? {
        didSet {
            guard imported != oldValue else { return }
            showState()
        }
    }
    var isImported: Bool {
        return imported != nil
    }
    /// The rings an import offers.
    var rings: [OptionsPlusRingOffer] = [] {
        didSet {
            guard rings != oldValue else { return }
            ringArtwork.rings = rings
            showState()
        }
    }
    /// The `id`s of the rings that came over in this run of the guide.
    var importedRings: Set<String> = [] {
        didSet {
            guard importedRings != oldValue else { return }
            showState()
        }
    }

    /// After an import of rings nothing opens the Shortcut Ring: the text says where to choose it.
    var ringNeedsATrigger = false {
        didSet {
            guard ringNeedsATrigger != oldValue else { return }
            showState()
        }
    }

    init(mouseSource: @escaping () -> MouseArtworkModel, target: AnyObject, importAction: Selector) {
        self.mouseSource = mouseSource
        let card = WelcomeGuideCardView(frame: NSRect(origin: .zero, size: WelcomeGuideLayout.pictureSize))
        artwork = WelcomeGuideOptionsPlusPicture(frame: card.bounds)
        artwork.autoresizingMask = [.width, .height]
        card.addSubview(artwork)
        ringArtwork = WelcomeGuideOptionsPlusRings(frame: card.bounds)
        ringArtwork.autoresizingMask = [.width, .height]
        card.addSubview(ringArtwork)
        picture = card

        let title = WelcomeGuideText.makeTitle(WelcomeGuideText.localized("intro-options-plus-title"))
        let text = WelcomeGuideText.makeText("")
        let name = WelcomeGuideText.localized("general-options-plus")
        let button = PreferencesGroupedForm.makePushButton(
            title: WelcomeGuideText.localized("general-settings-file-import"), target: target, action: importAction
        )
        button.setAccessibilityLabel([button.title, name].joined(separator: ", "))
        let row = PreferencesGroupRow(
            title: name, explanation: WelcomeGuideText.localized("general-options-plus-hint"), accessory: button
        )
        let box = PreferencesGroupBox(width: WelcomeGuideLayout.rowBoxWidth, rows: [row])
        let done = WelcomeGuideStatusBox()
        // (That the settings are imported is the step's heading then.)
        done.show(.done, texts: (WelcomeGuideText.localized("intro-options-plus-done-detail"), ""))
        let (view, stack) = WelcomeGuideText.makeContent([title, text, box, done])
        stack.setCustomSpacing(WelcomeGuideLayout.titleToText, after: title)
        stack.setCustomSpacing(WelcomeGuideLayout.textToControl, after: text)
        content = view

        titleLabel = title
        textLabel = text
        importRow = row
        importBox = box
        importButton = button
        doneBox = done
        showState()
    }

    private func showState() {
        let key = isImported
            ? (importedRings.isEmpty ? "intro-options-plus-text-done" : "intro-options-plus-text-done-rings")
            : (rings.isEmpty ? "intro-options-plus-text" : "intro-options-plus-text-rings")
        let saysHowToOpenIt = isImported && !importedRings.isEmpty && ringNeedsATrigger
        textLabel.stringValue = LocalizedText.joined(
            ([key] + (saysHowToOpenIt ? ["general-options-plus-no-trigger"] : [])).map(WelcomeGuideText.localized)
        )
        titleLabel.stringValue = WelcomeGuideText.localized(isImported ? "intro-options-plus-done" : "intro-options-plus-title")
        ringArtwork.imported = isImported ? importedRings : nil
        artwork.isHidden = !rings.isEmpty
        ringArtwork.isHidden = rings.isEmpty
        importBox.isHidden = isImported
        doneBox.isHidden = !isImported
        artwork.imported = imported
        artwork.setAnimating(isAnimating)
    }

    private var isAnimating: Bool {
        return isShown && !isImported && rings.isEmpty
    }

    /// The loop plays while there is something to bring over; imported, the picture stands still.
    func setShown(_ shown: Bool) {
        isShown = shown
        if shown { artwork.model = mouseSource() }
        artwork.setAnimating(isAnimating)
    }
}

/// The picture of the step with rings: up to three of them beside each other, each with its
/// name under it, and how many more there are.
final class WelcomeGuideOptionsPlusRings: NSView {

    static let maximumCount = 3
    static let scale: CGFloat = 0.62
    /// A ring with its name. The name leaves room for the check mark from the start: one that
    /// fits before the import fits after it.
    static let columnWidth: CGFloat = 174
    static let markWidth: CGFloat = 22
    static let nameWidth: CGFloat = columnWidth - markWidth

    var rings: [OptionsPlusRingOffer] = [] {
        didSet { rebuild() }
    }
    /// The `id`s of those that came over; nil before an import.
    var imported: Set<String>? {
        didSet {
            guard imported != oldValue else { return }
            rebuild()
        }
    }
    private(set) var nameLabels: [NSTextField] = []
    private(set) var checkMarks: [NSImageView] = []
    /// "and 2 more"; nil when all are shown.
    private(set) var moreLabel: NSTextField?
    private var row: NSStackView?

    private func rebuild() {
        row?.removeFromSuperview()
        moreLabel?.removeFromSuperview()
        moreLabel = nil
        nameLabels = []
        checkMarks = []
        let shown = rings.prefix(Self.maximumCount)
        guard !shown.isEmpty else { return }
        let row = NSStackView(views: shown.map(makeRing))
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = 4
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: centerXAnchor), row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        self.row = row
        var names = shown.map(Self.name)
        // After an import only what came over counts.
        let more = rings.dropFirst(shown.count).filter { imported?.contains($0.id) ?? true }.count
        if more > 0 {
            names.append(String(format: WelcomeGuideText.localized("intro-options-plus-picture-more"), more))
            let label = NSTextField(labelWithString: String(format: WelcomeGuideText.localized("intro-options-plus-rings-more"), more))
            label.font = PreferencesGroupedForm.explanationFont
            label.textColor = .secondaryLabelColor
            label.setAccessibilityElement(false)
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: centerXAnchor), label.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 6),
            ])
            moreLabel = label
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(String(format: WelcomeGuideText.localized("intro-options-plus-picture-rings"), InterfaceList.joined(names)))
    }

    /// "Shortcut Ring", and for an app's own ring the app.
    private static func name(of ring: OptionsPlusRingOffer) -> String {
        return ring.applicationName ?? ring.name
    }

    private func makeRing(_ ring: OptionsPlusRingOffer) -> NSView {
        let picture = OptionsPlusRingPicture(ring, scale: Self.scale)
        // (The whole picture is one image to VoiceOver.)
        picture.setAccessibilityElement(false)
        let name = NSTextField(labelWithString: Self.name(of: ring))
        name.font = WelcomeGuideText.bodyFont
        name.textColor = .secondaryLabelColor
        name.lineBreakMode = .byTruncatingTail
        name.setAccessibilityElement(false)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabels.append(name)
        let line = NSStackView(views: [name])
        line.spacing = 5
        // As wide as the name: it stands under the middle of its ring.
        line.setHuggingPriority(.required, for: .horizontal)
        name.setContentHuggingPriority(.required, for: .horizontal)
        if imported?.contains(ring.id) == true {
            let mark = NSImageView()
            mark.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
            mark.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white, .systemGreen]))
            mark.setAccessibilityElement(false)
            checkMarks.append(mark)
            line.insertArrangedSubview(mark, at: 0)
        }
        name.widthAnchor.constraint(lessThanOrEqualToConstant: Self.nameWidth).isActive = true
        let column = NSStackView(views: [picture, line])
        column.orientation = .vertical
        column.alignment = .centerX
        column.spacing = 8
        column.widthAnchor.constraint(equalToConstant: Self.columnWidth).isActive = true
        return column
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }
}

/// The drawing of the step: the mouse, and beside it the places of Settings its settings
/// come to.
final class WelcomeGuideOptionsPlusPicture: WelcomeGuideAnimatedView {

    /// Points per unit of the mouse drawing's grid, and where the grid starts.
    static let unit: CGFloat = 1.36
    static let mouseOrigin = NSPoint(x: 84, y: 36)
    static let glowRadius: CGFloat = 62
    static let rowHeight: CGFloat = 44
    static let listRect = NSRect(x: 284, y: 52, width: 204, height: 3 * rowHeight)
    static let tileSize = PreferencesSidebarViewController.tileSize
    /// How far to the left a row starts on its way in.
    static let rowTravel: CGFloat = 22

    static let phaseLength: TimeInterval = 1.6
    static let loopLength: TimeInterval = 7.4

    /// A place of Settings, the parts of the mouse whose settings it holds, and which those are.
    struct Place {
        let identifier: String
        let parts: [MouseArtworkPart]
        let groups: Set<OptionsGroup>
    }

    /// In the sidebar's order.
    static let places = [
        Place(identifier: PANEL_IDENTIFIER.buttons, parts: [.forward, .back], groups: [.buttons]),
        Place(identifier: GesturesPreferencesViewController.tabIdentifier, parts: [.gesture], groups: [.gesture]),
        Place(identifier: MousePreferencesViewController.tabIdentifier, parts: [.wheel], groups: [.logiMouse, .logiWheel]),
    ]

    struct Frame: Equatable {
        /// The place that comes over now; nil: all are there (the still).
        var phase: Int?
        /// How far each row has come (0...1).
        var rows: [CGFloat] = [1, 1, 1]
        /// From the last part's glow to this one's (0...1).
        var glowTravel: CGFloat = 1
        /// How far the mouse has turned to its view from the thumb side (0...1).
        var turn: CGFloat = 0
    }

    var model: MouseArtworkModel = .generic {
        didSet {
            guard model != oldValue else { return }
            needsDisplay = true
            updateClock()
        }
    }

    /// The settings that were imported: every row is there, with a check mark where something
    /// came to, and nothing moves. Nil: none yet.
    var imported: Set<OptionsGroup>? {
        didSet {
            guard imported != oldValue else { return }
            updateClock()
            needsDisplay = true
        }
    }

    private(set) var shownFrame = Frame()
    private let panes = places.map { place in PreferencesPane.all.first { $0.identifier == place.identifier } }
    private lazy var tiles = panes.map { pane in
        pane.map { PreferencesSidebarViewController.tileImage(symbolName: $0.symbolName, color: $0.tileColor) }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(WelcomeGuideText.localized("intro-options-plus-picture"))
    }

    required init?(coder: NSCoder) {
        fatalError("built in code")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    /// The parts a place lights; a mouse without a gesture button lights as a whole.
    func parts(ofPhase phase: Int) -> [MouseArtworkPart] {
        let parts = Self.places[phase].parts.filter(model.has)
        return parts.isEmpty ? [.body] : parts
    }

    private func turn(ofPhase phase: Int) -> CGFloat {
        return MouseArtworkTurn.progress(showing: model.viewpoint(lighting: parts(ofPhase: phase).first))
    }

    /// The moment `time` seconds into the loop: a place every 1.6 s, then all three stand
    /// until they fade at 6.8 s.
    func frame(at time: TimeInterval) -> Frame {
        var loop = time.isFinite ? time.truncatingRemainder(dividingBy: Self.loopLength) : 0
        if loop < 0 { loop += Self.loopLength }
        let count = Self.places.count
        let phase = min(count - 1, Int(loop / Self.phaseLength))
        let local = loop - Double(phase) * Self.phaseLength
        let fade = Self.clamp01((loop - 6.8) / 0.35)
        var frame = Frame(phase: phase)
        frame.rows = (0..<count).map { row in
            CGFloat(Self.easeOut((loop - Double(row) * Self.phaseLength - 0.45) / 0.5) * (1 - fade))
        }
        // The mouse turns to the view the parts light in, from the one of the place before
        // (the loop's very first has none before it).
        let isFirstEver = time.isFinite && time >= 0 && time < Self.phaseLength
        frame.glowTravel = isFirstEver ? 1 : CGFloat(Self.easeOut(local / 0.45))
        frame.turn = isFirstEver ? turn(ofPhase: phase) : MouseArtworkTurn.progress(
            from: turn(ofPhase: (phase + count - 1) % count), to: turn(ofPhase: phase), elapsed: local
        )
        return frame
    }

    /// Everything is there, nothing moves: the mouse from the side its buttons are on.
    var stillFrame: Frame {
        return Frame(turn: turn(ofPhase: 0))
    }

    override func show(time: TimeInterval) {
        apply(imported != nil ? stillFrame : frame(at: time))
    }

    override func showStill() {
        apply(stillFrame)
    }

    private func apply(_ next: Frame) {
        guard next != shownFrame else { return }
        shownFrame = next
        needsDisplay = true
    }

    /// The glow behind the lit part, in the view the mouse shows it in.
    private func glowCentre(ofPhase phase: Int?, drawing: WelcomeGuideMouseDrawing) -> NSPoint {
        let middle = drawing.point(MouseArtworkShapes.centre)
        return phase.flatMap { drawing.centre(of: parts(ofPhase: $0)) } ?? middle
    }

    override func draw(_ dirtyRect: NSRect) {
        // Everything stays inside the card.
        let radius = WelcomeGuideLayout.pictureCornerRadius - 1
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius).addClip()
        let frame = shownFrame
        var drawing = WelcomeGuideMouseDrawing(model: model, unit: Self.unit, origin: Self.mouseOrigin)
        drawing.turn = frame.turn

        let to = glowCentre(ofPhase: frame.phase, drawing: drawing)
        var centre = to
        if let phase = frame.phase, frame.glowTravel < 1 {
            let from = glowCentre(ofPhase: (phase + Self.places.count - 1) % Self.places.count, drawing: drawing)
            centre = NSPoint(x: from.x + (to.x - from.x) * frame.glowTravel, y: from.y + (to.y - from.y) * frame.glowTravel)
        }
        let accent = NSColor.controlAccentColor
        NSGradient(colors: [accent.withAlphaComponent(0.28), accent.withAlphaComponent(0)])?
            .draw(fromCenter: centre, radius: 0, toCenter: centre, radius: Self.glowRadius, options: [])
        drawing.lit = Set(frame.phase.map { [$0] } ?? Array(Self.places.indices)).reduce(into: []) { lit, phase in
            lit.formUnion(self.parts(ofPhase: phase))
        }
        // (The still lights the parts, not the outline around them.)
        if frame.phase == nil { drawing.lit.remove(.body) }
        drawing.draw()

        drawArrow()
        drawList(frame)
    }

    /// From the mouse to the list.
    private func drawArrow() {
        let end = NSPoint(x: Self.listRect.minX - 18, y: Self.listRect.midY)
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: end.x - 24, y: end.y))
        arrow.line(to: end)
        arrow.move(to: NSPoint(x: end.x - 7, y: end.y - 7))
        arrow.line(to: end)
        arrow.line(to: NSPoint(x: end.x - 7, y: end.y + 7))
        arrow.lineWidth = 2
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        WelcomeGuidePalette.faint.setStroke()
        arrow.stroke()
    }

    private func drawList(_ frame: Frame) {
        let list = Self.listRect
        let path = NSBezierPath(roundedRect: list, xRadius: 10, yRadius: 10)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = WelcomeGuidePalette.settingsShadow
        shadow.shadowBlurRadius = 11
        shadow.shadowOffset = NSSize(width: 0, height: -6)
        shadow.set()
        WelcomeGuidePalette.settingsList.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        WelcomeGuidePalette.settingsEdge.setStroke()
        path.lineWidth = 0.5
        path.stroke()
        WelcomeGuidePalette.hairline.setFill()
        for index in 1..<Self.places.count {
            NSRect(x: list.minX + 44, y: list.minY + CGFloat(index) * Self.rowHeight, width: list.width - 44, height: 0.5)
                .fill(using: .sourceOver)
        }
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        for index in Self.places.indices where frame.rows[index] > 0 {
            drawRow(index, arrived: frame.rows[index])
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawRow(_ index: Int, arrived: CGFloat) {
        guard let pane = panes[index] else { return }
        let row = NSRect(
            x: Self.listRect.minX - Self.rowTravel * (1 - arrived), y: Self.listRect.minY + CGFloat(index) * Self.rowHeight,
            width: Self.listRect.width, height: Self.rowHeight
        )
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(arrived)
        let tile = NSRect(
            x: row.minX + 12, y: (row.midY - Self.tileSize / 2).rounded(), width: Self.tileSize, height: Self.tileSize
        )
        tiles[index]?.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        let name = NSAttributedString(string: pane.title, attributes: [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor,
        ])
        name.draw(at: NSPoint(x: tile.maxX + 10, y: row.midY - name.size().height / 2))
        if let imported, !imported.isDisjoint(with: Self.places[index].groups) {
            let check = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [.white, .systemGreen])))
            if let check {
                check.draw(
                    in: NSRect(x: row.maxX - 14 - check.size.width, y: row.midY - check.size.height / 2, width: check.size.width, height: check.size.height),
                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil
                )
            }
        } else {
            // What can be set there, as a placeholder.
            let width: CGFloat = [46, 34, 40][index]
            WelcomeGuidePalette.placeholder.setFill()
            NSBezierPath(
                roundedRect: NSRect(x: row.maxX - 16 - width, y: row.midY - 3, width: width, height: 6), xRadius: 3, yRadius: 3
            ).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}
