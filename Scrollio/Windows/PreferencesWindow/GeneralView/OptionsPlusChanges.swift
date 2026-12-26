//
//  OptionsPlusChanges.swift
//  Scrollio
//
//  What an import from Logi Options+ changes on this Mac, line by line, for the sheet before
//  it (`SettingsImportSheet.swift`): against the settings that are here, not against the
//  defaults, because it goes into them.
//
//  - Every button and key that comes over with its action, and the action it has now when
//    that is another one: "Back button: Lock Screen, instead of Find".
//  - Every direction of the gestures that changes, the mode and "Invert left and right" when
//    they do: "Gesture Up: Mission Control, instead of Copy", "Gestures: One action per hold,
//    instead of Follow the hand". For a button or an app that gets gestures of its own now,
//    all five directions.
//  - Every app whose thumb wheel gets a function.
//  - "instead of" stands only for what somebody set: not for a default of Scrollio's.
//
//  The words are those of a settings file's lines (`SettingsFileText`). Pure.
//

import Foundation

struct OptionsPlusChanges {

    private let here: SettingsFile.Contents
    private let brought: SettingsFile.Contents
    private let merged: SettingsFile.Contents
    private let logitech: ButtonTriggerNaming.Logitech
    /// The general gestures before and after the import.
    private let gesturesHere: MouseGestureSettings
    private let gesturesAfter: MouseGestureSettings

    init(_ preview: OptionsPlusPreview, logitech: ButtonTriggerNaming.Logitech = .live) {
        here = preview.here
        brought = preview.brought
        merged = preview.merged
        self.logitech = logitech
        gesturesHere = here.gesture ?? .default
        gesturesAfter = merged.gesture ?? gesturesHere
    }

    var lines: [String] {
        return buttonLines + thumbWheelLines + gestureLines
    }

    /// "Volume, instead of Zoom"; only the new value when there is none it takes the place of.
    static func text(_ new: String, insteadOf old: [String]) -> String {
        guard !old.isEmpty else { return new }
        return String(
            format: NSLocalizedString("general-options-plus-instead", comment: ""), new, ListFormatter.localizedString(byJoining: old)
        )
    }

    // MARK: - Where a button is set

    /// Every app, or one of the list, with its buttons and the gestures they share there.
    private struct Place {
        let bindings: [ButtonBinding]
        let gestures: MouseGestureSettings
        /// The gestures are the app's own.
        let hasOwnGestures: Bool
    }

    private func place(
        of application: Application?, in contents: SettingsFile.Contents, general: MouseGestureSettings
    ) -> Place {
        guard let application else {
            return Place(bindings: contents.bindings ?? [], gestures: general, hasOwnGestures: false)
        }
        let entry = contents.application(path: application.path, bundleID: application.bundleID)
        return Place(
            bindings: entry?.ownButtonBindings ?? [], gestures: entry?.gesturesThatRun(general: general) ?? general,
            hasOwnGestures: entry?.ownGestures != nil
        )
    }

    private func places(of application: Application?) -> (before: Place, after: Place) {
        return (place(of: application, in: here, general: gesturesHere), place(of: application, in: merged, general: gesturesAfter))
    }

    // MARK: - Buttons and the thumb wheel

    private var buttonLines: [String] {
        return brought.allBindings.map { binding, application in
            var replaced: [String] = []
            for old in places(of: application).before.bindings where old.identity == binding.identity && !old.systemShortcutName.isEmpty {
                let isTheSame = old.systemShortcutName == binding.systemShortcutName && old.openTarget == binding.openTarget && old.label == binding.label
                let name = SettingsFileText.actionName(of: old)
                if !isTheSame, !replaced.contains(name) { replaced.append(name) }
            }
            return SettingsFileText.actionLine(binding, application: application, insteadOf: replaced, logitech: logitech)
        }
    }

    private var thumbWheelLines: [String] {
        return brought.applicationThumbWheels.map { application, function in
            let old = here.application(path: application.path, bundleID: application.bundleID)?.ownThumbWheelFunction
            return SettingsFileText.thumbWheelLine(
                function, application: application, insteadOf: old == function ? [] : [old?.localizedName].compactMap { $0 }
            )
        }
    }

    // MARK: - Gestures

    /// Whose gestures a line is about.
    private enum Owner {
        case every, button(String), application(String)

