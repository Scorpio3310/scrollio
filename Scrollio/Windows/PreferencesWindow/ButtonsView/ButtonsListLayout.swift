//
//  ButtonsListLayout.swift
//  Mos
//  Which rows the Buttons pane shows, top to bottom. With a mouse that has a drawing of its
//  own connected (an MX Master, an MX Anywhere 3, the MX Vertical): one row per button of
//  that mouse, in the order they sit on it, each with the binding of that button without
//  modifiers, or none ("Default"), and on an MX Master the thumb wheel's row after the mode
//  shift button; then every other binding, as stored, under "Other buttons and keys". With
//  any other mouse: the bindings as stored, as before. Also the trigger a "Default" row
//  stores once it gets an action, and what it says until then. Pure: the pane and its tests
//  share it, and nothing is stored by it.
//
//  The thumb wheel's row is a row of its own kind: it is no button and has no binding. It
//  shows what the sideways wheel does (Options.shared.thumbWheel, as under Scrolling), and
//  the bindings are laid out exactly as without it.
//

import Cocoa

extension ButtonsMousePart {

    /// The buttons of `mouse` that get a row of their own, in the order they sit on it: the
    /// wheel and the button behind it, the side buttons front to back, then the thumb rest.
    /// On the MX Vertical the button on its top comes right after the wheel: what the
    /// fingers work first (the view from above), then what the thumb works. Left and right
    /// clicks are not listed; a mouse without a drawing of its own has none.
    static func listed(on mouse: MouseArtworkModel) -> [ButtonsMousePart] {
        let order: [ButtonsMousePart]
        switch mouse {
        case .mxMaster4: order = [.middle, .modeShift, .gesture, .forward, .back, .thumbPanel]
        case .mxMaster3, .mxMaster2S: order = [.middle, .modeShift, .forward, .back, .gesture]
        case .mxAnywhere3: order = [.middle, .modeShift, .forward, .back]
        case .mxVertical: order = [.middle, .pointerSpeed, .forward, .back]
        case .generic: order = []
        }
        return order.filter { mouse.has($0.artworkPart) }
    }

    /// The role of the Logitech control that is this part; nil for left and right.
    var logitechRole: LogiControlRole? {
        switch self {
        case .left, .right: return nil
        case .middle: return .middle
        case .back: return .back
        case .forward: return .forward
        case .gesture: return .gesture
        case .modeShift: return .modeShift
        case .thumbPanel: return .thumbPanel
        case .pointerSpeed: return .pointerSpeed
        }
    }

    /// What "+" records when this part of the connected Logitech mouse is pressed, without
    /// modifiers (`normalizedTrigger`): the standard middle, back or forward button where
    /// the mouse sends it as one (over Bluetooth Scrollio leaves those buttons native; a
    /// control no Logitech session reports is not diverted at all), otherwise the Logitech
    /// control, which reaches Scrollio only diverted (over a receiver every control is
    /// diverted while "+" records; the gesture button, the mode shift button and the thumb
    /// panel always). Left and right: the left and right buttons. Reads, never writes to a
    /// mouse.
    func recordedTrigger(
        logitechCode: (LogiControlRole) -> UInt16 = { LogiCenter.shared.scrollioCode(for: $0) },
        diagnosis: (UInt16) -> LogiButtonCaptureDiagnosis = { LogiCenter.shared.buttonCaptureDiagnosis(forScrollioCode: $0) }
    ) -> RecordedEvent {
        guard let role = logitechRole else {
            return RecordedEvent(type: .mouse, code: self == .left ? 0 : 1, modifiers: 0, deviceFilter: nil)
        }
        let code = logitechCode(role)
        let found = diagnosis(code)
        if let native = found.nativeMouseButton, found.ownershipKey == nil || found.usesNativeEvents {
            return RecordedEvent(type: .mouse, code: native, modifiers: 0, deviceFilter: nil)
        }
        return RecordedEvent(type: .mouse, code: code, modifiers: 0, deviceFilter: nil)
    }

    /// What the button does while it has no action, where that is certain: the standard
    /// buttons reach the app as they are, and the mode shift button switches the wheel by
    /// itself. Anything else: no claim.
    var defaultExplanationKey: String {
        switch self {
        case .back: return "buttons-default-back"
        case .forward: return "buttons-default-forward"
        case .middle: return "buttons-default-middle"
        case .modeShift: return "buttons-default-mode-shift"
        // The MX Vertical's top button: what it does by itself is known from Logitech's
        // description only, so no more is claimed than for the others.
        case .left, .right, .gesture, .thumbPanel, .pointerSpeed: return "buttons-default-own"
        }
    }

