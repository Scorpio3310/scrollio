//
//  ShortcutRingArtwork.swift
//  Scrollio
//
//  How the Shortcut Ring looks: what its places show (`ShortcutRingFace`, made from the
//  stored ring as the Buttons pane shows an action) and the drawing itself, the same
//  functions for the ring on screen, the ring in the Settings pane and the pictures the
//  render tests make. The ring is nine drops and no disc (`ShortcutRingDrops` says where
//  each is and how large); the sizes of the places are `ShortcutRingGeometry`'s.
//
//  A drop has a body and what stands in it (a place's symbol, icon or keys; the hub's
//  name of the lit action, or, in an app's own ring while nothing is lit, the app's icon,
//  faint: `ShortcutRingAppMark`). The body depends on the material (`Backdrop`): drawn opaque
//  by `drawBodies`; or the system's blurred material, which only the window server can
//  draw, with `drawBodies` adding its rim and the colours and `drawMask` cutting it to
//  the drops; or Liquid Glass, which is views of its own (`ShortcutRingPanel`) and gets
//  nothing drawn here.
//
//  A place with a color of its own (`ShortcutRingColor`) is filled with it, lit or not, and
//  what stands in it is white or near black, whichever can be read on it. The lit place only
//  grows and moves outwards: no outline, no other color. One without a color also stands out
//  from the drops beside it: opaque ones turn a pale gray (`litFill`); on glass and on the
//  blurred material, which take on what lies behind them, a translucent veil makes the drop
//  lighter in dark mode and darker in light mode than it was (`litVeil`).
//

import Cocoa

/// What the ring shows, place by place.
struct ShortcutRingFace {

    struct Place {
        /// The action's name, for the middle of the ring; empty for an empty place. A
        /// recorded key combination's is the name the user gave it, else its keys.
        var title: String
        /// The keys of a key combination that has a name: they stand under the name in
        /// the middle, smaller. Empty for everything else.
        var keys: String = ""
        /// The action's SF Symbol.
        var symbolName: String
        /// A picture instead of the symbol: the icon of an app or a file, already drawn
        /// (`drawnIcon`).
        var image: NSImage?
        /// Text instead of the symbol: a recorded key combination as its keys ("⇧⌘K"),
        /// on one line or two (the modifiers above a key with a long name).
        var glyphs: [String] = []
        /// `glyphs` is the one character the user chose as the icon, not keys: drawn as
        /// the keys are, at a symbol's size.
        var glyphIsIcon = false
        /// `image` is a picture of the user's own, the icon of a key combination: drawn
        /// whole, its corners a little round, not as an app's icon.
        var isPicture = false
        /// The place's own color, already one the drawing takes; nil: none.
        var color: NSColor?
        /// Nothing is here, or nothing this version runs: a faint dot.
        var isEmpty: Bool
        /// How the app or file was on disk when its name and icon were looked up; nil when
        /// nothing was.
        var file: ShortcutRingFileStamp?

        static let empty = Place(title: "", symbolName: "", isEmpty: true)
    }

    var places: [Place]

    /// Which places hold an action that runs, as `ShortcutRingSession` wants it.
    var filled: [Bool] {
        return places.map { !$0.isEmpty }
    }

    /// Each place's own color, nil where it has none or is empty.
    var colors: [NSColor?] {
        return places.map { $0.isEmpty ? nil : $0.color }
    }

    /// The same face in the colors of `ring`, whose places hold the same.
    func colored(as ring: [ShortcutRingPlace]) -> ShortcutRingFace {
        var face = self
        for (index, place) in ring.enumerated() where face.places.indices.contains(index) {
            face.places[index].color = place.color?.nsColor
        }
        return face
    }

    init(places: [Place]) {
        var places = Array(places.prefix(ShortcutRingSettings.placeCount))
        while places.count < ShortcutRingSettings.placeCount {
            places.append(.empty)
        }
        self.places = places
    }

    /// The face of a stored ring: each place as the Buttons pane shows that action (a
    /// listed action's name and symbol, an app's name and icon, a key combination's keys).
    /// A key combination with a label (`ShortcutLabel`): its icon stands in the drop
    /// instead of the keys, and its name in the middle with the keys under it; with only
    /// one of the two the other stays as it is without a label.
    ///
    /// An app's or a file's name and icon are looked up on disk (does the file exist,
    /// Launch Services, the icon): never while a ring is held or is being shown, when the
    /// event taps wait on the main thread. With `looksOnDisk` false such a place shows the
    /// file's own name and a plain symbol instead; `ShortcutRingController` shows that
    /// until a face made at a quiet moment is there (`prepare`, and after a ring closed).
    init(_ ring: ShortcutRingSettings, looksOnDisk: Bool = true, resolver: ActionDisplayResolver = ActionDisplayResolver()) {
        self.init(places: ring.places.map { Self.place($0, looksOnDisk: looksOnDisk, resolver: resolver) })
    }

    /// One place of a ring's face, as `init` makes it: of a suggested shortcut, what it is
    /// on the keyboard layout in use (`ShortcutRingPlace.inUse`).
    static func place(
        _ stored: ShortcutRingPlace, looksOnDisk: Bool = true, resolver: ActionDisplayResolver = ActionDisplayResolver()
    ) -> Place {
        var place = content(of: stored, looksOnDisk: looksOnDisk, resolver: resolver)
        place.color = stored.color?.nsColor
        return place
    }

