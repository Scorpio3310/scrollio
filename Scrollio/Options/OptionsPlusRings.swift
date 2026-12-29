//
//  OptionsPlusRings.swift
//  Scrollio
//
//  The Actions Ring of Logi Options+ in Scrollio's own terms: the ring for every app and those
//  of single apps, each with eight places, for the import of `OptionsPlusImport.swift`. Where
//  the files are is in `Scrollio/Logi/OptionsPlus/LogiOptionsPlusRingStore.swift`; which app of
//  this Mac a ring belongs to is found by `OptionsPlusApplicationFinder`. Pure.
//
//  1. `init` reads each file into eight `Item`s, away from the main thread.
//  2. `offers` says what each ring becomes here: its places, whether there is a ring already,
//     and what stays behind, by its name and its place.
//  3. `settings` is what an import of the chosen ones brings, as names and values of a settings
//     file, so it passes the same checks as one.
//
//  A file, as far as it is read ("ProfileInfo.json"):
//
//      {"layout": {"layoutModes": [{"workspaces": [{"pressPages": [{"controls": [
//          {"controlId": 0, "pressAction": "$DefaultMac___MediaPlayPause"},
//          {"controlId": 1, "pressAction": "$@Generic___@ProfileAction___<id>"},
//          {"controlId": 2, "pressAction": "$@Generic___@Macro___<id>"},
//          {"controlId": 3, "pressAction": null}, …]}]}]}],
//                  "folderPages": [{"name": …, "controls": […]}]},
//       "profileActions": [{"name": "$@Generic___@ProfileAction___<id>", "displayName": …,
//          "templateActionName": "$@Generic___@KeyboardKey",
//          "actionParameters": {"parameters": {"keyboardKey": "…___mac-12#¤%&+?1310729#¤%&+?…"}}}],
//       "macroCommands": [{"name": "<id>", "displayName": …, "actions": [<steps>],
//          "actionEditorCommands": [{"name": <a step>, "templateName": …, "actionParameters": {…}}]}]}
//
//  - `controlId` 0 is on top, then clockwise, as the places of the Shortcut Ring.
//  - A key combination names its key by the key code of macOS and its modifiers by the flags of
//    an event, with the bits that tell left from right.
//  - A macro with one step is that step; one with several has no counterpart.
//
//  What comes over: a key combination (with the name it has there), an app, a file or a web
//  address to open, and the actions of macOS both have. Nothing becomes a script: a file is
//  opened with its app, and an AppleScript stays behind. Logitech's icons are not taken.
//
//  The ring a new installation of Options+ has is nobody's choice (`asInstalled`): while the
//  one for every app is still exactly that, it is not offered.
//

import Cocoa

struct OptionsPlusRings {

    typealias JSON = [String: Any]

    /// The files of one app, as the store gives them.
    struct Stored {
        /// The name of the app's folder.
        let application: String
        /// ApplicationInfo.json, ProfileInfo.json; nil: it could not be read.
        let info: Data?
        let profile: Data?
    }

    /// An app of this Mac.
    struct Application: Equatable {
        let path: String
        let bundleID: String?
    }

    /// What Options+ calls an app.
    struct Names: Equatable {
        /// A bundle identifier, or the name of a program or an app.
        let names: [String]
        /// What it shows as the app's name; nil for the app of a plugin, which can be called
        /// something else.
        let shown: String?
    }

    /// What one place of a ring holds.
    enum Item: Equatable {
        case nothing
        case keys(Keys)
        /// An absolute path or an address.
        case open(String, name: String)
        /// An action of Logitech's plugin for macOS.
        case system(String)
        case folder(name: String, [Item])
        /// Several steps, and which.
        case steps(name: String, String)
        /// An action of another plugin.
        case plugin(name: String)
        case other(name: String)
    }

    struct Keys: Equatable {
        let code: UInt16
        /// Without the bits that tell left from right.
        let modifiers: UInt64
        let name: String
        /// The keys as Options+ writes them: "Cmd+Ctrl+Q".
        let written: String
    }

