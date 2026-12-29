//
//  ButtonsMouseMiniature.swift
//  Mos
//  The small picture in front of each row of the Buttons pane: the card's mouse (the
//  connected model's drawing, MouseArtwork.swift) about 20 pt tall with the row's button
//  (or the thumb wheel, for its row) filled in the accent colour, a keyboard for a key, and
//  for a button the drawing cannot show the mouse with nothing lit and the button's number
//  on a badge. The outline, the
//  seams and the two buttons are the card's; the side buttons, the thumb wheel, the wheel
//  and the button behind it are the schematic variant's, larger and further apart than on
//  the card, so the front, middle and rear side buttons can be told apart at this size.
//  A mouse drawn in two views (the MX Master 4) is shown in the view the row's part lights
//  in: from above for the buttons and the wheel, from the thumb side, lying across the
//  picture, for the thumb wheel, the side buttons and the thumb panel.
//  "Button or key" of Shortcut Ring shows the same drawing larger (`largeSize`), where the
//  mouse fills the picture in either view.
//

import Cocoa

enum ButtonsMouseMiniature {

    /// The list's picture size (PreferencesListRow, an image icon).
    static let size = NSSize(width: PreferencesListRow.imageIconSize, height: PreferencesListRow.imageIconSize)
    /// The mouse's height in the picture.
    static let mouseHeight: CGFloat = 22
    /// The badge with a button's number, at the picture's lower right.
    static let badgeHeight: CGFloat = 11
    static var badgeFont: NSFont {
        return NSFont.systemFont(ofSize: 8.5, weight: .bold)
    }

    /// The picture before "Button or key" of Shortcut Ring, where one button matters and
    /// nothing else shows the mouse: large enough that the lit button is seen at a glance.
    static let largeSize = NSSize(width: 68, height: 58)
    private static let largeOutlineWidth: CGFloat = 1.3
    private static let largeBadgeHeight: CGFloat = 17
    private static var largeBadgeFont: NSFont {
        return NSFont.systemFont(ofSize: 12, weight: .bold)
    }