    private static func content(of stored: ShortcutRingPlace, looksOnDisk: Bool, resolver: ActionDisplayResolver) -> Place {
        let place = stored.inUse
        switch place.content {
        case .nothing:
            return .empty
        case .shortcut(let shortcut):
            return Place(title: shortcut.localizedName, symbolName: shortcut.symbolName, isEmpty: false)
        case .keyCombination(let code, let modifiers):
            let text = ButtonTriggerNaming.shortcutText(type: .keyboard, code: code, modifiers: modifiers)
            var shown = Place(
                title: text, symbolName: "keyboard",
                glyphs: Self.glyphLines(code: code, modifiers: modifiers), isEmpty: false
            )
            if let name = place.label?.name {
                shown.title = name
                shown.keys = text
            }
            switch place.label?.icon {
            case .symbol(let name)? where Self.hasSymbol(named: name):
                shown.symbolName = name
                shown.glyphs = []
            case .character(let character)?:
                shown.glyphs = [character]
                shown.glyphIsIcon = true
            case .picture(let picture)?:
                // (One that is no picture after all: the keys, as without an icon.)
                guard let image = ShortcutPictureMaker.image(of: picture) else { break }
                shown.image = image
                shown.isPicture = true
                shown.glyphs = []
            case .symbol?, nil:
                // (A symbol this Mac does not have: the keys, as without an icon.)
                break
            }
            return shown
        case .open(let target):
            // An address or a shortcut: its symbol and its name, nothing on disk.
            if !target.kind.isFile {
                return Place(title: target.plainName, symbolName: target.symbolName ?? "link", isEmpty: false)
            }
            guard looksOnDisk else {
                return Place(title: Self.plainName(of: target), symbolName: "arrow.up.forward.app", isEmpty: false)
            }
            // (Taken first: a change during the look is found the next time.)
            let file = ShortcutRingFileStamp(target)
            let shown = resolver.resolve(state: CellActionState(binding: place.asBinding()))
            return Place(
                title: shown.title, symbolName: shown.symbolName ?? "arrow.up.forward.app",
                image: shown.image.map { Self.drawnIcon($0) }, isEmpty: false, file: file
            )
        }
    }

    /// A ring's whole face made one place at a time, for turns of the main queue (where
    /// the event taps wait) that take no longer than one icon's drawing: begun without a
    /// look on disk, then one place that opens something per `step`, looked up on disk and
    /// its icon drawn. (Measured with icons the process had not drawn yet: a ring of eight
    /// apps in one go 80–210 ms, one place 5–96 ms.)
    struct InSteps {
        let ring: ShortcutRingSettings
        private var face: ShortcutRingFace
        /// The places that open an app or a file and are not looked up yet, in order.
        private var waiting: [Int]

        init(_ ring: ShortcutRingSettings) {
            self.ring = ring
            face = ShortcutRingFace(ring, looksOnDisk: false)
            waiting = face.places.indices.filter { ring[$0].openTarget?.kind.isFile == true }
        }

        /// Begun from a whole face of `ring`: only `places`, whose apps or files changed
        /// since, are looked up again.
        init(_ ring: ShortcutRingSettings, renewing places: [Int], of face: ShortcutRingFace) {
            self.ring = ring
            self.face = face
            waiting = places
        }

        /// The whole face, once the last place is in; nil before.
        var whole: ShortcutRingFace? {
            return waiting.isEmpty ? face : nil
        }

        /// Looks up the next place that opens something (`makePlace`: one place with its
        /// look on disk).
        mutating func step(_ makePlace: (ShortcutRingPlace) -> Place) {
            guard !waiting.isEmpty else { return }
            let index = waiting.removeFirst()
            face.places[index] = makePlace(ring[index])
        }
    }

    /// An app's or a file's icon as pixels drawn now, at the size a lit place shows it on
    /// a Retina screen (or at `side`). The workspace's icon renders its pixels only when it
    /// is first drawn at a size (about 17 ms an icon, measured): drawn here, while the face
    /// is made at a quiet moment, the ring that is held only scales a bitmap.
    static func drawnIcon(_ icon: NSImage, side: CGFloat = ShortcutRingArtwork.iconSide * ShortcutRingDrops.litContentScale) -> NSImage {
        let pixels = Int((side * 2).rounded(.up))
        guard let blank = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let bitmap = blank.retagging(with: .displayP3) else { return icon }
        // The size in points comes first: the context takes its scale from it.
        bitmap.size = NSSize(width: side, height: side)
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return icon }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        icon.draw(in: CGRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let drawn = NSImage(size: bitmap.size)
        drawn.addRepresentation(bitmap)
        return drawn
    }

    private static var knownSymbols: [String: Bool] = [:]
    private static let knownSymbolsLock = NSLock()

    /// Whether this Mac has an SF Symbol of that name (a settings file can come from a
    /// newer macOS). Asked once per name.
    static func hasSymbol(named name: String) -> Bool {
        knownSymbolsLock.lock()
        defer { knownSymbolsLock.unlock() }
        if let known = knownSymbols[name] { return known }
        let has = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        knownSymbols[name] = has
        return has
    }

    /// What a place that opens something is called without a look on disk: the file's
    /// name as its path has it, an app's without ".app"; an address as a row shows it, a
    /// shortcut by its name (`OpenTargetPayload.plainName`).
    static func plainName(of target: OpenTargetPayload) -> String {
        return target.plainName
    }

    /// A key combination as it stands in a place: "⇧⌘K" on one line; the modifiers above
    /// the key when the key's name is a word ("⌃⌥" over "Space").
    static func glyphLines(code: UInt16, modifiers: UInt64) -> [String] {
        let whole = ButtonTriggerNaming.shortcutText(type: .keyboard, code: code, modifiers: modifiers)
        let key = ButtonTriggerNaming.keyName(code, modifiers: modifiers)
        guard key.count > 1, whole.hasSuffix(key), whole.count > key.count else { return [whole] }
        let symbols = String(whole.dropLast(key.count)).trimmingCharacters(in: .whitespaces)
        return symbols.isEmpty ? [whole] : [symbols, key]
    }
}

/// How an app or a file that a ring shows was on disk when its name and icon were looked
/// up. `isOutdated` looks again and says whether they can be others by now: the app was
/// updated, moved or deleted, the file is gone or back. A few looks at the file system and
/// nothing more, safe on any thread; on a network volume that went away they can take long,
/// so the ring asks away from the main thread (`ShortcutRingController.renewLater`).
struct ShortcutRingFileStamp: Equatable {

    /// What is at a path: which file, and when it last changed.
    private struct State: Equatable {
        var file: UInt64 = 0
        var seconds = 0
        var nanoseconds = 0
    }