    enum Owner: Equatable {
        case everyApp
        /// `found` nil: no app of this Mac that is it for sure.
        case application(name: String, found: Application?)
    }

    struct Ring {
        let owner: Owner
        /// Eight; nil: the file could not be read, or has no ring in a form that is known.
        let items: [Item]?
    }

    /// The one for every app first, then by the app's name.
    let rings: [Ring]

    /// The folder of the ring for every app, on every Mac.
    static let everyApp = "@_defaultmac"

    /// There is a ring for every app, whatever it holds.
    var hasRingForEveryApp: Bool {
        return rings.contains { $0.owner == .everyApp }
    }

    /// No rings.
    init() {
        rings = []
    }

    /// `find`: the app of this Mac, asked only for an app whose ring holds something.
    init(_ stored: [Stored], find: (Names) -> Application?) {
        var everyApp: Ring?
        var others: [(name: String, ring: Ring)] = []
        for entry in stored {
            let items = entry.profile.flatMap(OptionsPlusDocument.json).flatMap(Self.items)
            if entry.application == Self.everyApp {
                everyApp = Ring(owner: .everyApp, items: items)
                continue
            }
            // An empty ring is what an app has that was only added: nothing to say.
            if let items, items.allSatisfy({ $0 == .nothing }) { continue }
            let info = entry.info.flatMap(OptionsPlusDocument.json) ?? [:]
            let shown = (info["displayName"] as? String).flatMap(Self.name)
            let isPlugin = entry.application.hasPrefix("@")
            let names = [info["processOrBundleName"] as? String, isPlugin ? nil : entry.application]
                .compactMap { $0.flatMap(Self.name) }
            let found = find(Names(names: names, shown: isPlugin ? nil : shown))
            let name = found.map { SettingsFileText.fileName(ofApplicationAt: $0.path) } ?? shown ?? entry.application
            others.append((name, Ring(owner: .application(name: name, found: found), items: items)))
        }
        rings = [everyApp].compactMap { $0 }
            + others.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.map(\.ring)
    }

    // MARK: - One file

    /// The eight places of a ring; nil when `profile` has none.
    private static func items(of profile: JSON) -> [Item]? {
        let layout = profile["layout"] as? JSON
        func first(_ key: String, of object: JSON?) -> JSON? {
            return (object?[key] as? [Any])?.first as? JSON
        }
        let page = first("pressPages", of: first("workspaces", of: first("layoutModes", of: layout)))
        guard let controls = page?["controls"] as? [Any], controls.count <= OptionsPlusDocument.maximumEntries else { return nil }
        let definitions = Definitions(profile)
        return places(controls, count: ShortcutRingSettings.placeCount) { definitions.item($0, opensFolders: true) }
    }

    /// The first control of each place.
    private static func places(_ controls: [Any], count: Int, _ item: (String) -> Item) -> [Item] {
        var items = [Item](repeating: .nothing, count: count)
        var seen: Set<Int> = []
        for case let control as JSON in controls {
            guard let place = SettingsFile.integer(control["controlId"]), items.indices.contains(place), seen.insert(place).inserted,
                  let action = control["pressAction"] as? String, !action.isEmpty else { continue }
            items[place] = item(action)
        }
        return items
    }

    /// `text` as a name: on one line, without spaces around it, and not longer than a line of
    /// the sheet.
    private static func name(_ text: String) -> String? {
        let name = text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : String(name.prefix(60))
    }

    /// What the places refer to.
    private struct Definitions {

        private static let action = "$@Generic___@ProfileAction___"
        private static let macro = "$@Generic___@Macro___"
        private static let execute = "$@Generic___@ExecuteApplication___"
        private static let system = "$DefaultMac___"
        /// Logitech's own part, for keys, macros, folders and what is opened.
        private static let generic = "$@Generic___"
        /// How many folders a place may be in: they hold no folder.
        private static let folderPlaces = 4

        private var actions: [String: JSON] = [:]
        private var macros: [String: JSON] = [:]
        private var folders: [String: JSON] = [:]

