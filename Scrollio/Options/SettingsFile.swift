//
//  SettingsFile.swift
//  Scrollio
//  All of the user's settings as one file: "Export…" writes it, "Import…" reads it
//  (General › Settings file). This file is the format, the list of what is in it, the
//  checks of a file that is read, and the two steps themselves; no UI in here.
//
//  The format: JSON (UTF-8), readable and changeable in a text editor.
//
//      {
//        "format": "scrollio-settings",
//        "formatVersion": 1,
//        "appVersion": "1.0.1",
//        "appBuild": "1612",
//        "exported": "2026-11-12T09:42:07Z",
//        "settings": { "smooth": true, "speed": 6.3, "buttonBindings": [ … ], … }
//      }
//
//  "settings" holds the app's own stored representation: each name is the UserDefaults
//  key of that setting (OptionItem), and its value is what the preferences hold under it.
//  A switch is a JSON boolean, a number a JSON number, and what the preferences keep as
//  JSON data (the bindings, the per-app list, the gesture, thumb wheel and Logitech
//  settings, the hold keys) stands in the file as that JSON itself. So the names inside
//  are persisted identifiers like the keys of the preferences: never rename one
//  (AGENTS.md), and that includes the six names of the file's own top level.
//
//  Why JSON and not a property list: the larger half of the settings is JSON already. A
//  property list would hold it as base64 data nobody can read, or as a second
//  representation that has to be kept in step with the first.
//
//  What is in a file and what is not: `exportedKeys` and `leftOut` below. Two things are
//  left out on purpose and never imported: "Let Scrollio manage this mouse" (it stays as
//  it is on this Mac, so a file alone never makes Scrollio write to a mouse it was not
//  allowed to write to) and "Open at login" (the system's own state).
//
//  Reading a file (`read`): a regular file of at most `maximumFileSize` bytes, JSON, the
//  format's name, a format version this build knows, at most `maximumEntries` buttons
//  and keys and as many apps. Then only the names on the allow-list are looked at,
//  each checked for its type; a name the list does not have is ignored. What is JSON in
//  the preferences is decoded by the same decoders as at launch, with their tolerance
//  (one bad value falls back, one unreadable entry of a list does not take the list with
//  it; an app under a path longer than any path on a Mac counts as unreadable), and what
//  goes into the store afterwards is what those decoders understood, written
//  by the app's own encoders: an entry or a name this version cannot read is left out,
//  not kept for a later version. The same goes for an action: a button or key whose
//  action this version does not run is left out, and a gesture direction or a place of
//  the Shortcut Ring with such an action gets none (`StoredAction`, `ShortcutRingPlace`), or a later version that gives the name a meaning
//  would run something the sheet never showed. The four numbers of Scrolling (and of each app's own
//  settings) are brought into the range the panes and the engine work with
//  (`range(ofScrollNumber:)`), and what was corrected is counted for the sheet: the
//  preferences take any number, but a file can come from anywhere, and a dead zone of
//  1e300 is a wheel that does nothing in a setting no pane shows. What a file can make the app do is therefore exactly
//  what `Contents` holds, and the sheet shown before the import is drawn from it
//  (`launchActions`: every app, file, address, script and shortcut of the Shortcuts app
//  a button, a key or a place of the Shortcut Ring would open or run). An app's own
//  Shortcut Ring, stored inside the app's
//  entry, is checked and shown as the general ring is (`applicationRing`,
//  `applicationRings`), and so are an app's own gestures (`gestureSet`,
//  `applicationGestures`), the gestures of a button's own inside its binding (`gestureSet`)
//  and an app's own thumb wheel (`applicationThumbWheels`).
//
//  The color of a place (`ShortcutRingColor`) and a picture that is a shortcut's icon
//  (`ShortcutPicture`) are checked where they are read, by what they are and by their size,
//  before anything decodes a picture; one that is not fine is left out and its place or
//  binding stays. Neither makes the app do anything, so the sheet does not list them.
//
//  All that is for a file from anywhere. The settings of this Mac itself, that is a backup
//  "Restore…" brings back and the settings an import from Logi Options+ adds to, are taken
//  as the launch takes them (`Source.thisMac`): what this version cannot read or does not
//  run stays as it is stored, for the version that knows it, and no number is changed. They
//  were here before, and nothing in them is new to this Mac.
//
//  Importing (`apply`): the settings come in group by group (OptionsGroup). A group the
//  file holds replaces that group as a whole: a name of the group that the file does not
//  have reads as it does at launch (a switch or a number is the default, a hold key is
//  "none"). A group the file does not hold stays as it is. The values go into the store
//  under their keys, and then everything is read again exactly as at launch
//  (`Options.reloadFromStore`), so the launch's clean-up runs too, and the observers of
//  the imported groups are told as after a change made by hand. Importing runs nothing:
//  nothing in this file can open an app or an address, or start a script or a shortcut.
//
//  Before an import the current settings are written to a backup with the code of an
//  export (`SettingsFileCenter.importSettings`, `SettingsBackups`).
//

import Foundation

enum SettingsFile {

    // MARK: - The format

    /// The value of "format": what makes a JSON file a Scrollio settings file.
    static let formatName = "scrollio-settings"
    /// The newest "formatVersion" this build reads, and the one it writes. A file with a
    /// higher one is refused; raise it only for a change an older build must not read.
    static let formatVersion = 1
    /// ".json": any text editor opens it, the open and save panels know the type
    /// (`public.json`), and nothing has to be registered with macOS. Scrollio claims no
    /// document type: a settings file is imported from Settings, by a click there, never
    /// by opening the file.
    static let fileExtension = "json"
    /// A file larger than this is refused before it is parsed. A real one has a few
    /// kilobytes (200 apps and 200 buttons stay under 200 KB) and up to 54 for each picture
    /// that is a shortcut's icon (`ShortcutPicture`): 300 of the largest fit, so what
    /// "Export…" and a backup write can be read back.
    static let maximumFileSize = 16 * 1024 * 1024
    /// How many buttons and keys (those of every app and each app's own together), and
    /// how many apps, a file may bring. Far more than anybody sets by hand; a file with
    /// more is refused. (Every megabyte holds about 6,000 bindings or 50,000 apps, and
    /// putting that many in effect takes seconds on the main thread.)
    static let maximumEntries = 1000

    /// The names of the file's top level. Persisted identifiers: never rename one.
    enum Field {
        static let format = "format"
        static let formatVersion = "formatVersion"
        static let appVersion = "appVersion"
        static let appBuild = "appBuild"
        static let exported = "exported"
        static let settings = "settings"
    }

