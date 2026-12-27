//
//  ShortcutRingSuggestions.swift
//  Scrollio
//
//  The Shortcut Ring suggested for popular apps (100): for each, the app's most used
//  shortcuts on the eight places, from `ShortcutRingSuggestions.json` beside this file
//  (made by a generator from the researched presets; no notes, no sources in it; a place
//  left empty on purpose says why: no safe shortcut there, or its key is a guess).
//
//  Nothing is filled by itself. A suggestion is used only when the user turns off "Use the
//  general ring" on the page of an app that has one and never had a ring of its own (its
//  ring starts with the suggestion instead of a copy of the general ring), and when the
//  user clicks "Reset to Defaults" under that ring. What it fills in are ordinary places: a
//  listed action (Undo, Copy … where the suggestion is exactly that action) or a recorded
//  key combination with the suggestion's name and symbol as its label. So the settings
//  file, Undo and older versions read them as any other place.
//
//  A place filled as a key combination also keeps the shortcut as the suggestion has it
//  (`LayoutFreeKeys`, stored under "suggested" beside the keys), and finds its keys again
//  on the keyboard layout in use each time it runs or is shown (`ShortcutRingPlace.inUse`):
//  a ring filled on a US keyboard still sends Redo, not Undo, after a switch to German. A
//  version from before that key reads the keys the place was filled with.
//
//  An app is found by the bundle identifier of its entry's app, read from the bundle's
//  Info.plist when the page asks (never in the event path): one of the app's identifiers,
//  case aside, or else the longest of its prefixes (versioned identifiers:
//  "com.autodesk.AutoCAD2026").
//
//  The keys: a suggestion stores what a shortcut is on a US keyboard (the unshifted
//  character of its key, or a named key, and its modifiers). When it fills a ring, and
//  whenever a place filled from it runs or is shown, each becomes the key that types that
//  character on the keyboard layout in use (`KeyboardLayoutLayers`): on QWERTZ ⌘Z is the US
//  Y key and stays Undo. A shortcut whose character the layout types only with Option ("["
//  on German) takes the layout-free alternative the suggestion names (Back and Forward of
//  the browsers: Scrollio's own Back and Forward), else its place stays empty: filled on
//  that layout it is stored empty, met there later it sends nothing and shows as an empty
//  place until a layout that types it is in use again.
//
//  An app with a menu of macOS is another case: macOS moves the keys of its shortcuts to
//  ones the layout has (Finder's ⌘[ is ⌘Ö on German). Where the app's menu was looked at, the
//  suggestion says so with an alternative that is the shortcut as the menu has it, and the
//  key is the one macOS gives it (`Alternative.keys`). A version from before that reads it
//  as other keys and finds them as it finds the shortcut's own.
//
//  Resource format (`scrollio-ring-suggestions`, version 1):
//
//      {"format": "scrollio-ring-suggestions", "version": 1, "apps": [
//        {"name": "Figma", "bundleIdentifiers": ["com.figma.Desktop"],
//         "bundleIdentifierPrefixes": [...],                 (optional)
//         "places": [                                        (eight, clockwise from the top)
//           {"name": "Zoom In", "symbol": "plus.magnifyingglass", "character": "=",
//            "modifiers": ["command"], "modifierless": false,
//            "alternative": {"action": "navigateBack"} | {"character": "left", "modifiers": [...]}
//                         | {"character": "+", "modifiers": ["command"]}},   (as the app's menu has it)
//           {"empty": "why the place is left empty"}, …]}]}
//

import Cocoa

/// The ring suggested for one app.
struct ShortcutRingSuggestion: Equatable {

    /// A shortcut as a US keyboard has it.
    struct Keys: Equatable {
        /// The unshifted character of the US key ("z", "=", "[") or a named key
        /// (`namedKeys`: "left", "space", "keypad-0" …).
        let character: String
        /// Control, Option, Shift and Command, Shift where the US shortcut needs it.
        let modifiers: CGEventFlags