        init(_ profile: JSON) {
            func byName(_ list: Any?) -> [String: JSON] {
                let entries = (list as? [Any] ?? []).compactMap { $0 as? JSON }
                return Dictionary(entries.compactMap { entry in (entry["name"] as? String).map { ($0, entry) } }) { first, _ in first }
            }
            actions = byName(profile["profileActions"])
            macros = byName(profile["macroCommands"])
            folders = byName((profile["layout"] as? JSON)?["folderPages"])
        }

        func item(_ reference: String, opensFolders: Bool) -> Item {
            if let action = actions[reference] {
                let name = Self.name(of: action, else: reference)
                let parameters = (action["actionParameters"] as? JSON)?["parameters"] as? JSON ?? [:]
                return template(action["templateActionName"] as? String ?? "", parameters, name: name, opensFolders: opensFolders)
            }
            if reference.hasPrefix(Self.macro), let macro = macros[String(reference.dropFirst(Self.macro.count))] {
                return item(ofMacro: macro, name: Self.name(of: macro, else: reference))
            }
            return step(reference, name: OptionsPlusRings.words(of: reference))
        }

        private static func name(of definition: JSON, else reference: String) -> String {
            return (definition["displayName"] as? String).flatMap(OptionsPlusRings.name) ?? OptionsPlusRings.words(of: reference)
        }

        /// What needs no definition: an action of macOS, something to open, a plugin's action.
        private func step(_ reference: String, name: String) -> Item {
            if reference.hasPrefix(Self.system) { return .system(String(reference.dropFirst(Self.system.count))) }
            if reference.hasPrefix(Self.execute) {
                // "<path>|<…>|<…>": what stands after the path was only ever seen empty.
                let parts = reference.dropFirst(Self.execute.count).components(separatedBy: "|")
                guard let target = parts.first, !target.isEmpty, parts.dropFirst().allSatisfy(\.isEmpty) else { return .other(name: name) }
                return .open(target, name: name)
            }
            return reference.hasPrefix("$") && !reference.hasPrefix(Self.generic) ? .plugin(name: name) : .other(name: name)
        }

        private func template(_ template: String, _ parameters: JSON, name: String, opensFolders: Bool) -> Item {
            switch template {
            case Self.generic + "@KeyboardKey":
                let text = parameters["keyboardKey"] as? String ?? ""
                return OptionsPlusRings.keys(text, name: name).map(Item.keys) ?? .other(name: name)
            case Self.generic + "@ShellExecute":
                guard let path = parameters["filePath"] as? String, !path.isEmpty else { return .other(name: name) }
                return .open(path, name: name)
            case Self.generic + "@OpenFolder":
                let page = (parameters["folderName"] as? String).flatMap { folders[$0] }
                guard opensFolders, let controls = page?["controls"] as? [Any], controls.count <= OptionsPlusDocument.maximumEntries else {
                    return .folder(name: name, [])
                }
                return .folder(name: name, OptionsPlusRings.places(controls, count: Self.folderPlaces) { item($0, opensFolders: false) })
            default:
                return template.hasPrefix("$") && !template.hasPrefix(Self.generic) ? .plugin(name: name) : .other(name: name)
            }
        }

        private func item(ofMacro macro: JSON, name: String) -> Item {
            let steps = (macro["actions"] as? [Any] ?? []).prefix(OptionsPlusDocument.maximumEntries).map { $0 as? String ?? "" }
            var commands: [String: JSON] = [:]
            for case let command as JSON in macro["actionEditorCommands"] as? [Any] ?? [] {
                if let id = command["name"] as? String, commands[id] == nil { commands[id] = command }
            }
            guard steps.count != 1 else {
                guard let command = commands[steps[0]] else { return step(steps[0], name: name) }
                return template(
                    command["templateName"] as? String ?? "", command["actionParameters"] as? JSON ?? [:], name: name, opensFolders: false
                )
            }
            return .steps(name: name, steps.map { shape(ofStep: $0, commands[$0]) }.joined(separator: " | "))
        }