        /// "Gestures", "Gestures with Back button", "Gestures in Music".
        var title: String {
            switch self {
            case .every: return NSLocalizedString("general-settings-import-gestures", comment: "")
            case .button(let name): return String(format: NSLocalizedString("general-options-plus-gestures-button", comment: ""), name)
            case .application(let name): return String(format: NSLocalizedString("general-options-plus-gestures-app", comment: ""), name)
            }
        }

        func line(_ direction: String, _ action: String) -> String {
            switch self {
            case .every:
                return String(format: NSLocalizedString("general-settings-import-gesture-line", comment: ""), direction, action)
            case .button(let name):
                return String(format: NSLocalizedString("general-settings-import-gesture-line-button", comment: ""), name, direction, action)
            case .application(let name):
                return String(format: NSLocalizedString("general-settings-import-gesture-line-app", comment: ""), name, direction, action)
            }
        }
    }

    private var gestureLines: [String] {
        var lines: [String] = []
        if brought.gesture != nil {
            lines += directions(of: .every, before: gesturesHere.actions, after: gesturesAfter.actions)
            lines += mode(of: .every, before: gesturesHere, after: gesturesAfter) + invert(of: .every, before: gesturesHere, after: gesturesAfter)
        }
        for (binding, application) in brought.allBindings where binding.runsGestures {
            let (before, after) = places(of: application)
            let old = before.bindings.first { $0.identity == binding.identity && $0.runsGestures }
            // (A button that ran the shared gestures and still does: they are said above.)
            guard binding.gestures != nil || old?.gestures != nil else { continue }
            var name = ButtonTriggerNaming.title(for: binding.triggerEvent, logitech: logitech)
            if let application {
                name = String(
                    format: NSLocalizedString("general-settings-import-launch-trigger-app", comment: ""), name, SettingsFileText.name(of: application)
                )
            }
            let now = binding.gestures?.settings(over: after.gestures) ?? after.gestures
            lines += directions(of: .button(name), before: old?.gestures?.actions, after: now.actions)
            if let old {
                lines += mode(of: .button(name), before: old.gestures?.settings(over: before.gestures) ?? before.gestures, after: now)
            }
        }
        for (application, _) in brought.applicationGestures {
            let (before, after) = places(of: application)
            let owner = Owner.application(SettingsFileText.name(of: application))
            lines += directions(of: owner, before: before.hasOwnGestures ? before.gestures.actions : nil, after: after.gestures.actions)
            lines += mode(of: owner, before: before.gestures, after: after.gestures) + invert(of: owner, before: before.gestures, after: after.gestures)
        }
        return lines
    }

    /// The directions that change; every one when there was no set before (`before` nil).
    private func directions(of owner: Owner, before: GestureActions?, after: GestureActions) -> [String] {
        return MouseGestureSettingsControls.Slot.allCases.compactMap { slot in
            let new = after[keyPath: slot.path]
            let old = before?[keyPath: slot.path]
            guard new != old else { return nil }
            let wasSet = old.map { !$0.isEmpty && $0 != GestureActions.default[keyPath: slot.path] } == true
            return owner.line(
                NSLocalizedString(slot.labelKey, comment: ""),
                Self.text(SettingsFileText.actionName(of: new), insteadOf: wasSet ? old.map { [SettingsFileText.actionName(of: $0)] } ?? [] : [])
            )
        }
    }

    private func mode(of owner: Owner, before: MouseGestureSettings, after: MouseGestureSettings) -> [String] {
        guard before.mode != after.mode else { return [] }
        func name(_ mode: MouseGestureMode) -> String {
            return NSLocalizedString("gesture-mode-" + mode.rawValue, comment: "")
        }
        return [line(owner.title, Self.text(name(after.mode), insteadOf: [name(before.mode)]))]
    }

    /// (An import from there never turns it on.)
    private func invert(of owner: Owner, before: MouseGestureSettings, after: MouseGestureSettings) -> [String] {
        guard before.invertHorizontal, !after.invertHorizontal else { return [] }
        return [line(owner.title, NSLocalizedString("general-options-plus-invert-off", comment: ""))]
    }

    private func line(_ name: String, _ value: String) -> String {
        return String(format: NSLocalizedString("general-options-plus-item", comment: ""), name, value)
    }
}

private extension ButtonBinding {
    /// Its button starts a gesture.
    var runsGestures: Bool {
        return systemShortcutName == SystemShortcut.mouseGestureNavigation.identifier
    }
}
