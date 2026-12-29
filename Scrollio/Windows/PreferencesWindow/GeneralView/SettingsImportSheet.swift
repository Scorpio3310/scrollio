//
//  SettingsImportSheet.swift
//  Scrollio
//  The sheet between choosing a settings file and importing it (General › Settings file ›
//  Import…, and Restore…). It says what the file holds, in the words of the panes, and
//  asks before anything changes:
//
//      Import these settings?
//      “Scrollio Settings 2026-11-12.json”. It says it was saved by Scrollio 1.0.1 on …
//      ┌ Scrolling settings · Thumb wheel · 3 button and key actions · Gestures ·
//      └ Logitech mouse values · 4 apps on the list · Show in menu bar: on
//      ┌ ⚠ 1 action opens an app or a file, or runs a script
//      │ Each starts at a press of its button or key. …
//      └ ⌥ F5: runs the script /Users/…/sync.sh (arguments: --all)
//      ┌ What the buttons, keys and gestures will do
//      │ ⌥ F5: Open App or File: sync.sh
//      │ ⌘ C: Switch to Computer 2
//      │ Middle button: ⇧ ⌘ Q
//      └ Gesture Up: Empty Trash
//      These settings replace the ones on this Mac. Your current settings are saved first, …
//                                                                   [Cancel] [Import]
//
//  What an imported setting can do when a button or key is pressed is the one thing a
//  user has to see before the import (SECURITY.md). So the sheet lists every button and
//  key of the file with its action, in the words of the Buttons pane, and the directions
//  of Gesture Navigation (the general ones, a button's own, an app's own) and the places of
//  the Shortcut Ring whose action is not the default one: a Logitech action writes to
//  the mouse whatever "Let Scrollio manage this mouse" says, a recorded shortcut can be
//  any key combination, "Move to Trash" on ⇧E is not what anybody wants to find out by
//  typing. Above that list, a box of its own for the actions that open an app or a file
//  or run a script (a button's, a key's, or a place's of the Shortcut Ring, named by
//  where it is, and for an app's own ring by the app too): how many, and every one with
//  its whole path and arguments.
//
//  "Import" is the button Return presses only when the file gives no button or key an
//  action and leaves the gestures and the ring as they are by default; otherwise Return is "Cancel"
//  (Esc cancels as always), and importing takes a click on "Import".
//
//  The boxes are the middle part of the sheet and scroll together when they are taller
//  than the screen leaves room for (`maximumHeight`); the title above and, below, the
//  notes and the buttons stay in place. A path, an argument or a name from the file is
//  shown as it is stored, with characters that draw nothing or turn the text around
//  written out ("\u{202E}", `SettingsFileText.visible`).
//
//  The settings of Logi Options+ are asked about with the same sheet (General › Settings from
//  Logi Options+): the same boxes with what comes over, the values of the mouse written out,
//  and a last box with what does not. They go into the settings of this Mac, so the lines say
//  what changes there (`OptionsPlusChanges`). With settings for several mice a pop-up chooses
//  one. The rings have a box of their own, "Rings": a line for each with a check box, the ring
//  drawn small as it will be (`OptionsPlusRingRow`), its name and how many shortcuts it brings.
//  A ring starts chosen only where nothing somebody set up is replaced. What the places of all
//  of them open is in the box about that whether they are chosen or not: a check box changes
//  only what "Import" does, never what the sheet shows or how tall it is. That box stands after
//  the rings here, names an app by its name, and speaks of a script or a shortcut only when one
//  would run (`runs`).
//
//  The same sheet says why a file cannot be used, or why an export or import failed: a
//  title, one or two plain sentences, "OK". It is a sheet on the settings window, never
//  an alert that is modal for the app (AGENTS.md, "Module boundaries").
//
//  `SettingsFileText` holds every text of it, pure, so the tests read the same words.
//

import Cocoa

// MARK: - Texts

enum SettingsFileText {

    private static func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    /// One line of what a file holds, with the symbol before it.
    struct Item: Equatable {
        let symbolName: String
        let text: String
    }

    /// What `contents` holds, in the order of the sidebar: one line per group of settings
    /// an import would replace. `here`, for what comes from Logi Options+: the settings it goes
    /// into. What the thumb wheel does and each value of a Logitech mouse is then written out,
    /// with the one it takes the place of ("Pointer speed: 1750 DPI, instead of 800 DPI").
    static func items(of contents: SettingsFile.Contents, into here: SettingsFile.Contents? = nil) -> [Item] {
        var items: [Item] = []
        if contents.groups.contains(.scroll) {
            items.append(Item(symbolName: "arrow.up.and.down", text: text("general-settings-import-scrolling")))
        }
        if contents.groups.contains(.thumbWheel) {
            let title = text("general-settings-import-thumb-wheel")
            let line = here.flatMap { here in
                let old = here.thumbWheel.flatMap { $0.function == ThumbWheelSettings.default.function ? nil : $0.function.localizedName }
                return value(title, contents.thumbWheel?.function.localizedName, insteadOf: old)
            }
            items.append(Item(symbolName: "arrow.left.and.right", text: line ?? title))
        }
        if contents.groups.contains(.buttons) {
            items.append(Item(
                symbolName: "button.horizontal.top.press",
                text: counted(contents.bindings?.count ?? 0, "general-settings-import-actions")
            ))
        }
        if contents.groups.contains(.gesture) {
            items.append(Item(symbolName: "hand.draw", text: text("general-settings-import-gestures")))
        }
        if contents.groups.contains(.desktops), let number = contents.scrollNumbers[OptionItem.Desktops.SwitchSpeed] {
            items.append(Item(
                symbolName: SystemShortcut.moveSpaceRight.symbolName,
                text: String(
                    format: text("general-settings-import-desktops"),
                    DesktopSwitchSpeed(stored: number).localizedName
                )
            ))
        }
        if contents.groups.contains(.ring) {
            items.append(Item(symbolName: SystemShortcut.shortcutRing.symbolName, text: text("general-settings-import-ring")))
        }
        if let here {
            items += logitechValues(of: contents, into: here).map { Item(symbolName: "computermouse", text: $0) }
        } else if contents.holdsLogitechValues {
            items.append(Item(symbolName: "computermouse", text: text("general-settings-import-logitech")))
        }
        if contents.groups.contains(.pointer), let speed = contents.scrollNumbers[OptionItem.Pointer.PreciseSpeed] {
            items.append(Item(
                symbolName: SystemShortcut.precisePointer.symbolName,
                text: String(
                    format: text("general-settings-import-precise-pointer"),
                    MouseText.percent(PrecisePointerSpeed.percent(of: speed))
                )
            ))
        }
        if contents.groups.contains(.application) {
            // Every app of the file's list ("3 apps on the list"), with or without settings
            // of its own: the list is what an import replaces. The lines after it count
            // the apps that have something of their own.
            items.append(Item(
                symbolName: "square.grid.2x2",
                text: counted(contents.applications?.count ?? 0, "general-settings-import-apps")
            ))
            // Apps whose own Shortcut Ring is in use ("Use the general ring" off).
            let ownRings = (contents.applications ?? []).filter { !$0.usesGeneralRing }.count
            if ownRings > 0 {
                items.append(Item(
                    symbolName: SystemShortcut.shortcutRing.symbolName,
                    text: counted(ownRings, "general-settings-import-app-rings")
                ))
            }
            // Apps with buttons of their own (only what differs from Buttons), the thumb
            // wheel among them.
            let ownButtons = (contents.applications ?? []).filter(\.hasOwnButtonsPart).count
            if ownButtons > 0 {
                items.append(Item(
                    symbolName: "button.horizontal.top.press",
                    text: counted(ownButtons, "general-settings-import-app-buttons")
                ))
            }
            // Apps whose own gestures are in use ("Use the general gestures" off).
            let ownGestures = (contents.applications ?? []).filter { !$0.usesGeneralGestures }.count
            if ownGestures > 0 {
                items.append(Item(symbolName: "hand.draw", text: counted(ownGestures, "general-settings-import-app-gestures")))
            }
            if contents.allowlist == true {
                items.append(Item(symbolName: "line.3.horizontal.decrease", text: text("general-settings-import-apps-limit")))
            }
        }
        if let hidden = contents.hidesMenuBarIcon {
            items.append(Item(
                symbolName: "menubar.rectangle",
                text: text(hidden ? "general-settings-import-menu-bar-off" : "general-settings-import-menu-bar-on")
            ))
        }
        return items
    }