        /// A step of several, for telling whether they are still the same: its keys, how long
        /// its text is, or its own name.
        private func shape(ofStep step: String, _ command: JSON?) -> String {
            guard let command else { return step.hasPrefix(Self.generic) ? String(step.dropFirst(Self.generic.count)) : step }
            let parameters = command["actionParameters"] as? JSON ?? [:]
            if let keys = parameters["keyboardKey"] as? String { return OptionsPlusRings.written(keys) }
            if let text = parameters["text"] as? String { return "text \(text.unicodeScalars.count)" }
            return command["templateName"] as? String ?? ""
        }
    }

    // MARK: - Keys

    /// The bits of an event's flags that say which modifiers are held.
    private static let modifierFlags: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl, .maskSecondaryFn]

    /// "ControlOrCommand+KeyQ___4108___Cmd+Q___mac-12#¤%&+?1048584#¤%&+?q#¤%&+?<input source>":
    /// between "___" the keys by their names, the layout they were recorded on and the keys as
    /// they are shown, and last what macOS calls them. Nil without that last part (Options+ has
    /// some of its own like this; nothing says which key they are) or for a key no keyboard has.
    private static func keys(_ text: String, name: String) -> Keys? {
        // In bytes: what follows a separator can be a mark that joins with it to one character.
        let bytes = Array(text.utf8)
        let separator = Array("#¤%&+?".utf8)
        let mark = Array("___mac-".utf8)
        guard let start = Self.last(mark, in: bytes) else { return nil }
        var rest = bytes[(start + mark.count)...]
        func number(_ limit: Int) -> UInt64? {
            let digits = rest.prefix { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
            guard !digits.isEmpty, digits.count <= limit else { return nil }
            rest = rest.dropFirst(digits.count)
            return UInt64(String(decoding: digits, as: UTF8.self))
        }
        guard let code = number(3), code < 128, rest.starts(with: separator) else { return nil }
        rest = rest.dropFirst(separator.count)
        guard let flags = number(19), rest.isEmpty || rest.starts(with: separator) else { return nil }
        return Keys(code: UInt16(code), modifiers: flags & modifierFlags.rawValue, name: name, written: written(text))
    }

    private static func last(_ part: [UInt8], in bytes: [UInt8]) -> Int? {
        guard bytes.count >= part.count else { return nil }
        return (0...(bytes.count - part.count)).last { bytes[$0..<($0 + part.count)].elementsEqual(part) }
    }

    /// The third part of the text above.
    private static func written(_ text: String) -> String {
        let parts = text.components(separatedBy: "___")
        return parts.count > 2 ? String(parts[2].prefix(60)) : ""
    }

    /// Whether a name only says the keys again: "Cmd+Ctrl+Q", "⌃⌘Q", "Command Control Q".
    static func repeats(_ keys: Keys) -> Bool {
        let shown = ButtonTriggerNaming.shortcutText(type: .keyboard, code: keys.code, modifiers: keys.modifiers)
        let name = words(ofKeys: keys.name)
        return name == words(ofKeys: keys.written) || name == words(ofKeys: shown)
    }

    private static func words(ofKeys text: String) -> [String] {
        let signs = ["⌘": "+cmd+", "⌃": "+ctrl+", "⌥": "+opt+", "⇧": "+shift+"]
        let same = ["command": "cmd", "control": "ctrl", "option": "opt", "alt": "opt"]
        let spelled = text.lowercased().reduce(into: "") { $0 += signs[String($1)] ?? String($1) }
        return spelled.split { $0 == "+" || $0 == " " }.map { same[String($0)] ?? String($0) }.sorted()
    }

    /// The last part of an action's own name in words: "$X___A.B.NewTabCommand" is "New Tab
    /// Command".
    fileprivate static func words(of reference: String) -> String {
        let last = reference.components(separatedBy: "___").last { !$0.isEmpty } ?? reference
        let name = last.split(separator: ".").last.map(String.init) ?? last
        var words = ""
        var before: Character?
        for character in name {
            if character.isUppercase, let before, before.isLowercase || before.isNumber { words.append(" ") }
            words.append(character)
            before = character
        }
        return self.name(words) ?? "?"
    }

    // MARK: - The ring of a new installation

    /// What the ring for every app holds after an installation (Options+ 3.10, Logi Plugin
    /// Service 6.5): read from one, and compared whole, the folder and the steps too.
    static let asInstalled: [Item] = {
        func keys(_ code: UInt16, _ modifiers: CGEventFlags, _ name: String, _ written: String) -> Item {
            return .keys(Keys(code: code, modifiers: modifiers.rawValue, name: name, written: written))
        }
        return [
            .system("MediaPlayPause"),
            .steps(name: "New Note", "Cmd+Space | text 5 | Return | Cmd+N"),
            .folder(name: "Explore AI", [
                .steps(name: "Reply with ChatGPT", "Cmd+C | @ExecuteApplication___https://chatgpt.com | @Sleep___1000 | text 149 | Cmd+V | Return"),
                .open("https://www.perplexity.ai/", name: "Ask Perplexity"),
                .open("https://gemini.google.com/", name: "Rephrase with Gemini"),
                .open("https://copilot.microsoft.com/", name: "Open MS Copilot"),
            ]),
            keys(12, [.maskCommand, .maskControl], "Lock Workstation", "Cmd+Ctrl+Q"),
            .open("/Applications/logioptionsplus.app", name: "Logi Options+"),
            keys(23, [.maskCommand, .maskShift], "Screenshot", "Cmd+Shift+5"),
            keys(49, [.maskCommand, .maskControl], "Emoji", "Cmd+Ctrl+Space"),
            .system("Finder"),
        ]
    }()
}