        /// The named keys a suggestion may use, and the marks of a real press of them that
        /// a recorded combination keeps ("fn" for the arrows, the page keys and the F-keys).
        static let namedKeys: [String: (code: CGKeyCode, flags: CGEventFlags)] = [
            "up": (126, .maskSecondaryFn), "down": (125, .maskSecondaryFn),
            "left": (123, .maskSecondaryFn), "right": (124, .maskSecondaryFn),
            "home": (115, .maskSecondaryFn), "end": (119, .maskSecondaryFn),
            "pageup": (116, .maskSecondaryFn), "pagedown": (121, .maskSecondaryFn),
            "f6": (97, .maskSecondaryFn),
            "delete": (51, []), "return": (36, []), "tab": (48, []), "space": (49, []), "escape": (53, []),
            "keypad-decimal": (65, []), "keypad-0": (82, []), "keypad-divide": (75, []),
        ]

        static let modifierNames: [String: CGEventFlags] = [
            "control": .maskControl, "option": .maskAlternate, "shift": .maskShift, "command": .maskCommand,
        ]

        /// The key and modifiers that send this shortcut on `layout`; nil when the layout
        /// types its character only with Option, or not at all.
        func combination(on layout: KeyboardLayoutLayers) -> (code: CGKeyCode, modifiers: CGEventFlags)? {
            if let named = Self.namedKeys[character] {
                return (named.code, modifiers.union(named.flags))
            }
            return layout.key(for: character, modifiers: modifiers)
        }

        /// The key of this shortcut on a US keyboard.
        var usKeyCode: CGKeyCode? {
            return Self.namedKeys[character]?.code ?? KeyboardLayoutLayers.us.key(for: character, modifiers: [])?.code
        }
    }

    /// What a place falls back to where its character needs Option.
    enum Alternative: Equatable {
        /// One of Scrollio's listed actions (Back, Forward).
        case listed(SystemShortcut.Shortcut)
        /// Other keys, under the place's name and symbol. A named key (Spotify's ⌥⌘←) is
        /// pressed where the shortcut's own cannot be. A character with ⌘ or ⇧⌘ says that
        /// the app's menu, a menu of macOS, has the shortcut, and how it is written there
        /// (Finder's ⌘[, ⌘+ in Preview): macOS chooses the key for it on every layout, so
        /// that key comes first (`KeyboardLayoutLayers.menuKey`). Only for apps whose menu
        /// was looked at: apps that draw their own do not follow macOS, and there the key
        /// could be another shortcut.
        case keys(Keys)
    }

    struct Place: Equatable {
        /// What the place is called (at most `ShortcutLabel.maximumNameLength`).
        let name: String
        /// An SF Symbol.
        let symbol: String
        let keys: Keys
        /// A key without any modifier (only in apps whose canvas takes such keys).
        let modifierless: Bool
        let alternative: Alternative?
    }

    enum Slot: Equatable {
        case place(Place)
        /// Left empty on purpose, and why.
        case empty(reason: String)

        var place: Place? {
            if case .place(let place) = self { return place }
            return nil
        }
    }

    /// The app's name in the research (for the tests; the page names the app by its entry).
    let appName: String
    let bundleIdentifiers: [String]
    let bundleIdentifierPrefixes: [String]
    /// `ShortcutRingSettings.placeCount` slots, clockwise from the top.
    let slots: [Slot]

    // MARK: - Filling a ring

    /// The ring's places on `layout`: each suggested shortcut as a place of the ring.
    func places(on layout: KeyboardLayoutLayers) -> [ShortcutRingPlace] {
        return ShortcutRingSettings.filledUp(slots.map { slot in
            guard let place = slot.place else { return .empty }
            return Self.ringPlace(for: place, on: layout)
        })
    }

    /// How many suggested places `places` (this suggestion's places on a layout) leaves
    /// empty: the layout cannot type their keys and they have no alternative there.
    /// (Places the suggestion leaves empty on purpose are not counted.)
    func placesLeftEmpty(in places: [ShortcutRingPlace]) -> Int {
        return zip(slots, places).filter { $0.place != nil && $1 == .empty }.count
    }

    /// Of those (`placesLeftEmpty(in:)`), how many the ring `own` still has empty: a place
    /// the user filled by hand is no longer one. A place filled from a suggestion on
    /// another layout, whose keys the layout in use cannot type, is one: it shows and runs
    /// as an empty place there.
    func placesStillEmpty(in places: [ShortcutRingPlace], own: [ShortcutRingPlace]) -> Int {
        return zip(zip(slots, places), own).filter { suggested, mine in
            suggested.0.place != nil && suggested.1 == .empty && (mine == .empty || (mine.suggested != nil && !mine.runs))
        }.count
    }