    /// "Pointer speed: 1750 DPI, instead of 800 DPI"; nil without a value.
    private static func value(_ name: String, _ new: String?, insteadOf old: String?) -> String? {
        guard let new else { return nil }
        return String(
            format: text("general-options-plus-item"), name, OptionsPlusChanges.text(new, insteadOf: [old].compactMap { $0 }.filter { $0 != new })
        )
    }

    /// The values of a Logitech mouse that Logi Options+ has too, by the names of Mouse.
    private static func logitechValues(of contents: SettingsFile.Contents, into here: SettingsFile.Contents) -> [String] {
        func line<Value>(_ key: String, _ path: KeyPath<SettingsFile.Contents, Value?>, _ shown: (Value) -> String) -> String? {
            return value(text(key), contents[keyPath: path].map(shown), insteadOf: here[keyPath: path].map(shown))
        }
        return [
            line("mouse-pointer-speed", \.logiMouse?.pointerDPI) { MouseText.dpi($0) },
            line("mouse-wheel-mode-label", \.logiWheel?.mode) { MouseText.modeName($0) },
            line("mouse-wheel-sensitivity-label", \.logiWheel?.smartShiftSensitivity) { MouseText.percent($0) },
            line("mouse-wheel-force-label", \.logiWheel?.scrollForce) { MouseText.percent($0) },
        ].compactMap { $0 }
    }

    /// "No …", or "1 …" and "%d …" (`key` + "-none", `key` + "-other"; the catalog has the
    /// plural forms of the second).
    static func counted(_ count: Int, _ key: String) -> String {
        return count == 0 ? text(key + "-none") : String(format: text(key + "-other"), count)
    }

    /// The line under the title: the file's name, and who saved it when, if the file says.
    static func source(
        fileName: String, header: SettingsFile.Header, locale: Locale = .current, timeZone: TimeZone = .current
    ) -> String {
        let name = visible(fileName)
        guard let version = header.appVersion else {
            return String(format: text("general-settings-import-source-plain"), name)
        }
        guard let exported = header.exported else {
            return String(format: text("general-settings-import-source-version"), name, version)
        }
        return String(format: text("general-settings-import-source"), name, version, moment(exported, locale: locale, timeZone: timeZone))
    }

    /// "12 Nov 2026 at 10:42" in the user's format.
    static func moment(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    /// "2 actions open an app or a file, or run a script".
    static func launchTitle(count: Int) -> String {
        return String(format: text("general-settings-import-launch-other"), count)
    }

    /// The box's title for `actions`: `launchTitle(count:)` while they only open apps and
    /// files and run scripts; with an address to open or a shortcut to run among them, "2
    /// actions open an app, a file or an address, or run a script or a shortcut".
    static func launchTitle(of actions: [SettingsFile.LaunchAction]) -> String {
        guard actions.contains(where: { !$0.target.kind.isFile }) else {
            return launchTitle(count: actions.count)
        }
        return String(format: text("general-settings-import-launch-any-other"), actions.count)
    }

    /// Opening it runs something: a script, a shortcut, a file Terminal runs when it is opened,
    /// or an address that runs a shortcut.
    static func runs(_ target: OpenTargetPayload) -> Bool {
        switch target.kind {
        case .script, .shortcut: return true
        case .application: return false
        case .file: return ["command", "tool", "terminal"].contains((target.path as NSString).pathExtension.lowercased())
        case .url: return target.path.lowercased().hasPrefix("shortcuts:") && target.path.lowercased().contains("run-shortcut")
        }
    }

    /// The box's title for what comes from Logi Options+: "2 actions open an app or a file",
    /// with an address among them "2 actions open an app, a file or a web address"; the title of
    /// a settings file when one of them runs something.
    static func openTitle(of actions: [SettingsFile.LaunchAction]) -> String {
        guard !actions.contains(where: { runs($0.target) }) else { return launchTitle(of: actions) }
        let hasAddress = actions.contains { !$0.target.kind.isFile }
        return String(format: text(hasAddress ? "general-settings-import-launch-open-any" : "general-settings-import-launch-open"), actions.count)
    }

    /// The line of what comes from Logi Options+: "Safari › Shortcut Ring, Top: opens the app
    /// Notes". An app in the Applications folders by its name; anything else with its whole path
    /// or address (`isPath`). `names`: what the rings' box calls the apps of the rings.
    static func openLine(
        for action: SettingsFile.LaunchAction, names: [String: String], logitech: ButtonTriggerNaming.Logitech = .live
    ) -> (text: String, isPath: Bool) {
        let place = action.ringPlace.map { place in
            OptionsPlusRingOffer.name(ofPlace: place, inRingFor: action.applicationPath.map { names[$0] ?? fileName(ofApplicationAt: $0) })
        }
        guard action.target.kind == .application, OptionsPlusApplicationFinder.mayLook(at: action.target.path) else {
            return (launchLine(for: action, trigger: place, logitech: logitech), true)
        }
        let trigger = place ?? launchTrigger(of: action, logitech: logitech)
        return (String(format: text("general-settings-import-launch-app"), trigger, visible(Utils.getApplicationName(fromPath: action.target.path))), false)
    }

    /// "⌥ Button 5: runs the script /Users/…/sync.sh (arguments: --all)": the button or
    /// key, what a press does, and the whole path as it is stored. An app is opened at
    /// its path, and when nothing is there, as the app macOS knows by the stored
    /// identifier (`ShortcutExecutor.applicationURL`): the identifier is part of what a
    /// press can open, so it is written out too.
    /// `trigger`: what the line begins with, where it is not to be the usual name.
    static func launchLine(
        for action: SettingsFile.LaunchAction, trigger: String? = nil, logitech: ButtonTriggerNaming.Logitech = .live
    ) -> String {
        var target = visible(action.target.path)
        if action.target.kind == .application, let identifier = action.target.bundleID, !identifier.isEmpty {
            target = String(format: text("general-settings-import-launch-identifier"), target, visible(identifier))
        }
        if !action.target.arguments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            target = String(format: text("general-settings-import-launch-arguments"), target, visible(action.target.arguments))
        }
        let key: String
        switch action.target.kind {
        case .application: key = "general-settings-import-launch-app"
        case .file: key = "general-settings-import-launch-file"
        case .script: key = "general-settings-import-launch-script"
        // The address as it is stored, whole; the shortcut by the name it runs by.
        case .url: key = "general-settings-import-launch-address"
        case .shortcut: key = "general-settings-import-launch-shortcut"
        }
        return String(format: text(key), trigger ?? launchTrigger(of: action, logitech: logitech), target)
    }

