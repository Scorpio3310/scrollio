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
//  The file is read and drawn away from the main thread, which serves the event taps
//  (`make`): a slow disk or a drawing with a thousand paths must not hold the pointer. A
//  photograph is made small by ImageIO while it is read, never decoded whole.
//

import Cocoa
import UniformTypeIdentifiers

enum ShortcutPictureMaker {

    /// What "Your Picture…" and a drop take.
    static let contentTypes: [UTType] = [.png, .jpeg, .heic, .svg, .pdf]

    /// A file larger than this is no icon: it is not read.
    static let maximumFileSize = 64 * 1024 * 1024
    /// Nor is a picture with more pixels than this (a small file can hold a great many).
    static let maximumPixels = 64_000_000

    /// Whether the file at `url` is of a kind that is taken (by its name's ending).
    static func takes(_ url: URL) -> Bool {
        guard url.isFileURL, let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return contentTypes.contains { type.conforms(to: $0) }
    }

    /// The small copy of the picture in the file at `url`, made away from the main thread and
    /// handed over on it; nil when the file holds none that can be drawn, or is too large.
    static func make(contentsOf url: URL, _ done: @escaping (ShortcutPicture?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let picture = autoreleasepool { picture(contentsOf: url) }
            DispatchQueue.main.async { done(picture) }
        }
    }

    /// The same, here and now: not for the main thread.
    static func picture(contentsOf chosen: URL) -> ShortcutPicture? {
        // (A URL keeps the size it was asked for before; the file may have grown since.)
        var url = chosen
        url.removeAllCachedResourceValues()
        guard takes(url), let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize, size <= maximumFileSize else { return nil }
        let isDrawing = UTType(filenameExtension: url.pathExtension).map { $0.conforms(to: .svg) || $0.conforms(to: .pdf) }
        return isDrawing == true ? drawing(at: url) : photograph(at: url)
    }

    /// A file of pixels: its small copy is made while it is read.
    private static func photograph(at url: URL) -> ShortcutPicture? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              // (Its header says how large it is, before anything is decoded.)
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let wide = properties[kCGImagePropertyPixelWidth] as? Int, let high = properties[kCGImagePropertyPixelHeight] as? Int,
              wide > 0, high > 0, wide <= maximumPixels / high,
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: ShortcutPicture.maximumSide,
              ] as CFDictionary) else { return nil }
        return drawn(wide: small.width, high: small.height) { context, rect in
            context.draw(small, in: rect)
        }
    }

    /// An SVG or a PDF has no pixels of its own: as large as a copy may be.
    private static func drawing(at url: URL) -> ShortcutPicture? {
        guard let data = try? Data(contentsOf: url), let image = NSImage(data: data), image.isValid,
              image.size.width > 0, image.size.height > 0, image.size.width.isFinite, image.size.height.isFinite else { return nil }
        let scale = CGFloat(ShortcutPicture.maximumSide) / max(image.size.width, image.size.height)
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
        return ShortcutPicture(png: png, isOneColored: isOneColored(context))
    }

    /// Whether what was drawn is one color on clear ground, and that color is black, white, a
    /// gray, or so dark that a dark ring would hide it: at least a fiftieth of it is clear, and everything that can be seen has the
    /// same color, a little apart at most (an edge is as clear as it is soft, not another
    /// color). A logo all in red or blue is not one: its color is what it is known by.
    private static func isOneColored(_ context: CGContext) -> Bool {
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        let farthestApart = 24
        var clear = 0
        var least = [255, 255, 255], most = [0, 0, 0]
        for y in 0..<context.height {
            for x in 0..<context.width {
                let pixel = bytes + y * context.bytesPerRow + x * 4
                let alpha = Int(pixel[3])
                if alpha < 16 { clear += 1 }
                // (The color of what is hardly there cannot be told.)
                guard alpha >= 64 else { continue }
                for channel in 0..<3 {
                    let value = min(255, Int(pixel[channel]) * 255 / alpha)
                    least[channel] = min(least[channel], value)
                    most[channel] = max(most[channel], value)
                    if most[channel] - least[channel] > farthestApart { return false }
                }
            }
        }
        guard most[0] >= least[0], clear * 50 >= context.width * context.height else { return false }
        let strongest = most.max() ?? 0
        return strongest - (least.min() ?? 0) <= farthestApart || strongest <= 96
    }

    // MARK: Showing one

    /// By whether they are in one color, then by their data.
    private static let images: [Bool: NSCache<NSData, NSImage>] = {
        func cache() -> NSCache<NSData, NSImage> {
            let cache = NSCache<NSData, NSImage>()
            cache.countLimit = 64
            return cache
        }
        return [false: cache(), true: cache()]
    }()

    /// The picture, decoded now and kept, at half its pixels in points (as sharp as a Retina
    /// screen shows it); nil when its data is no picture after all. One in one color is a
    /// template image, as a symbol's is.
    static func image(of picture: ShortcutPicture) -> NSImage? {
        let key = picture.png as NSData
        let images = images[picture.isOneColored]
        if let known = images?.object(forKey: key) { return known }
        guard let source = CGImageSourceCreateWithData(key, nil),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, [
                  kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: decoded, size: NSSize(width: CGFloat(decoded.width) / 2, height: CGFloat(decoded.height) / 2))
        image.isTemplate = picture.isOneColored
        images?.setObject(image, forKey: key)
        return image
    }

    /// `size` made to fit a square of `side` whole, in its middle.
    static func fitted(_ size: NSSize, in rect: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let shown = NSSize(width: size.width * scale, height: size.height * scale)
        return NSRect(x: rect.midX - shown.width / 2, y: rect.midY - shown.height / 2, width: shown.width, height: shown.height)
    }

    /// Draws `image` whole in the middle of `rect`: its corners a little round, or, in one
    /// color, in `ink` (what a symbol would be drawn in there).
    static func draw(_ image: NSImage, in rect: NSRect, ink: NSColor) {
        let shown = fitted(image.size, in: rect)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let hints: [NSImageRep.HintKey: Any] = [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        if image.isTemplate, let context = NSGraphicsContext.current?.cgContext {
            let around = shown.insetBy(dx: -1, dy: -1)
            context.beginTransparencyLayer(in: around, auxiliaryInfo: nil)
            image.draw(in: shown, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: hints)
            ink.setFill()
            around.fill(using: .sourceIn)
            context.endTransparencyLayer()
            return
        }
        let radius = rect.width * 0.14
        NSBezierPath(roundedRect: shown, xRadius: radius, yRadius: radius).addClip()
        image.draw(in: shown, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: hints)
    }
}