    /// The picture of `picture` on `mouse`'s drawing; `highlighted`: on the accent-coloured
    /// selection, drawn in white. It is drawn each time it shows, in the appearance and
    /// accent colour of then.
    static func image(for picture: ButtonTriggerPicture, mouse: MouseArtworkModel, highlighted: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: true) { rect in
            draw(picture, mouse: mouse, in: rect, highlighted: highlighted)
            return true
        }
        image.cacheMode = .never
        return image
    }

    /// The picture of `picture` on `mouse`'s drawing in `largeSize`.
    static func largeImage(for picture: ButtonTriggerPicture, mouse: MouseArtworkModel) -> NSImage {
        let image = NSImage(size: largeSize, flipped: true) { rect in
            drawLarge(picture, mouse: mouse, in: rect)
            return true
        }
        image.cacheMode = .never
        return image
    }

    /// The mouse with `part` of the drawing lit, for a row that is about a part that is no
    /// button (the thumb wheel). Drawn like `image(for:mouse:highlighted:)`.
    static func image(lighting part: MouseArtworkPart, mouse: MouseArtworkModel, highlighted: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: true) { rect in
            drawMouse(mouse, in: rect, lit: part, highlighted: highlighted)
            return true
        }
        image.cacheMode = .never
        return image
    }

    static func draw(_ picture: ButtonTriggerPicture, mouse: MouseArtworkModel, in rect: NSRect, highlighted: Bool) {
        switch picture {
        case .key:
            drawKeyboard(in: rect, highlighted: highlighted)
        case .mouse(let part, let number, _):
            drawMouse(mouse, in: rect, lit: part?.artworkPart, highlighted: highlighted)
            if let number {
                let fill = highlighted ? NSColor.white : MiniaturePalette.badge
                let text = highlighted ? NSColor.controlAccentColor : MiniaturePalette.badgeText
                let badgeSize = badgeSize(for: number, font: badgeFont, height: badgeHeight)
                let badge = NSRect(
                    x: rect.maxX - badgeSize.width, y: rect.maxY - badgeSize.height,
                    width: badgeSize.width, height: badgeSize.height
                )
                drawBadge(number, in: badge, font: badgeFont, fill: fill, text: text)
            }
        }
    }

    private static func drawLarge(_ picture: ButtonTriggerPicture, mouse: MouseArtworkModel, in rect: NSRect) {
        switch picture {
        case .key:
            drawKeyboard(in: rect, pointSize: 32, highlighted: false)
        case .mouse(let part, let number, _):
            let (transform, unit) = largeTransform(of: mouse, lighting: part?.artworkPart, in: rect)
            var ink = ink(highlighted: false)
            ink.outlineWidth = largeOutlineWidth
            ink.seamWidth = 0.9
            ink.partEdgeWidth = 0.9
            drawMouse(mouse, lit: part?.artworkPart, ink: ink, transform: transform, unit: unit)
            if let number {
                let size = badgeSize(for: number, font: largeBadgeFont, height: largeBadgeHeight)
                let badge = NSRect(x: rect.maxX - size.width, y: rect.maxY - size.height, width: size.width, height: size.height)
                drawBadge(number, in: badge, font: largeBadgeFont, fill: MiniaturePalette.badge, text: MiniaturePalette.badgeText)
            }
        }
    }

    // MARK: - Geometry

    /// Where the mouse stands in the large picture drawn in `rect` (flipped), with its
    /// outline and everything on it: as large as fits, in the middle.
    static func largeBounds(of mouse: MouseArtworkModel, lighting part: MouseArtworkPart?, in rect: NSRect) -> NSRect {
        let path = NSBezierPath(rect: drawnBounds(of: mouse, lighting: part))
        path.transform(using: largeTransform(of: mouse, lighting: part, in: rect).transform)
        return path.bounds
    }

    private static func largeTransform(
        of mouse: MouseArtworkModel, lighting part: MouseArtworkPart?, in rect: NSRect
    ) -> (transform: AffineTransform, unit: CGFloat) {
        let drawn = drawnBounds(of: mouse, lighting: part)
        let room = rect.insetBy(dx: largeOutlineWidth / 2, dy: largeOutlineWidth / 2)
        let unit = min(room.width / drawn.width, room.height / drawn.height)
        var transform = AffineTransform(translationByX: rect.midX - drawn.midX * unit, byY: rect.midY - drawn.midY * unit)
        transform.scale(unit)
        return (transform, unit)
    }

    /// The mouse in the drawing's grid, in the view that lights `part`, with what stands out
    /// of its outline (the wheel from the side).
    private static func drawnBounds(of mouse: MouseArtworkModel, lighting part: MouseArtworkPart?) -> NSRect {
        let shapes = MouseArtworkShapes(model: mouse, schematic: true, lighting: part)
        return MouseArtworkPart.allCases.reduce(shapes.outline().bounds) { bounds, part in
            guard shapes.lights(part), let shape = shapes.shape(of: part) else { return bounds }
            return bounds.union(shape.bounds)
        }
    }

    /// The shape of `part` in the picture of `mouse` that lights it, drawn in `rect`
    /// (flipped); nil when the mouse does not have it.
    static func shape(of part: ButtonsMousePart, mouse: MouseArtworkModel, in rect: NSRect) -> NSBezierPath? {
        let shapes = MouseArtworkShapes(model: mouse, schematic: true, lighting: part.artworkPart)
        guard let path = shapes.shape(of: part.artworkPart) else { return nil }
        path.transform(using: transform(in: rect))
        return path
    }

    /// The mouse's outline in a picture drawn in `rect` (flipped): the picture that lights
    /// `part`, or the one with nothing lit (from above).
    static func bodyPath(of mouse: MouseArtworkModel, lighting part: ButtonsMousePart? = nil, in rect: NSRect) -> NSBezierPath {
        let path = MouseArtworkShapes(model: mouse, schematic: true, lighting: part?.artworkPart).outline()
        path.transform(using: transform(in: rect))
        return path
    }

    /// Points per unit of the drawing's grid.
    private static var unit: CGFloat {
        return mouseHeight / MouseArtworkShapes.grid.height
    }

    /// From the drawing's grid to the picture: the grid `mouseHeight` tall, in the middle
    /// of `rect`.
    private static func transform(in rect: NSRect) -> AffineTransform {
        let grid = MouseArtworkShapes.grid
        var transform = AffineTransform(
            translationByX: rect.minX + (rect.width - grid.width * unit) / 2,
            byY: rect.minY + (rect.height - mouseHeight) / 2
        )
        transform.scale(unit)
        return transform
    }

    // MARK: - Drawing

    /// What a lit part is filled with: the accent colour, brighter in dark mode, where a deep
    /// one (purple, blue) is lost on the dark body.
    static let litColor = NSColor(name: nil) { appearance in
        let accent = NSColor.controlAccentColor
        guard appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua,
              let color = accent.usingColorSpace(.sRGB) else { return accent }
        return NSColor(
            hue: color.hueComponent, saturation: color.saturationComponent * 0.85,
            brightness: min(1, color.brightnessComponent * 1.32), alpha: 1
        )
    }

    private static func drawMouse(_ mouse: MouseArtworkModel, in rect: NSRect, lit: MouseArtworkPart?, highlighted: Bool) {
        drawMouse(mouse, lit: lit, ink: ink(highlighted: highlighted), transform: transform(in: rect), unit: unit)
    }

    private static func drawMouse(
        _ mouse: MouseArtworkModel, lit: MouseArtworkPart?, ink: MouseArtworkInk, transform: AffineTransform, unit: CGFloat
    ) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        (transform as NSAffineTransform).concat()
        MouseArtworkPainter.draw(
            MouseArtworkShapes(model: mouse, schematic: true, lighting: lit), ink: ink, lit: lit, unit: unit
        )
    }

    /// The card's drawing with finer lines and clearer colours: at this size the card's grey
    /// outline and the accent colour are lost on a dark row. On the selection everything in
    /// white, the parts that are not lit faint, so the lit one stands out.
    private static func ink(highlighted: Bool) -> MouseArtworkInk {
        let white = NSColor.white
        var ink = MouseArtworkInk.card
        ink.bodyFill = highlighted ? white.withAlphaComponent(0.14) : MiniaturePalette.body
        ink.outline = highlighted ? white : MiniaturePalette.outline
        ink.seam = highlighted ? white.withAlphaComponent(0.5) : MiniaturePalette.seam
        ink.partEdge = highlighted ? white.withAlphaComponent(0.4) : MiniaturePalette.partEdge
        ink.lit = highlighted ? white : litColor
        ink.outlineWidth = 1
        ink.seamWidth = 0.6
        ink.partEdgeWidth = 0.6
        ink.ridges = false
        ink.shadow = false
        ink.drawsWell = false
        ink.fillsParts = !highlighted
        return ink
    }

    private static func drawKeyboard(in rect: NSRect, pointSize: CGFloat = 15, highlighted: Bool) {
        let color = highlighted ? NSColor.white : MiniaturePalette.outline
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let symbol = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let size = symbol.size
        symbol.draw(
            in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height),
            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil
        )
    }

    // MARK: - The badge (also the card's)

    /// A capsule `height` tall that holds `number` in `font`, at least as wide as tall.
    static func badgeSize(for number: Int, font: NSFont, height: CGFloat) -> NSSize {
        let text = NSAttributedString(string: String(number), attributes: [.font: font])
        let padding = height * 0.45
        return NSSize(width: max(height, ceil(text.size().width) + padding), height: height)
    }

    static func drawBadge(_ number: Int, in rect: NSRect, font: NSFont, fill: NSColor, text color: NSColor) {
        fill.setFill()
        let radius = min(rect.width, rect.height) / 2
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        let text = NSAttributedString(string: String(number), attributes: [.font: font, .foregroundColor: color])
        let size = text.size()
        text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }
}