    /// What "Default" does, named in its parentheses ("Default (Back)"), for the parts whose
    /// `defaultExplanationKey` says it for certain; nil for every other part.
    var defaultEffectKey: String? {
        switch self {
        case .back: return "buttons-default-effect-back"
        case .forward: return "buttons-default-effect-forward"
        case .middle: return "buttons-default-effect-middle"
        // The action of that name does the same thing.
        case .modeShift: return SystemShortcut.logiSmartShiftToggle.identifier
        case .left, .right, .gesture, .thumbPanel, .pointerSpeed: return nil
        }
    }

    /// The part whose effect a row of `trigger` without an action names ("Default (Back)"),
    /// nil where it is not certain: a key, a button pressed with modifier keys, a button the
    /// Mac knows only by its number (one placed on a part still sends its number), a part
    /// without a known effect, and a part whose Logitech control Scrollio catches for
    /// another binding (`isCaught`, `ButtonsListLayout.catchesControl`: the plain press then
    /// reaches only Scrollio). An app's own "Default" still sends the standard middle, back
    /// or forward button then (`InputProcessor.standardButton(forAppsOwnDefault:)`), never
    /// the mode shift button's switch (`isAppsOwn`).
    /// - Parameter part: the row's part; nil: the part `trigger` presses.
    static func defaultEffect(
        of trigger: RecordedEvent,
        part: ButtonsMousePart? = nil,
        isCaught: Bool,
        isAppsOwn: Bool = false,
        logitechRole: (UInt16) -> LogiControlRole? = { LogiCenter.shared.controlRole(forScrollioCode: $0) }
    ) -> ButtonsMousePart? {
        guard trigger.type == .mouse,
              UInt64(trigger.modifiers) & ButtonBinding.customBindingRelevantModifierMask == 0,
              ButtonTriggerPicture.number(for: trigger) == nil,
              let part = part ?? ButtonsListLayout.plainPart(of: trigger, logitechRole: logitechRole),
              part.defaultEffectKey != nil
        else { return nil }
        if isCaught && !(isAppsOwn && part != .modeShift) {
            return nil
        }
        return part
    }

    /// "Back", "Middle Click", "Switch Wheel Mode": what "Default" does, for its parentheses.
    var defaultEffectName: String? {
        return defaultEffectKey.map { NSLocalizedString($0, comment: "") }
    }

    /// What a row says without an action: "Default (Back)" where `effect` is certain, else
    /// "Default".
    static func defaultTitle(effect: ButtonsMousePart?) -> String {
        guard let name = effect?.defaultEffectName else { return NSLocalizedString("buttons-default", comment: "") }
        return String(format: NSLocalizedString("buttons-default-with", comment: ""), name)
    }
}

/// What a press of a button or key does while its row has no action, as the input side
/// decides it (`InputProcessor`, `ButtonUtils`): "Default" only where the press passes
/// through. Pure: the Buttons pane, the trigger choosers and an app's Buttons part share it.
enum ButtonDefaultOutcome: Equatable {
    /// The press passes through: the button or key does what it does by itself, with the
    /// effect where that is certain ("Default (Back)").
    case passes(ButtonsMousePart?)
    /// Another binding with an action runs on that press: a button bound without modifier
    /// keys also runs with them, and a binding without an action is skipped ("No Action",
    /// "A press runs Mission Control.").
    case runs(ButtonBinding)
    /// Scrollio catches the button's Logitech control for another binding (or for a key of
    /// Scrolling › While you hold a key), no binding runs and the press is not passed on:
    /// it does nothing ("No Action"). A control without a standard button (the gesture
    /// button, the mode shift button, the thumb panel), and any button While you hold a key
    /// takes; a caught middle, back or forward button that no binding takes goes on as the
    /// standard button and `passes`.
    case caught

    /// What the row's pull-down says: "Default (Back)", "Default", or "No Action" where a
    /// press does not pass through.
    var title: String {
        switch self {
        case .passes(let effect): return ButtonsMousePart.defaultTitle(effect: effect)
        case .runs, .caught: return NSLocalizedString("unbound", comment: "")
        }
    }

    /// What "Default" does where that is certain; nil for any other outcome.
    var effect: ButtonsMousePart? {
        guard case .passes(let effect) = self else { return nil }
        return effect
    }