    private static func launchTrigger(of action: SettingsFile.LaunchAction, logitech: ButtonTriggerNaming.Logitech) -> String {
        // A place of the Shortcut Ring is named by where it is ("Shortcut Ring, Top right"),
        // one of an app's own ring with the app ("Shortcut Ring in Notes, Top right"); an
        // app's own button with the app it runs in ("⌥ F5 in Notes").
        return action.ringPlace.map { place -> String in
            let name = text(ShortcutRingPlaceName.key(of: place))
            guard let path = action.applicationPath else {
                return String(format: text("general-settings-import-ring-trigger"), name)
            }
            return String(format: text("general-settings-import-ring-trigger-app"), fileName(ofApplicationAt: path), name)
        } ?? {
            let button = ButtonTriggerNaming.title(for: action.trigger, logitech: logitech)
            guard let path = action.applicationPath else { return button }
            return String(format: text("general-settings-import-launch-trigger-app"), button, fileName(ofApplicationAt: path))
        }()
    }

    // MARK: Every button, key and gesture

    /// One line per button and key of the file, in the order of the file: "⌥ F5: Mission
    /// Control", and for a button that is one app's own "⌥ F5 in Notes: Mission Control".
    /// The trigger and the action are named as the Buttons pane names them; a button or key
    /// without an action is "Default", as Buttons and an app's page say (it does what it does
    /// by itself, in an app's case while that app is in front). What that is, the sheet does
    /// not claim: it depends on the mouse.
    static func actionLines(of contents: SettingsFile.Contents, logitech: ButtonTriggerNaming.Logitech = .live) -> [String] {
        return contents.allBindings.map { actionLine($0.binding, application: $0.application, logitech: logitech) }
    }

    /// `insteadOf`: the actions the button or key has now, for what comes from Logi Options+.
    static func actionLine(
        _ binding: ButtonBinding, application: Application?, insteadOf old: [String] = [], logitech: ButtonTriggerNaming.Logitech
    ) -> String {
        let trigger = ButtonTriggerNaming.title(for: binding.triggerEvent, logitech: logitech)
        let action = OptionsPlusChanges.text(
            binding.systemShortcutName.isEmpty ? text("buttons-default") : actionName(of: binding), insteadOf: old
        )
        guard let application else {
            return String(format: text("general-settings-import-action-line"), trigger, action)
        }
        return String(format: text("general-settings-import-action-line-app"), trigger, name(of: application), action)
    }

    /// One line per app whose thumb wheel has a function of its own, by the names of
    /// Scrolling › Thumb wheel: "Thumb wheel in Notes: Zoom", "Thumb wheel in Mail: Scroll
    /// Sideways" (what the wheel does there, as its page's "Everywhere" line names it).
    static func thumbWheelLines(of contents: SettingsFile.Contents) -> [String] {
        return contents.applicationThumbWheels.map { thumbWheelLine($0.function, application: $0.application) }
    }

    static func thumbWheelLine(_ function: ThumbWheelFunction, application: Application, insteadOf old: [String] = []) -> String {
        return String(
            format: text("general-settings-import-action-line-app"),
            ThumbWheelPresentation.title, name(of: application), OptionsPlusChanges.text(function.localizedName, insteadOf: old)
        )
    }

    /// What an action does, in the Buttons pane's words: the action's name, a recorded
    /// shortcut as its keys, "No Action" (a button's or key's line says "Default" instead,
    /// `actionLines`). An action that opens or runs something
    /// is named by its file here ("Open App or File: sync.sh"); its whole path is in the
    /// box above. Nothing on disk is looked at: the paths are a file's, not the user's.
    /// A recorded shortcut the file gives a name is listed by its keys first, the name
    /// after them: the keys are what it does, the name is only what the file calls it.
    /// (An action this version does not run is only among the settings of this Mac itself,
    /// `SettingsFile.Source.thisMac`: it says so, and not what it might be.)
    static func actionName(of binding: ButtonBinding) -> String {
        guard StoredAction.isKnown(binding) else { return text("general-settings-import-action-unknown") }
        if let target = binding.openTarget {
            switch target.kind {
            case .url:
                return String(format: text("general-settings-import-action-address"), visible(target.plainName))
            case .shortcut:
                return String(format: text("general-settings-import-action-shortcut"), visible(target.path))
            case .application, .script, .file:
                let name = (target.path as NSString).lastPathComponent
                return String(format: text("general-settings-import-action-open"), visible(name.isEmpty ? target.path : name))
            }
        }
        let shown = ActionDisplayResolver().resolve(state: CellActionState(binding: binding))
        if shown.kind == .unbound {
            return text("unbound")
        }
        if let keys = shown.detail {
            return String(format: text("general-settings-import-action-named"), keys, visible(shown.title))
        }
        return shown.title
    }

    /// The same for a direction of the gestures, or their click.
    static func actionName(of held: GestureAction) -> String {
        guard !held.isEmpty else { return text("gesture-action-none") }
        return StoredAction.isKnown(gestureAction: held.action)
            ? actionName(of: held.asBinding()) : text("general-settings-import-action-unknown")
    }

    /// An app of the file's list, in every box of the sheet, by its file's name: its own
    /// actions run while that app is in front. (A name the file stores for it is only what
    /// the file calls it.)
    static func name(of application: Application) -> String {
        return fileName(ofApplicationAt: application.path)
    }

    /// An app by its file's name ("Notes" for /Applications/Notes.app), the whole path
    /// when there is none. For a program inside an app (as running apps are stored) the
    /// app's: an entry with an identifier also counts for an app of that name elsewhere
    /// (`ApplicationIdentity`), so the sheet must not name the program instead.
    static func fileName(ofApplicationAt path: String) -> String {
        let shown = ApplicationIdentity.bundlePath(ofStoredPath: path) ?? path
        let file = ((shown as NSString).lastPathComponent as NSString).deletingPathExtension
        return visible(file.isEmpty ? path : file)
    }