    /// How many places this suggestion leaves empty on purpose (`Slot.empty`): of those the
    /// ring `own` still has empty, or all of them (nil).
    func placesEmptyOnPurpose(own: [ShortcutRingPlace]? = nil) -> Int {
        return slots.indices.filter { index in
            guard slots[index].place == nil else { return false }
            guard let own else { return true }
            return own.indices.contains(index) && own[index] == .empty
        }.count
    }

    /// A suggested shortcut as a place: the listed action it is exactly (Undo, Copy …:
    /// the same name, symbol, US key and modifiers), sent with the layout's key when it
    /// runs; else the key combination that sends it on `layout`, named and with its
    /// symbol; else its alternative; else nothing. A key combination keeps the shortcut's
    /// layout-free form with it (`LayoutFreeKeys`), so the place finds its keys again when
    /// another layout is in use; a listed action needs none, and an empty place has none.
    static func ringPlace(for place: Place, on layout: KeyboardLayoutLayers) -> ShortcutRingPlace {
        if let listed = listedAction(matching: place) {
            return ShortcutRingPlace(listed)
        }
        let keys = LayoutFreeKeys(keys: place.keys, alternative: place.alternative)
        let filled = keys.place(labelled: ShortcutLabel(name: place.name, icon: .symbol(place.symbol)), on: layout)
        // (Only a key combination keeps it: `ShortcutRingPlace.init`.)
        return ShortcutRingPlace(action: filled.action, label: filled.label, suggested: keys)
    }

    /// The names of suggested shortcuts the app has in every language, because an action of its
    /// own is called the same: the suggestion's name → the catalog's key. The other names stay
    /// English (they are the apps' own commands).
    static let translatedNames: [String: String] = [
        "Back": "navigateBack", "Forward": "navigateForward", "Zoom In": "zoomIn", "Zoom Out": "zoomOut",
        "Undo": "undo", "Redo": "redo", "Copy": "copy", "Paste": "paste", "Bold": "bold",
        "Next Tab": "nextTab", "Previous Tab": "previousTab", "Duplicate": "duplicateFile",
        "New Folder": "newFolder", "Move to Trash": "moveToTrash",
        "Play/Pause": "mediaPlayPause", "Next Track": "mediaNextTrack", "Previous Track": "mediaPreviousTrack",
        "Volume Up": "volumeUp", "Volume Down": "volumeDown",
    ]

    /// The label of a suggested place as it is shown: its name in the app's language where
    /// there is one. Stored it stays English, so a ring is the same in every language and
    /// follows when the language changes. A name the user gave is no such name, or means it.
    static func shown(_ label: ShortcutLabel) -> ShortcutLabel {
        guard let name = label.name, let key = translatedNames[name] else { return label }
        return ShortcutLabel(name: NSLocalizedString(key, comment: ""), icon: label.icon) ?? label
    }

    /// The listed actions a suggested place can be: those apps share under one name. (The
    /// suggestions' names are English in every language, so it is the English name of an
    /// action that is compared: with the shown one no place was a listed action in any other
    /// language.)
    static let listedCandidates: [SystemShortcut.Shortcut] = [
        SystemShortcut.undo, SystemShortcut.redo, SystemShortcut.copy, SystemShortcut.paste, SystemShortcut.cut,
        SystemShortcut.bold, SystemShortcut.italic, SystemShortcut.underline, SystemShortcut.selectAll,
        SystemShortcut.moveToTrash, SystemShortcut.newFolder, SystemShortcut.nextTab, SystemShortcut.previousTab,
    ]

    static func listedAction(matching place: Place) -> SystemShortcut.Shortcut? {
        guard let code = place.keys.usKeyCode else { return nil }
        let modifiers = UInt64(place.keys.modifiers.rawValue)
        return listedCandidates.first { shortcut in
            shortcut.code == code && UInt64(shortcut.modifiers.rawValue) == modifiers
                && shortcut.englishName == place.name && shortcut.symbolName == place.symbol
        }
    }

}

// MARK: - A suggested shortcut kept with its place

extension ShortcutRingSuggestion {

