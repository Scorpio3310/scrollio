// Makes a picture for a version's release notes: parts of a capture of a pane or a sheet, one
// under the other on a card, on the violet backdrop of the README's pictures, with a ring around
// what is new.
//
//     swift -O assets/releases/card.swift <picture.png> <capture.png> <X,Y,W,H>... [--ring X,Y,W,H] [--open]
//
// The capture is what the render tests write at 2x (`PreferencesWindowRenderTests`), in light
// appearance: one picture serves a light and a dark page, as the backdrop is its own. X,Y,W,H are
// pixels of the capture from its top left corner; the parts have one width. The ring's too: it
// goes around that place where a part shows it. The picture is 1200 pixels wide, twice what a
// page or the update window shows it at, and a part is never made larger than it was captured.
// --open: the last part ends in the middle of a box, so the card ends with it, without a margin.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}
func rect(_ text: String) -> CGRect {
    let values = text.split(separator: ",").compactMap { Double($0) }
    guard values.count == 4 else { fail("Expected X,Y,W,H in \(text)") }
    return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
}
var arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 3 else { fail("usage: swift -O card.swift <picture.png> <capture.png> <X,Y,W,H>... [--ring X,Y,W,H]") }
let output = arguments.removeFirst(), input = arguments.removeFirst()
var parts: [CGRect] = [], ring: CGRect?, open = false
while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    if argument == "--ring" {
        guard !arguments.isEmpty else { fail("--ring needs X,Y,W,H") }
        ring = rect(arguments.removeFirst())
    } else if argument == "--open" {
        open = true
    } else {
        parts.append(rect(argument))
    }
}
guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: input) as CFURL, nil),
      let capture = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("Cannot read \(input)") }
guard let first = parts.first, parts.allSatisfy({ $0.width == first.width }) else { fail("The parts need one width") }
let whole = CGRect(x: 0, y: 0, width: capture.width, height: capture.height)
guard parts.allSatisfy(whole.contains) else { fail("A part runs off the capture (\(capture.width)×\(capture.height))") }

let room = 80.0, width = 1200.0, inset = 20.0   // the room around the card; the card's own margin above and below
let scale = min(1, (width - 2 * room) / first.width)
let inside = parts.reduce(0) { $0 + $1.height } * scale
let card = CGRect(x: ((width - first.width * scale) / 2).rounded(), y: room, width: (first.width * scale).rounded(), height: (inside + (open ? 1 : 2) * inset).rounded())
let size = CGSize(width: width, height: card.maxY + room)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.interpolationQuality = .high
func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
}
// y goes down from here on, as in the capture.
context.translateBy(x: 0, y: size.height)
context.scaleBy(x: 1, y: -1)
let shades = CGGradient(colorsSpace: space, colors: [color(0x7A5CC8), color(0x4A2F98)] as CFArray, locations: [0, 1])!
// (Straight down: a row of one colour costs next to nothing in the file.)
context.drawLinearGradient(shades, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])

// The card, in the colour of the capture's own top left pixel, with its shadow.
let shape = CGPath(roundedRect: card, cornerWidth: 28, cornerHeight: 28, transform: nil)
guard let sample = capture.cropping(to: CGRect(x: first.minX + 6, y: first.minY + 2, width: 1, height: 1)) else { fail("Cannot read \(input)") }
var pixel = [UInt8](repeating: 0, count: 4)
CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    .draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
let paper = color(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -14), blur: 44, color: color(0x140A33, 0.45))
context.addPath(shape)
context.setFillColor(paper)
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(shape)
context.clip()
var top = card.minY + inset
var ringFrame: CGRect?
for part in parts {
    let frame = CGRect(x: card.minX, y: top, width: card.width, height: part.height * scale)
    context.saveGState()
    context.translateBy(x: frame.minX, y: frame.maxY)
    context.scaleBy(x: 1, y: -1)
    context.draw(capture.cropping(to: part)!, in: CGRect(origin: .zero, size: frame.size))
    context.restoreGState()
    if let ring, part.contains(CGPoint(x: ring.midX, y: ring.midY)) {
        ringFrame = CGRect(x: frame.minX + (ring.minX - part.minX) * scale, y: frame.minY + (ring.minY - part.minY) * scale,
                           width: ring.width * scale, height: ring.height * scale)
    }
    top = frame.maxY
}
context.restoreGState()
if ring != nil && ringFrame == nil { fail("No part shows the ring's place") }
if let ringFrame {
    context.addPath(CGPath(roundedRect: ringFrame, cornerWidth: 20, cornerHeight: 20, transform: nil))
    context.setStrokeColor(color(0x7C4DFF))
    context.setLineWidth(6)
    context.strokePath()
}

guard let picture = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fail("Cannot write \(output)") }
CGImageDestinationAddImage(destination, picture, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
guard CGImageDestinationFinalize(destination) else { fail("Cannot write \(output)") }
print("\(output): \(picture.width)×\(picture.height)")