    /// One line per direction of Gesture Navigation (and its click) whose action is not
    /// the default one: "Gesture Up: App Exposé". None when the file leaves them alone.
    /// A recorded key combination as a button's: its keys, and a name after them. Then the
    /// same for the gestures of a button's own, with the button ("Gesture with Back button,
    /// Up: Copy"; an app's button "Gesture with Back button in Notes, …"), and for each app's
    /// own gestures (a set kept for later too), with the app: "Gesture in Notes, Up: Reload".
    /// A set in use with only default actions says so (they replace the general ones for that
    /// button, or in that app), and an app's set with "Invert left and right" on says that too.
    static func gestureLines(of contents: SettingsFile.Contents, logitech: ButtonTriggerNaming.Logitech = .live) -> [String] {
        let defaults = GestureActions.default
        func action(_ held: GestureAction) -> String {
            return held.isEmpty ? text("gesture-action-none") : actionName(of: held.asBinding())
        }
        var lines: [String] = []
        if let gesture = contents.gesture {
            lines += MouseGestureSettingsControls.Slot.allCases.compactMap { slot in
                let held = slot.action(in: gesture)
                guard held != defaults[keyPath: slot.path] else { return nil }
                return String(format: text("general-settings-import-gesture-line"), text(slot.labelKey), action(held))
            }
        }
        for entry in contents.allBindings {
            guard let gestures = entry.binding.gestures else { continue }
            var name = ButtonTriggerNaming.title(for: entry.binding.triggerEvent, logitech: logitech)
            if let application = entry.application {
                name = String(format: text("general-settings-import-launch-trigger-app"), name, Self.name(of: application))
            }
            let changed = MouseGestureSettingsControls.Slot.allCases.compactMap { slot -> String? in
                let held = gestures.actions[keyPath: slot.path]
                guard held != defaults[keyPath: slot.path] else { return nil }
                return String(format: text("general-settings-import-gesture-line-button"), name, text(slot.labelKey), action(held))
            }
            lines += changed.isEmpty ? [String(format: text("general-settings-import-gesture-defaults-button"), name)] : changed
        }
        for entry in contents.applicationGestures {
            let name = name(of: entry.application)
            let changed = MouseGestureSettingsControls.Slot.allCases.compactMap { slot -> String? in
                let held = entry.gestures.actions[keyPath: slot.path]
                guard held != defaults[keyPath: slot.path] else { return nil }
                return String(format: text("general-settings-import-gesture-line-app"), name, text(slot.labelKey), action(held))
            }
            lines += changed
            if changed.isEmpty, !entry.gestures.inherit {
                lines.append(String(format: text("general-settings-import-gesture-defaults-app"), name))
            }
            if entry.gestures.invertHorizontal {
                lines.append(String(format: text("general-settings-import-gesture-invert-app"), name))
            }
        }
        return lines
    }

    /// One line per place of the Shortcut Ring whose action is not the default one: "Ring
    /// Top right: Paste". None when the file leaves the ring as a new one is. Then the
    /// same for each app's own ring (one kept for later too), with the app: "Ring in
    /// Notes, Top right: Paste".
    static func ringLines(of contents: SettingsFile.Contents) -> [String] {
        let defaults = ShortcutRingSettings.default
        // As a button's action is named: a listed action, a key combination as its
        // keys, "Open App or File: <file>" (its whole path is in the box above).
        func action(_ place: ShortcutRingPlace) -> String {
            guard !place.isEmpty else { return text("ring-action-none") }
            return place.isKnown ? actionName(of: place.asBinding()) : text("general-settings-import-action-unknown")
        }
        var lines: [String] = (contents.ring?.places ?? []).enumerated().compactMap { index, place in
            guard place != defaults[index] else { return nil }
            return String(format: text("general-settings-import-ring-line"), text(ShortcutRingPlaceName.key(of: index)), action(place))
        }
        for ring in contents.applicationRings {
            let name = name(of: ring.application)
            lines += ring.places.enumerated().compactMap { index, place in
                guard place != defaults[index] else { return nil }
                return String(
                    format: text("general-settings-import-ring-line-app"),
                    name, text(ShortcutRingPlaceName.key(of: index)), action(place)
                )
            }
        }
        return lines
    }

    /// "3 values were out of range and were corrected."
    static func corrected(count: Int) -> String {
        return String(format: text("general-settings-import-corrected-other"), count)
    }

    /// "2 entries this version of Scrollio does not know are left out.": entries it
    /// cannot read, and buttons, keys and gesture directions with an action it does not run.
    static func unreadable(count: Int) -> String {
        return String(format: text("general-settings-import-unreadable-other"), count)
    }

    /// "2 entries this version of Scrollio does not know are kept as they are.": of this Mac's
    /// own settings, which "Restore…" brings back whole.
    static func kept(count: Int) -> String {
        return String(format: text("general-settings-import-kept-other"), count)
    }

    /// Why a file cannot be used, or an export or import was not done: plain sentences.
    static func explanation(of problem: SettingsFile.Problem) -> String {
        switch problem {
        case .cannotRead(let reason):
            return joined(text("general-settings-problem-read"), reason)
        case .tooLarge:
            return text("general-settings-problem-too-large")
        case .notASettingsFile:
            return text("general-settings-problem-not-settings")
        case .newerFormat:
            return text("general-settings-problem-newer")
        case .damaged(let part):
            return String(format: text("general-settings-problem-damaged"), visible(part))
        case .nothingToImport:
            return text("general-settings-problem-empty")
        case .tooManyEntries:
            return String(format: text("general-settings-problem-too-many"), SettingsFile.maximumEntries)
        case .cannotStore:
            return text("general-settings-problem-not-stored")
        case .cannotWrite(let reason):
            return joined(text("general-settings-problem-write"), reason)
        case .backupFailed(let reason):
            return joined(text("general-settings-problem-backup"), reason)
        case .storeUnavailable:
            return text("general-settings-problem-store")
        }
    }

    /// Why nothing can be brought over from Logi Options+.
    static func explanation(of problem: OptionsPlusProblem) -> String {
        switch problem {
        case .notFound: return text("general-options-plus-problem-read")
        case .cannotRead(let reason): return joined(text("general-options-plus-problem-read"), reason)
        case .notUnderstood: return text("general-options-plus-problem-format")
        case .nothingToBring: return text("general-options-plus-problem-nothing")
        }
    }

    private static func joined(_ sentence: String, _ reason: String) -> String {
        let reason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return LocalizedText.joined([sentence, reason])
    }

    /// `text` with every character that draws nothing, draws only space, breaks the line
    /// or turns the writing direction around written out as "\u{…}". A path, an argument
    /// or a name from a file is shown through this, so that no part of it is out of sight.
    ///
    /// What is written out (`isWrittenOut`): every space but the ordinary one (a no-break
    /// space looks like a space, and the arguments of an action are split at it too),
    /// controls and line breaks, the characters that format or are ignored by default
    /// (zero width, direction marks, variation selectors, the Hangul fillers), blank
    /// glyphs, and what has no character.
    ///
    /// A run of such characters is one mark with its length ("\u{A0}×3000"), and so is
    /// a run of four or more ordinary spaces ("\u{20}×40"): three thousand no-break
    /// spaces between two arguments showed a harmless first line and forty blank ones,
    /// the second argument far below. However long a run is, what stands for it is short.
    /// Ordinary spaces at the very start or end are written out too. Letters that look
    /// like other letters are not told apart.
    static func visible(_ text: String) -> String {
        let scalars = Array(text.unicodeScalars)
        var out = ""
        var index = 0
        while index < scalars.count {
            guard isBlank(scalars[index]) else {
                out.unicodeScalars.append(scalars[index])
                index += 1
                continue
            }
            var end = index
            while end < scalars.count, isBlank(scalars[end]) {
                end += 1
            }
            out += mark(for: scalars[index..<end], atAnEdge: index == 0 || end == scalars.count)
            index = end
        }
        return out
    }

    /// Glyphs that are blank although their character is a symbol: the Braille pattern
    /// without dots, and the object replacement character.
    static let blankGlyphs: Set<UInt32> = [0x2800, 0xFFFC]