    // MARK: - What is in a file

    /// How a setting stands in the file, and what `read` checks it for.
    enum Kind {
        /// A JSON boolean.
        case bool
        /// A JSON number (finite).
        case number
        /// A hold key of Scrolling (`ScrollHotkey`), a JSON object. No name: no key.
        case hotkey
        /// The buttons and keys with their actions, a JSON array of `ButtonBinding`.
        case bindings
        /// The per-app list, a JSON array of `Application`.
        case applications
        /// `MouseGestureSettings`, a JSON object.
        case gesture
        /// `LogiWheelSettings`, a JSON object, without "managedByScrollio".
        case logiWheel
        /// `LogiMouseSettings`, a JSON object.
        case logiMouse
        /// `ThumbWheelSettings`, a JSON object.
        case thumbWheel
        /// `ShortcutRingSettings`, a JSON object: the ring's eight places and its switch.
        case ring
    }

    struct Key: Equatable {
        /// The UserDefaults key, and the name in the file.
        let name: String
        let group: OptionsGroup
        let kind: Kind
    }

    /// The allow-list: every setting a file holds, in the order it is written. A file's
    /// name that is not here is never read, and no other key of the store is ever touched
    /// by an import.
    static let exportedKeys: [Key] = [
        // Scrolling
        Key(name: OptionItem.Scroll.Smooth, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.Reverse, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.ReverseVertical, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.ReverseHorizontal, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.Step, group: .scroll, kind: .number),
        Key(name: OptionItem.Scroll.Speed, group: .scroll, kind: .number),
        Key(name: OptionItem.Scroll.Duration, group: .scroll, kind: .number),
        Key(name: OptionItem.Scroll.DeadZone, group: .scroll, kind: .number),
        Key(name: OptionItem.Scroll.SmoothSimTrackpad, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.SmoothVertical, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.SmoothHorizontal, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.ReverseScreenZoom, group: .scroll, kind: .bool),
        Key(name: OptionItem.Scroll.Dash, group: .scroll, kind: .hotkey),
        Key(name: OptionItem.Scroll.Slow, group: .scroll, kind: .hotkey),
        Key(name: OptionItem.Scroll.Toggle, group: .scroll, kind: .hotkey),
        Key(name: OptionItem.Scroll.Zoom, group: .scroll, kind: .hotkey),
        Key(name: OptionItem.Scroll.Block, group: .scroll, kind: .hotkey),
        // The thumb wheel
        Key(name: OptionItem.ThumbWheel.Settings, group: .thumbWheel, kind: .thumbWheel),
        // Apps: the "only these apps" switch and the list with each app's own settings
        Key(name: OptionItem.Application.Allowlist, group: .application, kind: .bool),
        Key(name: OptionItem.Application.Applications, group: .application, kind: .applications),
        // Buttons and keys
        Key(name: OptionItem.Button.Bindings, group: .buttons, kind: .bindings),
        // Gestures
        Key(name: OptionItem.Gesture.Settings, group: .gesture, kind: .gesture),
        // Gestures › Desktops: how fast desktops switch
        Key(name: OptionItem.Desktops.SwitchSpeed, group: .desktops, kind: .number),
        // The Shortcut Ring: what its places hold. (What opens it is a button or key above.)
        Key(name: OptionItem.Ring.Settings, group: .ring, kind: .ring),
        // Logitech: the wheel and the basics
        Key(name: OptionItem.MouseWheel.Settings, group: .logiWheel, kind: .logiWheel),
        Key(name: OptionItem.MouseBasics.Settings, group: .logiMouse, kind: .logiMouse),
        // Mouse › Precise Pointer
        Key(name: OptionItem.Pointer.PreciseSpeed, group: .pointer, kind: .number),
        // General: "Show in menu bar" (stored as its opposite)
        Key(name: OptionItem.General.HideStatusItem, group: .general, kind: .bool),
    ]

    /// The JSON name inside "logiWheelSettings" that is never written and never read:
    /// "Let Scrollio manage this mouse".
    static let managedSwitchName = "managedByScrollio"

    /// A stored value that is not in a file, and why.
    struct LeftOut: Equatable {
        /// The UserDefaults key, or the beginning of several (`isPrefix`).
        let key: String
        let isPrefix: Bool
        let reason: String

        init(_ key: String, prefix: Bool = false, _ reason: String) {
            self.key = key
            self.isPrefix = prefix
            self.reason = reason
        }
    }

    /// Everything else the app's preferences can hold, each with the reason it stays out
    /// of a file. Together with `exportedKeys` this is every key the app or the system
    /// writes there (`SettingsFileFormatTests` saves every setting and looks for a key
    /// that is on neither list). Not UserDefaults keys, and left out too: "Open at login"
    /// (the login item is the system's), "Let Scrollio manage this mouse"
    /// (`managedSwitchName`, a name inside "logiWheelSettings"), and where notices sit and
    /// how they look (a preferences domain of its own, "<bundle id>.toast").
    static let leftOut: [LeftOut] = [
        LeftOut(OptionItem.General.OptionsExist, "marks that settings were saved once; the app writes it itself"),
        LeftOut(OptionItem.General.WelcomeGuideCompletedVersion, "the Welcome Guide's progress on this Mac"),
        LeftOut(AppsLeftToMacOS.offeredKey, "written by version 1.0.4, which put Calendar on the list of apps by itself; nothing reads it, and the list of apps is in the file"),
        LeftOut("preferencesSelectedPane", "window state: the pane that was open last"),
        LeftOut("scrollingAdvancedExpanded", "window state: whether Advanced is open"),
        LeftOut(ApplicationPagePart.shownDefaultsKey, "window state: the part of an app's page that was shown last"),
        LeftOut("generalAdvancedExpanded", "retired window state; nothing reads it"),
        LeftOut("durationForOtherTrackpadState", "retired scroll setting, removed at launch"),
        LeftOut("scrollTuning", "retired scroll settings, removed at launch"),
        LeftOut("trackpadStyleInBrowsers", "retired scroll setting, removed at launch"),
        LeftOut("trackpadStyleInMacApps", "retired scroll setting, removed at launch"),
        LeftOut("logitechFeatureCache", "a cache of what a mouse model supports, read again from the mouse"),
        LeftOut(MiceCenter.storeKey, "the mice of this Mac: which of them are left to macOS (Mouse › Mice)"),
        LeftOut("fineWheelForEveryMouse", "a developer's test switch for the high-resolution wheel, which the debug build reads and nothing writes"),
        // (A prefix, and not the key's whole name: the boundary lint reads every name that
        // begins with these four letters and a capital as a type of Scrollio/Logi.)
        LeftOut("Logi", prefix: true, "a developer's trace switch that the debug build reads and nothing writes"),
        LeftOut("SU", prefix: true, "the updater's own choices and state (Sparkle keeps them in the same preferences)"),
        LeftOut("NSStatusItem ", prefix: true, "where the menu bar icon sits and whether macOS shows it, kept by macOS"),
        LeftOut("NSWindow Frame ", prefix: true, "where a window was, kept by macOS"),
        LeftOut("NSSplitView Subview Frames ", prefix: true, "a debug window's layout, kept by macOS"),
        LeftOut("NSNav", prefix: true, "where the open and save panels were, kept by macOS"),
        LeftOut("NSOSPLastRootDirectory", "where the open panel was, kept by macOS"),
    ]