    /// Whether the connected mouse sends the Logitech control of `code` as the standard
    /// button it is, whatever Scrollio asks of it: over Bluetooth the middle, back and
    /// forward buttons are never diverted (the Logitech side's delivery rule), so no binding
    /// and no hold key catches them and their press always arrives as the standard button.
    /// False on a receiver, for every other control and without a Logitech mouse. A seam
    /// (tests have no mouse); it reads what the sessions know and never asks a mouse.
    static var arrivesAsStandardButton: (UInt16) -> Bool = {
        LogiCenter.shared.buttonCaptureDiagnosis(forScrollioCode: $0).usesNativeEvents
    }

    /// What a press of `trigger` does while it has no action.
    /// - Parameters:
    ///   - part: the row's part (a button of the mouse); nil: the part `trigger` presses.
    ///   - bindings: the bindings the press goes by (an app's own merged over Buttons' for a
    ///     row of the app's own).
    ///   - catching: the bindings whose Logitech controls Scrollio asks the mouse for; nil:
    ///     `bindings` (for an app's own row: those with an action, not its own "Default").
    ///   - holdKeys: the keys of Scrolling › While you hold a key the mouse is asked for
    ///     (`holdKeysThatCatch`): a Logitech one catches its control, a standard one only
    ///     listens. Nothing catches a button the mouse keeps to itself
    ///     (`arrivesAsStandardButton`).
    ///   - isAppsOwn: the row is an app's own "Default": a caught press that reaches it goes
    ///     on as the standard middle, back or forward button
    ///     (`InputProcessor.standardButton(forAppsOwnDefault:)`). Only one stored under the
    ///     Logitech code is reached: a caught press arrives as the control.
    static func of(
        _ trigger: RecordedEvent,
        part rowPart: ButtonsMousePart? = nil,
        bindings: [ButtonBinding],
        catching: [ButtonBinding]? = nil,
        holdKeys: [ScrollHotkey] = [],
        isAppsOwn: Bool = false,
        isLogitechCode: (UInt16) -> Bool = { LogiCenter.shared.isLogiCode($0) },
        logitechRole: (UInt16) -> LogiControlRole? = { LogiCenter.shared.controlRole(forScrollioCode: $0) }
    ) -> ButtonDefaultOutcome {
        // (A Double Click or a Hold has no effect of its own to name: see below.)
        let effect = trigger.pressKind == .click
            ? ButtonsMousePart.defaultEffect(of: trigger, part: rowPart, isCaught: false, logitechRole: logitechRole) : nil
        // The control the button is, whatever the modifier keys (a key and a button the Mac
        // knows only by its number are none).
        let part = trigger.type == .mouse && ButtonTriggerPicture.number(for: trigger) == nil
            ? ButtonsMousePart.part(for: trigger, logitechRole: logitechRole) : nil
        // The part as far as catching goes: none while the mouse keeps the button to itself
        // (over Bluetooth the middle, back and forward buttons).
        let control = isLogitechCode(trigger.code)
            ? trigger.code : LogiStandardMouseButtonAlias.logitechCode(forNativeButton: trigger.code) ?? trigger.code
        let catchable = part != nil && arrivesAsStandardButton(control) ? nil : part
        let isHoldKey = catchable.map { part in
            holdKeys.contains { key in
                key.type == .mouse && isLogitechCode(key.code) && ButtonsMousePart.part(
                    for: RecordedEvent(type: .mouse, code: key.code, modifiers: 0, deviceFilter: nil), logitechRole: logitechRole
                ) == part
            }
        } ?? false
        let caught = isHoldKey || catchable.map { part in
            ButtonsListLayout.catchesControl(
                of: part, in: catching ?? bindings, isLogitechCode: isLogitechCode, logitechRole: logitechRole
            )
        } ?? false
        // The press as it reaches Scrollio: a caught control as itself (over HID++); one the
        // mouse keeps as the standard middle, back or forward button it sends, or not at
        // all (the mouse does its own thing).
        var code = trigger.code
        if part != nil {
            if caught {
                code = isLogitechCode(code) ? code : LogiStandardMouseButtonAlias.logitechCode(forNativeButton: code) ?? code
            } else if isLogitechCode(code) {
                guard let native = LogiStandardMouseButtonAlias.nativeButtonCode(forScrollioCode: code) else {
                    return .passes(effect)
                }
                code = native
            }
        }
        let press = InputEvent(
            type: trigger.type, code: code, modifiers: CGEventFlags(rawValue: UInt64(trigger.modifiers)),
            phase: .down, source: .hidPP, device: nil
        )
        // (A Double Click goes by the Double Click bindings only, a Hold by the Holds.)
        let match = ButtonUtils.bestMatch(
            among: bindings, for: press, kind: trigger.pressKind, where: { ButtonUtils.isRunnable($0.triggerEvent) }
        )
        if let match, CellActionState(binding: match).hasBoundAction {
            return .runs(match)
        }
        // A Double Click or a Hold without an action is as if it were not there: the
        // presses do what the button's Click does (`InputProcessor.pressKindBindings`).
        guard trigger.pressKind == .click else { return .passes(nil) }
        guard caught else { return .passes(effect) }
        // A caught middle, back or forward button goes on as the standard button it is
        // when no binding takes its press (`InputProcessor.standardButton(
        // forCaughtPressWithoutBinding:)`), unless While you hold a key takes it or a
        // binding stored under the standard number has an action for it (the caught press
        // does not reach that one); and when the app's own "Default" takes it
        // (`standardButton(forAppsOwnDefault:)`).
        if let native = LogiStandardMouseButtonAlias.nativeButtonCode(forScrollioCode: code), (2...4).contains(native) {
            if match == nil, !isHoldKey {
                let asStandard = InputEvent(
                    type: .mouse, code: native, modifiers: press.modifiers, phase: .down, source: .hidPP, device: nil
                )
                let other = ButtonUtils.bestMatch(among: bindings, for: asStandard, where: { ButtonUtils.isRunnable($0.triggerEvent) })
                if other?.systemShortcutName.isEmpty ?? true {
                    return .passes(effect)
                }
            }
            if isAppsOwn, let match, match.systemShortcutName.isEmpty {
                return .passes(effect)
            }
        }
        return .caught
    }