private enum MiniaturePalette {
    /// In dark mode the body is darker than the row it stands on and the outline nearly
    /// white: the mouse stands out from the row, and the lit button from the mouse.
    static let body = ScrollPreviewPalette.adaptive(light: .white, dark: NSColor(white: 0.20, alpha: 1))
    static let outline = ScrollPreviewPalette.adaptive(light: NSColor(white: 0, alpha: 0.72), dark: NSColor(white: 1, alpha: 0.92))
    static let seam = ScrollPreviewPalette.adaptive(light: NSColor(white: 0, alpha: 0.30), dark: NSColor(white: 1, alpha: 0.38))
    /// The edge of a part inside the body: finer than the outline, clearer than the seam.
    static let partEdge = ScrollPreviewPalette.adaptive(
        light: NSColor(white: 0, alpha: 0.50),
        dark: NSColor(white: 1, alpha: 0.60)
    )
    /// The badge of a button the drawing cannot show: grey, as nothing is lit.
    static let badge = ScrollPreviewPalette.adaptive(
        light: NSColor(white: 0.40, alpha: 1),
        dark: NSColor(white: 0.78, alpha: 1)
    )
    static let badgeText = ScrollPreviewPalette.adaptive(light: .white, dark: NSColor(white: 0.12, alpha: 1))
}
