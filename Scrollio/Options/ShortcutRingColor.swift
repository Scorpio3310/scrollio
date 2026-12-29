//
//  ShortcutRingColor.swift
//  Scrollio
//
//  The color a place of a Shortcut Ring can have. A ring has none by default: its drops
//  are what the system's material makes of them. A color belongs to the place, not to what
//  the place holds: another action in it keeps the color, a swap takes it along.
//
//  Stored in the place, under "color", and only when there is one:
//
//      {"action": "copy", "color": "#2F7BFF"}
//
//  Six hexadecimal digits of sRGB after a "#". Anything else is no color and never fails
//  the place it stands in. A version from before colors ignores the key. Do not rename it.
//

import Foundation

struct ShortcutRingColor: Equatable, Hashable, Codable {

    let red: UInt8
    let green: UInt8
    let blue: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// "#2F7BFF" (small letters too); nil for anything else.
    init?(hex: String) {
        let digits = Array(hex.utf8)
        guard digits.count == 7, digits[0] == UInt8(ascii: "#") else { return nil }
        var value: UInt32 = 0
        for digit in digits.dropFirst() {
            let number: UInt8
            switch digit {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): number = digit - UInt8(ascii: "0")
            case UInt8(ascii: "A")...UInt8(ascii: "F"): number = digit - UInt8(ascii: "A") + 10
            case UInt8(ascii: "a")...UInt8(ascii: "f"): number = digit - UInt8(ascii: "a") + 10
            default: return nil
            }
            value = value << 4 | UInt32(number)
        }
        self.init(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    /// As it is stored: "#2F7BFF".
    var hex: String {
        return String(format: "#%02X%02X%02X", red, green, blue)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let color = ShortcutRingColor(hex: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a color")
        }
        self = color
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(hex)
    }

    // MARK: The colors that are offered

    /// One of the eight colors of the row, with the catalog key of its name.
    struct Offered: Equatable {
        let color: ShortcutRingColor
        let nameKey: String
    }

    /// As many as the ring has places: "A Color for Each" gives them out clockwise from the
    /// top. Only what is offered: a stored color may be any. White stands on all but yellow
    /// with some room (3.3:1 and more, `ShortcutRingArtwork.litInk(on:)`).
    static let offered: [Offered] = [
        Offered(color: ShortcutRingColor(red: 0x2F, green: 0x7B, blue: 0xFF), nameKey: "ring-color-blue"),
        Offered(color: ShortcutRingColor(red: 0x8B, green: 0x45, blue: 0xD9), nameKey: "ring-color-purple"),
        Offered(color: ShortcutRingColor(red: 0xE6, green: 0x3F, blue: 0x8C), nameKey: "ring-color-pink"),
        Offered(color: ShortcutRingColor(red: 0xE0, green: 0x34, blue: 0x2B), nameKey: "ring-color-red"),
        Offered(color: ShortcutRingColor(red: 0xDE, green: 0x6E, blue: 0x0C), nameKey: "ring-color-orange"),
        Offered(color: ShortcutRingColor(red: 0xF2, green: 0xC2, blue: 0x00), nameKey: "ring-color-yellow"),
        Offered(color: ShortcutRingColor(red: 0x2F, green: 0x9E, blue: 0x44), nameKey: "ring-color-green"),
        Offered(color: ShortcutRingColor(red: 0x10, green: 0x9C, blue: 0x9C), nameKey: "ring-color-teal"),
    ]
}

/// What the row of colors shows of a whole ring, or gives to one.
enum ShortcutRingPaint: Equatable {
    /// No place has a color.
    case none
    /// Every place has this one.
    case one(ShortcutRingColor)
    /// Every place has the one of the eight that "A Color for Each" gives it.
    case each
    /// Anything else: nothing of the row is chosen.
    case mixed

    /// What `places` agree on. An empty place shows no color, so it has no say, as long as
    /// one place holds something. One place by itself is not "a color for each".
    init(of places: [ShortcutRingPlace]) {
        let all = Array(places.enumerated())
        let held = all.filter { $0.element.runs }
        let counted = held.isEmpty ? all : held
        guard let first = counted.first else {
            self = .none
            return
        }
        if counted.allSatisfy({ $0.element.color == first.element.color }) {
            self = first.element.color.map { .one($0) } ?? .none
        } else if counted.count > 1, counted.allSatisfy({ $0.element.color == Self.each(at: $0.offset) }) {
            self = .each
        } else {
            self = .mixed
        }
    }

    private static func each(at place: Int) -> ShortcutRingColor {
        return ShortcutRingColor.offered[place % ShortcutRingColor.offered.count].color
    }

    /// `places` painted with it, the empty ones too (what is put there later has the ring's
    /// color). `.mixed` changes nothing.
    func painted(_ places: [ShortcutRingPlace]) -> [ShortcutRingPlace] {
        return places.enumerated().map { index, place in
            switch self {
            case .none: return place.colored(nil)
            case .one(let color): return place.colored(color)
            case .each: return place.colored(Self.each(at: index))
            case .mixed: return place
            }
        }
    }
}
