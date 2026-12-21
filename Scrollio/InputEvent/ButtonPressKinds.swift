//
//  ButtonPressKinds.swift
//  Scrollio
//
//  Click, Double Click and Hold of one mouse button as bindings of their own. The kind of
//  press is part of a binding's trigger (`RecordedEvent.pressKind`), as the modifier keys
//  are: "Back button" and "Back button · Double Click" are two triggers, each with its own
//  action, and every rule that goes by the trigger (one binding per trigger, an app's
//  binding replacing the general one of the same trigger, the Logitech divert) treats
//  them apart. Only a mouse button has kinds; a key, and the left and right buttons (never
//  a trigger), have Click alone.
//
//  Stored inside the trigger under "pressKind" ("doubleClick", "hold"), and only when the
//  kind is not Click: a trigger without it is written as before, and a trigger stored
//  before reads as a Click. A value this version does not know makes the binding one it
//  cannot read: it is kept as stored and never run (a kind it does not know must not run
//  on a single click). The trigger's type is then "mousePress", which version 1.1.4 cannot
//  read: it keeps the binding as stored and never runs it.
//
//  What a press is (`ButtonPressSequence`, pure, its clock injected): a button whose
//  bindings for the press are only a Click binding behaves exactly as before, with no
//  delay. With a Double Click binding a release waits up to the double-click time of
//  System Settings (`NSEvent.doubleClickInterval`) for a second press; with a Hold binding
//  a press held for `ButtonPressKind.holdTime` is a hold. A held action (keys, a scroll key,
//  Drag to Scroll, Precise Pointer, the Shortcut Ring, Gesture Navigation) starts once the
//  kind is known: a Hold at the hold time, a Double Click at the second press, and lasts
//  until its release. A Click whose action reads the hand while it is held (Gesture
//  Navigation, Drag to Scroll and the like) starts before the hold time as soon as the hand
//  moves further than a click does (`moved()`): a quick flick is a gesture, not a click. Not
//  when the Hold's action reads the hand too: then time alone tells the two apart.
//  A click that is only known at the release, or after the double-click
//  time, runs as one press then: its Click binding down and up, or the button's own click
//  sent again. `InputProcessor` keeps the presses that wait (`PendingButtonPress`) and
//  runs what they turn out to be.
//

import Cocoa

/// How a mouse button is pressed for a binding. Persisted inside the trigger: never rename
/// the raw values.
enum ButtonPressKind: String, Codable, CaseIterable {
    /// A press as every binding had it before: no delay while the button has no other kind.
    case click
    /// Two presses within the double-click time of System Settings.
    case doubleClick
    /// Held for `holdTime`.
    case hold

    /// Held this long, a press is a hold.
    static let holdTime: TimeInterval = 0.35

    /// Whether `trigger` can have a kind other than Click: a mouse button that can be a
    /// trigger at all (not the left or the right button).
    static func isOffered(for trigger: RecordedEvent) -> Bool {
        return trigger.type == .mouse && !KeyCode.mouseMainKeys.contains(trigger.code)
    }

    /// "Click", "Double Click", "Hold": the menu's items and the end of a row's title.
    var localizedName: String {
        switch self {
        case .click: return NSLocalizedString("buttons-press-click", comment: "")
        case .doubleClick: return NSLocalizedString("buttons-press-double-click", comment: "")
        case .hold: return NSLocalizedString("buttons-press-hold", comment: "")
        }
    }

    /// For the log: never the user's words.
    var logName: String {
        switch self {
        case .click: return "click"
        case .doubleClick: return "double click"
        case .hold: return "hold"
        }
    }
}

/// What one press of a button with a Double Click or a Hold binding is, as time and the
/// button tell it. Pure: the clock is the caller's (`InputProcessor` reads it at each event
/// and when its timer fires; the tests give their own).
///
/// The caller asks `advance(to:)` first at every event and when the timer it set for
/// `deadline` fires: what time alone decides comes before the event (a timer that fired
/// late must not turn a hold into a click). Once a decision is made the sequence is over:
/// every call returns nil.
struct ButtonPressSequence: Equatable {