    /// The keys of Scrolling › While you hold a key that the mouse is asked for: the
    /// Scrolling pane's and those of every app with Scrolling settings of its own
    /// (`LogiUsageBootstrap` asks for all of them, whatever app is in front).
    static func holdKeysThatCatch(
        general: OPTIONS_SCROLL_DEFAULT = Options.shared.scroll,
        applications: EnhanceArray<Application> = Options.shared.application.applications
    ) -> [ScrollHotkey] {
        func keys(_ scroll: OPTIONS_SCROLL_DEFAULT) -> [ScrollHotkey] {
            return [scroll.dash, scroll.slow, scroll.toggle, scroll.zoom, scroll.block].compactMap { $0 }
        }
        var result = keys(general)
        for index in 0..<applications.count {
            guard let application = applications.get(by: index), !application.inherit else { continue }
            result += keys(application.scroll)
        }
        return result
    }
}

/// The rows of the Buttons pane (see the file header). Pure.
struct ButtonsListLayout: Equatable {

    /// A button of the shown mouse.
    struct PartRow: Equatable {
        let part: ButtonsMousePart
        /// The stored binding of the button without modifiers; nil: none ("Default").
        let binding: ButtonBinding?
    }

    /// One row of the list.
    enum Row: Equatable {
        /// A button of the shown mouse.
        case part(PartRow)
        /// The thumb wheel of the shown mouse: what it does, not a binding.
        case thumbWheel
        /// Any other binding, under "Other buttons and keys".
        case other(ButtonBinding)
    }

    /// The id of the thumb wheel's row in the list. A part of the drawing, so it is never
    /// the id of another row (a button of the mouse, or a binding's id).
    static let thumbWheelRowID = AnyHashable(MouseArtworkPart.thumbWheel)

    /// The buttons of the shown mouse, in the order they sit on it; none for a mouse
    /// without a drawing of its own.
    let partRows: [PartRow]
    /// The shown mouse has a thumb wheel: it gets a row after the mode shift button.
    let hasThumbWheel: Bool
    /// Every other binding, in the stored order: with modifiers, keys, numbered buttons not
    /// placed on a part, controls the shown mouse does not have, and a second binding of a
    /// button that has its row.
    let others: [ButtonBinding]

    init(partRows: [PartRow], hasThumbWheel: Bool = false, others: [ButtonBinding]) {
        self.partRows = partRows
        self.hasThumbWheel = hasThumbWheel
        self.others = others
    }