// MARK: - What a ring becomes here

/// A ring that can come over.
struct OptionsPlusRingOffer: Equatable {

    /// What stands in its place on this Mac.
    enum Here: Equatable {
        /// The ring Scrollio starts with, or an app that has none of its own.
        case nothingSet
        /// The same places.
        case theSame
        /// Another one that was set up here: the import would replace it.
        case another
    }

    /// Nil: the ring for every app.
    let application: OptionsPlusRings.Application?
    /// Always eight.
    let places: [ShortcutRingPlace]
    let here: Here
    /// Comes over with "Import".
    var isChosen: Bool

    /// Names the ring from one preview to the next: the app's path, empty for every app.
    var id: String {
        return application?.path ?? ""
    }

    /// How many places come over with something in them.
    var count: Int {
        return places.filter { !$0.isEmpty }.count
    }

    var applicationName: String? {
        return application.map { SettingsFileText.fileName(ofApplicationAt: $0.path) }
    }

    /// "Shortcut Ring", "Photoshop › Shortcut Ring".
    var name: String {
        let ring = NSLocalizedString("ring-tab-title", comment: "")
        guard let applicationName else { return ring }
        return String(format: NSLocalizedString("gestures-own-place-app", comment: ""), applicationName, ring)
    }
}

extension OptionsPlusRings {