    static func isExported(_ key: String) -> Bool {
        return exportedKeys.contains { $0.name == key }
    }

    static func isLeftOut(_ key: String) -> Bool {
        return leftOut.contains { $0.isPrefix ? key.hasPrefix($0.key) : key == $0.key }
    }

    /// Whose settings are read.
    enum Source {
        /// A file from anywhere: only what this version understands comes in, in range.
        case file
        /// This Mac's own, taken as the launch takes them: what this version does not know
        /// stays as stored, and no number is changed.
        case thisMac
    }

    // MARK: - What a file was found to hold

    /// The lines of a file above its settings. For the reader only: nothing is decided by them.
    struct Header: Equatable {
        var appVersion: String?
        var appBuild: String?
        var exported: Date?
    }

    /// An action that opens an app, a file or an address, or runs a script or a shortcut,
    /// when its button or key is pressed. The sheet before an import lists each one.
    struct LaunchAction: Equatable {
        let trigger: RecordedEvent
        let target: OpenTargetPayload
        /// The app whose own buttons, or whose own Shortcut Ring, the action is stored
        /// with; nil for the buttons and the ring of every app. (An app's own buttons run
        /// while it is in front, `ApplicationButtons`.)
        let applicationPath: String?
        /// The place of the Shortcut Ring that holds the action (0 the top one, clockwise);
        /// nil for a button or key. `trigger` means nothing then: a place is chosen in
        /// the ring, not pressed. With `applicationPath`: a place of that app's own ring.
        let ringPlace: Int?

        init(trigger: RecordedEvent, target: OpenTargetPayload, applicationPath: String?, ringPlace: Int? = nil) {
            self.trigger = trigger
            self.target = target
            self.applicationPath = applicationPath
            self.ringPlace = ringPlace
        }
    }

    /// A file that was read and found usable: only what is on the allow-list, each value
    /// of its type and decoded as at launch. Nothing of it is in effect before `apply`.
    struct Contents {
        var header = Header()
        /// The groups the file holds: the ones an import replaces.
        var groups: Set<OptionsGroup> = []

        /// "hideStatusItem".
        var hidesMenuBarIcon: Bool?
        /// The switches of Scrolling, by their key.
        var scrollSwitches: [String: Bool] = [:]
        /// The numbers of Scrolling, by their key (and the two of other groups: Precise
        /// Pointer's speed, `OptionItem.Pointer.PreciseSpeed`, and how fast desktops
        /// switch, `OptionItem.Desktops.SwitchSpeed`).
        var scrollNumbers: [String: Double] = [:]
        /// The hold keys of Scrolling, by their key. A key not in here is "none".
        var scrollHotkeys: [String: ScrollHotkey] = [:]
        var thumbWheel: ThumbWheelSettings?
        var allowlist: Bool?
        var applications: [Application]?
        var bindings: [ButtonBinding]?
        var gesture: MouseGestureSettings?
        /// The Shortcut Ring: its places, and whether the pointer stays still while its
        /// button is held. A place can open an app or a file or run a script, as a button
        /// can: such places are among `launchActions`, and the sheet shows each one before
        /// an import.
        var ring: ShortcutRingSettings?
        /// Its "Let Scrollio manage this mouse" means nothing: `apply` puts this Mac's in.
        var logiWheel: LogiWheelSettings?
        var logiMouse: LogiMouseSettings?
        /// Entries of the two lists that this version cannot read. They are left out.
        var unreadableEntries = 0
        /// Buttons and keys whose action this version does not run (left out), and gesture
        /// directions and places of the ring with such an action (they got no action).
        var unknownActions = 0
        /// What the sheet counts as left out: both of the above.
        var leftOutCount: Int {
            return unreadableEntries + unknownActions
        }
        /// Numbers of Scrolling, the file's or an app's own, that were out of range and
        /// were brought into it.
        var correctedValues = 0
        /// Of this Mac's own settings (`Source.thisMac`): the entries of the two lists this
        /// version cannot read, as stored. They go into the store behind the others.
        var unreadBindings: [Any] = []
        var unreadApplications: [Any] = []
        /// How many entries and actions of them this version does not know, all of them kept:
        /// what would be left out of a file (`leftOutCount`).
        var keptUnknown = 0

        /// Every button and key of the file with its action: those of every app first,
        /// then each app's own (with the app they belong to).
        var allBindings: [(binding: ButtonBinding, application: Application?)] {
            var all: [(binding: ButtonBinding, application: Application?)] = (bindings ?? []).map { ($0, nil) }
            for application in applications ?? [] {
                all += (application.buttons?.binding ?? []).map { ($0, application) }
            }
            return all
        }

        /// The apps of the file that have a Shortcut Ring of their own stored, in use or
        /// kept for later ("Use the general ring" on), each with its eight places.
        var applicationRings: [(application: Application, places: [ShortcutRingPlace])] {
            return (applications ?? []).compactMap { application in
                application.ring.map { (application, $0.places) }
            }
        }

        /// The apps of the file that have gestures of their own stored, in use or kept for
        /// later ("Use the general gestures" on), each with its set.
        var applicationGestures: [(application: Application, gestures: ApplicationGestures)] {
            return (applications ?? []).compactMap { application in
                application.gestures.map { (application, $0) }
            }
        }

