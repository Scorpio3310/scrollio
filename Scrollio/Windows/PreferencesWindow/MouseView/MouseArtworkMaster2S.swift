//
//  MouseArtworkMaster2S.swift
//  Scrollio
//  The drawing of the MX Master 2S: its two views on the grid of MouseArtwork.swift.
//
//  From above (front at the top, thumb side on the left): the front runs to a point at the
//  split, the wheel and the small button behind it sit in the spine between the two
//  buttons, and the thumb wing carries the thumb rest. The thumb wheel and the two side
//  buttons are under the body's overhang: they are not here.
//
//  From the thumb side (front to the left, the mouse on its base; wider than the grid,
//  inside MouseArtworkShapes.canvas): one long opening under the edge of the body holds the
//  thumb wheel and, right behind it, the two side buttons one over the other, Forward above
//  (it carries an arrow to the front) and Back below: two blades that taper against each
//  other. The MX Master 3 has them in a row under its thumb wheel. As on that mouse the
//  gesture button is the thumb rest itself, pressed down, so it lights from above.
//
//  Both views are the same mouse at the same size, 117 units long. Where the parts are was
//  read off the pictures of Logitech's user guide and a photograph; nobody had the mouse.
//  The lines are this app's own, and every point is a number below that can be moved. How
//  the shapes are painted is in MouseArtworkTwoViews.swift.
//

import Cocoa

struct MouseArtworkMaster2S: MouseArtworkTwoViews {

    typealias Bar = MouseArtworkBar

    let viewpoint: MouseArtworkViewpoint
    /// For the small pictures: the parts larger and further apart, not to scale; from the
    /// side the mouse is also drawn taller (`MouseArtworkBar.schematicRise`).
    var schematic = false

    /// The gesture button is the tinted area of the thumb rest (from above). No clear rim,
    /// no light and no marks on this mouse.
    let restPart = MouseArtworkPart.gesture
    let hasClearRim = false
    var panelDots: NSBezierPath? { return nil }
    var restRidge: NSBezierPath? { return nil }
    var light: NSBezierPath? { return nil }
    /// From above the thumb wheel is under the overhang.
    var roller: Bar? { return viewpoint == .thumbSide ? thumbWheel : nil }

    // MARK: - Body

    /// The outline.
    /// From above: a front like a low roof with its ridge at the split, sides that widen a
    /// little to the back, a round tail, and the thumb wing: a corner at its front, a
    /// straight outer side, and a long slant into the tail.
    /// From the side: a low nose, the back rising to the hump in the middle, a straight
    /// fall to the tail's corner, and a base that steps down behind the front.
    func outline() -> NSBezierPath {
        let path = NSBezierPath()
        switch viewpoint {
        case .above:
            path.move(to: p(Self.split, 1.5))
            // The right half of the front, and its corner.
            path.line(to: p(72.9, 10.2))
            path.curve(to: p(77.2, 20.5), controlPoint1: p(75.8, 11.4), controlPoint2: p(76.6, 14.5))
            // The right side.
            path.curve(to: p(83.1, 83), controlPoint1: p(78.6, 38), controlPoint2: p(82.8, 62))
            // The tail.
            path.curve(to: p(75.1, 108.1), controlPoint1: p(83.2, 94), controlPoint2: p(81.4, 102.4))
            path.curve(to: p(52.4, 118.5), controlPoint1: p(68.4, 114.4), controlPoint2: p(61, 118.5))
            path.curve(to: p(25, 107.5), controlPoint1: p(41.6, 118.5), controlPoint2: p(34.4, 113.2))
            // The wing: the slant, the rear corner, the outer side, the front corner.
            path.line(to: p(9.4, 96.6))
            path.curve(to: p(4.9, 87.2), controlPoint1: p(6.2, 94.2), controlPoint2: p(4.7, 91.4))
            path.line(to: p(7.0, 61.6))
            path.curve(to: p(12.4, 49.9), controlPoint1: p(7.6, 55.6), controlPoint2: p(8.8, 52.2))
            path.curve(to: p(19.7, 44.8), controlPoint1: p(15.2, 48.2), controlPoint2: p(18.2, 47.2))
            // The left side, up to the front's left corner.
            path.curve(to: p(25.0, 15.4), controlPoint1: p(20.4, 34), controlPoint2: p(22.6, 22.6))
            path.curve(to: p(28.7, 10.6), controlPoint1: p(25.9, 12.8), controlPoint2: p(26.8, 11.4))
        case .thumbSide:
            // The nose, and the back up to the hump.
            path.move(to: p(-14.4, 62.4))
            path.curve(to: p(1.4, 51.7), controlPoint1: p(-10.6, 58.6), controlPoint2: p(-5.0, 55.2))
            path.curve(to: p(33.2, 36.5), controlPoint1: p(11.4, 46.2), controlPoint2: p(21.6, 40.4))
            path.curve(to: p(55.4, 31.9), controlPoint1: p(40.4, 34.0), controlPoint2: p(48.0, 31.9))
            // Over it, and down to the tail's corner.
            path.curve(to: p(85.3, 41.1), controlPoint1: p(67.6, 31.9), controlPoint2: p(77.2, 34.8))
            path.line(to: p(100.2, 53.7))
            path.curve(to: p(101.6, 64.0), controlPoint1: p(103.2, 56.2), controlPoint2: p(103.4, 60.0))
            // The tail, down to the base.
            path.line(to: p(95.9, 75.8))
            path.curve(to: p(74.7, 88.1), controlPoint1: p(90.6, 85.0), controlPoint2: p(84.0, 88.1))
            path.line(to: p(44.8, 88.1))
            // The step of the base, and the chin.
            path.curve(to: p(36.6, 85.8), controlPoint1: p(41.4, 88.1), controlPoint2: p(39.0, 87.6))
            path.line(to: p(25.5, 77.4))
            path.line(to: p(3.6, 78.2))
            path.curve(to: p(-2.6, 73.2), controlPoint1: p(-1.4, 78.2), controlPoint2: p(-1.0, 75.4))
            path.curve(to: p(-13.2, 67.0), controlPoint1: p(-4.8, 70.4), controlPoint2: p(-9.8, 69.4))
            path.curve(to: p(-14.4, 62.4), controlPoint1: p(-14.8, 65.8), controlPoint2: p(-15.4, 63.6))
        }
        path.close()
        return risen(path)
    }

