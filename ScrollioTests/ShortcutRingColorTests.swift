//
//  ShortcutRingColorTests.swift
//  ScrollioTests
//
//  The color of a place of the ring (`ShortcutRingColor`) and a picture of the user's own as
//  a key combination's icon (`ShortcutPicture`): how they are stored, what a settings file
//  may bring of them, and how the ring shows them.
//

import XCTest
@testable import Scrollio_Debug

final class ShortcutRingColorTests: XCTestCase {

    private static let keys = "custom::40:1179648"
    private let blue = ShortcutRingColor(red: 0x2F, green: 0x7B, blue: 0xFF)

    private func decoded(_ json: String) throws -> ShortcutRingSettings {
        return try JSONDecoder().decode(ShortcutRingSettings.self, from: Data(json.utf8))
    }

    private func objects(_ ring: ShortcutRingSettings) throws -> [[String: Any]] {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ring)) as? [String: Any]
        return try XCTUnwrap(object?["places"] as? [[String: Any]])
    }

    /// "color" stands beside the action, only where there is one: a ring without colors is
    /// written as before.
    func testAColorIsStoredInItsPlaceAndOnlyThere() throws {
        var ring = ShortcutRingSettings.default
        XCTAssertTrue(try objects(ring).allSatisfy { $0["color"] == nil })
        ring[1] = ring[1].colored(blue)
        ring[2] = ShortcutRingPlace.empty.colored(blue)
        let places = try objects(ring)
        XCTAssertEqual(places[1]["color"] as? String, "#2F7BFF")
        XCTAssertEqual(places[1]["action"] as? String, "screenshotSelection")
        XCTAssertEqual(places[2]["color"] as? String, "#2F7BFF", "an empty place keeps its color for what comes")
        XCTAssertEqual(places.filter { $0["color"] != nil }.count, 2)
        XCTAssertEqual(try JSONDecoder().decode(ShortcutRingSettings.self, from: JSONEncoder().encode(ring)), ring)
    }

    /// What is no color is none, and the place keeps its action.
    func testAnUnreadableColorIsNoneAndThePlaceStays() throws {
        for bad in ["\"blue\"", "\"#12345\"", "\"#1234567\"", "\"#GG0000\"", "\"2F7BFF0\"", "7", "null", "[1]", "{\"r\": 1}", "\"#２F7BF\""] {
            let ring = try decoded("{\"places\": [{\"action\": \"copy\", \"color\": \(bad)}]}")
            XCTAssertEqual(ring[0], ShortcutRingPlace(action: "copy"), bad)
        }
        XCTAssertEqual(try decoded(##"{"places": [{"action": "copy", "color": "#2f7bff"}]}"##)[0].color, blue)
    }

    /// The color is the place's: a new name, other keys, the layout in use and a suggested
    /// shortcut keep it.
    func testThePlaceKeepsItsColor() {
        let place = ShortcutRingPlace(action: Self.keys, color: blue)
        XCTAssertEqual(place.inUse.color, blue)
        XCTAssertEqual(place.taking(action: "custom::15:1179648", label: ShortcutLabel(name: "R", icon: nil)).color, blue)
        XCTAssertTrue(place.holdsTheSame(as: ShortcutRingPlace(action: Self.keys)))
        XCTAssertFalse(place.holdsTheSame(as: .empty))
        XCTAssertNotEqual(place, ShortcutRingPlace(action: Self.keys))
        XCTAssertNil(place.colored(nil).color)
    }

    /// What the row of colors shows of a ring: a color all places agree on, none, one for
    /// each, or nothing. An empty place has no say.
    func testTheRowShowsWhatThePlacesAgreeOn() {
        let ring = ShortcutRingSettings.default
        XCTAssertEqual(ShortcutRingPaint(of: ring.places), .none)
        XCTAssertEqual(ShortcutRingColor.offered.count, ShortcutRingSettings.placeCount)
        for paint in [ShortcutRingPaint.one(blue), .each, .none] {
            XCTAssertEqual(ShortcutRingPaint(of: paint.painted(ring.places)), paint)
        }
        let each = ShortcutRingPaint.each.painted(ring.places)
        XCTAssertEqual(Set(each.map(\.color)).count, 8)
        var mixed = ShortcutRingPaint.one(blue).painted(ring.places)
        mixed[3] = mixed[3].colored(nil)
        XCTAssertEqual(ShortcutRingPaint(of: mixed), .mixed)
        // One place by itself has one color; "a color for each" begins with two.
        var few: [ShortcutRingPlace] = Array(repeating: .empty, count: 8)
        few[3] = ShortcutRingSettings.default[3]
        few = ShortcutRingPaint.each.painted(few)
        XCTAssertEqual(ShortcutRingPaint(of: few), .one(ShortcutRingColor.offered[3].color))
        few[5] = ShortcutRingSettings.default[5].colored(few[5].color)
        XCTAssertEqual(ShortcutRingPaint(of: few), .each)
        XCTAssertEqual(ShortcutRingPaint.mixed.painted(mixed), mixed)
        mixed[3] = .empty
        XCTAssertEqual(ShortcutRingPaint(of: mixed), .one(blue), "the empty place does not count")
        XCTAssertEqual(ShortcutRingPaint(of: ShortcutRingPaint.one(blue).painted(Array(repeating: .empty, count: 8))), .one(blue))
    }

    /// A settings file with colors: read with the ring and with an app's own; colors alone
    /// make no action, so the sheet does not warn of any.
    func testASettingsFileCarriesColorsAndTheyAreNoAction() throws {
        let places = ShortcutRingPaint.one(blue).painted(ShortcutRingSettings.default.places)
        func json(_ places: [ShortcutRingPlace]) throws -> String {
            return String(decoding: try JSONEncoder().encode(places), as: UTF8.self)
        }
        func contents(_ settings: String) throws -> SettingsFile.Contents {
            return try SettingsFile.read(Data("""
            {"format": "scrollio-settings", "formatVersion": 1, "settings": {\(settings)}}
            """.utf8)).get()
        }
        let colored = try contents("\"\(OptionItem.Ring.Settings)\": {\"places\": \(json(places))}")
        XCTAssertEqual(colored.ring?.places, places)
        XCTAssertFalse(colored.bringsActions)
        XCTAssertEqual(colored.unknownActions, 0)
        let bad = try contents(
            "\"\(OptionItem.Ring.Settings)\": {\"places\": [{\"action\": \"missionControl\", \"color\": \"javascript:\"}]}"
        )
        XCTAssertEqual(bad.ring?[0], ShortcutRingSettings.default[0])
    }

    // MARK: How the ring shows it

    /// A colored place is filled with its color, lit or not, and its symbol is white or
    /// dark by contrast; one without turns gray while it is lit, never the accent colour.
    func testALitPlaceKeepsItsColorAndOneWithoutTurnsGray() throws {
        var ring = ShortcutRingSettings.default
        ring[2] = ring[2].colored(blue)
        let face = ShortcutRingFace(ring, looksOnDisk: false)
        XCTAssertEqual(face.colors.compactMap { $0 }.count, 1)
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                let gray = ShortcutRingArtwork.litFill.usingColorSpace(.sRGB)
                XCTAssertLessThan(gray?.saturationComponent ?? 1, 0.1, "no accent colour")
                let rest = ShortcutRingArtwork.dropFill(dark: name == .darkAqua, contrast: false).usingColorSpace(.sRGB)
                XCTAssertGreaterThan(abs((gray?.brightnessComponent ?? 0) - (rest?.brightnessComponent ?? 0)), 0.1, "it can be told apart")
            }
            for lit in [nil, 2] as [Int?] {
                let pixel = try color(of: face, lit: lit, atPlace: 2, appearance: name)
                XCTAssertEqual(pixel.redComponent, 0x2F / 255, accuracy: 0.03)
                XCTAssertEqual(pixel.blueComponent, 1, accuracy: 0.03)
            }
        }
        XCTAssertEqual(ShortcutRingArtwork.litInk(on: blue.nsColor), .white)
        let yellow = try XCTUnwrap(ShortcutRingColor.offered.first { $0.nameKey == "ring-color-yellow" })
        XCTAssertNotEqual(ShortcutRingArtwork.litInk(on: yellow.color.nsColor), .white)
        XCTAssertEqual(ShortcutRingColor(blue.nsColor), blue)
    }

    /// On glass and on the blurred material the lit place moves away from the drops beside it
    /// wherever the ring lies: lighter in dark mode, darker in light mode, and what stands in
    /// it can be read. Over the usual ground it is about the gray of the opaque drops.
    func testTheVeilOfTheLitPlaceShowsOnEveryGround() throws {
        func linear(_ value: CGFloat) -> CGFloat { return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        func luminance(_ color: NSColor) throws -> CGFloat {
            let color = try XCTUnwrap(color.usingColorSpace(.sRGB))
            return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        }
        func over(_ ground: NSColor, _ color: NSColor) throws -> NSColor {
            // (As the window server does it, on the sRGB values.)
            let ground = try XCTUnwrap(ground.usingColorSpace(.sRGB)), color = try XCTUnwrap(color.usingColorSpace(.sRGB))
            let alpha = color.alphaComponent
            return NSColor(
                srgbRed: ground.redComponent * (1 - alpha) + color.redComponent * alpha,
                green: ground.greenComponent * (1 - alpha) + color.greenComponent * alpha,
                blue: ground.blueComponent * (1 - alpha) + color.blueComponent * alpha, alpha: 1
            )
        }
        // What glass is at rest, from a black ground to a white one (measured on macOS 26).
        for (name, grounds, usual) in [(NSAppearance.Name.darkAqua, 33...99, 33), (.aqua, 172...247, 247)] {
            let dark = name == .darkAqua
            for ground in stride(from: grounds.lowerBound, through: grounds.upperBound, by: 6) {
                let rest = NSColor(srgbRed: CGFloat(ground) / 255, green: CGFloat(ground) / 255, blue: CGFloat(ground) / 255, alpha: 1)
                let lit = try over(rest, ShortcutRingArtwork.litVeil(dark: dark))
                let of = "\(name.rawValue) \(ground)"
                XCTAssertLessThan(lit.saturationComponent, 0.12, "no color")
                let values = [try luminance(rest), try luminance(lit)]
                XCTAssertEqual(values[1] > values[0], dark, of)
                XCTAssertGreaterThan(((values.max() ?? 0) + 0.05) / ((values.min() ?? 0) + 0.05), 1.4, of)
                var ink = NSColor.clear
                try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                    ink = ShortcutRingArtwork.ink(.labelColor, lit: 1, dark: dark)
                }
                let read = [try luminance(lit), try luminance(try over(lit, ink))]
                XCTAssertGreaterThan(((read.max() ?? 0) + 0.05) / ((read.min() ?? 0) + 0.05), 3, of)
            }
            let rest = NSColor(srgbRed: CGFloat(usual) / 255, green: CGFloat(usual) / 255, blue: CGFloat(usual) / 255, alpha: 1)
            let lit = try over(rest, ShortcutRingArtwork.litVeil(dark: dark))
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                let opaque = ShortcutRingArtwork.litFill.usingColorSpace(.sRGB)
                XCTAssertEqual(lit.redComponent, opaque?.redComponent ?? 0, accuracy: 0.03, "as it looked")
                XCTAssertEqual(lit.blueComponent, opaque?.blueComponent ?? 0, accuracy: 0.03)
            }
        }
    }

    /// White stands on a color only where it has 3:1 to it; else near black, which has 5:1
    /// there at least. On the colors that are offered white has some room, but on yellow.
    func testTheInkOnAColorCanBeRead() throws {
        func luminance(_ color: NSColor) throws -> CGFloat {
            let color = try XCTUnwrap(color.usingColorSpace(.sRGB))
            func linear(_ value: CGFloat) -> CGFloat { return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        }
        func contrast(_ one: NSColor, _ other: NSColor) throws -> CGFloat {
            let values = [try luminance(one), try luminance(other)].sorted()
            return (values[1] + 0.05) / (values[0] + 0.05)
        }
        let steps = stride(from: 0, through: 255, by: 51).map { UInt8($0) }
        for red in steps {
            for green in steps {
                for blue in steps {
                    let color = ShortcutRingColor(red: red, green: green, blue: blue)
                    let fill = color.nsColor, white = try contrast(fill, .white)
                    let ink = ShortcutRingArtwork.litInk(on: fill)
                    XCTAssertEqual(ink == .white, white >= 3, color.hex)
                    guard ink != .white else { continue }
                    let shown = try XCTUnwrap(fill.blended(withFraction: ink.alphaComponent, of: .black))
                    XCTAssertGreaterThan(try contrast(fill, shown), 5, color.hex)
                }
            }
        }
        for offered in ShortcutRingColor.offered where offered.nameKey != "ring-color-yellow" {
            XCTAssertGreaterThanOrEqual(try contrast(offered.color.nsColor, .white), 3.3, offered.nameKey)
            XCTAssertEqual(ShortcutRingArtwork.litInk(on: offered.color.nsColor), .white)
        }
    }

    /// The color of the drop of `place`, near its lower edge, where nothing stands on it.
    private func color(of face: ShortcutRingFace, lit: Int?, atPlace place: Int, appearance: NSAppearance.Name) throws -> NSColor {
        let side: CGFloat = 260
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )?.retagging(with: .sRGB))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        var style = ShortcutRingArtwork.Style()
        style.backdrop = .drawn
        try XCTUnwrap(NSAppearance(named: appearance)).performAsCurrentDrawingAppearance {
            ShortcutRingArtwork.draw(face, lit: lit, centre: CGPoint(x: side / 2, y: side / 2), style: style)
        }
        NSGraphicsContext.restoreGraphicsState()
        let drop = ShortcutRingDrops.settled(filled: face.filled, lit: lit).places[place]
        let x = side / 2 + drop.offset.x, y = side / 2 + drop.offset.y + drop.diameter / 2 - 6
        return try XCTUnwrap(bitmap.colorAt(x: Int(x), y: Int(y)))
    }

    /// The ring on the screen gives each drop its color: on glass a fill under what stands
    /// in it, all of it at once; elsewhere the painted body.
    func testTheRingOnScreenShowsTheColors() throws {
        var ring = ShortcutRingSettings.default
        ring[3] = ring[3].colored(blue)
        let drawn = ShortcutRingDropsView(material: .drawn)
        drawn.face = ShortcutRingFace(ring, looksOnDisk: false)
        XCTAssertEqual(drawn.bodiesView?.colors.compactMap { $0 }, [blue.nsColor])
        if #available(macOS 26.0, *) {
            let glass = ShortcutRingDropsView(material: .glass)
            glass.face = ShortcutRingFace(ring, looksOnDisk: false)
            glass.show(ShortcutRingDrops.settled(filled: glass.face.filled, lit: 1))
            let bodies = try XCTUnwrap(glass.glassBodies as? ShortcutRingGlassBodies)
            bodies.fills.forEach { $0.updateLayer() }
            XCTAssertEqual(bodies.fills[3].layer?.backgroundColor, blue.nsColor.cgColor)
            XCTAssertNil(bodies.fills[0].layer?.backgroundColor)
            XCTAssertEqual(bodies.fills[1].color, nil)
            XCTAssertNotNil(bodies.fills[1].layer?.backgroundColor, "the lit one is gray")
            // The color goes with the ring that has it.
            glass.face = ShortcutRingFace(.default, looksOnDisk: false)
            bodies.fills.forEach { $0.updateLayer() }
            XCTAssertNil(bodies.fills[3].layer?.backgroundColor)
        }
    }

    // MARK: Pictures

    /// The ring without a color, in one and in eight, each at rest and with a place pointed
    /// at: light and dark, plain and with "Increase contrast".
    func testRenderTheColors() throws {
        guard let folder = ProcessInfo.processInfo.environment["SCROLLIO_SHOTS_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCROLLIO_SHOTS_DIR to draw the pictures")
        }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        var withPicture = ShortcutRingSettings.default
        withPicture[6] = ShortcutRingPlace(
            action: Self.keys, label: ShortcutLabel(name: "Mine", icon: .picture(try XCTUnwrap(ShortcutPictureTests.picture())))
        )
        let rings = [ShortcutRingPaint.none, .one(ShortcutRingColor.offered[1].color), .each].map {
            ShortcutRingSettings(places: $0.painted(withPicture.places))
        }
        let cell: CGFloat = 270
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let size = NSSize(width: cell * 3, height: cell * 4)
            let image = NSImage(size: size, flipped: false) { rect in
                NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
                    NSColor.windowBackgroundColor.setFill()
                    rect.fill()
                    for (column, ring) in rings.enumerated() {
                        let face = ShortcutRingFace(ring, looksOnDisk: false)
                        for (row, state) in [(nil, false), (1, false), (6, false), (1, true)].enumerated() {
                            var style = ShortcutRingArtwork.Style()
                            style.backdrop = .drawn
                            style.increasesContrast = state.1
                            ShortcutRingArtwork.draw(
                                face, lit: state.0,
                                centre: CGPoint(x: cell * (CGFloat(column) + 0.5), y: size.height - cell * (CGFloat(row) + 0.5)), style: style
                            )
                        }
                    }
                }
                return true
            }
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("ring-colors-\(name).png"))
        }
    }
}