    private let paths: [String]
    /// False for a document or a script: what is written into it changes neither its name
    /// nor its icon, so only whether it is there counts.
    private let isApp: Bool
    /// Neither at its path nor known to macOS by its identifier: it may be by now, which
    /// no path tells, so it is looked up again each time.
    private let isMissing: Bool
    /// One per path; nil: nothing is there.
    private let states: [State?]

    private init(paths: [String], isApp: Bool, isMissing: Bool = false) {
        self.paths = paths
        self.isApp = isApp
        self.isMissing = isMissing
        states = paths.map { Self.state(ofPath: $0, isApp: isApp) }
    }

    /// The app at `path`: its bundle (an update puts another in its place) and its
    /// Info.plist (one that is updated in place gets a new one). An app that is not at its
    /// stored path is shown from `shown`, where an update put it: both places count.
    init(appAt path: String, shownFrom shown: String? = nil) {
        self.init(paths: Self.watched([path] + [shown].compactMap { $0 }.filter { $0 != path }), isApp: true)
    }

    /// What `target` opens. An app that is not at its stored path is shown from where macOS
    /// knows it (`ShortcutExecutor.applicationURL`): both places count.
    init(_ target: OpenTargetPayload) {
        guard target.kind == .application else {
            self.init(paths: [target.path], isApp: false)
            return
        }
        let shown = ShortcutExecutor.applicationURL(
            for: target,
            fileExists: { FileManager.default.fileExists(atPath: $0) },
            urlForBundleIdentifier: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        )?.path
        self.init(
            paths: Self.watched([target.path] + [shown].compactMap { $0 }.filter { $0 != target.path }),
            isApp: true, isMissing: shown == nil && target.bundleID != nil
        )
    }

    private static func watched(_ apps: [String]) -> [String] {
        return apps.flatMap { [$0, $0 + "/Contents/Info.plist"] }
    }

    private static func state(ofPath path: String, isApp: Bool) -> State? {
        var found = stat()
        guard stat(path, &found) == 0 else { return nil }
        guard isApp else { return State() }
        return State(file: UInt64(found.st_ino), seconds: found.st_mtimespec.tv_sec, nanoseconds: found.st_mtimespec.tv_nsec)
    }

    /// The name or the icon can be another one now. Looks at the file system.
    var isOutdated: Bool {
        return isMissing || states != paths.map { Self.state(ofPath: $0, isApp: isApp) }
    }
}

/// What an app's own ring shows of the app: its icon in the middle while nothing is lit,
/// and its name for VoiceOver. Made with a look on disk at a quiet moment
/// (`ShortcutRingController.prepareAppMarks`), never at a press, and not part of a face:
/// two apps whose rings have the same places share one face, never an icon.
struct ShortcutRingAppMark {
    /// The app's icon as pixels drawn at the size the middle shows it.
    var icon: NSImage
    /// The app's name, as the Apps list shows it.
    var name: String
    /// How the app was on disk when these were looked up; nil when they were not.
    var file: ShortcutRingFileStamp?

    /// The mark of the app stored at `path` (an app's bundle, or its program), with its
    /// look on disk: the icon by `NSWorkspace.icon(forFile:)`, drawn now, from where the app
    /// is (`ApplicationLocation`).
    static func make(forPath path: String) -> ShortcutRingAppMark {
        let shown = ApplicationLocation.current(ofStoredPath: path)
        let file = ShortcutRingFileStamp(appAt: path, shownFrom: shown)
        let icon = Utils.getApplicationIcon(fromPath: shown)
        return ShortcutRingAppMark(
            icon: ShortcutRingFace.drawnIcon(icon, side: ShortcutRingArtwork.appIconSide),
            name: Utils.getApplicationName(fromPath: shown), file: file
        )
    }

    /// The app's name without a look on disk, for a ring whose mark is not made yet: the
    /// name of the app's bundle in its path, without ".app", else the path's last part.
    static func plainName(ofPath path: String) -> String {
        let parts = (path as NSString).pathComponents
        if let bundle = parts.last(where: { $0.lowercased().hasSuffix(".app") }) {
            return (bundle as NSString).deletingPathExtension
        }
        return (path as NSString).lastPathComponent
    }
}

/// Whose ring is on the screen.
enum ShortcutRingOwner: Equatable {
    /// The general ring: its middle is empty while nothing is lit.
    case general
    /// The own ring of an app: `name` for VoiceOver, `icon` in the middle while nothing is
    /// lit (nil while it is not made yet: the middle stays empty).
    case app(name: String, icon: NSImage?)

    /// The icon the middle shows while nothing is lit.
    var hubIcon: NSImage? {
        guard case .app(_, let icon) = self else { return nil }
        return icon
    }

    /// What VoiceOver calls the ring: "Shortcut Ring", or "Shortcut Ring for Safari".
    var accessibilityLabel: String {
        switch self {
        case .general:
            return NSLocalizedString("ring-tab-title", comment: "")
        case .app(let name, _):
            return String(format: NSLocalizedString("ring-panel-label-app", comment: ""), name)
        }
    }
}

extension ShortcutRingColor {

    var nsColor: NSColor {
        return NSColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    /// The nearest sRGB color, without its transparency; nil for a color that has none (a
    /// pattern).
    init?(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ part: CGFloat) -> UInt8 {
            return UInt8((min(max(part, 0), 1) * 255).rounded())
        }
        self.init(red: byte(color.redComponent), green: byte(color.greenComponent), blue: byte(color.blueComponent))
    }
}

enum ShortcutRingArtwork {

    /// What the drops' bodies are.
    enum Backdrop {
        /// Opaque drops, drawn here: "Reduce transparency", "Increase contrast", the
        /// Settings pane and pictures made without a screen.
        case drawn
        /// The window's blurred material shows in each drop: only the rim and the colours
        /// are drawn.
        case material
        /// Liquid Glass: the bodies are glass views, nothing of them is drawn.
        case glass
    }