    /// Whether `scalar` is shown as "\u{…}" and not as itself.
    static func isWrittenOut(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == " " {
            return false
        }
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .spaceSeparator, .surrogate, .privateUse, .unassigned:
            return true
        default:
            return scalar.properties.isDefaultIgnorableCodePoint || blankGlyphs.contains(scalar.value)
        }
    }

    private static func isBlank(_ scalar: Unicode.Scalar) -> Bool {
        return scalar == " " || isWrittenOut(scalar)
    }

    private static func written(_ scalar: Unicode.Scalar) -> String {
        return "\\u{" + String(scalar.value, radix: 16, uppercase: true) + "}"
    }

    /// What stands for a run of blank characters: each kind with how many of it in a
    /// row, or, when the kinds change more than four times, one mark for all of it (its
    /// first kinds and the length). Up to three ordinary spaces stay spaces, unless they
    /// stand at an edge of the text.
    private static func mark(for run: ArraySlice<Unicode.Scalar>, atAnEdge: Bool) -> String {
        var groups: [(scalar: Unicode.Scalar, count: Int)] = []
        for scalar in run {
            if let last = groups.last, last.scalar == scalar {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((scalar, 1))
            }
        }
        guard groups.count <= 4 else {
            var kinds: [Unicode.Scalar] = []
            for group in groups where !kinds.contains(group.scalar) {
                kinds.append(group.scalar)
                if kinds.count > 4 { break }
            }
            return kinds.prefix(4).map(written).joined() + (kinds.count > 4 ? "…" : "") + "×\(run.count)"
        }
        return groups.map { group -> String in
            if group.scalar == " ", group.count < 4, !atAnEdge {
                return String(repeating: " ", count: group.count)
            }
            return written(group.scalar) + (group.count > 1 ? "×\(group.count)" : "")
        }.joined()
    }
}

// MARK: - The sheet

final class SettingsImportSheetViewController: NSViewController {

    enum Content {
        /// What the file holds, with "Cancel" and "Import".
        case confirm(SettingsFile.Contents, fileName: String)
        /// What comes over from Logi Options+ and what does not, with "Cancel" and "Import".
        case optionsPlus(OptionsPlusPreview)
        /// Why something could not be done, with "OK".
        case problem(title: String, text: String)
    }