    /// What of the rings can come over, and what stays behind, one line each.
    /// `chosen`: the `id`s of the rings that are to come over; nil: those that take the place of
    /// nothing somebody set up here.
    func offers(world: OptionsPlusTranslation.World, chosen: Set<String>? = nil) -> (offers: [OptionsPlusRingOffer], leftOut: [String]) {
        var offers: [OptionsPlusRingOffer] = []
        var leftOut: [String] = []
        for ring in rings {
            var application: Application?
            if case .application(let name, let found) = ring.owner {
                // (Two rings can turn out to be of one app: the first is it.)
                guard let found, found.path.hasPrefix("/"), StoredPathLinks.canBeAPath(found.path), world.appExists(found.path),
                      !offers.contains(where: { $0.id == found.path }) else {
                    leftOut.append(Self.line("general-options-plus-left-out-ring-app", name))
                    continue
                }
                guard !world.here.unreadApplications.contains(where: { ($0 as? JSON)?["path"] as? String == found.path }) else {
                    leftOut.append(Self.line("general-options-plus-left-out-unknown-app", name))
                    continue
                }
                application = found
            }
            guard let items = ring.items else {
                let named = OptionsPlusRingOffer(application: application, places: [], here: .nothingSet, isChosen: false).name
                leftOut.append(Self.line("general-options-plus-left-out-ring-unreadable", named))
                continue
            }
            guard application != nil || items != Self.asInstalled else { continue }

            var places: [ShortcutRingPlace] = []
            for (index, item) in items.enumerated() {
                let place = Self.place(item, world: world)
                places.append(place ?? .empty)
                guard place == nil else { continue }
                let position = NSLocalizedString(ShortcutRingPlaceName.key(of: index), comment: "")
                let trigger = application.map {
                    Self.line("general-settings-import-ring-trigger-app", SettingsFileText.fileName(ofApplicationAt: $0.path), position)
                } ?? Self.line("general-settings-import-ring-trigger", position)
                leftOut.append(Self.line("general-options-plus-item", trigger, Self.nameOfWhatIsLeftOut(item)))
            }
            guard places.contains(where: { !$0.isEmpty }) else { continue }
            let here = Self.here(application, places, in: world.here)
            var offer = OptionsPlusRingOffer(application: application, places: places, here: here, isChosen: here == .nothingSet)
            if let chosen { offer.isChosen = chosen.contains(offer.id) }
            offers.append(offer)
        }
        return (offers, leftOut)
    }

    private static func line(_ key: String, _ arguments: String...) -> String {
        return String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
    }

    /// (A ring of an app's own that is kept while the app uses the general one was set up too.)
    private static func here(
        _ application: Application?, _ places: [ShortcutRingPlace], in contents: SettingsFile.Contents
    ) -> OptionsPlusRingOffer.Here {
        guard let application else {
            let ring = contents.ring ?? .default
            return ring.places == ShortcutRingSettings.default.places ? .nothingSet : ring.places == places ? .theSame : .another
        }
        guard let ring = contents.application(path: application.path, bundleID: application.bundleID)?.ring else { return .nothingSet }
        return !ring.inherit && ring.places == places ? .theSame : .another
    }

    // MARK: One place

    /// What the place holds here; nil when it has no counterpart.
    static func place(_ item: Item, world: OptionsPlusTranslation.World) -> ShortcutRingPlace? {
        let place: ShortcutRingPlace?
        switch item {
        case .nothing: return .empty
        case .keys(let keys): place = self.place(keys, world: world)
        case .open(let text, _): place = target(text).map { ShortcutRingPlace(openTarget: $0) }
        case .system(let name): place = system(name)
        case .folder, .steps, .plugin, .other: place = nil
        }
        // A key that means something only while it is held, or what this version does not run.
        return place?.isKnown == true ? place : nil
    }

    /// macOS's own shortcuts, the same in every app: whatever Options+ calls the keys, this is
    /// what they do.
    private static let ofMacOS: Set<String> = Set([
        SystemShortcut.lockScreen, SystemShortcut.logout, SystemShortcut.forceQuit, SystemShortcut.characterViewer, SystemShortcut.spotlight,
        SystemShortcut.screenshot, SystemShortcut.screenshotSelection, SystemShortcut.screenshotAndRecording,
        SystemShortcut.switchApp, SystemShortcut.switchAppReverse, SystemShortcut.moveSpaceLeft, SystemShortcut.moveSpaceRight,
    ].map(\.identifier))