    struct Style {
        var backdrop = Backdrop.material
        /// "Increase contrast": firmer outlines.
        var increasesContrast = false
        /// "Reduce transparency": the app's icon in the middle is not faint.
        var reducesTransparency = false
        /// Drawn `scale` times as large (the pane shows the ring smaller than the screen).
        var scale: CGFloat = 1
    }

    // MARK: Sizes

    static let symbolPointSize: CGFloat = 20
    /// An app's or a file's icon in a place.
    static let iconSide: CGFloat = 34
    /// A picture of the user's own in a place: a square one keeps its corners off the edge.
    static let pictureSide: CGFloat = 30
    /// A key combination's text in a place: at most this large, smaller when it is long,
    /// and never wider than this part of the place.
    static let glyphPointSize: CGFloat = 15
    static let glyphWidth: CGFloat = 40
    /// The name in the hub. (13 in the free middle of the disc, which was wider.)
    static let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    /// The room the name has in the hub: the drop without 6 points at either side.
    static let titleWidth: CGFloat = ShortcutRingDrops.hubDiameter - 12
    /// A name too long for two lines of the hub gets three, this much smaller.
    static let longTitleShrink: CGFloat = 0.88
    /// A named key combination's keys under its name in the hub: this much of the name's
    /// size, and this much of its colour (all of it under "Increase contrast": at 60 % the
    /// keys came to about 3.8:1 on the light hub).
    static let titleKeysShrink: CGFloat = 0.84
    static let titleKeysOpacity: CGFloat = 0.6
    /// The app's icon in the middle of the app's own ring, while nothing is lit: this
    /// large, and this faint, so that it says whose ring it is and never reads as a place
    /// to choose (no outline, no shadow, no accent).
    static let appIconSide: CGFloat = 40
    static let appIconOpacity: CGFloat = 0.5

    /// How faint the app's icon is: whole where transparency is not wanted or contrast is
    /// asked for.
    static func appIconOpacity(increasesContrast: Bool, reducesTransparency: Bool) -> CGFloat {
        return increasesContrast || reducesTransparency ? 1 : appIconOpacity
    }

    // MARK: Colours

    /// The body of the lit place when it has no color of its own, where the drops are drawn
    /// opaque (`dropFill`): a pale gray, never the accent colour; further from the drops
    /// around it under "Increase contrast".
    static let litFill = NSColor(name: "ShortcutRingLitFill") { appearance in
        let dark = appearance.bestMatch(from: [
            .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
        ])
        switch dark {
        case .darkAqua?: return NSColor(srgbRed: 0.39, green: 0.39, blue: 0.42, alpha: 1)
        case .accessibilityHighContrastDarkAqua?: return NSColor(srgbRed: 0.40, green: 0.40, blue: 0.43, alpha: 1)
        case .accessibilityHighContrastAqua?: return NSColor(srgbRed: 0.76, green: 0.77, blue: 0.80, alpha: 1)
        default: return NSColor(srgbRed: 0.80, green: 0.81, blue: 0.84, alpha: 1)
        }
    }

    /// What lies over the lit place without a color of its own on glass or the blurred
    /// material. Both are as light as what is behind them. Measured at rest over black and
    /// over white (of 255): in dark mode 33 and 99 on macOS 26, 25 and 157 on macOS 27, the
    /// blur 27 and 177; in light mode 172 and 247, 151 and 243, 133 and 238. A fixed gray was
    /// gone over one ground or another. The veil moves the drop the same way wherever it lies:
    /// lighter in dark mode (over black about to the gray of the opaque drops), darker in light
    /// mode. (With "Increase contrast" and "Reduce transparency" the drops are opaque.)
    static func litVeil(dark: Bool) -> NSColor {
        return dark
            ? NSColor(srgbRed: 0.95, green: 0.95, blue: 0.99, alpha: 0.34)
            : NSColor(srgbRed: 0.06, green: 0.11, blue: 0.24, alpha: 0.24)
    }

    /// What stands in a place without a color, `lit` (0 … 1) of the way to its lit size: `ink`
    /// at rest, and all of white or near black on the veil, which is nearer to them.
    static func ink(_ ink: NSColor, lit: CGFloat, dark: Bool) -> NSColor {
        return blend(ink, NSColor(white: dark ? 1 : 0, alpha: dark ? 1 : 0.85), lit)
    }

    /// What stands on `fill` (a place's own color, the accent colour of a key): white where
    /// it has a contrast of at least 3:1 to it, what an icon and large text need to be seen
    /// (WCAG); near black on every lighter one (5:1 there and more). Not the better of the
    /// two: near black is that on many a color on which macOS, too, puts white.
    static func litInk(on fill: NSColor) -> NSColor {
        return contrast(fill, .white) >= 3 ? .white : NSColor(white: 0, alpha: 0.85)
    }