    static let width: CGFloat = 480
    static let margin: CGFloat = 20
    /// Between the title, the middle part and the notes.
    static let gap: CGFloat = 12
    /// The middle part's scroll bar stands in the sheet's right margin, so the boxes are
    /// as wide with it as without: what is left of the margin to the right of the bar.
    static var scrollBarInset: CGFloat {
        return max(0, margin - NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy))
    }
    /// The least the middle part shows, however low `maximumHeight` is.
    static let minimumMiddleHeight: CGFloat = 120

    /// The tallest the sheet gets. What does not fit scrolls, in the middle part.
    var maximumHeight = SettingsImportSheetViewController.defaultMaximumHeight()

    /// Room for the sheet under the window's title bar on the screen in use, and never
    /// more than 720 pt: a sheet is not a window.
    static func defaultMaximumHeight(screenHeight: CGFloat? = NSScreen.main?.visibleFrame.height) -> CGFloat {
        return min(720, max(420, (screenHeight ?? 900) - 160))
    }

    private(set) var content: Content
    /// "Import" was clicked.
    var onImport: (() -> Void)?
    /// Another mouse was chosen: its index in the preview's `mice`.
    var onChooseMouse: ((Int) -> Void)?
    /// "Cancel" or "OK" was clicked, or Esc pressed.
    var onClose: (() -> Void)?

    // MARK: Views (read access for tests)

    private(set) var titleLabel: NSTextField!
    /// The file's name and who it says saved it; the explanation of a problem.
    private(set) var detailLabel: NSTextField!
    /// "Mouse": for which one of several the settings of Logi Options+ are shown.
    private(set) var mousePopUp: NSPopUpButton?
    /// What the file holds, one line each.
    private(set) var itemLabels: [NSTextField] = []
    /// "2 actions open an app or a file, or run a script"; nil without such actions.
    private(set) var launchTitleLabel: NSTextField?
    private(set) var launchHintLabel: NSTextField?
    /// Every such action with its whole path, one per paragraph.
    private(set) var launchList: NSTextView?
    /// "What the buttons, keys and gestures will do"; nil when the file brings none.
    private(set) var actionsTitleLabel: NSTextField?
    /// Every button and key with its action, then the gesture directions that are not
    /// the default, one per paragraph.
    private(set) var actionList: NSTextView?
    /// "Rings": one line for each ring that can come over from Logi Options+.
    private(set) var ringRows: [OptionsPlusRingRow] = []
    private(set) var ringsTitleLabel: NSTextField?
    /// The `id`s of the rings whose check box is on.
    var chosenRings: Set<String> {
        return Set(ringRows.filter(\.isChosen).map(\.offer.id))
    }
    /// What has no counterpart, one per paragraph; nil when everything comes over.
    private(set) var leftOutList: NSTextView?
    /// The middle part: the boxes, scrolling together when they do not fit.
    private(set) var middleScrollView: NSScrollView?
    /// A line above and one below the middle part while it scrolls: where it is cut.
    private(set) var middleEdgeLines: [NSBox] = []
    private(set) var noteLabel: NSTextField?
    /// More to know under it: Logi Options+ is running, a switch is off.
    private(set) var furtherNoteLabels: [NSTextField] = []
    private(set) var unreadableLabel: NSTextField?
    /// "1 entry this version of Scrollio does not know is kept as it is."; nil when there is none.
    private(set) var keptLabel: NSTextField?
    /// "3 values were out of range and were corrected."; nil when none was.
    private(set) var correctedLabel: NSTextField?
    private(set) var importButton: NSButton?
    /// "Cancel", or "OK" of a problem.
    private(set) var closeButton: NSButton!

    /// Everything the sheet shows. Measured by itself (`rebuild`).
    private var body: NSView?
    private var contentWidth: CGFloat { return Self.width - 2 * Self.margin }

    init(content: Content) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("SettingsImportSheetViewController is built in code")
    }

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    // MARK: Building

    override func loadView() {
        let root = SettingsImportSheetView()
        root.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = root
        rebuild()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // The keyboard starts on the sheet itself, not in a list (a text that can be
        // selected would take it, and the keys with it): Return and Esc reach the buttons.
        view.window?.makeFirstResponder(view)
    }

    /// Shows something else in the same sheet: why an import that was confirmed failed.
    func show(_ content: Content) {
        self.content = content
        guard isViewLoaded else { return }
        rebuild()
    }

    private func rebuild() {
        body?.removeFromSuperview()
        itemLabels = []
        launchTitleLabel = nil
        launchHintLabel = nil
        launchList = nil
        actionsTitleLabel = nil
        actionList = nil
        leftOutList = nil
        ringRows = []
        ringsTitleLabel = nil
        mousePopUp = nil
        middleScrollView = nil
        middleEdgeLines = []
        noteLabel = nil
        furtherNoteLabels = []
        unreadableLabel = nil
        keptLabel = nil
        correctedLabel = nil
        importButton = nil

        let header = makeColumn(spacing: 4)
        let footer = makeColumn(spacing: 4)
        var middle: NSStackView?
        switch content {
        case .confirm(let contents, let fileName):
            middle = buildConfirmation(Confirmation(contents, fileName: fileName), header: header, footer: footer)
        case .optionsPlus(let preview):
            middle = buildConfirmation(Confirmation(preview), header: header, footer: footer)
        case .problem(let title, let text):
            buildProblem(title: title, text: text, header: header, footer: footer)
        }

        // The body is as tall as its parts; the middle part is as tall as its boxes, or as
        // the tallest sheet leaves room for, and then it scrolls.
        let body = NSView()
        body.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(header)
        body.addSubview(footer)
        // The margin under the buttons is the one place that gives: the sheet's height is
        // a whole number of points, what it holds may not be.
        let bottomMargin = footer.bottomAnchor.constraint(equalTo: body.bottomAnchor, constant: -Self.margin)
        bottomMargin.priority = .init(999)
        var constraints = [
            body.widthAnchor.constraint(equalToConstant: Self.width),
            header.topAnchor.constraint(equalTo: body.topAnchor, constant: Self.margin),
            header.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: Self.margin),
            footer.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: Self.margin),
            footer.bottomAnchor.constraint(lessThanOrEqualTo: body.bottomAnchor, constant: -Self.margin),
            bottomMargin,
        ]
        if let middle {
            let natural = ceil(middle.fittingSize.height)
            let others = 2 * Self.margin + header.fittingSize.height + footer.fittingSize.height + 2 * Self.gap
            let shown = min(natural, max(Self.minimumMiddleHeight, floor(maximumHeight - others)))
            let scroll = makeMiddleScroll(for: middle, scrolls: natural > shown)
            middleScrollView = scroll
            body.addSubview(scroll)
            constraints += [
                scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: Self.gap),
                scroll.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: Self.margin),
                scroll.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -Self.scrollBarInset),
                scroll.heightAnchor.constraint(equalToConstant: shown),
                footer.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: Self.gap),
            ]
            if natural > shown {
                // Where the boxes are cut, a line says so (with the scroll bar, which
                // stays in sight): what shows is not all there is.
                for edge in [scroll.topAnchor, scroll.bottomAnchor] {
                    let line = NSBox()
                    line.boxType = .separator
                    line.translatesAutoresizingMaskIntoConstraints = false
                    body.addSubview(line)
                    middleEdgeLines.append(line)
                    constraints += [
                        line.centerYAnchor.constraint(equalTo: edge),
                        line.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: Self.margin),
                        line.widthAnchor.constraint(equalToConstant: contentWidth),
                    ]
                }
            }
        } else {
            constraints.append(footer.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 16))
        }
        NSLayoutConstraint.activate(constraints)

        // Measured on the body, not on the controller's view: AppKit holds that view at its
        // preferred size (a constraint of priority 501 on the view itself), and with the
        // old size in place a sheet that shows less would measure as tall as it was.
        let size = NSSize(width: Self.width, height: ceil(body.fittingSize.height))
        view.addSubview(body)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: view.topAnchor),
            body.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        self.body = body
        view.setFrameSize(size)
        preferredContentSize = size
        // A sheet that is up does not grow with that by itself (macOS 26 and 27: the title of a
        // taller one was cut off above the edge), so its window is told.
        if let window = view.window, window.isSheet {
            window.setContentSize(size)
        }
        view.layoutSubtreeIfNeeded()
    }

    /// A column of the sheet's content width whose rows are as wide as itself.
    private func makeColumn(spacing: CGFloat) -> NSStackView {
        let column = NSStackView()
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = spacing
        // Exactly as tall as what it holds.
        column.setHuggingPriority(.required, for: .vertical)
        column.translatesAutoresizingMaskIntoConstraints = false
        column.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        return column
    }

    private func add(_ view: NSView, to column: NSStackView, spacingBefore: CGFloat? = nil) {
        if let spacingBefore, let previous = column.arrangedSubviews.last {
            column.setCustomSpacing(spacingBefore, after: previous)
        }
        column.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
    }

    /// The middle part in its scroll view. The boxes keep the sheet's content width; the
    /// scroll view reaches into the right margin, where its bar stands when there is one.
    /// A bar that is needed stays in sight (the system's own would hide until it is
    /// used): nobody takes the first boxes for all of them.
    private func makeMiddleScroll(for middle: NSStackView, scrolls: Bool) -> NSScrollView {
        let document = PreferencesPaneDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(middle)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = scrolls
        scroll.scrollerStyle = .legacy
        scroll.autohidesScrollers = false
        scroll.hasHorizontalScroller = false
        scroll.verticalScrollElasticity = scrolls ? .allowed : .none
        scroll.horizontalScrollElasticity = .none
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        NSLayoutConstraint.activate([
            middle.topAnchor.constraint(equalTo: document.topAnchor),
            middle.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            middle.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            middle.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
        ])
        return scroll
    }

    /// What a sheet with "Import" says, for a file and for Logi Options+.
    private struct Confirmation {
        let titleKey: String
        let detail: String
        var mice: [String] = []
        var selectedMouse = 0
        let items: [SettingsFileText.Item]
        /// What the boxes list, and every button, key, gesture and place of the ring in words.
        let contents: SettingsFile.Contents
        let lines: [String]
        let launchHintKey: String
        var leftOut: [String] = []
        /// What an import does with the settings of this Mac; none when there is none to make.
        let noteKey: String?
        var furtherNoteKeys: [String] = []
        /// The rings that can come over from Logi Options+, and what their places open.
        var rings: [OptionsPlusRingOffer] = []
        var ringLaunches: [SettingsFile.LaunchAction] = []
        var isFromOptionsPlus = false
        /// There is something to import whatever is chosen among the rings.
        var canImport = true
        /// Entries of `contents` that do not come in, values that were corrected, and entries
        /// that are kept although this version does not know them.
        var leftOutCount: Int { return contents.leftOutCount }
        var correctedValues: Int { return contents.correctedValues }
        var keptUnknown: Int { return contents.keptUnknown }

        init(_ contents: SettingsFile.Contents, fileName: String) {
            titleKey = "general-settings-import-title"
            detail = SettingsFileText.source(fileName: fileName, header: contents.header)
            items = SettingsFileText.items(of: contents)
            self.contents = contents
            lines = SettingsFileText.actionLines(of: contents) + SettingsFileText.thumbWheelLines(of: contents)
                + SettingsFileText.gestureLines(of: contents) + SettingsFileText.ringLines(of: contents)
            launchHintKey = "general-settings-import-launch-hint"
            noteKey = "general-settings-import-note"
        }

        init(_ preview: OptionsPlusPreview) {
            canImport = !preview.brought.groups.isEmpty
            isFromOptionsPlus = true
            rings = preview.rings
            ringLaunches = preview.ringLaunches
            titleKey = preview.bringsSomething ? "general-options-plus-title" : "general-options-plus-problem-title"
            let names = preview.mice.map { SettingsFileText.visible($0.name) }
            // (Without a mouse there are only rings.)
            detail = names.indices.contains(preview.selected)
                ? String(format: NSLocalizedString("general-options-plus-source", comment: ""), names[preview.selected])
                : NSLocalizedString("general-options-plus-source-rings", comment: "")
            if names.count > 1 { mice = names }
            selectedMouse = preview.selected
            items = SettingsFileText.items(of: preview.brought, into: preview.here)
            contents = preview.brought
            lines = OptionsPlusChanges(preview).lines
            launchHintKey = ringLaunches.isEmpty ? "general-options-plus-launch-hint" : "general-options-plus-launch-hint-rings"
            leftOut = preview.leftOut.map(SettingsFileText.visible)
            noteKey = !preview.bringsSomething ? nil : rings.isEmpty ? "general-options-plus-note" : "general-options-plus-note-rings"
            if !rings.isEmpty, !preview.opensTheRing { furtherNoteKeys.append("general-options-plus-no-trigger") }
            if !preview.mouseIsManaged, preview.brought.holdsLogitechValues { furtherNoteKeys.append("general-options-plus-not-managed") }
            if preview.optionsPlusRuns, preview.bringsSomething { furtherNoteKeys.append("general-options-plus-running") }
        }
    }

    /// Fills the title, the notes and the buttons, and returns the middle part: what the
    /// file holds, the actions that open or run something, every button, key and gesture
    /// with its action, and what does not come over from Logi Options+.
    private func buildConfirmation(_ confirmation: Confirmation, header: NSStackView, footer: NSStackView) -> NSStackView {
        let contents = confirmation.contents
        titleLabel = makeTitle(text(confirmation.titleKey))
        add(titleLabel, to: header)
        detailLabel = makeNote(confirmation.detail, width: contentWidth)
        add(detailLabel, to: header)
        if !confirmation.mice.isEmpty {
            add(makeMouseLine(confirmation.mice, selected: confirmation.selectedMouse), to: header, spacingBefore: 10)
        }

        let middle = makeColumn(spacing: Self.gap)
        if !confirmation.items.isEmpty {
            add(SettingsImportBox(rows: confirmation.items.map(makeItemRow)), to: middle)
        }
        let launches = contents.launchActions + confirmation.ringLaunches
        if !launches.isEmpty, !confirmation.isFromOptionsPlus {
            add(makeLaunchBox(
                title: SettingsFileText.launchTitle(of: launches), hint: text(confirmation.launchHintKey),
                lines: launches.map { (SettingsFileText.launchLine(for: $0), true) }
            ), to: middle)
        }
        if !confirmation.lines.isEmpty {
            let box = makeListBox(title: text("general-settings-import-actions-title"), lines: confirmation.lines)
            actionsTitleLabel = box.title
            actionList = box.list
            add(box.view, to: middle)
        }
        if !confirmation.rings.isEmpty {
            add(makeRingBox(confirmation.rings), to: middle)
        }
        if !launches.isEmpty, confirmation.isFromOptionsPlus {
            let names = Dictionary(confirmation.rings.compactMap { ring in ring.applicationName.map { (ring.id, $0) } }) { first, _ in first }
            add(makeLaunchBox(
                title: SettingsFileText.openTitle(of: launches), hint: text(confirmation.launchHintKey),
                lines: launches.map { SettingsFileText.openLine(for: $0, names: names) }
            ), to: middle)
        }
        if !confirmation.leftOut.isEmpty {
            let box = makeListBox(title: text("general-options-plus-left-out"), lines: confirmation.leftOut)
            leftOutList = box.list
            add(box.view, to: middle)
        }

        if let key = confirmation.noteKey {
            let note = makeNote(text(key), width: contentWidth)
            noteLabel = note
            add(note, to: footer)
        }
        for key in confirmation.furtherNoteKeys {
            let further = makeNote(text(key), width: contentWidth)
            furtherNoteLabels.append(further)
            add(further, to: footer)
        }
        if confirmation.leftOutCount > 0 {
            let unreadable = makeNote(SettingsFileText.unreadable(count: confirmation.leftOutCount), width: contentWidth)
            unreadableLabel = unreadable
            add(unreadable, to: footer)
        }
        if confirmation.keptUnknown > 0 {
            let kept = makeNote(SettingsFileText.kept(count: confirmation.keptUnknown), width: contentWidth)
            keptLabel = kept
            add(kept, to: footer)
        }
        if confirmation.correctedValues > 0 {
            let corrected = makeNote(SettingsFileText.corrected(count: confirmation.correctedValues), width: contentWidth)
            correctedLabel = corrected
            add(corrected, to: footer)
        }

        let cancel = SettingsSheetCancelButton(
            title: text("general-settings-import-cancel"), target: self, action: #selector(closeClicked(_:))
        )
        cancel.bezelStyle = .push
        cancel.controlSize = .regular
        cancel.translatesAutoresizingMaskIntoConstraints = false
        let confirm = PreferencesGroupedForm.makePushButton(
            title: text("general-settings-import-confirm"), target: self, action: #selector(importClicked(_:))
        )
        // Return imports only a file that gives no button or key an action and leaves the
        // gestures at their defaults. Otherwise Return is "Cancel" (and so is Esc, as
        // always), and importing takes a click on "Import".
        // The same while there is nothing to import, only something that is left out, and with
        // rings, whose places are actions too.
        canImportWithoutRings = confirmation.canImport
        importButton = confirm
        ringChoiceChanged()
        if contents.bringsActions || !confirmation.canImport || !confirmation.rings.isEmpty {
            cancel.keyEquivalent = "\r"
            cancel.alsoTakesEscape = true
        } else {
            confirm.keyEquivalent = "\r"
            cancel.keyEquivalent = "\u{1b}"
        }
        closeButton = cancel
        add(makeButtonLine([cancel, confirm]), to: footer, spacingBefore: 16)
        return middle
    }

    private func buildProblem(title: String, text problem: String, header: NSStackView, footer: NSStackView) {
        titleLabel = makeTitle(title)
        add(titleLabel, to: header)
        detailLabel = makeNote(problem, width: contentWidth)
        detailLabel.font = PreferencesGroupedForm.titleFont
        detailLabel.textColor = .labelColor
        add(detailLabel, to: header, spacingBefore: 6)
        let ok = PreferencesGroupedForm.makePushButton(
            title: text("general-settings-import-ok"), target: self, action: #selector(closeClicked(_:))
        )
        ok.keyEquivalent = "\r"
        closeButton = ok
        add(makeButtonLine([ok]), to: footer)
    }

    private func makeTitle(_ title: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: title)
        label.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        label.textColor = .labelColor
        label.isSelectable = false
        label.preferredMaxLayoutWidth = contentWidth
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    /// A muted line of the hint size that wraps at `width`.
    private func makeNote(_ note: String, width: CGFloat) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: note)
        label.font = PreferencesGroupedForm.explanationFont
        label.textColor = .secondaryLabelColor
        label.isSelectable = false
        label.preferredMaxLayoutWidth = width
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    /// The title of a box: the size of a row's title, semibold.
    private func makeBoxTitle(_ title: String, width: CGFloat) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: title)
        label.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        label.textColor = .labelColor
        label.isSelectable = false
        label.preferredMaxLayoutWidth = width
        return label
    }

    private func makeSymbol(_ name: String, color: NSColor) -> NSImageView {
        let image = NSImageView()
        image.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: NSFont.systemFontSize, weight: .regular)
        image.contentTintColor = color
        image.imageScaling = .scaleNone
        // The words next to it say what the line is.
        image.setAccessibilityElement(false)
        image.translatesAutoresizingMaskIntoConstraints = false
        image.widthAnchor.constraint(equalToConstant: 20).isActive = true
        return image
    }

    private func makeItemRow(_ item: SettingsFileText.Item) -> NSView {
        let label = NSTextField(labelWithString: item.text)
        label.font = PreferencesGroupedForm.titleFont
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        itemLabels.append(label)
        let row = NSStackView(views: [makeSymbol(item.symbolName, color: .secondaryLabelColor), label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    /// The box about actions that open an app, a file or an address, or run a script or a
    /// shortcut: how many, what that means, and every one of them with its whole path (the
    /// whole address, the shortcut's name).
    /// (A path is set in a typewriter's letters.)
    private func makeLaunchBox(title titleText: String, hint hintText: String, lines: [(text: String, isPath: Bool)]) -> NSView {
        let inner = contentWidth - 2 * SettingsImportBox.inset
        let title = makeBoxTitle(titleText, width: inner - 28)
        launchTitleLabel = title
        let heading = NSStackView(views: [makeSymbol("exclamationmark.triangle.fill", color: .systemOrange), title])
        heading.orientation = .horizontal
        heading.alignment = .top
        heading.spacing = 8

        let hint = makeNote(hintText, width: inner)
        launchHintLabel = hint

        let list = makeList(
            lines.map(\.text), font: Self.listFont,
            fonts: lines.map { $0.isPath ? NSFont.monospacedSystemFont(ofSize: PreferencesForm.hintFontSize, weight: .regular) : Self.listFont },
            width: inner, accessibilityLabel: title.stringValue
        )
        launchList = list
        return SettingsImportBox(rows: [heading, hint, list])
    }

    private static let listFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize + 1)

    /// A box with a title and a line for each entry: every button and key of the file with
    /// what it will do and the directions of Gesture Navigation that are not the default; or
    /// what does not come over.
    private func makeListBox(title: String, lines: [String]) -> (view: NSView, title: NSTextField, list: NSTextView) {
        let inner = contentWidth - 2 * SettingsImportBox.inset
        let title = makeBoxTitle(title, width: inner)
        let list = makeList(
            lines, font: Self.listFont, width: inner, accessibilityLabel: title.stringValue
        )
        return (SettingsImportBox(rows: [title, list]), title, list)
    }

    /// There is something to import when no ring is chosen.
    private var canImportWithoutRings = true

    /// "Rings", and a line for each.
    private func makeRingBox(_ rings: [OptionsPlusRingOffer]) -> NSView {
        let inner = contentWidth - 2 * SettingsImportBox.inset
        let title = makeBoxTitle(text("general-options-plus-rings"), width: inner)
        ringsTitleLabel = title
        ringRows = rings.map { OptionsPlusRingRow($0, width: inner) }
        for row in ringRows {
            row.onChange = { [weak self] in self?.ringChoiceChanged() }
        }
        return SettingsImportBox(rows: [title] + ringRows)
    }

    private func ringChoiceChanged() {
        importButton?.isEnabled = canImportWithoutRings || !chosenRings.isEmpty
    }

    /// "Mouse" and the pop-up with the mice Logi Options+ keeps settings for.
    private func makeMouseLine(_ names: [String], selected: Int) -> NSView {
        let label = NSTextField(labelWithString: text("general-options-plus-mouse"))
        label.font = PreferencesGroupedForm.titleFont
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        // (Items of a menu: the button's own `addItem(withTitle:)` drops one of the same name.)
        for name in names {
            popUp.menu?.addItem(NSMenuItem(title: name, action: nil, keyEquivalent: ""))
        }
        popUp.selectItem(at: selected)
        popUp.target = self
        popUp.action = #selector(mouseChosen(_:))
        popUp.setAccessibilityTitleUIElement(label)
        mousePopUp = popUp
        let line = NSStackView(views: [label, popUp])
        line.orientation = .horizontal
        line.alignment = .firstBaseline
        line.spacing = 8
        return line
    }

    /// Lines of text, each a paragraph of its own (what does not fit goes on, indented, on
    /// the next line), as tall as the text: a list does not scroll by itself, the middle
    /// part of the sheet does. The text can be selected and copied.
    /// `fonts`: one for each line, where they are not all `font`.
    private func makeList(_ lines: [String], font: NSFont, fonts: [NSFont] = [], width: CGFloat, accessibilityLabel: String) -> NSTextView {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 10))
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.isRichText = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = false
        textView.isVerticallyResizable = false
        textView.isHorizontallyResizable = false
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.headIndent = 14
        paragraph.paragraphSpacing = 4
        textView.textStorage?.setAttributedString(NSAttributedString(string: lines.joined(separator: "\n"), attributes: [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]))
        var start = 0
        for (line, own) in zip(lines, fonts) {
            let length = (line as NSString).length
            textView.textStorage?.addAttribute(.font, value: own, range: NSRange(location: start, length: length))
            start += length + 1
        }
        textView.setAccessibilityLabel(accessibilityLabel)
        var height: CGFloat = 0
        if let container = textView.textContainer, let layout = textView.layoutManager {
            layout.ensureLayout(for: container)
            height = ceil(layout.usedRect(for: container).height)
        }
        textView.setFrameSize(NSSize(width: width, height: height))
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.heightAnchor.constraint(equalToConstant: max(height, 14)).isActive = true
        return textView
    }

    /// The buttons at the right edge, the one that goes on last.
    private func makeButtonLine(_ buttons: [NSButton]) -> NSView {
        let line = NSView()
        line.translatesAutoresizingMaskIntoConstraints = false
        let row = NSStackView(views: buttons)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        line.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: line.topAnchor),
            row.bottomAnchor.constraint(equalTo: line.bottomAnchor),
            row.trailingAnchor.constraint(equalTo: line.trailingAnchor),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: line.leadingAnchor),
        ])
        for button in buttons {
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 76).isActive = true
        }
        return line
    }

    // MARK: Actions

    @objc func importClicked(_ sender: Any?) {
        onImport?()
    }

    /// Shows what comes over for that mouse, in the same sheet. The keyboard stays on the
    /// pop-up when it was there: the sheet is built anew.
    @objc func mouseChosen(_ sender: NSPopUpButton) {
        let hadKeyboard = view.window?.firstResponder === sender
        onChooseMouse?(sender.indexOfSelectedItem)
        if hadKeyboard, let mousePopUp { view.window?.makeFirstResponder(mousePopUp) }
    }

    @objc func closeClicked(_ sender: Any?) {
        onClose?()
    }

    /// Esc.
    override func cancelOperation(_ sender: Any?) {
        onClose?()
    }
}