    /// The body without the thumb wing, for centring the drawing (from the side: all of it).
    var mainBody: NSRect {
        switch viewpoint {
        case .above: return NSRect(x: 19.7, y: 1.5, width: 63.4, height: 117)
        case .thumbSide: return risen(NSBezierPath(rect: NSRect(x: -14.8, y: 31.9, width: 117.3, height: 56.2))).bounds
        }
    }

    /// `path` as the small pictures draw the view from the side: taller. Everything else
    /// is `path` itself.
    private func risen(_ path: NSBezierPath) -> NSBezierPath {
        return schematic && viewpoint == .thumbSide ? MouseArtworkBar.risen(path) : path
    }

    /// The fine lines inside the outline; the painter clips them to it.
    /// From above: each button's end, which runs up beside the wheel and round the front
    /// of the spine; the split; and the body's edge over the thumb rest.
    /// From the side: the edge of the body from the nose over the thumb wheel's opening and
    /// round its end, and the thumb rest beneath.
    func seams() -> NSBezierPath {
        let path = NSBezierPath()
        switch viewpoint {
        case .above:
            path.move(to: p(18, 57.6))
            path.line(to: p(41.8, 50.4))
            path.curve(to: p(44.2, 47.2), controlPoint1: p(43.4, 49.9), controlPoint2: p(44.2, 48.9))
            path.line(to: p(44.2, 16.4))
            path.curve(to: p(47.6, 13), controlPoint1: p(44.2, 14.2), controlPoint2: p(45.4, 13))
            path.line(to: p(54.2, 13))
            path.curve(to: p(57.6, 16.4), controlPoint1: p(56.4, 13), controlPoint2: p(57.6, 14.2))
            path.line(to: p(57.6, 47.2))
            path.curve(to: p(60, 50.4), controlPoint1: p(57.6, 48.9), controlPoint2: p(58.4, 49.9))
            path.line(to: p(86, 58.4))
            // The split.
            path.move(to: p(Self.split, -2))
            path.line(to: p(Self.split, 13))
            // The body's edge over the thumb rest.
            path.move(to: p(19.7, 44.8))
            path.curve(to: p(22.6, 71.1), controlPoint1: p(19.4, 54), controlPoint2: p(20.4, 63))
            path.curve(to: p(30.2, 90), controlPoint1: p(24.4, 77.8), controlPoint2: p(27.0, 84.6))
        case .thumbSide:
            // The edge of the body, over the opening and round its end.
            path.move(to: p(-6.2, 70.2))
            path.line(to: p(-5.8, 65.2))
            path.curve(to: p(35.2, 43.5), controlPoint1: p(6.0, 57.0), controlPoint2: p(20.6, 48.6))
            path.curve(to: p(69.9, 37.6), controlPoint1: p(46.6, 39.8), controlPoint2: p(58.6, 37.6))
            path.curve(to: p(76.6, 45.4), controlPoint1: p(76.0, 37.6), controlPoint2: p(78.4, 40.4))
            path.curve(to: p(68.4, 50.2), controlPoint1: p(75.4, 48.8), controlPoint2: p(72.4, 49.4))
            // The thumb rest: its top edge, its front corner, its lower edge and its rear.
            path.line(to: p(32.4, 60.2))
            path.curve(to: p(29.8, 65.6), controlPoint1: p(28.6, 61.4), controlPoint2: p(27.8, 63.4))
            path.line(to: p(42.4, 78.6))
            path.curve(to: p(48.0, 80.4), controlPoint1: p(43.8, 80.0), controlPoint2: p(45.6, 80.4))
            path.line(to: p(75.7, 79.4))
            path.curve(to: p(91.1, 68.1), controlPoint1: p(84.0, 79.0), controlPoint2: p(88.4, 75.0))
            path.curve(to: p(93.6, 48.2), controlPoint1: p(93.4, 62.0), controlPoint2: p(94.2, 55.4))
        }
        return risen(path)
    }