        /// The apps of the file whose thumb wheel has a function of their own, each with it.
        var applicationThumbWheels: [(application: Application, function: ThumbWheelFunction)] {
            return (applications ?? []).compactMap { application in
                application.ownThumbWheelFunction.map { (application, $0) }
            }
        }

        /// Every action of the file that opens an app, a file or an address, or runs a
        /// script or a shortcut: of the buttons and keys, switched on or off, of each app's
        /// own buttons, of the places of the Shortcut Ring, and of the places of each app's
        /// own ring (one that is kept for later too: a switch on the app's page brings it
        /// into use).
        var launchActions: [LaunchAction] {
            var actions: [LaunchAction] = allBindings.compactMap { entry in
                entry.binding.openTarget.map {
                    LaunchAction(trigger: entry.binding.triggerEvent, target: $0, applicationPath: entry.application?.path)
                }
            }
            let rings: [(path: String?, places: [ShortcutRingPlace])] = [(nil, ring?.places ?? [])]
                + applicationRings.map { ($0.application.path, $0.places) }
            for ring in rings {
                for (place, held) in ring.places.enumerated() {
                    guard let target = held.openTarget else { continue }
                    actions.append(LaunchAction(
                        trigger: held.asBinding().triggerEvent, target: target, applicationPath: ring.path, ringPlace: place
                    ))
                }
            }
            return actions
        }

        /// The file gives a button or a key an action, or a direction of Gesture
        /// Navigation (or its click), of every app's or of an app's own, or a place of the
        /// Shortcut Ring, or of an app's own ring, another action than the default one, or
        /// swaps left and right in an app's own gestures. The sheet then lists them, and
        /// Return does not import.
        var bringsActions: Bool {
            guard allBindings.isEmpty else { return true }
            // (Colors alone are no action.)
            func holdsOtherActions(_ places: [ShortcutRingPlace]) -> Bool {
                return !zip(places, ShortcutRingSettings.default.places).allSatisfy { $0.holdsTheSame(as: $1) }
            }
            if let ring, holdsOtherActions(ring.places) { return true }
            if applicationRings.contains(where: { holdsOtherActions($0.places) }) { return true }
            if applicationGestures.contains(where: { $0.gestures.actions != GestureActions.default || $0.gestures.invertHorizontal }) {
                return true
            }
            guard let gesture else { return false }
            return gesture.actions != GestureActions.default
        }

        /// The file has Logitech values (the wheel's or the basics').
        var holdsLogitechValues: Bool {
            return groups.contains(.logiWheel) || groups.contains(.logiMouse)
        }
    }

    /// Why a file cannot be used, or an export or import could not be done.
    enum Problem: Error, Equatable {
        /// The file could not be opened or read; the system's own words.
        case cannotRead(String)
        /// Larger than `maximumFileSize`.
        case tooLarge
        /// Not JSON, or JSON without the format's name: some other file, or a broken one.
        case notASettingsFile
        /// Its format version is newer than this build knows.
        case newerFormat
        /// A settings file, but a part of it is not what it has to be: the name of the part.
        case damaged(String)
        /// A settings file without a single setting this build knows.
        case nothingToImport
        /// More buttons and keys, or more apps, than `maximumEntries`.
        case tooManyEntries
        /// A value of the file could not be written in the form the store takes: nothing
        /// was changed.
        case cannotStore
        /// The file could not be written; the system's own words.
        case cannotWrite(String)
        /// The current settings could not be saved before an import: nothing was changed.
        case backupFailed(String)
        /// The store is not open to settings files (the app's real preferences under XCTest).
        case storeUnavailable
    }

    // MARK: - Reading

    /// Reads the file at `url`: only a regular file, and never more than
    /// `maximumFileSize` bytes of it.
    ///
    /// It is opened without waiting and then asked what it is, on the opened file itself
    /// (so it cannot be swapped between the question and the read). A named pipe called
    /// "settings.json" held a plain open, on the main thread, until somebody wrote to it;
    /// a device would be read without end. A file's size is known before a byte is read.
    static func read(contentsOf url: URL, from source: Source = .file) -> Result<Contents, Problem> {
        return data(ofFileAt: url).flatMap { read($0, from: source) }
    }

