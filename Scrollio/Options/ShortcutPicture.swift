//
//  ShortcutPicture.swift
//  Scrollio
//
//  A picture of the user's own as the icon of a recorded key combination
//  (`ShortcutLabel.Icon.picture`): a small PNG that is stored itself, not the path it came
//  from, so it is there when the file is gone and travels with a settings file.
//
//  Whatever comes in, from the preferences or from a settings file of anywhere, is looked
//  at before anything decodes it (`init(png:)`): a PNG by its signature, no larger than
//  `maximumBytes`, no more than `maximumSide` pixels wide and high, its parts whole and in
//  their order. Only the parts that hold the picture are kept: text, a camera's data, a
//  color profile and an animation's further frames are left out. What does not pass is no
//  picture. `ShortcutPictureMaker` (`Keys/`) makes one from a file, and says then whether it
//  is all in one color.
//

import Foundation

struct ShortcutPicture: Equatable, Hashable {

    /// The widest and highest a picture is, in pixels: twice what the ring shows of it on
    /// a Retina screen while its place is lit.
    static let maximumSide = 96
    /// The most bytes a picture takes: every PNG of 96 × 96 pixels fits (four bytes for
    /// each, if nothing of it can be made smaller).
    static let maximumBytes = 40 * 1024

    let png: Data
    /// One color on clear ground (the usual black icon): it stands in the color of the text
    /// around it, as a symbol does, so it can be seen in dark mode and on any color.
    let isOneColored: Bool

    /// Nil when `data` is not such a PNG.
    init?(png data: Data, isOneColored: Bool = false) {
        guard let kept = Self.checked(data) else { return nil }
        png = kept
        self.isOneColored = isOneColored
    }

    private static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    /// What a still picture needs, and how its colors are meant in a few bytes. The others
    /// (iCCP, zTXt, iTXt …) hold compressed data of any size.
    private static let keptChunks: Set<String> = [
        "IHDR", "PLTE", "tRNS", "IDAT", "IEND", "sRGB", "gAMA", "cHRM", "sBIT", "pHYs",
    ]

    /// `data` with only the chunks above; nil when it is not a small, whole PNG.
    private static func checked(_ data: Data) -> Data? {
        // (Checked again at the end: what is left out may be what made it too large, but
        // never more than this is walked through.)
        guard data.count > signature.count, data.count <= 4 * maximumBytes else { return nil }
        let bytes = [UInt8](data)
        guard Array(bytes.prefix(signature.count)) == signature else { return nil }
        func number(at index: Int) -> Int {
            return bytes[index..<index + 4].reduce(0) { $0 << 8 | Int($1) }
        }
        var kept = Data(signature)
        var position = signature.count
        var isFirst = true
        var hasPixels = false
        while position + 12 <= bytes.count {
            let length = number(at: position)
            let end = position + 12 + length
            guard length <= bytes.count, end <= bytes.count,
                  let name = String(bytes: bytes[position + 4..<position + 8], encoding: .ascii) else { return nil }
            if isFirst {
                guard name == "IHDR", length == 13 else { return nil }
                let wide = number(at: position + 8), high = number(at: position + 12)
                guard (1...maximumSide).contains(wide), (1...maximumSide).contains(high) else { return nil }
                isFirst = false
            } else if name == "IHDR" {
                return nil
            }
            if name == "IDAT" { hasPixels = true }
            if keptChunks.contains(name) {
                kept.append(contentsOf: bytes[position..<end])
            }
            position = end
            if name == "IEND" {
                return hasPixels && kept.count <= maximumBytes ? kept : nil
            }
        }
        return nil
    }

    // MARK: As it is stored

    /// The PNG in Base64.
    var stored: String {
        return png.base64EncodedString()
    }

    init?(stored text: String, isOneColored: Bool = false) {
        // (Not decoded at all when it is too long to be one.)
        guard text.utf8.count <= 4 * Self.maximumBytes / 3 + 4, let data = Data(base64Encoded: text) else { return nil }
        self.init(png: data, isOneColored: isOneColored)
    }
}