    /// A suggested shortcut as a place of a ring keeps it: what the shortcut is on a US
    /// keyboard and what it falls back to, as the suggestion has them. Free of any layout:
    /// the place's keys are found from it on the keyboard layout in use each time the
    /// place runs or is shown (`ShortcutRingPlace.inUse`), as a fill finds them.
    ///
    /// Stored with the place, under "suggested", in the words of the suggestions file:
    ///
    ///     {"action": "custom::16:1048576", "label": {"name": "Redo", "symbol": "arrow.uturn.forward"},
    ///      "suggested": {"character": "y", "modifiers": ["command"]}}
    ///     … "suggested": {"character": "[", "modifiers": ["command"], "alternative": {"action": "navigateBack"}}
    ///     … "suggested": {"character": "[", "modifiers": ["command"],
    ///                     "alternative": {"character": "left", "modifiers": ["command"]}}
    ///
    /// Read strictly: a character that is neither one character nor a named key, a modifier
    /// or an action this version does not know, and the place has no layout-free form (it
    /// keeps the keys it was filled with). Do not rename the keys.
    struct LayoutFreeKeys: Codable, Equatable {
        let keys: Keys
        let alternative: Alternative?

        init(keys: Keys, alternative: Alternative? = nil) {
            self.keys = keys
            self.alternative = alternative
        }

        /// The place this shortcut is on `layout`, under `label`: the key macOS gives it in
        /// the app's menu, where the suggestion says it is there (`Alternative.keys`); the key
        /// combination that sends it there; else its alternative (a listed action, which has
        /// its own name, or other keys under `label`); else an empty place. Never holds the
        /// layout-free form itself.
        func place(labelled label: ShortcutLabel?, on layout: KeyboardLayoutLayers) -> ShortcutRingPlace {
            if case .keys(let inMenu)? = alternative,
               let keys = layout.menuKey(for: inMenu.character, modifiers: inMenu.modifiers) {
                return Self.recorded(keys, labelled: label)
            }
            if let keys = keys.combination(on: layout) {
                return Self.recorded(keys, labelled: label)
            }
            switch alternative {
            case .listed(let shortcut)?:
                return ShortcutRingPlace(shortcut)
            case .keys(let alternative)?:
                guard let keys = alternative.combination(on: layout) else { return .empty }
                return Self.recorded(keys, labelled: label)
            case nil:
                return .empty
            }
        }

        private static func recorded(
            _ keys: (code: CGKeyCode, modifiers: CGEventFlags), labelled label: ShortcutLabel?
        ) -> ShortcutRingPlace {
            let action = ButtonBinding.normalizedCustomBindingName(code: keys.code, modifiers: keys.modifiers.rawValue)
            return ShortcutRingPlace(action: action, label: label)
        }

        // MARK: Codable

        private enum CodingKeys: String, CodingKey {
            case character, modifiers, alternative
        }

        private enum AlternativeKeys: String, CodingKey {
            case action, character, modifiers
        }

        /// The modifiers' names in the order they are written.
        private static let writtenModifiers: [(name: String, flag: CGEventFlags)] = [
            ("control", .maskControl), ("option", .maskAlternate), ("shift", .maskShift), ("command", .maskCommand),
        ]

        private static func names(of modifiers: CGEventFlags) -> [String] {
            return writtenModifiers.filter { modifiers.contains($0.flag) }.map(\.name)
        }