    /// How well one opaque colour can be told from another (WCAG: 1 to 21).
    static func contrast(_ one: NSColor, _ other: NSColor) -> CGFloat {
        func luminance(_ colour: NSColor) -> CGFloat {
            guard let colour = colour.usingColorSpace(.sRGB) else { return 0 }
            func linear(_ value: CGFloat) -> CGFloat {
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(colour.redComponent) + 0.7152 * linear(colour.greenComponent)
                + 0.0722 * linear(colour.blueComponent)
        }
        let values = [luminance(one), luminance(other)].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    static func isDark() -> Bool {
        return NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// A drawn drop's body.
    static func dropFill(dark: Bool, contrast: Bool) -> NSColor {
        if contrast {
            return dark ? NSColor(white: 0.10, alpha: 1) : NSColor(white: 0.98, alpha: 1)
        }
        return dark ? NSColor(white: 0.19, alpha: 1) : NSColor(white: 0.97, alpha: 1)
    }

    static func rim(dark: Bool, contrast: Bool) -> NSColor {
        if contrast {
            return dark ? NSColor(white: 1, alpha: 0.75) : NSColor(white: 0, alpha: 0.65)
        }
        return dark ? NSColor(white: 1, alpha: 0.18) : NSColor(white: 0, alpha: 0.14)
    }

    static func ink(dark: Bool) -> NSColor {
        return dark ? NSColor(white: 1, alpha: 0.92) : NSColor(white: 0, alpha: 0.82)
    }

    /// `amount` of the way from one colour to another (0: `from`, 1: `to`).
    static func blend(_ from: NSColor, _ to: NSColor, _ amount: CGFloat) -> NSColor {
        guard amount > 0 else { return from }
        guard amount < 1 else { return to }
        return from.usingColorSpace(.sRGB)?.blended(withFraction: amount, of: to.usingColorSpace(.sRGB) ?? to) ?? to
    }

    // MARK: Drawing the whole ring

    /// Draws the ring at rest with its middle at `centre` into the current context (y
    /// upwards), in the current drawing appearance: the Settings pane and still pictures.
    /// `appIcon`: an app's own ring, whose middle shows the app's icon while nothing is lit.
    static func draw(
        _ face: ShortcutRingFace, lit: Int?, centre: CGPoint, style: Style = Style(), appIcon: NSImage? = nil
    ) {
        let lit = lit.flatMap { face.places.indices.contains($0) && !face.places[$0].isEmpty ? $0 : nil }
        draw(
            face, drops: ShortcutRingDrops.settled(filled: face.filled, lit: lit),
            title: lit.map { face.places[$0].title }, keys: lit.map { face.places[$0].keys } ?? "",
            centre: centre, style: style, appIcon: appIcon
        )
    }

    /// Draws the ring as `drops` has it: the bodies, what stands in the places and
    /// `title` in the hub, with `keys` under it when the title is a key combination's name;
    /// without a title, `appIcon` (an app's own ring) in the hub.
    static func draw(
        _ face: ShortcutRingFace, drops: ShortcutRingDrops.Frame, title: String?, keys: String = "",
        centre: CGPoint, style: Style = Style(), appIcon: NSImage? = nil
    ) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let dark = isDark()
        let scale = style.scale
        drawBodies(drops, colors: face.colors, centre: centre, style: style)
        for (place, drop) in zip(face.places, drops.places) where !place.isEmpty && drop.opacity > 0 {
            context.saveGState()
            context.setAlpha(drop.opacity)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            drawContent(
                of: place, at: middle(of: drop, centre: centre, scale: scale),
                scale: scale * drop.contentScale, colour: place.color.map { litInk(on: $0) } ?? ink(dark: dark)
            )
            context.endTransparencyLayer()
            context.restoreGState()
        }
        if let title, !title.isEmpty {
            let grow = drops.hub.contentScale
            drawTitle(
                title, keys: keys, centre: centre, colour: ink(dark: dark), width: titleWidth * scale * grow,
                pointSize: titleFont.pointSize * scale * grow, increasesContrast: style.increasesContrast
            )
        } else if let appIcon, drops.hub.opacity > 0 {
            drawAppIcon(
                appIcon, centre: centre, side: appIconSide * scale * drops.hub.contentScale,
                opacity: drops.hub.opacity * appIconOpacity(
                    increasesContrast: style.increasesContrast, reducesTransparency: style.reducesTransparency
                )
            )
        }
    }

    /// One place by itself, its middle at `middle`, `lit` (0 … 1) of the way to its lit size:
    /// the drop, its shadow and what stands in it (the card in Settings, where each drop is
    /// an element of its own, and grows by `growth`: names stand beside it). An empty place
    /// is its small faint drop.
    static func drawPlace(
        _ place: ShortcutRingFace.Place, lit: CGFloat, growth: CGFloat = ShortcutRingDrops.litScale, middle: CGPoint,
        style: Style = Style()
    ) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let less = (1 + (growth - 1) * lit) / (1 + (ShortcutRingDrops.litScale - 1) * lit)
        let drop = ShortcutRingDrops.Drop(
            offset: .zero,
            restDiameter: place.isEmpty ? ShortcutRingDrops.emptyDiameter : ShortcutRingGeometry.placeDiameter * less,
            grow: 1, lit: place.isEmpty ? 0 : lit, opacity: place.isEmpty ? ShortcutRingDrops.emptyOpacity : 1
        )
        let noHub = ShortcutRingDrops.Drop(offset: .zero, restDiameter: 0, grow: 0, lit: 0, opacity: 0)
        drawBodies(
            ShortcutRingDrops.Frame(places: [drop], hub: noHub), colors: [place.isEmpty ? nil : place.color],
            centre: middle, style: style
        )
        guard !place.isEmpty else { return }
        context.saveGState()
        drawContent(
            of: place, at: middle, scale: style.scale * drop.contentScale,
            colour: place.color.map { litInk(on: $0) } ?? ink(dark: isDark())
        )
        context.restoreGState()
    }

    /// The app's icon in the middle of its own ring: `side` wide about `centre`, `opacity`
    /// of it, and nothing around it.
    static func drawAppIcon(_ icon: NSImage, centre: CGPoint, side: CGFloat, opacity: CGFloat) {
        guard side > 0, opacity > 0 else { return }
        icon.draw(
            in: CGRect(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side),
            from: .zero, operation: .sourceOver, fraction: min(opacity, 1), respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        )
    }

    /// Where a drop's middle is in a drawing with its ring's middle at `centre`.
    static func middle(of drop: ShortcutRingDrops.Drop, centre: CGPoint, scale: CGFloat = 1) -> CGPoint {
        // The geometry's y grows downwards, the drawing's upwards.
        return CGPoint(x: centre.x + drop.offset.x * scale, y: centre.y - drop.offset.y * scale)
    }

    static func circle(of drop: ShortcutRingDrops.Drop, centre: CGPoint, scale: CGFloat = 1) -> CGRect {
        let middle = self.middle(of: drop, centre: centre, scale: scale)
        let diameter = drop.diameter * scale
        return CGRect(x: middle.x - diameter / 2, y: middle.y - diameter / 2, width: diameter, height: diameter)
    }

    // MARK: The bodies

    /// The drops' bodies as far as they are drawn (see `Backdrop`), each with a soft shadow
    /// around it and none under it: what lies under a drop of material must show through.
    /// `colors`: each place's own, clockwise from the top (`ShortcutRingFace.colors`).
    static func drawBodies(
        _ drops: ShortcutRingDrops.Frame, colors: [NSColor?] = [], centre: CGPoint, style: Style = Style()
    ) {
        guard style.backdrop != .glass, let context = NSGraphicsContext.current?.cgContext else { return }
        let dark = isDark()
        let contrast = style.increasesContrast
        let scale = style.scale
        // From the bottom up: the hub, then the places with their colors.
        let visible = ([(drops.hub, nil)] + drops.places.enumerated().map { index, drop in
            (drop, colors.indices.contains(index) ? colors[index] : nil)
        } as [(drop: ShortcutRingDrops.Drop, color: NSColor?)]).filter { $0.drop.opacity > 0 && $0.drop.diameter > 0 }

        for (drop, _) in visible {
            let circle = self.circle(of: drop, centre: centre, scale: scale)
            context.saveGState()
            let outside = CGMutablePath()
            outside.addRect(circle.insetBy(dx: -24 * scale, dy: -24 * scale))
            outside.addEllipse(in: circle)
            context.addPath(outside)
            context.clip(using: .evenOdd)
            context.setShadow(
                offset: CGSize(width: 0, height: -2 * scale), blur: 9 * scale,
                color: NSColor(white: 0, alpha: (dark ? 0.42 : 0.24) * drop.opacity).cgColor
            )
            context.setFillColor(NSColor.black.cgColor)
            context.fillEllipse(in: circle)
            context.restoreGState()
        }

        let rimWidth: CGFloat = contrast ? 1.5 : 1
        for (drop, color) in visible {
            let circle = self.circle(of: drop, centre: centre, scale: scale)
            context.saveGState()
            context.setAlpha(drop.opacity)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            switch style.backdrop {
            case .drawn:
                (color ?? blend(dropFill(dark: dark, contrast: contrast), litFill, drop.lit)).setFill()
                NSBezierPath(ovalIn: circle).fill()
            case .material, .glass:
                if let color {
                    color.setFill()
                    NSBezierPath(ovalIn: circle).fill()
                } else if drop.lit > 0 {
                    let veil = litVeil(dark: dark)
                    veil.withAlphaComponent(veil.alphaComponent * drop.lit).setFill()
                    NSBezierPath(ovalIn: circle).fill()
                }
            }
            // A lit drop and one with a color need no outline, except where outlines are
            // asked for.
            let rimAlpha = contrast ? 1 : color != nil ? 0 : 1 - drop.lit
            if rimAlpha > 0, circle.width > rimWidth * 2 {
                let outline = NSBezierPath(ovalIn: circle.insetBy(dx: rimWidth / 2, dy: rimWidth / 2))
                outline.lineWidth = rimWidth
                let colour = rim(dark: dark, contrast: contrast)
                colour.withAlphaComponent(colour.alphaComponent * rimAlpha).setStroke()
                outline.stroke()
            }
            context.endTransparencyLayer()
            context.restoreGState()
        }
    }

    /// Where the blurred material shows: every drop's circle, as opaque as the drop is
    /// (an `NSVisualEffectView`'s `maskImage` is drawn with this).
    static func drawMask(_ drops: ShortcutRingDrops.Frame, centre: CGPoint) {
        for drop in drops.all where drop.opacity > 0 && drop.diameter > 0 {
            NSColor(white: 0, alpha: drop.opacity).setFill()
            NSBezierPath(ovalIn: circle(of: drop, centre: centre)).fill()
        }
    }

    // MARK: What stands in a drop

    /// A place's icon, keys or symbol with its middle at `middle`, `scale` times as large
    /// as on screen at rest. Nothing for an empty place.
    /// `shade` (0 … 1): a soft dark edge around a white symbol, for the lit place in dark mode:
    /// over a white window its glass is so light that white alone would be lost on it.
    static func drawContent(
        of place: ShortcutRingFace.Place, at middle: CGPoint, scale: CGFloat, colour: NSColor, shade: CGFloat = 0
    ) {
        guard !place.isEmpty, scale > 0 else { return }
        if shade > 0, place.image?.isTemplate ?? true, let context = NSGraphicsContext.current?.cgContext {
            context.saveGState()
            context.setShadow(offset: .zero, blur: 5, color: NSColor(white: 0, alpha: 0.6 * shade).cgColor)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            drawContent(of: place, at: middle, scale: scale, colour: colour)
            context.endTransparencyLayer()
            context.restoreGState()
            return
        }
        if let image = place.image, place.isPicture {
            let side = pictureSide * scale
            ShortcutPictureMaker.draw(
                image, in: CGRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side), ink: colour
            )
            return
        }
        if let image = place.image {
            let side = iconSide * scale
            image.draw(
                in: CGRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
            )
            return
        }
        if !place.glyphs.isEmpty {
            drawGlyphs(place.glyphs, at: middle, colour: colour, scale: scale, isIcon: place.glyphIsIcon)
            return
        }
        guard let symbol = symbolImage(named: place.symbolName, pointSize: symbolPointSize * scale, colour: colour) else {
            return
        }
        // The middle of what is seen of the symbol goes on `middle`, not the middle of its
        // image: a symbol's image leaves room that is not the same on all sides (measured
        // for a new ring's symbols: the ink lies up to 0.25 pt low and 0.44 pt left). The
        // corner then goes onto a pixel, so that the symbol's straight strokes stay crisp.
        let size = symbol.size
        let off = symbolInkOffset(named: place.symbolName)
        let flipped = NSGraphicsContext.current?.isFlipped ?? false
        let corner = onPixel(CGPoint(
            x: middle.x - size.width / 2 - off.x * size.width,
            y: middle.y - size.height / 2 + (flipped ? off.y : -off.y) * size.height
        ))
        symbol.draw(
            in: CGRect(origin: corner, size: size),
            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil
        )
    }