    /// The bytes of the file at `url`, under the rules of `read(contentsOf:)`: a regular
    /// file, no larger than `maximumFileSize`.
    static func data(ofFileAt url: URL) -> Result<Data, Problem> {
        func systemReason() -> String {
            return NSError(domain: NSPOSIXErrorDomain, code: Int(errno)).localizedDescription
        }
        let descriptor = open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { return .failure(.cannotRead(systemReason())) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { return .failure(.cannotRead(systemReason())) }
        guard info.st_mode & S_IFMT == S_IFREG else { return .failure(.notASettingsFile) }
        guard info.st_size <= off_t(maximumFileSize) else { return .failure(.tooLarge) }
        do {
            let data = try handle.read(upToCount: maximumFileSize + 1) ?? Data()
            return data.count <= maximumFileSize ? .success(data) : .failure(.tooLarge)
        } catch {
            return .failure(.cannotRead(error.localizedDescription))
        }
    }

    /// Whether two files hold the same settings, whoever wrote them and when: their
    /// "settings" are equal as JSON, but for the identifiers of the apps on the list, which
    /// Scrollio learns by itself (`ApplicationIdentity`) and nobody sets. False when either
    /// is no file with settings.
    static func holdSameSettings(_ first: Data, _ second: Data) -> Bool {
        func settings(_ data: Data) -> NSDictionary? {
            let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            guard var settings = root?[Field.settings] as? [String: Any] else { return nil }
            if let applications = settings[OptionItem.Application.Applications] as? [Any] {
                settings[OptionItem.Application.Applications] = applications.map { entry -> Any in
                    guard var application = entry as? [String: Any] else { return entry }
                    application["bundleID"] = nil
                    return application
                }
            }
            return settings as NSDictionary
        }
        guard let one = settings(first), let other = settings(second) else { return false }
        return one == other
    }

    /// Checks `data` and decodes what is on the allow-list. Pure: nothing is changed.
    static func read(_ data: Data, from source: Source = .file) -> Result<Contents, Problem> {
        guard data.count <= maximumFileSize else { return .failure(.tooLarge) }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              root[Field.format] as? String == formatName else {
            return .failure(.notASettingsFile)
        }
        guard let version = integer(root[Field.formatVersion]), version >= 1 else {
            return .failure(.damaged(Field.formatVersion))
        }
        guard version <= formatVersion else { return .failure(.newerFormat) }
        guard let settings = root[Field.settings] as? [String: Any] else {
            return .failure(.damaged(Field.settings))
        }

        // Counted before a single entry is decoded.
        for name in [OptionItem.Button.Bindings, OptionItem.Application.Applications] {
            if let entries = settings[name] as? [Any], entries.count > maximumEntries {
                return .failure(.tooManyEntries)
            }
        }
        var contents = Contents()
        contents.header = header(of: root)
        for key in exportedKeys {
            guard let value = settings[key.name] else { continue }
            guard take(value, for: key, from: source, into: &contents) else {
                return .failure(.damaged(key.name))
            }
            contents.groups.insert(key.group)
        }
        if source == .thisMac, case .success(let understood) = read(data) {
            contents.keptUnknown = max(0, understood.leftOutCount - contents.leftOutCount)
        }
        guard !contents.groups.isEmpty else { return .failure(.nothingToImport) }
        // Each app's own buttons count with the others.
        guard contents.allBindings.count <= maximumEntries else { return .failure(.tooManyEntries) }
        return .success(contents)
    }

    /// Puts the value of one allow-listed name into `contents`. False: not of its type.
    private static func take(_ value: Any, for key: Key, from source: Source, into contents: inout Contents) -> Bool {
        switch key.kind {
        case .bool:
            guard let flag = bool(value) else { return false }
            switch key.name {
            case OptionItem.General.HideStatusItem: contents.hidesMenuBarIcon = flag
            case OptionItem.Application.Allowlist: contents.allowlist = flag
            default: contents.scrollSwitches[key.name] = flag
            }
        case .number:
            guard let number = number(value) else { return false }
            let kept = source == .thisMac ? number : inRange(number, scrollNumber: key.name)
            contents.scrollNumbers[key.name] = kept
            if kept != number { contents.correctedValues += 1 }
        case .hotkey:
            guard let hotkey: ScrollHotkey = decoded(value) else { return false }
            contents.scrollHotkeys[key.name] = hotkey
        case .bindings:
            guard let entries = value as? [Any] else { return false }
            guard source == .file else {
                let list: StoredList<ButtonBinding> = storedList(entries)
                contents.bindings = list.read
                contents.unreadBindings = list.unread
                contents.unreadableEntries += list.lost
                break
            }
            var counts = EntryCounts()
            contents.bindings = decodedEntries(entries.compactMap { bindingEntry($0, counts: &counts) })
            contents.unreadableEntries += counts.unreadable
            contents.unknownActions += counts.unknownActions
        case .applications:
            guard let entries = value as? [Any] else { return false }
            guard source == .file else {
                let list: StoredList<Application> = storedList(entries)
                contents.applications = list.read
                contents.unreadApplications = list.unread
                contents.unreadableEntries += list.lost
                break
            }
            var applications: [Application] = []
            for entry in entries {
                var counts = EntryCounts()
                // An app under a path no file can have is an entry that cannot be read.
                guard let application: Application = decoded(applicationEntry(entry, counts: &counts)),
                      StoredPathLinks.canBeAPath(application.path) else { continue }
                applications.append(application)
                contents.correctedValues += counts.corrected
                contents.unreadableEntries += counts.unreadable
                contents.unknownActions += counts.unknownActions
            }
            contents.applications = applications
            contents.unreadableEntries += entries.count - applications.count
        case .gesture:
            guard var gesture: MouseGestureSettings = decoded(value) else { return false }
            if source == .file { contents.unknownActions += blankUnknownActions(of: &gesture) }
            contents.gesture = gesture
        case .logiWheel:
            guard let wheel: LogiWheelSettings = decoded(value) else { return false }
            contents.logiWheel = wheel
        case .logiMouse:
            guard let mouse: LogiMouseSettings = decoded(value) else { return false }
            contents.logiMouse = mouse
        case .thumbWheel:
            guard let thumbWheel: ThumbWheelSettings = decoded(value) else { return false }
            contents.thumbWheel = thumbWheel
        case .ring:
            // Cut to the eight places before a single one is decoded (a file can list any
            // number; only the first eight are ever kept, shown and stored).
            guard var object = value as? [String: Any] else { return false }
            if let places = object["places"] as? [Any], places.count > ShortcutRingSettings.placeCount {
                object["places"] = Array(places.prefix(ShortcutRingSettings.placeCount))
            }
            guard let ring: ShortcutRingSettings = decoded(object) else { return false }
            guard source == .file else {
                contents.ring = ring
                break
            }
            // A place whose action this version does not run comes in empty.
            let kept = ring.keepingOnlyWhatRuns()
            contents.unknownActions += kept.emptied
            contents.ring = kept.ring
        }
        return true
    }

    // MARK: - Numbers in range

    /// The dead zone a file may bring. No pane sets it and the app only ever writes its
    /// default (1); a file's is kept within a factor of ten of that. Far below, a glide
    /// takes very long to count as ended; far above, the frames of a scroll are slower
    /// than the dead zone and none is posted: the wheel does nothing.
    static let deadZoneRange: ClosedRange<Double> = 0.1...10

    /// The range a number of Scrolling is kept in, by its name (the UserDefaults key, and
    /// the name inside an app's own "scroll"): what the pane's sliders can set, and for
    /// the dead zone `deadZoneRange`.
    static func range(ofScrollNumber name: String) -> ClosedRange<Double>? {
        switch name {
        case OptionItem.Scroll.Step: return ScrollSliderSetting.smallestStep.range
        case OptionItem.Scroll.Speed: return ScrollSliderSetting.speed.range
        case OptionItem.Scroll.Duration: return ScrollSliderSetting.glideTime.range
        case OptionItem.Scroll.DeadZone: return deadZoneRange
        // Not of Scrolling, but a number with a range all the same (Mouse › Precise Pointer).
        case OptionItem.Pointer.PreciseSpeed: return PrecisePointerSpeed.range
        // Nor is this one (Gestures › Desktops): the numbers of the speeds.
        case OptionItem.Desktops.SwitchSpeed: return DesktopSwitchSpeed.range
        default: return nil
        }
    }

    static func inRange(_ number: Double, scrollNumber name: String) -> Double {
        // (One of the speeds; any other number is the default, not the nearest.)
        if name == OptionItem.Desktops.SwitchSpeed { return Double(DesktopSwitchSpeed(stored: number).rawValue) }
        guard let range = range(ofScrollNumber: name) else { return number }
        return min(max(number, range.lowerBound), range.upperBound)
    }

    /// What was done to one app's entry before it was decoded.
    private struct EntryCounts {
        var corrected = 0
        var unreadable = 0
        var unknownActions = 0
    }

    /// An app's entry as it goes to the decoder, changed in the JSON itself (changing the
    /// decoded object would tell the app's observers of a change):
    /// - a name the file gives the app ("displayName") is left out: the app keeps the
    ///   name of its file, the one the sheet showed for it. Nothing in Scrollio writes a
    ///   name there and no pane can change one, so an imported one would rename the app
    ///   for good (Safari listed as "Notes", with Safari's icon);
    /// - the numbers of its own scroll settings are brought into range;
    /// - of its own buttons, those that cannot be read or whose action this version does
    ///   not run are left out, one by one (as a whole they would take the app with them);
    /// - its own Shortcut Ring is checked as the ring of every app is (`applicationRing`);
    /// - its own gestures are checked as those of every app are (`gestureSet`);
    /// - its own thumb wheel keeps only a function this version knows (`applicationThumbWheel`).
    /// Anything else is left for the decoder to judge. `counts` says what was changed.
    private static func applicationEntry(_ entry: Any, counts: inout EntryCounts) -> Any {
        guard var object = entry as? [String: Any] else { return entry }
        object["displayName"] = nil
        if var scroll = object["scroll"] as? [String: Any] {
            for key in exportedKeys where key.kind == .number {
                guard let number = number(scroll[key.name]) else { continue }
                let kept = inRange(number, scrollNumber: key.name)
                if kept != number {
                    scroll[key.name] = kept
                    counts.corrected += 1
                }
            }
            object["scroll"] = scroll
        }
        if var buttons = object["buttons"] as? [String: Any], let entries = buttons["binding"] as? [Any] {
            buttons["binding"] = entries.compactMap { bindingEntry($0, counts: &counts) }
            object["buttons"] = buttons
        }
        if let ring = object["ring"] {
            object["ring"] = applicationRing(ring, counts: &counts)
        }
        if let gestures = object["gestures"] {
            object["gestures"] = gestureSet(gestures, actions: { (decoded($0) as ApplicationGestures?)?.actions }, counts: &counts)
        }
        if let thumbWheel = object["thumbWheel"] {
            object["thumbWheel"] = applicationThumbWheel(thumbWheel, counts: &counts)
        }
        return object
    }

    /// A button or key as it goes to the decoder, of Buttons or of an app's own: one that
    /// cannot be read, or whose action this version does not run, is left out and counted;
    /// the gestures of a button's own are checked as an app's own are (`gestureSet`).
    private static func bindingEntry(_ entry: Any, counts: inout EntryCounts) -> Any? {
        guard let binding: ButtonBinding = decoded(entry), var object = entry as? [String: Any] else {
            counts.unreadable += 1
            return nil
        }
        guard StoredAction.isKnown(binding) else {
            counts.unknownActions += 1
            return nil
        }
        // (On another action than Gesture Navigation the decoder keeps none.)
        if let gestures = object["gestures"], binding.systemShortcutName == SystemShortcut.mouseGestureNavigation.identifier {
            object["gestures"] = gestureSet(gestures, actions: { (decoded($0) as ButtonGestures?)?.actions }, counts: &counts)
        }
        return object
    }

    /// An app's own thumb wheel as it goes to the decoder: one whose function this version
    /// does not know is left out (a later version that gives the name a meaning would run
    /// what the sheet never showed) and counted, and so is what is no thumb wheel (no object,
    /// no function's name). The app then turns the wheel as Buttons says.
    private static func applicationThumbWheel(_ value: Any, counts: inout EntryCounts) -> Any? {
        guard let object = value as? [String: Any], let thumbWheel: ApplicationThumbWheel = decoded(object) else {
            counts.unreadable += 1
            return nil
        }
        guard thumbWheel.function != nil else {
            counts.unknownActions += 1
            return nil
        }
        return object
    }

    /// An app's or a button's own gestures as they go to the decoder, checked as the general
    /// gestures are: a direction (or the click) whose action this version does not run gets
    /// none, and its label goes with it; each is counted. What is no set (no object, or one
    /// the decoder cannot read) is left out and counted as an entry that cannot be read: the
    /// app or the button then uses the general gestures. `actions`: those of the set, as its
    /// model decodes them.
    private static func gestureSet(
        _ value: Any, actions: ([String: Any]) -> GestureActions?, counts: inout EntryCounts
    ) -> Any? {
        guard var object = value as? [String: Any], let held = actions(object) else {
            counts.unreadable += 1
            return nil
        }
        let keys: [(action: String, label: String, path: KeyPath<GestureActions, GestureAction>)] = [
            ("upAction", "upLabel", \.up), ("downAction", "downLabel", \.down), ("leftAction", "leftLabel", \.left),
            ("rightAction", "rightLabel", \.right), ("clickAction", "clickLabel", \.click),
        ]
        for key in keys where !StoredAction.isKnown(gestureAction: held[keyPath: key.path].action) {
            object[key.action] = ""
            object.removeValue(forKey: key.label)
            counts.unknownActions += 1
        }
        return object
    }

    /// An app's own Shortcut Ring as it goes to the decoder, checked as the general ring
    /// is: cut to the eight places before a single one is decoded, and a place whose
    /// action this version does not run comes in empty and is counted. What is no ring (no
    /// object, no list of places) is left out and counted as an entry that cannot be
    /// read: the app then uses the general ring.
    private static func applicationRing(_ value: Any, counts: inout EntryCounts) -> Any? {
        guard var object = value as? [String: Any], let places = object["places"] as? [Any] else {
            counts.unreadable += 1
            return nil
        }
        object["places"] = places.prefix(ShortcutRingSettings.placeCount).map { entry -> Any in
            // (A place that cannot be read is an empty one for the decoder, as at launch.)
            guard let place: ShortcutRingPlace = decoded(entry), !place.isEmpty, !place.isKnown else { return entry }
            counts.unknownActions += 1
            return ["action": ""]
        }
        return object
    }

    /// Takes the action (and a label with it) from every direction of Gesture Navigation
    /// (and its click) whose action this version does not run. Returns how many.
    private static func blankUnknownActions(of gesture: inout MouseGestureSettings) -> Int {
        var blanked = 0
        for path in [\GestureActions.up, \.down, \.left, \.right, \.click]
        where !StoredAction.isKnown(gestureAction: gesture.actions[keyPath: path].action) {
            gesture.actions[keyPath: path] = .none
            blanked += 1
        }
        return blanked
    }

    /// A JSON object of the file as the model's own decoder reads it (the decoder the
    /// preferences are read with at launch). Nil: not an object, not one that can be
    /// written as JSON again, or the decoder refused it.
    ///
    /// `isValidJSONObject` is not a formality: JSONSerialization reads a number such as
    /// -1e999 as negative infinity, and writing that back raises an Objective-C
    /// exception, which `try?` does not catch. The launch has the same guard
    /// (`Options.decodeButtonBindingsWithUnknowns`).
    private static func decoded<Value: Decodable>(_ value: Any) -> Value? {
        guard let object = value as? [String: Any],
              JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    /// The entries of a list that the model's decoder can read, in their order. One that
    /// it cannot read does not take the others with it, as at launch; here it is left out.
    private static func decodedEntries<Value: Decodable>(_ entries: [Any]) -> [Value] {
        return entries.compactMap { decoded($0) }
    }

    /// A list of this Mac's own settings, as the launch reads it.
    private struct StoredList<Value> {
        var read: [Value] = []
        /// Entries the model's decoder cannot read, as stored.
        var unread: [Any] = []
        /// What is no entry of any version (a number, null): the launch drops it too.
        var lost = 0
    }

    private static func storedList<Value: Decodable>(_ entries: [Any]) -> StoredList<Value> {
        var list = StoredList<Value>()
        for entry in entries {
            if let value: Value = decoded(entry) {
                list.read.append(value)
            } else if JSONSerialization.isValidJSONObject(entry) {
                list.unread.append(entry)
            } else {
                list.lost += 1
            }
        }
        return list
    }

    private static func header(of root: [String: Any]) -> Header {
        var header = Header()
        header.appVersion = versionText(root[Field.appVersion])
        header.appBuild = versionText(root[Field.appBuild])
        if let text = root[Field.exported] as? String {
            header.exported = ISO8601DateFormatter().date(from: text)
        }
        return header
    }

    /// A version or build as a file may say it: short, and only letters, digits, ".", "+"
    /// and "-". The sheet shows it, and a file is not to put a sentence there.
    static func versionText(_ value: Any?) -> String? {
        guard let text = value as? String, !text.isEmpty, text.count <= 24 else { return nil }
        let allowed = CharacterSet(charactersIn: "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.+-")
        return text.unicodeScalars.allSatisfy(allowed.contains) ? text : nil
    }

    // MARK: - JSON values

    /// A JSON boolean: `true` or `false`, not a number.
    static func bool(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    /// A JSON number that is finite, not a boolean.
    static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        return double.isFinite ? double : nil
    }

    /// A JSON number that is a whole number an Int holds.
    static func integer(_ value: Any?) -> Int? {
        guard let double = number(value), double == double.rounded(), abs(double) < 1e15 else { return nil }
        return Int(double)
    }

    // MARK: - Exporting

    /// The settings of `options` as a file's bytes. The store is made complete and current
    /// first (`saveOptions`: every group, as the app writes it), and the file is what the
    /// store then holds under the keys of the allow-list.
    static func export(
        from options: Options,
        bundleInfo: [String: Any] = Bundle.main.infoDictionary ?? [:],
        now: Date = Date()
    ) -> Result<Data, Problem> {
        assertMainThread()
        guard options.writesToDefaults else { return .failure(.storeUnavailable) }
        options.saveOptions()

        let defaults = options.defaults
        var settings: [(String, Any)] = []
        for key in exportedKeys {
            if let value = fileValue(of: key, in: defaults) {
                settings.append((key.name, value))
            }
        }
        var header: [(String, Any)] = [
            (Field.format, formatName),
            (Field.formatVersion, formatVersion),
        ]
        if let version = versionText(bundleInfo["CFBundleShortVersionString"]) {
            header.append((Field.appVersion, version))
        }
        if let build = versionText(bundleInfo["CFBundleVersion"]) {
            header.append((Field.appBuild, build))
        }
        let formatter = ISO8601DateFormatter()
        header.append((Field.exported, formatter.string(from: now)))
        return .success(Data(SettingsFileJSON.fileText(header: header, settings: settings).utf8))
    }

    /// What the store holds under `key`, as it stands in a file. Nil: nothing stored, or
    /// something the app itself would not read (it is left out, and reads as the default).
    private static func fileValue(of key: Key, in defaults: UserDefaults) -> Any? {
        guard let stored = defaults.object(forKey: key.name) else { return nil }
        switch key.kind {
        case .bool:
            return defaults.bool(forKey: key.name)
        case .number:
            guard let number = stored as? Double, number.isFinite else { return nil }
            return number
        case .bindings, .applications:
            guard let data = stored as? Data,
                  let list = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { return nil }
            return list
        case .hotkey, .gesture, .logiMouse, .thumbWheel, .ring:
            guard let data = stored as? Data,
                  let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
            return object
        case .logiWheel:
            guard let data = stored as? Data,
                  var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
            object[managedSwitchName] = nil
            return object
        }
    }

    // MARK: - Importing

    /// Puts `contents` in effect: the groups it holds replace those of `options`, in the
    /// store and in memory, and their observers are told. The caller has saved the current
    /// settings first (`SettingsFileCenter.importSettings`). False: the store is not open
    /// to settings files, or a value could not be put in the form the store takes; nothing
    /// was changed then. Runs nothing. Main thread.
    @discardableResult
    static func apply(_ contents: Contents, to options: Options) -> Bool {
        assertMainThread()
        guard options.writesToDefaults else { return false }
        // An app the list holds under the very same path keeps the identifier it is known by
        // when the file has none for it (a file of version 1.2.0 or before): when an update
        // moved the app, nothing runs at that path any more that could teach it again.
        for application in contents.applications ?? [] where application.bundleID == nil {
            guard let known = options.application.applications.get(by: application.path), known.path == application.path else { continue }
            application.bundleID = known.bundleID
        }
        // Every new value is made first: a group's keys are only removed once all of its
        // values, and all the others', are there to be written.
        guard let values = storeValues(of: contents, managedByScrollio: options.logiMouseManaged) else { return false }
        // What was changed and not written yet, in any group, is in the store before the
        // store is read again.
        options.saveOptions()

        let defaults = options.defaults
        let keepsDirection = saysNothingOfTheDirection(contents)
        for key in exportedKeys where contents.groups.contains(key.group) {
            if keepsDirection, directionKeys.contains(key.name) { continue }
            defaults.removeObject(forKey: key.name)
        }
        for (name, value) in values {
            defaults.set(value, forKey: name)
        }
        options.reloadFromStore(notifying: OptionsGroup.allCases.filter(contents.groups.contains))
        ApplicationIdentity.readMissing(options: options)
        return true
    }

    /// The three stored flags of the wheel's direction ("Reverse wheel direction").
    static let directionKeys: Set<String> = [
        OptionItem.Scroll.Reverse, OptionItem.Scroll.ReverseVertical, OptionItem.Scroll.ReverseHorizontal,
    ]

    /// The file holds scroll settings and none of the three direction flags (only a file
    /// made or trimmed by hand: Export… writes all three). An import then leaves the
    /// stored direction as it is. Every other missing value becomes its default, but the
    /// direction has none that is right on every Mac: a missing "reverse" reads as on,
    /// which turns the wheel round on a Mac whose Natural scrolling is off.
    static func saysNothingOfTheDirection(_ contents: Contents) -> Bool {
        return contents.groups.contains(.scroll) && directionKeys.allSatisfy { contents.scrollSwitches[$0] == nil }
    }

    /// What goes into the store for `contents`, by key: a switch as a Bool, a number as a
    /// Double, everything else as the JSON data the app's own encoders make of it
    /// (`Options.save(group:)` writes the same). `managedByScrollio` is this Mac's "Let
    /// Scrollio manage this mouse": whatever the file said, it stays. Nil when one of
    /// the values cannot be encoded: then none is to be written.
    static func storeValues(of contents: Contents, managedByScrollio: Bool) -> [String: Any]? {
        let encoder = JSONEncoder()
        var values: [String: Any] = [:]
        if let hidden = contents.hidesMenuBarIcon {
            values[OptionItem.General.HideStatusItem] = hidden
        }
        for (name, flag) in contents.scrollSwitches {
            values[name] = flag
        }
        for (name, number) in contents.scrollNumbers {
            values[name] = number
        }
        do {
            for (name, hotkey) in contents.scrollHotkeys {
                values[name] = try encoder.encode(hotkey)
            }
            if let thumbWheel = contents.thumbWheel {
                values[OptionItem.ThumbWheel.Settings] = try encoder.encode(thumbWheel)
            }
            if let allowlist = contents.allowlist {
                values[OptionItem.Application.Allowlist] = allowlist
            }
            if let applications = contents.applications {
                guard let list = Options.applicationsDataForSaving(
                    known: try encoder.encode(applications), preservedUnknown: contents.unreadApplications
                ) else { return nil }
                values[OptionItem.Application.Applications] = list
            }
            if let bindings = contents.bindings {
                guard let list = Options.bindingsDataForSaving(
                    known: try encoder.encode(bindings), preservedUnknown: contents.unreadBindings
                ) else { return nil }
                values[OptionItem.Button.Bindings] = list
            }
            if let gesture = contents.gesture {
                values[OptionItem.Gesture.Settings] = try encoder.encode(gesture)
            }
            if let ring = contents.ring {
                values[OptionItem.Ring.Settings] = try encoder.encode(ring)
            }
            if var wheel = contents.logiWheel {
                wheel.managedByScrollio = managedByScrollio
                values[OptionItem.MouseWheel.Settings] = try encoder.encode(wheel)
            }
            if let mouse = contents.logiMouse {
                values[OptionItem.MouseBasics.Settings] = try encoder.encode(mouse)
            }
        } catch {
            return nil
        }
        return values
    }

    // MARK: - Names

    /// "2026-11-12": the day in a file's name, in the user's time zone.
    static func dayStamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// The name the save panel offers: "Scrollio Settings 2026-11-12.json".
    static func defaultFileName(now: Date = Date(), timeZone: TimeZone = .current) -> String {
        let name = String(
            format: NSLocalizedString("general-settings-file-default-name", comment: ""),
            dayStamp(now, timeZone: timeZone)
        )
        return name + "." + fileExtension
    }
}

// MARK: - The file's text

/// Writes the JSON of a settings file: two spaces per level, one name per line, numbers
/// as short as they can be read back exactly ("6.3", not "6.2999999999999998", which is
/// what JSONSerialization writes). The top level and "settings" keep the order they are
/// given in; every object inside is sorted by name, so a file of the same settings is the
/// same text.
enum SettingsFileJSON {

    static func fileText(header: [(String, Any)], settings: [(String, Any)]) -> String {
        var lines = header.map { "  \(quoted($0.0)): \(text(of: $0.1, depth: 1))," }
        if settings.isEmpty {
            lines.append("  \(quoted(SettingsFile.Field.settings)): {}")
        } else {
            lines.append("  \(quoted(SettingsFile.Field.settings)): {")
            let last = settings.count - 1
            for (index, entry) in settings.enumerated() {
                lines.append("    \(quoted(entry.0)): \(text(of: entry.1, depth: 2))" + (index < last ? "," : ""))
            }
            lines.append("  }")
        }
        return "{\n" + lines.joined(separator: "\n") + "\n}\n"
    }

    /// A JSON value as text. `depth`: how deep the value's own line stands.
    static func text(of value: Any, depth: Int = 0) -> String {
        let inner = String(repeating: "  ", count: depth + 1)
        let outer = String(repeating: "  ", count: depth)
        if value is NSNull {
            return "null"
        }
        if let string = value as? String {
            return quoted(string)
        }
        if let number = value as? NSNumber {
            return text(of: number)
        }
        if let list = value as? [Any] {
            guard !list.isEmpty else { return "[]" }
            let items = list.map { inner + text(of: $0, depth: depth + 1) }
            return "[\n" + items.joined(separator: ",\n") + "\n" + outer + "]"
        }
        if let object = value as? [String: Any] {
            guard !object.isEmpty else { return "{}" }
            let items = object.keys.sorted().map { name in
                inner + quoted(name) + ": " + text(of: object[name] as Any, depth: depth + 1)
            }
            return "{\n" + items.joined(separator: ",\n") + "\n" + outer + "}"
        }
        return "null"
    }

    private static func text(of number: NSNumber) -> String {
        if CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue ? "true" : "false"
        }
        if CFNumberIsFloatType(number) {
            let double = number.doubleValue
            // Swift writes the shortest text that reads back as the same number.
            return double.isFinite ? "\(double)" : "null"
        }
        return number.stringValue
    }

    static func quoted(_ string: String) -> String {
        var out = "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }
}