        /// Throws for anything but one character or a named key with known modifiers.
        private static func keys(character: String, modifiers: [String], at path: [CodingKey]) throws -> Keys {
            var flags: CGEventFlags = []
            for name in modifiers {
                guard let flag = Keys.modifierNames[name] else {
                    throw DecodingError.dataCorrupted(.init(codingPath: path, debugDescription: "Unknown modifier"))
                }
                flags.insert(flag)
            }
            guard character.count == 1 || Keys.namedKeys[character] != nil else {
                throw DecodingError.dataCorrupted(.init(codingPath: path, debugDescription: "Neither a character nor a named key"))
            }
            return Keys(character: character, modifiers: flags)
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            keys = try Self.keys(
                character: c.decode(String.self, forKey: .character), modifiers: c.decode([String].self, forKey: .modifiers),
                at: decoder.codingPath
            )
            guard c.contains(.alternative) else {
                alternative = nil
                return
            }
            let a = try c.nestedContainer(keyedBy: AlternativeKeys.self, forKey: .alternative)
            if let action = try a.decodeIfPresent(String.self, forKey: .action) {
                // (Only what a place may hold: `ShortcutRingPlace.shortcut(named:)`.)
                guard let shortcut = ShortcutRingPlace.shortcut(named: action) else {
                    throw DecodingError.dataCorruptedError(forKey: .action, in: a, debugDescription: "Unknown action")
                }
                alternative = .listed(shortcut)
            } else {
                alternative = .keys(try Self.keys(
                    character: a.decode(String.self, forKey: .character), modifiers: a.decode([String].self, forKey: .modifiers),
                    at: a.codingPath
                ))
            }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(keys.character, forKey: .character)
            try c.encode(Self.names(of: keys.modifiers), forKey: .modifiers)
            switch alternative {
            case .listed(let shortcut)?:
                var a = c.nestedContainer(keyedBy: AlternativeKeys.self, forKey: .alternative)
                try a.encode(shortcut.identifier, forKey: .action)
            case .keys(let other)?:
                var a = c.nestedContainer(keyedBy: AlternativeKeys.self, forKey: .alternative)
                try a.encode(other.character, forKey: .character)
                try a.encode(Self.names(of: other.modifiers), forKey: .modifiers)
            case nil:
                break
            }
        }
    }
}

// MARK: - The catalog

enum ShortcutRingSuggestions {

    static let resourceName = "ShortcutRingSuggestions"

