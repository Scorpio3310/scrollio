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

    /// What came of a file.
    enum Outcome: Equatable {
        case picture(ShortcutPicture)
        /// It is larger, or has more pixels, than is read.
        case tooLarge
        /// It holds no picture that can be drawn, or one that shows nothing.
        case unusable

        var picture: ShortcutPicture? {
            guard case .picture(let picture) = self else { return nil }
            return picture
        }
    }

    /// The small copy of the picture in the file at `url`, made away from the main thread and
    /// handed over on it.
    static func make(contentsOf url: URL, _ done: @escaping (Outcome) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = autoreleasepool { read(url) }
            DispatchQueue.main.async { done(outcome) }
        }
    }

    /// The same, here and now: not for the main thread.
    static func read(_ chosen: URL) -> Outcome {
        // (A URL keeps the size it was asked for before; the file may have grown since.)
        var url = chosen
        url.removeAllCachedResourceValues()
        guard takes(url), let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize else { return .unusable }
        guard size <= maximumFileSize else { return .tooLarge }
        let isDrawing = UTType(filenameExtension: url.pathExtension).map { $0.conforms(to: .svg) || $0.conforms(to: .pdf) }
        return isDrawing == true ? drawing(at: url) : photograph(at: url)
    }

    /// The most pixels of a picture with clear ground that is decoded whole.
    private static let maximumWholePixels = 25_000_000

    /// A file of pixels: its small copy is made while it is read. (One with clear ground is
    /// read whole and drawn small, as far as it is no giant: ImageIO's small copy mixes the
    /// color under the clear ground, mostly black, into every soft edge, and a white icon
    /// got a dark one.)
    private static func photograph(at url: URL) -> Outcome {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              // (Its header says how large it is, before anything is decoded.)
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let wide = properties[kCGImagePropertyPixelWidth] as? Int, let high = properties[kCGImagePropertyPixelHeight] as? Int,
              wide > 0, high > 0 else { return .unusable }
        guard wide <= maximumPixels / high else { return .tooLarge }
        let isUpright = (properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1
        if properties[kCGImagePropertyHasAlpha] as? Bool == true, isUpright, wide <= maximumWholePixels / high,
           let whole = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary) {
            let scale = min(1, CGFloat(ShortcutPicture.maximumSide) / CGFloat(max(wide, high)))
            return drawn(
                wide: max(1, Int((CGFloat(wide) * scale).rounded())), high: max(1, Int((CGFloat(high) * scale).rounded()))
            ) { context, rect in
                context.draw(whole, in: rect)
            }
        }
        guard let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: ShortcutPicture.maximumSide,
        ] as CFDictionary) else { return .unusable }
        return drawn(wide: small.width, high: small.height) { context, rect in
            context.draw(small, in: rect)
        }
    }

    /// An SVG or a PDF has no pixels of its own: as large as a copy may be.
    private static func drawing(at url: URL) -> Outcome {
        guard let data = try? Data(contentsOf: url), let image = NSImage(data: data), image.isValid,
              image.size.width > 0, image.size.height > 0, image.size.width.isFinite, image.size.height.isFinite else { return .unusable }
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

    private static func drawn(wide: Int, high: Int, _ draw: (CGContext, CGRect) -> Void) -> Outcome {
        let side = ShortcutPicture.maximumSide
        guard (1...side).contains(wide), (1...side).contains(high), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return .unusable }
        context.interpolationQuality = .high
        draw(context, CGRect(x: 0, y: 0, width: wide, height: high))
        let look = Look(of: context)
        guard look.showsSomething, let image = context.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              let picture = ShortcutPicture(png: png, isOneColored: look.isOneColored) else { return .unusable }
        return .picture(picture)
    }

    /// What can be told from the pixels that were drawn.
    private struct Look {
        /// Something can be seen: an empty picture, or an SVG that macOS cannot draw, is all
        /// clear.
        private(set) var showsSomething = false
        /// One color on clear ground, and that color is black, white, a gray, or so dark that
        /// a dark ring would hide it: at least a fiftieth of the picture is clear, and
        /// everything that is as good as wholly there has the same color, a little apart at
        /// most. A logo all in red or blue is not one: its color is what it is known by.
        private(set) var isOneColored = false

        init(of context: CGContext) {
            guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return }
            let count = context.width * context.height
            func pixel(_ index: Int) -> UnsafeMutablePointer<UInt8> {
                return bytes + index / context.width * context.bytesPerRow + index % context.width * 4
            }
            var clear = 0, strongest = 0
            for index in 0..<count {
                let alpha = Int(pixel(index)[3])
                if alpha < 16 { clear += 1 }
                strongest = max(strongest, alpha)
            }
            showsSomething = strongest >= 16
            guard showsSomething, clear * 50 >= count else { return }
            // (A soft edge says nothing certain: its color may be mixed with that of the clear
            // ground. Thin lines have no other pixels: then the strongest there are.)
            let farthestApart = 24, counts = max(64, strongest * 9 / 10)
            var least = [255, 255, 255], most = [0, 0, 0]
            for index in 0..<count {
                let pixel = pixel(index), alpha = Int(pixel[3])
                guard alpha >= counts else { continue }
                for channel in 0..<3 {
                    let value = min(255, Int(pixel[channel]) * 255 / alpha)
                    least[channel] = min(least[channel], value)
                    most[channel] = max(most[channel], value)
                    if most[channel] - least[channel] > farthestApart { return }
                }
            }
            guard most[0] >= least[0] else { return }
            let lightest = most.max() ?? 0
            isOneColored = lightest - (least.min() ?? 0) <= farthestApart || lightest <= 96
        }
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