    /// - Parameters:
    ///   - bindings: as stored.
    ///   - mouse: the drawing of the shown mouse.
    ///   - logitechRole: what a Logitech code is on the mouse.
    static func make(
        bindings: [ButtonBinding],
        mouse: MouseArtworkModel,
        logitechRole: (UInt16) -> LogiControlRole? = { LogiCenter.shared.controlRole(forScrollioCode: $0) }
    ) -> ButtonsListLayout {
        var taken = Set<UUID>()
        let partRows = ButtonsMousePart.listed(on: mouse).map { part -> PartRow in
            let candidates = bindings.filter {
                !taken.contains($0.id) && plainPart(of: $0.triggerEvent, logitechRole: logitechRole) == part
            }
            // Two bindings of one button (the standard Back button and the Logitech one):
            // the one with an action is the row, the other stays below.
            let chosen = candidates.first { CellActionState(binding: $0).hasBoundAction } ?? candidates.first
            if let chosen {
                taken.insert(chosen.id)
            }
            return PartRow(part: part, binding: chosen)
        }
        return ButtonsListLayout(
            partRows: partRows,
            hasThumbWheel: showsThumbWheel(on: mouse),
            others: bindings.filter { !taken.contains($0.id) }
        )
    }

    /// The thumb wheel has a row on a mouse whose drawing has one (the MX Master 4, 3,
    /// 3S and 2S). Any other mouse's sideways wheel is set up under Scrolling only.
    static func showsThumbWheel(on mouse: MouseArtworkModel) -> Bool {
        return mouse.has(.thumbWheel) && !ButtonsMousePart.listed(on: mouse).isEmpty
    }

    /// Every row, top to bottom: the buttons of the mouse with the thumb wheel right after
    /// the mode shift button (after the last button if the mouse had none), then the other
    /// bindings.
    var rows: [Row] {
        var result = partRows.map(Row.part)
        if hasThumbWheel {
            let after = partRows.firstIndex { $0.part == .modeShift }.map { $0 + 1 } ?? partRows.count
            result.insert(.thumbWheel, at: after)
        }
        return result + others.map(Row.other)
    }

    /// The part `event` presses when it has no modifiers; nil for a key, a trigger with
    /// modifiers ("⌥ Back button"), a Double Click or a Hold ("Back button · Hold": listed
    /// under the other buttons) and a button the drawing does not show.
    static func plainPart(
        of event: RecordedEvent,
        logitechRole: (UInt16) -> LogiControlRole? = { LogiCenter.shared.controlRole(forScrollioCode: $0) }
    ) -> ButtonsMousePart? {
        guard event.type == .mouse,
              UInt64(event.modifiers) & ButtonBinding.customBindingRelevantModifierMask == 0,
              event.pressKind == .click
        else { return nil }
        return ButtonsMousePart.part(for: event, logitechRole: logitechRole)
    }

    /// The parts that have a row.
    var parts: [ButtonsMousePart] {
        return partRows.map(\.part)
    }

    /// The row of `part`, nil when it has none.
    func row(of part: ButtonsMousePart) -> PartRow? {
        return partRows.first { $0.part == part }
    }

    /// The part whose row `event` (without modifiers) is; nil when it has none.
    func part(for event: RecordedEvent, logitechRole: (UInt16) -> LogiControlRole? = { LogiCenter.shared.controlRole(forScrollioCode: $0) }) -> ButtonsMousePart? {
        guard let part = Self.plainPart(of: event, logitechRole: logitechRole), parts.contains(part) else { return nil }
        return part
    }

    /// Scrollio catches `part`'s Logitech control for another binding (one with modifiers
    /// that has an action): the mouse then sends it only to Scrollio. Without an action of
    /// its own the plain press of the middle, back or forward button is passed on as the
    /// standard button; any other control then does not do what it does by itself.
    static func catchesControl(
        of part: ButtonsMousePart,
        in bindings: [ButtonBinding],
        isLogitechCode: (UInt16) -> Bool = { LogiCenter.shared.isLogiCode($0) },
        logitechRole: (UInt16) -> LogiControlRole? = { LogiCenter.shared.controlRole(forScrollioCode: $0) }
    ) -> Bool {
        return bindings.contains { binding in
            let trigger = binding.triggerEvent
            return binding.isEnabled && trigger.type == .mouse && isLogitechCode(trigger.code)
                && ButtonsMousePart.part(for: trigger, logitechRole: logitechRole) == part
        }
    }
}