    /// The suggestions that ship with the app, read once; none when the file is missing or
    /// damaged (then no app has a suggestion and every switch copies the general ring).
    static let shipped: Catalog = {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return Catalog(apps: []) }
        return (try? Catalog.read(data)) ?? Catalog(apps: [])
    }()

    struct Catalog: Equatable {
        let apps: [ShortcutRingSuggestion]

        /// The suggestion for the app with `bundleIdentifier`: one whose identifiers hold it
        /// (case aside), else the one with the longest prefix of it.
        func suggestion(forBundleIdentifier bundleIdentifier: String) -> ShortcutRingSuggestion? {
            let wanted = bundleIdentifier.lowercased()
            guard !wanted.isEmpty else { return nil }
            if let exact = apps.first(where: { $0.bundleIdentifiers.contains { $0.lowercased() == wanted } }) {
                return exact
            }
            var best: (suggestion: ShortcutRingSuggestion, length: Int)?
            for app in apps {
                for prefix in app.bundleIdentifierPrefixes {
                    let lowered = prefix.lowercased()
                    guard wanted.count > lowered.count, wanted.hasPrefix(lowered),
                          lowered.count > (best?.length ?? 0) else { continue }
                    best = (app, lowered.count)
                }
            }
            return best?.suggestion
        }

        static func read(_ data: Data) throws -> Catalog {
            let file = try JSONDecoder().decode(File.self, from: data)
            guard file.format == "scrollio-ring-suggestions", file.version == 1 else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a suggestions file"))
            }
            return Catalog(apps: file.apps.map(\.suggestion))
        }
    }

    // MARK: - An app's suggestion

    /// The bundle identifier of the app stored at `path` (its bundle, or the program inside
    /// it). The seam: tests give fixture apps an identifier.
    static var bundleIdentifierOfApplication: (String) -> String? = { bundleIdentifier(ofApplicationAt: $0) }

    /// The layout a fill resolves the keys on, and a place filled from a suggestion finds
    /// its keys on each time it runs or is shown: the one in use (read once per layout,
    /// `KeyboardLayoutLayers.inUse`); the US layout under XCTest (tests that are about a
    /// layout set one) and when none can be read.
    static var layout: () -> KeyboardLayoutLayers = {
        guard !AppRuntime.isRunningXCTest else { return .us }
        return KeyboardLayoutLayers.inUse() ?? .us
    }

    /// What tells the layout in use from another: its input source id. Whatever was made
    /// on a layout and is kept (a ring's face with its keys' names, which places of a ring
    /// run) is made again when this changes. Nil under XCTest (tests that change the
    /// layout set one) and when none can be read.
    static var layoutID: () -> String? = {
        guard !AppRuntime.isRunningXCTest else { return nil }
        return KeyboardLayoutLayers.idInUse()
    }

    /// The suggestion for the app of `application`'s entry, if it has one: by the identifier
    /// the entry remembers, else by the one of the app at its path.
    static func suggestion(for application: Application, in catalog: Catalog = shipped) -> ShortcutRingSuggestion? {
        guard let identifier = application.bundleID ?? bundleIdentifierOfApplication(application.path) else { return nil }
        for id in ApplicationIdentity.runningIDs(of: identifier) {
            if let suggestion = catalog.suggestion(forBundleIdentifier: id) { return suggestion }
        }
        return nil
    }

    /// The bundle's identifier from its Info.plist, read now (Launch Services and
    /// `Bundle` keep what they read once). Nil for a program outside a bundle.
    static func bundleIdentifier(ofApplicationAt path: String) -> String? {
        guard let bundlePath = ApplicationIdentity.bundlePath(ofStoredPath: path) else { return nil }
        let info = URL(fileURLWithPath: bundlePath).appendingPathComponent("Contents/Info.plist")
        guard let plist = NSDictionary(contentsOf: info),
              let identifier = plist["CFBundleIdentifier"] as? String, !identifier.isEmpty else { return nil }
        return identifier
    }

    // MARK: - Reading the file

    private struct File: Decodable {
        let format: String
        let version: Int
        let apps: [App]
    }

    private struct App: Decodable {
        let name: String
        let bundleIdentifiers: [String]
        let bundleIdentifierPrefixes: [String]?
        let places: [StoredSlot]

        var suggestion: ShortcutRingSuggestion {
            return ShortcutRingSuggestion(
                appName: name, bundleIdentifiers: bundleIdentifiers,
                bundleIdentifierPrefixes: bundleIdentifierPrefixes ?? [], slots: places.map(\.slot)
            )
        }
    }

    private struct StoredKeys: Decodable {
        let character: String
        let modifiers: [String]

        func keys() throws -> ShortcutRingSuggestion.Keys {
            var flags: CGEventFlags = []
            for name in modifiers {
                guard let flag = ShortcutRingSuggestion.Keys.modifierNames[name] else {
                    throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Unknown modifier \(name)"))
                }
                flags.insert(flag)
            }
            return ShortcutRingSuggestion.Keys(character: character, modifiers: flags)
        }
    }

    private struct StoredSlot: Decodable {
        let slot: ShortcutRingSuggestion.Slot

        private enum CodingKeys: String, CodingKey {
            case empty, name, symbol, character, modifiers, modifierless, alternative
        }

        private enum AlternativeKeys: String, CodingKey {
            case action, character, modifiers
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let reason = try c.decodeIfPresent(String.self, forKey: .empty) {
                slot = .empty(reason: reason)
                return
            }
            let keys = try StoredKeys(
                character: c.decode(String.self, forKey: .character),
                modifiers: c.decode([String].self, forKey: .modifiers)
            ).keys()
            var alternative: ShortcutRingSuggestion.Alternative?
            if c.contains(.alternative) {
                let a = try c.nestedContainer(keyedBy: AlternativeKeys.self, forKey: .alternative)
                if let action = try a.decodeIfPresent(String.self, forKey: .action) {
                    guard let shortcut = ShortcutRingPlace.shortcut(named: action) else {
                        throw DecodingError.dataCorruptedError(forKey: .action, in: a, debugDescription: "Unknown action")
                    }
                    alternative = .listed(shortcut)
                } else {
                    alternative = .keys(try StoredKeys(
                        character: a.decode(String.self, forKey: .character),
                        modifiers: a.decode([String].self, forKey: .modifiers)
                    ).keys())
                }
            }
            slot = .place(ShortcutRingSuggestion.Place(
                name: try c.decode(String.self, forKey: .name),
                symbol: try c.decode(String.self, forKey: .symbol),
                keys: keys,
                modifierless: try c.decode(Bool.self, forKey: .modifierless),
                alternative: alternative
            ))
        }
    }
}

// MARK: - The app's ring from its suggestion

extension Application {

    /// The places the app's suggested shortcuts give on the layout in use; nil for an app
    /// without a suggestion. Reads the app's bundle and the layout: Settings only.
    func suggestedRingPlaces(in catalog: ShortcutRingSuggestions.Catalog = ShortcutRingSuggestions.shipped) -> [ShortcutRingPlace]? {
        return ShortcutRingSuggestions.suggestion(for: self, in: catalog)?.places(on: ShortcutRingSuggestions.layout())
    }
}