    /// The kinds the press has bindings for besides Click.
    struct Kinds: Equatable {
        var doubleClick: Bool
        var hold: Bool

        /// Some kind besides Click: the press waits.
        var waits: Bool {
            return doubleClick || hold
        }
    }

    /// What the press turned out to be.
    enum Decision: Equatable {
        /// A click: the Click binding, or the button's own click. `isHeld`: the button is
        /// still down, the action lasts until its release; else it runs as one press now.
        case click(isHeld: Bool)
        /// The second press of a double click: its binding lasts until that press's release.
        case doubleClick
        /// Held for the hold time: its binding lasts until the release.
        case hold
    }

    enum Phase: Equatable {
        /// The first press is down.
        case firstDown(since: TimeInterval)
        /// The first press was let go; a second one makes it a double click.
        case waitingForSecondPress(releasedAt: TimeInterval)
        /// Decided: nothing more.
        case decided
    }

    let kinds: Kinds
    let holdTime: TimeInterval
    let doubleClickInterval: TimeInterval
    private(set) var phase: Phase

    init(
        kinds: Kinds, pressedAt time: TimeInterval,
        holdTime: TimeInterval = ButtonPressKind.holdTime, doubleClickInterval: TimeInterval
    ) {
        self.kinds = kinds
        self.holdTime = holdTime
        // A double-click time of 0 (or one that cannot be read) still lets a second press come.
        self.doubleClickInterval = doubleClickInterval > 0 ? doubleClickInterval : 0.5
        phase = .firstDown(since: time)
    }

    /// When time alone decides the press, if nothing happens before; nil once decided.
    var deadline: TimeInterval? {
        switch phase {
        case .firstDown(let since): return since + holdTime
        case .waitingForSecondPress(let releasedAt): return releasedAt + doubleClickInterval
        case .decided: return nil
        }
    }

    /// What the press is once `now` has come, when time decides it: held for the hold time
    /// it is a hold (with a Hold binding) or a click that is held (with only a Double Click
    /// binding: a first click of a double click is never that long); no second press within
    /// the double-click time, a click. Nil while it is still open.
    mutating func advance(to now: TimeInterval) -> Decision? {
        guard let deadline, now >= deadline else { return nil }
        switch phase {
        case .firstDown:
            phase = .decided
            return kinds.hold ? .hold : .click(isHeld: true)
        case .waitingForSecondPress:
            phase = .decided
            return .click(isHeld: false)
        case .decided:
            return nil
        }
    }

    /// The hand moved further than a click does while the button is down, and the caller
    /// knows that its Click reads the hand: neither a hold nor the first press of a double
    /// click, but the Click, held from now on.
    mutating func moved() -> Decision? {
        guard case .firstDown = phase else { return nil }
        phase = .decided
        return .click(isHeld: true)
    }

    /// The button is let go at `now` (`advance(to:)` asked first). With a Double Click
    /// binding the press waits for a second one, unless it `moved` (as for `moved()`: such a
    /// press is never the first of a double click); else it was a click.
    mutating func released(at now: TimeInterval, moved: Bool = false) -> Decision? {
        guard case .firstDown = phase else { return nil }
        if kinds.doubleClick, !moved {
            phase = .waitingForSecondPress(releasedAt: now)
            return nil
        }
        phase = .decided
        return .click(isHeld: false)
    }

    /// The button is pressed again at `now` (`advance(to:)` asked first): the second press
    /// of a double click. A second down while the first is still down changes nothing.
    mutating func pressedAgain(at now: TimeInterval) -> Decision? {
        guard case .waitingForSecondPress = phase else { return nil }
        phase = .decided
        return .doubleClick
    }

    /// Another button or key was pressed: a click that waits for its second press is a
    /// click now, so that its action runs before the other press's. A press that is still
    /// down goes on waiting for the hold time.
    mutating func settle() -> Decision? {
        guard case .waitingForSecondPress = phase else { return nil }
        phase = .decided
        return .click(isHeld: false)
    }
}