/// The sheet's own view: it can hold the keyboard, so that the list of paths does not.
final class SettingsImportSheetView: NSView {
    override var acceptsFirstResponder: Bool {
        return true
    }
}

/// "Cancel" where it is the default button (Return): Esc presses it too. A button has one
/// key equivalent; this one also answers the Esc key, the way a window looks for the
/// button of a key (`performKeyEquivalent`).
final class SettingsSheetCancelButton: NSButton {

    static let escapeKeyCode: UInt16 = 53
    var alsoTakesEscape = false

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if alsoTakesEscape, isEnabled, event.type == .keyDown, modifiers.isEmpty, event.keyCode == Self.escapeKeyCode {
            return sendAction(action, to: target)
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// A rounded box of the panes' fill with its rows under each other.
final class SettingsImportBox: NSView {

    static let inset: CGFloat = 12

    init(rows: [NSView]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Self.inset),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.inset),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.inset),
        ])
        for row in rows {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    required init?(coder: NSCoder) {
        fatalError("SettingsImportBox is built in code")
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = PreferencesGroupedForm.boxCornerRadius
        PreferencesGroupedForm.boxFillColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        if PreferencesGroupedForm.isHighContrast(effectiveAppearance) {
            PreferencesGroupedForm.drawOutline(of: bounds)
        }
    }
}