    /// `point` moved onto the nearest pixel of the picture that is being drawn (whatever
    /// its scale: a Retina screen, a drop that is still small).
    static func onPixel(_ point: CGPoint) -> CGPoint {
        guard let context = NSGraphicsContext.current?.cgContext else { return point }
        let device = context.convertToDeviceSpace(point)
        return context.convertToUserSpace(CGPoint(x: device.x.rounded(), y: device.y.rounded()))
    }

    private static var inkOffsets: [String: CGPoint] = [:]
    private static let inkOffsetsLock = NSLock()

    /// How far the middle of a symbol's ink lies from the middle of its image, as a part of
    /// the image's width and height (y upwards). Measured once per symbol.
    static func symbolInkOffset(named name: String) -> CGPoint {
        inkOffsetsLock.lock()
        defer { inkOffsetsLock.unlock() }
        if let known = inkOffsets[name] { return known }
        let offset = symbolImage(named: name, pointSize: symbolPointSize, colour: .black).map(inkOffset(of:)) ?? .zero
        inkOffsets[name] = offset
        return offset
    }

    /// The offset of an image's ink (every pixel that is not clear) from its middle, as a
    /// part of its width and height, y upwards. Zero for an image with nothing in it.
    static func inkOffset(of image: NSImage) -> CGPoint {
        let size = image.size
        let oversampling: CGFloat = 4
        let wide = Int((size.width * oversampling).rounded(.up))
        let high = Int((size.height * oversampling).rounded(.up))
        guard wide > 0, high > 0, let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return .zero }
        // The size in points comes first: the context takes its scale from it.
        bitmap.size = NSSize(width: CGFloat(wide) / oversampling, height: CGFloat(high) / oversampling)
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap), let data = bitmap.bitmapData else { return .zero }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: CGRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()

        var left = wide, right = -1, top = high, bottom = -1
        let rowBytes = bitmap.bytesPerRow
        for row in 0..<high {
            for column in 0..<wide where data[row * rowBytes + column * 4 + 3] > 24 {
                left = min(left, column)
                right = max(right, column)
                top = min(top, row)
                bottom = max(bottom, row)
            }
        }
        guard right >= left, bottom >= top else { return .zero }
        // The bitmap's rows run downwards; the offset is given upwards.
        let middleX = CGFloat(left + right + 1) / 2 / oversampling
        let middleY = (CGFloat(high) - CGFloat(top + bottom + 1) / 2) / oversampling
        return CGPoint(x: (middleX - size.width / 2) / size.width, y: (middleY - size.height / 2) / size.height)
    }

    /// A key combination's keys in the middle of a place, as large as fits; or the one
    /// character that is its icon, at a symbol's size.
    private static func drawGlyphs(_ lines: [String], at middle: CGPoint, colour: NSColor, scale: CGFloat, isIcon: Bool = false) {
        let lines = Array(lines.prefix(2))
        let base = (isIcon ? symbolPointSize : lines.count > 1 ? glyphPointSize - 3 : glyphPointSize) * scale
        let texts: [NSAttributedString] = lines.map { line in
            var size = base
            let width = (line as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width
            let room = glyphWidth * scale
            if width > room {
                size = max(7 * scale, size * room / width)
            }
            return NSAttributedString(string: line, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                .foregroundColor: colour,
            ])
        }
        let heights = texts.map { ceil($0.size().height) }
        let gap: CGFloat = -2 * scale
        let total = heights.reduce(0, +) + gap * CGFloat(texts.count - 1)
        var top = middle.y + total / 2
        for (text, height) in zip(texts, heights) {
            let width = text.size().width
            text.draw(at: CGPoint(x: middle.x - width / 2, y: top - height))
            top -= height + gap
        }
    }

    /// An SF Symbol in one colour, at a size of its own.
    static func symbolImage(named name: String, pointSize: CGFloat, colour: NSColor) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [colour]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
    }

    /// The lit action's name in the hub, `width` wide: one or two lines; a name that
    /// needs a third ("Screenshot and Recording Options") gets it, a little smaller. Only
    /// what is longer still is cut with an ellipsis. With `keys` (a named key
    /// combination's): the name on one or two lines and the keys on a line under it,
    /// smaller and fainter (`namedTitleLayout`); with `increasesContrast`, smaller only.
    static func drawTitle(
        _ title: String, keys: String = "", centre: CGPoint, colour: NSColor, width: CGFloat, pointSize: CGFloat,
        increasesContrast: Bool = false
    ) {
        guard width > 0, pointSize > 0 else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        // (As labels break their lines: Korean between words, not between any two syllables.)
        paragraph.lineBreakStrategy = .standard
        func name(at size: CGFloat) -> NSAttributedString {
            return NSAttributedString(string: title, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                .foregroundColor: colour,
                .paragraphStyle: paragraph,
            ])
        }
        guard !keys.isEmpty else {
            let layout = titleLayout(title, width: width, pointSize: pointSize)
            name(at: layout.pointSize).draw(
                with: CGRect(x: centre.x - width / 2, y: centre.y - layout.height / 2, width: width, height: layout.height),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
            )
            return
        }
        let layout = namedTitleLayout(title, keys: keys, width: width, pointSize: pointSize)
        // The name above the keys, the two together about the middle. (Above is the
        // larger y in a drawing whose y grows upwards.)
        let flipped = NSGraphicsContext.current?.isFlipped ?? false
        let top = flipped ? centre.y - layout.height / 2 : centre.y + layout.height / 2
        let nameY = flipped ? top : top - layout.nameHeight
        name(at: layout.namePointSize).draw(
            with: CGRect(x: centre.x - width / 2, y: nameY, width: width, height: layout.nameHeight),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        )
        let keysOpacity = increasesContrast ? 1 : titleKeysOpacity
        let keysText = NSAttributedString(string: keys, attributes: [
            .font: NSFont.systemFont(ofSize: layout.keysPointSize, weight: .medium),
            .foregroundColor: colour.withAlphaComponent(colour.alphaComponent * keysOpacity),
        ])
        let keysWidth = keysText.size().width
        let keysY = flipped ? top + layout.nameHeight + layout.gap : top - layout.height
        keysText.draw(at: CGPoint(x: centre.x - keysWidth / 2, y: keysY))
    }

    /// A key combination's name too long for two lines of the hub gets smaller, a step of
    /// this part of the size at a time, until it fits two lines; at most down to
    /// `namedTitleSmallest` of the size.
    static let namedTitleStep: CGFloat = 0.04
    static let namedTitleSmallest: CGFloat = 0.72

    /// How a key combination's name stands in a hub with `width` of room when its keys
    /// stand under it: the name at `pointSize` on one or two lines, or as much smaller as
    /// it needs to be whole on two (only what is longer still at `namedTitleSmallest` is
    /// cut with an ellipsis); the keys on one line, `titleKeysShrink` of the name's size
    /// and smaller still when they are wider than the room. Never taller than three lines
    /// of a long name are today.
    static func namedTitleLayout(
        _ name: String, keys: String, width: CGFloat, pointSize: CGFloat
    ) -> (namePointSize: CGFloat, nameLines: Int, nameHeight: CGFloat, keysPointSize: CGFloat, gap: CGFloat, height: CGFloat) {
        let smallest = pointSize * namedTitleSmallest
        var size = max(smallest, sizeForTheLongestWord(of: name, width: width, pointSize: pointSize))
        var measured = titleLines(name, width: width, pointSize: size)
        while measured.lines > 2, size > smallest {
            size = max(smallest, size - pointSize * namedTitleStep)
            measured = titleLines(name, width: width, pointSize: size)
        }
        let nameLines = min(2, measured.lines)
        let nameHeight = measured.lineHeight * CGFloat(nameLines) + 1
        var keysSize = size * titleKeysShrink
        let keysWidth = (keys as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: keysSize, weight: .medium)]).width
        if keysWidth > width {
            keysSize = max(pointSize * 0.5, keysSize * width / keysWidth)
        }
        let keysFont = NSFont.systemFont(ofSize: keysSize, weight: .medium)
        let keysHeight = ceil(keysFont.ascender - keysFont.descender + keysFont.leading)
        let gap: CGFloat = 0
        return (size, nameLines, nameHeight, keysSize, gap, nameHeight + gap + keysHeight)
    }

    /// How a name stands in a hub with `width` of room: at `pointSize` on up to two lines, else
    /// smaller on up to three.
    static func titleLayout(_ title: String, width: CGFloat, pointSize usualSize: CGFloat) -> (pointSize: CGFloat, lines: Int, height: CGFloat) {
        let pointSize = sizeForTheLongestWord(of: title, width: width, pointSize: usualSize)
        let usual = titleLines(title, width: width, pointSize: pointSize)
        if usual.lines <= 2 {
            return (pointSize, usual.lines, usual.lineHeight * CGFloat(usual.lines) + 1)
        }
        let smaller = pointSize * longTitleShrink
        let shrunk = titleLines(title, width: width, pointSize: smaller)
        let lines = min(3, shrunk.lines)
        return (smaller, lines, shrunk.lineHeight * CGFloat(lines) + 1)
    }

    /// `pointSize`, or as much smaller as the longest word of `title` needs to stand on one
    /// line ("Скопировать"): the text system breaks a word that is wider than its room
    /// anywhere. Down to `smallestTitleShrink`. (Chinese and Japanese break between any two
    /// characters.) Measured step by step: the system font is spaced wider the smaller it is,
    /// so a size in proportion to the width still broke words by one letter.
    static func sizeForTheLongestWord(of title: String, width: CGFloat, pointSize: CGFloat) -> CGFloat {
        let words = unbrokenPieces(of: title)
        func fits(_ size: CGFloat) -> Bool {
            let font = NSFont.systemFont(ofSize: size, weight: .semibold)
            return words.allSatisfy { ($0 as NSString).size(withAttributes: [.font: font]).width <= width }
        }
        let smallest = pointSize * smallestTitleShrink
        var size = pointSize
        while size > smallest, !fits(size) { size = max(smallest, size - pointSize * 0.02) }
        return size
    }

    /// What of a name has to stand on one line: its words, and of a compound the pieces up to
    /// each hyphen or slash, after which a line may end ("Смарт-масштабирование").
    static func unbrokenPieces(of title: String) -> [String] {
        var pieces: [String] = []
        for word in title.split(whereSeparator: \.isWhitespace) where !word.unicodeScalars.contains(where: \.isIdeographOrKana) {
            var piece = ""
            for character in word {
                piece.append(character)
                if "-/".contains(character) { pieces.append(piece); piece = "" }
            }
            if !piece.isEmpty { pieces.append(piece) }
        }
        return pieces
    }

    /// "Mitteilungszentrale" needs it.
    static let smallestTitleShrink: CGFloat = 0.6

    /// How many lines a name takes in `width` at `pointSize`, and how high one line is, as
    /// the text system lays them out. (The font's ascender and descender added up and
    /// rounded are a point short of that at some sizes, such as 10.08 points: the room
    /// then held one line less than the name needed, and its first line was cut.)
    static func titleLines(_ title: String, width: CGFloat, pointSize: CGFloat) -> (lines: Int, lineHeight: CGFloat) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        // (As labels break their lines: Korean between words, not between any two syllables.)
        paragraph.lineBreakStrategy = .standard
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: pointSize, weight: .semibold), .paragraphStyle: paragraph,
        ]
        func height(in room: CGFloat) -> CGFloat {
            return (title as NSString).boundingRect(
                with: CGSize(width: room, height: 10_000), options: [.usesLineFragmentOrigin], attributes: attributes
            ).height
        }
        // One line of this very name (a script drawn with another font has taller lines).
        let lineHeight = max(1, ceil(height(in: 100_000)))
        return (max(1, Int((height(in: width) / lineHeight).rounded())), lineHeight)
    }
}
