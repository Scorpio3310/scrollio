//
//  ButtonGestures.swift
//  Scrollio
//
//  Gestures of a button's own: what a binding with Gesture Navigation stores when its
//  button does not follow the shared gestures (the Gestures pane's, or those of the app in
//  front that has gestures of its own, `ApplicationGestures`).
//
//  A set is what a direction means: the five actions (each direction and the click, a
//  recorded key combination with its name and icon), the mode and "Up and Down follow the
//  hand too". The rest stays shared by every button: "Invert left and right", the swipe
//  speed, "Freeze pointer during a gesture" and what a Logitech mouse does itself (so the
//  mouse is asked to track the same buttons as without a set).
//
//  Stored inside the binding, of Buttons or of an app's own buttons, under "gestures", in
//  the names of the gesture settings (`GestureActions`, `MouseGestureSettings`):
//
//      {"id": …, "triggerEvent": {…}, "systemShortcutName": "mouseGestureNavigation", …,
//       "gestures": {"upAction": "windowZoom", "downAction": "custom::46:1048576",
//                    "downLabel": {"name": "Minimize"}, "leftAction": …, "rightAction": …,
//                    "clickAction": …, "mode": "discrete", "actionsFollowHand": false}}
//
//  - No "gestures" (every binding from before): the button uses the shared gestures, and
//    the binding is written as it always was. There is no switch beside the set: a set that
//    is there is in use.
//  - The actions are read as the general ones are: a missing one, or one that is no text,
//    is the default action. "mode" and "actionsFollowHand" missing or unreadable: the
//    shared value counts, whatever it is at the time.
//  - A value that is no object is no set, and never fails the binding.
//  - Only a binding that runs Gesture Navigation has a set (`kept(_:for:)`): it goes with
//    the binding, and when the button gets another action (as the name of a recorded key
//    combination does); the Undo of either brings the whole binding back, the set in it.
//  - An older version ignores the name: the button uses the shared gestures there, and the
//    set is gone once that version stores the bindings.
//  Do not rename the keys.
//

import Foundation

struct ButtonGestures: Codable, Equatable {

    var actions: GestureActions
    /// nil: the shared mode counts.
    var mode: MouseGestureMode?
    /// "Up and Down follow the hand too"; nil: the shared switch counts.
    var actionsFollowHand: Bool?

    init(actions: GestureActions, mode: MouseGestureMode? = nil, actionsFollowHand: Bool? = nil) {
        self.actions = actions
        self.mode = mode
        self.actionsFollowHand = actionsFollowHand
    }

    /// What a set starts as: a copy of the shared gestures as they are now.
    init(copying shared: MouseGestureSettings) {
        self.init(actions: shared.actions, mode: shared.mode, actionsFollowHand: shared.actionsFollowHand)
    }

    /// `shared` with this set in it: what a hold of the button begins with.
    func settings(over shared: MouseGestureSettings) -> MouseGestureSettings {
        var settings = shared
        settings.actions = actions
        if let mode { settings.mode = mode }
        if let actionsFollowHand { settings.actionsFollowHand = actionsFollowHand }
        return settings
    }

    /// The set a binding with `action` keeps: none for any other action than Gesture
    /// Navigation.
    static func kept(_ gestures: ButtonGestures?, for action: String) -> ButtonGestures? {
        return action == SystemShortcut.mouseGestureNavigation.identifier ? gestures : nil
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case mode, actionsFollowHand
    }

    init(from decoder: Decoder) throws {
        // The actions are keys of this same object, read as the general entry's are.
        actions = try GestureActions(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = ((try? c.decodeIfPresent(String.self, forKey: .mode)) ?? nil).flatMap(MouseGestureMode.init(rawValue:))
        actionsFollowHand = (try? c.decodeIfPresent(Bool.self, forKey: .actionsFollowHand)) ?? nil
    }

    func encode(to encoder: Encoder) throws {
        try actions.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(mode, forKey: .mode)
        try c.encodeIfPresent(actionsFollowHand, forKey: .actionsFollowHand)
    }
}