    /// The listed action these keys are, or the keys with their name. The listed one only where
    /// it says what the name says, or there is none: ⌘D is "Duplicate" on the list, and
    /// "Deselect" in the ring somebody made for Photoshop.
    private static func place(_ keys: Keys, world: OptionsPlusTranslation.World) -> ShortcutRingPlace {
        var modifiers = keys.modifiers
        if OptionsPlusCard.keysWithFn.contains(keys.code) { modifiers |= CGEventFlags.maskSecondaryFn.rawValue }
        let action = ButtonBinding.normalizedCustomBindingName(code: keys.code, modifiers: modifiers)
        let name = repeats(keys) ? nil : keys.name
        if let listed = world.listed(action), ShortcutRingPlace.shortcut(named: listed.identifier) != nil {
            let saysTheSame = name.map { name in
                [listed.localizedName, listed.englishName].contains { $0.compare(name, options: .caseInsensitive) == .orderedSame }
            } ?? true
            if saysTheSame || ofMacOS.contains(listed.identifier) { return ShortcutRingPlace(listed) }
        }
        return ShortcutRingPlace(action: action, label: ShortcutLabel(name: name, icon: nil))
    }

    /// An app, a file that is opened with its app, or an address.
    private static func target(_ text: String) -> OpenTargetPayload? {
        if text.hasPrefix("/") { return OptionsPlusCard.file(text) }
        // (A word without a scheme is a program of Windows, not a web page.)
        guard OpenTargetPayload.hasScheme(text), case .address(let url) = OpenTargetPayload.reading(typedAddress: text) else { return nil }
        return .address(url)
    }

    /// The actions of Logitech's plugin for macOS that Scrollio has. By the plugin's own list;
    /// it also has "ResetVolume" and two that run an AppleScript.
    private static func system(_ name: String) -> ShortcutRingPlace? {
        let listed: [String: SystemShortcut.Shortcut] = [
            "MediaPlayPause": SystemShortcut.mediaPlayPause, "MediaNextTrack": SystemShortcut.mediaNextTrack,
            "MediaPrevTrack": SystemShortcut.mediaPreviousTrack, "VolumeUp": SystemShortcut.volumeUp, "VolumeDown": SystemShortcut.volumeDown,
            "VolumeMute": SystemShortcut.volumeMute, "BrightnessUp": SystemShortcut.brightnessUp, "BrightnessDown": SystemShortcut.brightnessDown,
            "PreviousApp": SystemShortcut.switchApp,
        ]
        let apps = [
            "Finder": ("/System/Library/CoreServices/Finder.app", "com.apple.finder"),
            "SystemPreferences": ("/System/Applications/System Settings.app", "com.apple.systempreferences"),
            "ActivityMonitor": ("/System/Applications/Utilities/Activity Monitor.app", "com.apple.ActivityMonitor"),
        ]
        if let shortcut = listed[name] { return ShortcutRingPlace(shortcut) }
        return apps[name].map { path, bundleID in
            ShortcutRingPlace(openTarget: OpenTargetPayload(path: path, bundleID: bundleID, arguments: "", kind: .application))
        }
    }

    private static func nameOfWhatIsLeftOut(_ item: Item) -> String {
        switch item {
        case .nothing: return ""
        case .keys(let keys): return keys.name
        case .open(_, let name), .other(let name): return name
        case .system(let name): return words(of: name)
        case .folder(let name, _): return line("general-options-plus-left-out-folder", name)
        case .steps(let name, _): return line("general-options-plus-left-out-steps", name)
        case .plugin(let name): return line("general-options-plus-left-out-plugin", name)
        }
    }

    // MARK: As settings

    /// `offers` as names and values of a settings file.
    static func settings(of offers: [OptionsPlusRingOffer]) -> JSON {
        var settings: JSON = [:]
        var applications: [JSON] = []
        for offer in offers {
            let places = offer.places.map { place -> Any in
                guard let data = try? JSONEncoder().encode(place) else { return JSON() }
                return (try? JSONSerialization.jsonObject(with: data)) ?? JSON()
            }
            guard let application = offer.application else {
                settings[OptionItem.Ring.Settings] = ["places": places]
                continue
            }
            var entry: JSON = ["path": application.path, "inherit": true, "ring": ["inherit": false, "places": places] as JSON]
            entry["bundleID"] = ApplicationIdentity.bundleIDToStore(application.bundleID, forStoredPath: application.path)
            applications.append(entry)
        }
        if !applications.isEmpty { settings[OptionItem.Application.Applications] = applications }
        return settings
    }
}
