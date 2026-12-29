//
//  ShortcutPictureMaker.swift
//  Scrollio
//
//  Makes the small copy of a picture the user chose for a key combination
//  (`ShortcutPicture`), and the image the app draws of one.
//
//  A PNG, a JPEG, a HEIC, an SVG or a PDF (its first page), from a file of the user's own
//  Mac, chosen in an open panel or dropped on the icons. It is drawn once, upright and
//  whole, into at most 96 × 96 pixels of sRGB, never larger than it is, and written as PNG;
//  the file is not kept and not looked at again.
//

import Cocoa
import UniformTypeIdentifiers

enum ShortcutPictureMaker {

    /// What "Your Picture…" and a drop take.
    static let contentTypes: [UTType] = [.png, .jpeg, .heic, .svg, .pdf]

    /// A file larger than this is no icon: it is not read.
    static let maximumFileSize = 64 * 1024 * 1024

    /// Whether the file at `url` is of a kind that is taken (by its name's ending).
    static func takes(_ url: URL) -> Bool {
        guard url.isFileURL, let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return contentTypes.contains { type.conforms(to: $0) }
    }

    /// The small copy of the picture in the file at `url`; nil when it holds none that can
    /// be drawn.
    static func picture(contentsOf url: URL) -> ShortcutPicture? {
        guard takes(url), let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize, size <= maximumFileSize,
              let data = try? Data(contentsOf: url) else { return nil }
        return picture(from: data)
    }

    /// The same of a file's contents.
    static func picture(from data: Data) -> ShortcutPicture? {
        let side = ShortcutPicture.maximumSide
        // A photograph is made small while it is read, never decoded whole.
        if let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
           (CGImageSourceGetType(source) as String?).flatMap({ UTType($0) })?.conforms(to: .pdf) != true,
           let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
               kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
               kCGImageSourceThumbnailMaxPixelSize: side,
           ] as CFDictionary) {
            return drawn(wide: small.width, high: small.height) { context, rect in
                context.draw(small, in: rect)
            }
        }
        // An SVG or a PDF has no pixels of its own: as large as a copy may be.
        guard let image = NSImage(data: data), image.isValid, image.size.width > 0, image.size.height > 0,
              image.size.width.isFinite, image.size.height.isFinite else { return nil }
        let scale = CGFloat(side) / max(image.size.width, image.size.height)
        return drawn(
            wide: max(1, Int((image.size.width * scale).rounded())), high: max(1, Int((image.size.height * scale).rounded()))
        ) { context, rect in
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    private static func drawn(wide: Int, high: Int, _ draw: (CGContext, CGRect) -> Void) -> ShortcutPicture? {
        let side = ShortcutPicture.maximumSide
        guard (1...side).contains(wide), (1...side).contains(high), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.interpolationQuality = .high
        draw(context, CGRect(x: 0, y: 0, width: wide, height: high))
        guard let image = context.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return nil }
        return ShortcutPicture(png: png)
    }

    // MARK: Showing one

    private static let images: NSCache<NSData, NSImage> = {
        let cache = NSCache<NSData, NSImage>()
        cache.countLimit = 64
        return cache
    }()

    /// The picture, decoded now and kept, at half its pixels in points (as sharp as a Retina
    /// screen shows it); nil when its data is no picture after all.
    static func image(of picture: ShortcutPicture) -> NSImage? {
        let key = picture.png as NSData
        if let known = images.object(forKey: key) { return known }
        guard let source = CGImageSourceCreateWithData(key, nil),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, [
                  kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: decoded, size: NSSize(width: CGFloat(decoded.width) / 2, height: CGFloat(decoded.height) / 2))
        images.setObject(image, forKey: key)
        return image
    }

    /// `size` made to fit a square of `side` whole, in its middle.
    static func fitted(_ size: NSSize, in rect: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let shown = NSSize(width: size.width * scale, height: size.height * scale)
        return NSRect(x: rect.midX - shown.width / 2, y: rect.midY - shown.height / 2, width: shown.width, height: shown.height)
    }

    /// Draws `image` whole in the middle of `rect`, its corners a little round.
    static func draw(_ image: NSImage, in rect: NSRect) {
        let shown = fitted(image.size, in: rect)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let radius = rect.width * 0.14
        NSBezierPath(roundedRect: shown, xRadius: radius, yRadius: radius).addClip()
        image.draw(
            in: shown, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        )
    }
}