    // MARK: - From above: the buttons and the wheel

    /// The split between the two buttons, and the middle of the wheel.
    static let split: CGFloat = 50.9

    /// The left (or right) button: the outline in front of where the buttons end, on its
    /// side of the split, without the spine that holds the wheel.
    func buttonArea(left: Bool) -> NSBezierPath? {
        guard viewpoint == .above else { return nil }
        let area = NSBezierPath()
        if left {
            area.move(to: p(Self.split, -4))
            area.line(to: p(Self.split, 13))
            area.line(to: p(47.6, 13))
            area.curve(to: p(44.2, 16.4), controlPoint1: p(45.4, 13), controlPoint2: p(44.2, 14.2))
            area.line(to: p(44.2, 47.2))
            area.curve(to: p(41.8, 50.4), controlPoint1: p(44.2, 48.9), controlPoint2: p(43.4, 49.9))
            area.line(to: p(18, 57.6))
            area.line(to: p(18, -4))
        } else {
            area.move(to: p(Self.split, -4))
            area.line(to: p(Self.split, 13))
            area.line(to: p(54.2, 13))
            area.curve(to: p(57.6, 16.4), controlPoint1: p(56.4, 13), controlPoint2: p(57.6, 14.2))
            area.line(to: p(57.6, 47.2))
            area.curve(to: p(60, 50.4), controlPoint1: p(57.6, 48.9), controlPoint2: p(58.4, 49.9))
            area.line(to: p(86, 58.4))
            area.line(to: p(86, -4))
        }
        area.close()
        return NSBezierPath(cgPath: outline().cgPath.intersection(area.cgPath))
    }

    var wheelRect: NSRect {
        let rect = NSRect(x: Self.split - 3.8, y: 17.4, width: 7.6, height: 16)
        return schematic ? grown(rect, width: 1.6, height: 1.25) : rect
    }

    /// The slot the wheel turns in.
    var wellRect: NSRect {
        return wheelRect.insetBy(dx: -1.7, dy: -1.9)
    }

    /// The small square button behind the wheel, in the spine.
    private var modeShiftRect: NSRect {
        let rect = NSRect(x: Self.split - 3.2, y: 42.2, width: 6.4, height: 6.6)
        return schematic ? grown(rect, width: 1.7, height: 1.6) : rect
    }

    // MARK: - The thumb wheel (from the thumb side)

    /// The thumb wheel: a ribbed roller in two halves, at the front of the opening.
    var thumbWheel: Bar {
        if schematic {
            return Bar(centre: p(37, 52), length: 19, thickness: 14, degrees: -20, startRadius: 2.6, endRadius: 2.6)
        }
        return Bar(centre: p(46.8, 48.9), length: 11.6, thickness: 8.0, degrees: -15.3, startRadius: 1.2, endRadius: 1.2)
    }

    /// The opening that holds the thumb wheel and the side buttons, drawn under them: from
    /// the round cap in front of the roller to the end of the side buttons.
    var thumbWheelHousing: NSBezierPath? {
        guard !schematic, viewpoint == .thumbSide else { return nil }
        let wheel = thumbWheel
        let front: CGFloat = -12.2, end: CGFloat = 26.2
        let centre = wheel.point(along: (front + end) / 2, across: -0.3)
        return Bar(
            centre: centre, length: end - front, thickness: 9.2, degrees: wheel.degrees, startRadius: 4.6, endRadius: 3
        ).path
    }

    // MARK: - The side buttons (from the thumb side)