final class ShortcutPictureTests: XCTestCase {

    private static let keys = "custom::40:1179648"

    /// A PNG of `wide` × `high` pixels, a red disc on clear.
    static func png(wide: Int = 64, high: Int = 64) -> Data {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: wide, height: high)).fill()
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])!
    }

    static func picture() -> ShortcutPicture? {
        return ShortcutPicture(png: png())
    }

    private func chunk(_ name: String, _ body: Data) -> Data {
        var data = withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) }
        data.append(Data(name.utf8))
        data.append(body)
        data.append(Data(count: 4))
        return data
    }

    /// Only a small, whole PNG is a picture; what else its file carries is left out.
    func testWhatIsAPicture() throws {
        let png = Self.png()
        let picture = try XCTUnwrap(ShortcutPicture(png: png))
        XCTAssertNotNil(ShortcutPictureMaker.image(of: picture))
        XCTAssertEqual(ShortcutPicture(png: picture.png), picture, "what was kept is kept again as it is")
        XCTAssertNotNil(ShortcutPicture(png: Self.png(wide: 96, high: 96)))

        XCTAssertNil(ShortcutPicture(png: Data()))
        XCTAssertNil(ShortcutPicture(png: Data("<svg/>".utf8)))
        XCTAssertNil(ShortcutPicture(png: Self.png(wide: 97, high: 20)), "too wide")
        XCTAssertNil(ShortcutPicture(png: Self.png(wide: 20, high: 97)), "too high")
        XCTAssertNil(ShortcutPicture(png: png.dropLast(20)), "cut short")
        XCTAssertNil(ShortcutPicture(png: png + Data(count: ShortcutPicture.maximumBytes * 5)), "far too large")

        // Text, a profile and anything unknown after the header do not come in.
        var with = Data(png.prefix(33))
        with.append(chunk("tEXt", Data("Comment\0where it was taken".utf8)))
        with.append(chunk("iCCP", Data(count: 4000)))
        with.append(png.dropFirst(33))
        let cleaned = try XCTUnwrap(ShortcutPicture(png: with))
        XCTAssertEqual(cleaned, picture)
        XCTAssertNil(cleaned.png.range(of: Data("tEXt".utf8)))
        // A part that says it is longer than the file.
        var lying = Data(png.prefix(33))
        lying.append(contentsOf: [0xFF, 0xFF, 0xFF, 0xFF])
        lying.append(png.dropFirst(37))
        XCTAssertNil(ShortcutPicture(png: lying))
    }

    /// Stored inside the label, beside the name; a picture that is not fine is no icon and
    /// takes neither the name nor the keys with it.
    func testAPictureIsStoredInItsLabel() throws {
        let picture = try XCTUnwrap(Self.picture())
        let place = ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: "Lasso", icon: .picture(picture)))
        let data = try JSONEncoder().encode(place)
        XCTAssertEqual(try JSONDecoder().decode(ShortcutRingPlace.self, from: data), place)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let label = try XCTUnwrap(object["label"] as? [String: Any])
        XCTAssertEqual(Set(label.keys), ["name", "picture"])
        XCTAssertEqual(label["picture"] as? String, picture.png.base64EncodedString())

        for bad in ["AAAA", "not base 64", Self.png(wide: 200, high: 200).base64EncodedString()] {
            let json = "{\"action\": \"\(Self.keys)\", \"label\": {\"name\": \"Lasso\", \"picture\": \"\(bad)\"}}"
            let read = try JSONDecoder().decode(ShortcutRingPlace.self, from: Data(json.utf8))
            XCTAssertEqual(read, ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: "Lasso", icon: nil)))
            let alone = "{\"action\": \"\(Self.keys)\", \"label\": {\"picture\": \"\(bad)\"}}"
            XCTAssertEqual(
                try JSONDecoder().decode(ShortcutRingPlace.self, from: Data(alone.utf8)), ShortcutRingPlace(action: Self.keys)
            )
        }
        // The largest there can be stays under the limit, and 300 of them under a file's.
        XCTAssertLessThan(96 * 96 * 4 + 96, ShortcutPicture.maximumBytes)
        XCTAssertLessThan(300 * ShortcutPicture.maximumBytes * 4 / 3, SettingsFile.maximumFileSize)
    }

    /// A chosen file becomes a small copy: whole, at most 96 pixels, never larger than it was.
    func testAFileBecomesASmallCopy() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func made(_ data: Data, _ name: String) throws -> NSSize? {
            let url = folder.appendingPathComponent(name)
            try data.write(to: url)
            return ShortcutPictureMaker.read(url).picture.flatMap { ShortcutPictureMaker.image(of: $0) }?.size
        }
        // (An image's size is half its pixels.)
        XCTAssertEqual(try made(Self.png(wide: 400, high: 200), "wide.png"), NSSize(width: 48, height: 24))
        XCTAssertEqual(try made(Self.png(wide: 20, high: 20), "small.png"), NSSize(width: 10, height: 10))
        let jpeg = try XCTUnwrap(NSBitmapImageRep(data: Self.png(wide: 300, high: 300))?.representation(using: .jpeg, properties: [:]))
        XCTAssertEqual(try made(jpeg, "photo.jpg"), NSSize(width: 48, height: 48))
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"12\"><rect width=\"24\" height=\"12\" fill=\"#f00\"/></svg>"
        XCTAssertEqual(try made(Data(svg.utf8), "logo.svg"), NSSize(width: 48, height: 24), "a drawing has no size of its own")
        let pdf = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 200, height: 100)
        let context = try XCTUnwrap(CGDataConsumer(data: pdf).flatMap { CGContext(consumer: $0, mediaBox: &box, nil) })
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        context.endPDFPage()
        context.closePDF()
        XCTAssertEqual(try made(pdf as Data, "page.pdf"), NSSize(width: 48, height: 24))
        XCTAssertNil(try made(Data("hello".utf8), "text.png"))
        XCTAssertNil(try made(Self.png(), "picture.txt"), "not by its name")
        XCTAssertFalse(ShortcutPictureMaker.takes(URL(string: "https://example.com/a.png")!))
    }

    /// A file or a picture too large for an icon is not read, whatever it holds.
    func testAFileThatIsTooLargeIsRefused() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let long = folder.appendingPathComponent("long.png")
        try Self.png().write(to: long)
        XCTAssertNotNil(ShortcutPictureMaker.read(long).picture)
        let handle = try FileHandle(forWritingTo: long)
        try handle.truncate(atOffset: UInt64(ShortcutPictureMaker.maximumFileSize) + 1)
        try handle.close()
        XCTAssertEqual(ShortcutPictureMaker.read(long), .tooLarge)

        // One bit for each pixel: many of them in a small file.
        func plain(_ side: Int) throws -> URL {
            let row = (side + 7) / 8
            let provider = try XCTUnwrap(CGDataProvider(data: Data(count: row * side) as CFData))
            let image = try XCTUnwrap(CGImage(
                width: side, height: side, bitsPerComponent: 1, bitsPerPixel: 1, bytesPerRow: row, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
            ))
            let url = folder.appendingPathComponent("plain-\(side).png")
            let file = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(file, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(file))
            return url
        }
        XCTAssertNotNil(ShortcutPictureMaker.read(try plain(1_000)).picture)
        XCTAssertEqual(ShortcutPictureMaker.read(try plain(8_200)), .tooLarge)
    }

    /// A picture in one color on clear ground is drawn in the ink of its place; the label
    /// says so, and only then. One with two colors, or without clear ground, keeps its own.
    func testAPictureInOneColorIsDrawnInTheInkOfItsPlace() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func made(_ body: String) throws -> ShortcutPicture {
            let url = folder.appendingPathComponent("\(UUID().uuidString).svg")
            try Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\">\(body)</svg>".utf8).write(to: url)
            return try XCTUnwrap(ShortcutPictureMaker.read(url).picture)
        }
        let disc = try made("<circle cx=\"12\" cy=\"12\" r=\"9\"/>")
        XCTAssertTrue(disc.isOneColored)
        XCTAssertTrue(try made("<path d=\"M4 4 L20 20 M20 4 L4 20\" stroke=\"#123456\" stroke-width=\"1.5\"/>").isOneColored, "thin and slanted, a blue that is nearly black")
        XCTAssertTrue(try made("<circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"#fff\"/>").isOneColored, "white")
        XCTAssertFalse(try made("<circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"#e01e1e\"/>").isOneColored, "a red logo stays red")
        XCTAssertFalse(try made("<circle cx=\"12\" cy=\"12\" r=\"9\"/><circle cx=\"12\" cy=\"12\" r=\"3\" fill=\"#f00\"/>").isOneColored)
        XCTAssertFalse(try made("<rect width=\"24\" height=\"24\"/>").isOneColored, "no clear ground: it would be a blot")

        // Stored beside the picture; what is no yes is a no, and never fails the label.
        let place = ShortcutRingPlace(action: Self.keys, label: ShortcutLabel(name: nil, icon: .picture(disc)))
        let data = try JSONEncoder().encode(place)
        XCTAssertEqual(try JSONDecoder().decode(ShortcutRingPlace.self, from: data), place)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual((object["label"] as? [String: Any])?["oneColor"] as? Bool, true)
        for (value, isOneColored) in [("true", true), ("false", false), ("1", false), ("\"yes\"", false), ("null", false), ("[]", false)] {
            let json = "{\"picture\": \"\(disc.stored)\", \"oneColor\": \(value)}"
            let label = try JSONDecoder().decode(ShortcutLabel.self, from: Data(json.utf8))
            guard case .picture(let read)? = label.icon else { return XCTFail(value) }
            XCTAssertEqual(read.isOneColored, isOneColored, value)
            XCTAssertEqual(read.png, disc.png)
        }

        // Drawn: the middle of the disc in the ink given, the corner clear; as it was when it
        // is not one of these.
        func middle(_ picture: ShortcutPicture, ink: NSColor) throws -> NSColor {
            let bitmap = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 48, pixelsHigh: 48, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            let image = try XCTUnwrap(ShortcutPictureMaker.image(of: picture))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            ShortcutPictureMaker.draw(image, in: NSRect(x: 0, y: 0, width: 48, height: 48), ink: ink)
            NSGraphicsContext.restoreGraphicsState()
            XCTAssertLessThan(bitmap.colorAt(x: 1, y: 1)?.alphaComponent ?? 1, 0.05)
            return try XCTUnwrap(bitmap.colorAt(x: 24, y: 24)?.usingColorSpace(.deviceRGB))
        }
        XCTAssertGreaterThan(try middle(disc, ink: .white).brightnessComponent, 0.95)
        XCTAssertLessThan(try middle(disc, ink: .black).brightnessComponent, 0.05)
        let own = try XCTUnwrap(ShortcutPicture(png: disc.png))
        XCTAssertNotEqual(own, disc)
        XCTAssertLessThan(try middle(own, ink: .white).brightnessComponent, 0.05, "its own black")
        XCTAssertEqual(ShortcutIconSet.image(of: .picture(disc))?.isTemplate, true, "a row tints it as a symbol")
        XCTAssertEqual(ShortcutIconSet.image(of: .picture(own))?.isTemplate, false)
    }

    /// A white icon on clear ground is one in one color at every size: the small copy's soft
    /// edges must not take on the black that lies, unseen, under the clear ground.
    func testAWhiteIconStaysWhiteAtEverySize() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for side in [48, 96, 256, 512, 1024, 4096] {
            for thin in [false, true] {
                let bitmap = try XCTUnwrap(NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
                ))
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                NSColor.white.set()
                let ring = NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: CGFloat(side) / 8, dy: CGFloat(side) / 8))
                ring.lineWidth = CGFloat(side) / 40
                if thin { ring.stroke() } else { ring.fill() }
                NSGraphicsContext.restoreGraphicsState()
                let url = folder.appendingPathComponent("white-\(side)-\(thin).png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
                XCTAssertEqual(ShortcutPictureMaker.read(url).picture?.isOneColored, true, "\(side) pixels, thin: \(thin)")
            }
        }
    }

    /// A picture that shows nothing is no icon: all clear, or an SVG with nothing macOS draws.
    func testAPictureThatShowsNothingIsRefused() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clear = folder.appendingPathComponent("clear.png"), svg = folder.appendingPathComponent("empty.svg")
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: clear)
        try Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\"><foreignObject width=\"24\" height=\"24\"/></svg>".utf8).write(to: svg)
        XCTAssertEqual(ShortcutPictureMaker.read(clear), .unusable)
        XCTAssertEqual(ShortcutPictureMaker.read(svg), .unusable)
        XCTAssertEqual(ShortcutPictureMaker.read(folder.appendingPathComponent("none.png")), .unusable)
    }

    /// The picture stands in the place of the ring, in a row's pull-down and in the gesture
    /// preview, where a symbol would.
    func testThePictureIsShownWhereASymbolWouldBe() throws {
        let picture = try XCTUnwrap(Self.picture())
        let label = try XCTUnwrap(ShortcutLabel(name: "Lasso", icon: .picture(picture)))
        let place = ShortcutRingFace.place(ShortcutRingPlace(action: Self.keys, label: label), looksOnDisk: false)
        XCTAssertNotNil(place.image)
        XCTAssertTrue(place.isPicture)
        XCTAssertEqual(place.glyphs, [])
        XCTAssertEqual(place.title, "Lasso")
        let shown = ActionDisplayResolver().resolve(state: .customBinding(name: Self.keys, label: label))
        XCTAssertNotNil(shown.image)
        XCTAssertNil(shown.glyph)
        XCTAssertEqual(GesturePreviewEffect(action: GestureAction(action: Self.keys, label: label)), .pulsePicture(picture))
        XCTAssertEqual(
            ShortcutPictureMaker.fitted(NSSize(width: 40, height: 20), in: NSRect(x: 0, y: 0, width: 20, height: 20)),
            NSRect(x: 0, y: 5, width: 20, height: 10)
        )
    }
}
