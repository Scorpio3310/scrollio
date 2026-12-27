// Makes the picture of the languages for a version's release notes: the greeting of the Welcome
// Guide in each of them, two columns on one card, on the violet backdrop of card.swift.
//
//     swift -O assets/releases/greetings.swift <picture.png> <X,Y,W,H> <capture.png>...
//
// The captures are the guide's first step in light appearance, one per language, as the render
// tests write it at 2x (`guide-1-welcome-mx-master-4-light.png`); X,Y,W,H is the place of the
// title and of the line under it, with some room: what is empty above and below the text is cut
// off, so that the text stands in the middle between two lines. The first half of the captures
// is the left column.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}
var arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 3 else { fail("usage: swift -O greetings.swift <picture.png> <X,Y,W,H> <capture.png>...") }
let output = arguments.removeFirst()
let values = arguments.removeFirst().split(separator: ",").compactMap { Double($0) }
guard values.count == 4 else { fail("Expected X,Y,W,H") }
let place = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
let captured: [CGImage] = arguments.map { path in
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let capture = CGImageSourceCreateImageAtIndex(source, 0, nil), let piece = capture.cropping(to: place) else { fail("Cannot read \(path)") }
    return piece
}
func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
}

/// The first and the last row of a piece with something else than its paper.
func inked(_ piece: CGImage) -> (top: Int, bottom: Int) {
    let w = piece.width, h = piece.height
    var gray = [UInt8](repeating: 0, count: w * h)
    CGContext(data: &gray, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        .draw(piece, in: CGRect(x: 0, y: 0, width: w, height: h))
    let rows = (0..<h).filter { y in (0..<w).contains { abs(Int(gray[y * w + $0]) - Int(gray[0])) > 60 } }
    guard let top = rows.first, let bottom = rows.last else { fail("The place is empty") }
    return (top, bottom)
}
// (One cut for all, by the text in the middle of the list: every title stands on the same line.)
let inks = captured.map(inked)
let top = inks.map(\.top).sorted()[inks.count / 2], bottom = inks.map(\.bottom).sorted()[inks.count / 2]
let spare = 12   // for what is higher or lower than most (an accent, a Chinese character)
let cut = CGRect(x: 0, y: max(0, top - spare), width: Int(place.width), height: bottom - top + 1 + 2 * spare)
let pieces = captured.map { $0.cropping(to: cut)! }

let room = 80.0, width = 1200.0, inset = 32.0, gap = 38.0
let rows = (pieces.count + 1) / 2
let column = (width - 2 * room) / 2
let scale = min(1, column / place.width)
let height = Double(pieces[0].height) * scale
let card = CGRect(x: room, y: room, width: width - 2 * room, height: (2 * inset + Double(rows) * height + Double(rows - 1) * gap).rounded())
let size = CGSize(width: width, height: card.maxY + room)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.interpolationQuality = .high
context.translateBy(x: 0, y: size.height)
context.scaleBy(x: 1, y: -1)
let shades = CGGradient(colorsSpace: space, colors: [color(0x7A5CC8), color(0x4A2F98)] as CFArray, locations: [0, 1])!
context.drawLinearGradient(shades, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])

// The card, in the colour of the captures.
guard let sample = pieces[0].cropping(to: CGRect(x: 2, y: 2, width: 1, height: 1)) else { fail("The place is empty") }
var pixel = [UInt8](repeating: 0, count: 4)
CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    .draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -14), blur: 44, color: color(0x140A33, 0.45))
context.addPath(CGPath(roundedRect: card, cornerWidth: 28, cornerHeight: 28, transform: nil))
context.setFillColor(color(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2])))
context.fillPath()
context.restoreGState()

for (index, piece) in pieces.enumerated() {
    let row = index % rows
    let frame = CGRect(x: card.minX + (index < rows ? 0 : column), y: card.minY + inset + Double(row) * (height + gap), width: column, height: height)
    context.saveGState()
    context.translateBy(x: frame.minX, y: frame.maxY)
    context.scaleBy(x: 1, y: -1)
    context.draw(piece, in: CGRect(origin: .zero, size: frame.size))
    context.restoreGState()
    if row > 0 {   // a hairline between two languages
        context.setFillColor(color(0x000000, 0.08))
        context.fill(CGRect(x: frame.minX + 60, y: frame.minY - gap / 2 - 1, width: column - 120, height: 2))
    }
}

guard let picture = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fail("Cannot write \(output)") }
CGImageDestinationAddImage(destination, picture, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
guard CGImageDestinationFinalize(destination) else { fail("Cannot write \(output)") }
print("\(output): \(picture.width)×\(picture.height)")