    /// Forward (above) and Back (below), right behind the thumb wheel: two blades. Forward
    /// is widest at the wheel and runs out to a point, Back is widest at its end.
    private func sideButton(_ part: MouseArtworkPart) -> NSBezierPath? {
        guard viewpoint == .thumbSide, part == .forward || part == .back else { return nil }
        if schematic {
            // Two bars one over the other: front and rear cannot tell them apart here,
            // above and below does.
            let centre = part == .forward ? p(62.5, 37) : p(65.5, 54.5)
            return Bar(centre: centre, length: 24, thickness: 10, degrees: -12, startRadius: 5, endRadius: 5).path
        }
        let wheel = thumbWheel
        func at(_ a: CGFloat, _ b: CGFloat) -> NSPoint { return wheel.point(along: a, across: b) }
        let path = NSBezierPath()
        if part == .forward {
            path.move(to: at(7.0, -3.9))
            path.line(to: at(19.6, -3.9))
            path.curve(to: at(20.0, -2.8), controlPoint1: at(21.2, -3.9), controlPoint2: at(21.4, -3.2))
            path.line(to: at(7.0, 0.7))
        } else {
            path.move(to: at(7.0, 1.9))
            path.line(to: at(22.4, -2.3))
            path.curve(to: at(25.0, -0.6), controlPoint1: at(24.4, -2.8), controlPoint2: at(25.0, -2.0))
            path.curve(to: at(21.6, 3.2), controlPoint1: at(25.0, 1.8), controlPoint2: at(23.8, 3.0))
            path.line(to: at(7.0, 3.6))
        }
        path.close()
        return path
    }

    // MARK: - The gesture button

    /// The gesture button: the thumb rest itself, a faceted plate the thumb presses down
    /// ("in the thumb rest", as Logitech's guide marks it). It shows and lights from above;
    /// from the side there is nothing to light.
    private func gesturePad() -> NSBezierPath? {
        guard viewpoint == .above else { return nil }
        let path = NSBezierPath()
        path.move(to: p(17.8, 50.6))
        // Its front corner, and down the wing's outer side.
        path.curve(to: p(9.9, 59.6), controlPoint1: p(13.0, 52.6), controlPoint2: p(10.6, 54.6))
        path.line(to: p(7.9, 84.4))
        path.curve(to: p(10.8, 90.4), controlPoint1: p(7.6, 87.6), controlPoint2: p(8.6, 89.2))
        // The slant at its rear, and up along the body's edge.
        path.line(to: p(24.4, 98.2))
        path.curve(to: p(26.6, 92.0), controlPoint1: p(28.2, 100.2), controlPoint2: p(28.8, 96.6))
        path.curve(to: p(17.8, 50.6), controlPoint1: p(21.2, 80.4), controlPoint2: p(18.0, 66.0))
        path.close()
        return path
    }

    /// The wheel as it shows over the buttons from the side: the top of a disc, the rest of
    /// it behind the body.
    var wheelCrest: NSBezierPath? {
        guard viewpoint == .thumbSide else { return nil }
        return risen(NSBezierPath(ovalIn: NSRect(x: 12.2 - 8, y: 52.0 - 8, width: 16, height: 16)))
    }

    // MARK: - Parts

    /// The shape of `part` in this view; nil when it does not show from here.
    func shape(of part: MouseArtworkPart) -> NSBezierPath? {
        switch part {
        case .body:
            return outline()
        case .left:
            return buttonArea(left: true)
        case .right:
            return buttonArea(left: false)
        case .wheel:
            guard viewpoint == .above else { return nil }
            return capsule(wheelRect)
        case .modeShift:
            guard viewpoint == .above else { return nil }
            let rect = modeShiftRect
            let radius = min(rect.width, rect.height) * 0.25
            return NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        case .thumbWheel:
            return roller?.path
        case .back, .forward:
            return sideButton(part)
        case .gesture:
            return gesturePad()
        case .thumbPanel, .pointerSpeed:
            return nil
        }
    }

    /// Where the badge of a button the drawing cannot show sits: on the right edge, low
    /// (the badge shows with the view from above).
    var badgeCentre: NSPoint {
        return p(77, 97)
    }

    // MARK: - Helpers

    private func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        return NSPoint(x: x, y: y)
    }

    private func grown(_ rect: NSRect, width: CGFloat, height: CGFloat) -> NSRect {
        return rect.insetBy(dx: -rect.width * (width - 1) / 2, dy: -rect.height * (height - 1) / 2)
    }

    private func capsule(_ rect: NSRect) -> NSBezierPath {
        let radius = min(rect.width, rect.height) / 2
        return NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    }
}
