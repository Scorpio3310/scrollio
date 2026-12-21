//
//  MousePreferencesMice.swift
//  Scrollio
//  Mouse › Mice: where the list comes from, and what its rows say. One row per connected
//  mouse with "Use Scrollio" or "Left to macOS"; a mouse left to macOS that is not
//  connected is listed dimmed, with "Forget". Trackpads, the Magic Mouse and drawing
//  tablets are not listed (`ConnectedMice`).
//

import Foundation

/// Where Mouse › Mice reads its rows and sends the choices. `live` uses MiceCenter; tests
/// and renders pass their own.
struct MiceSource {
    var rows: () -> [MiceRow]
    /// Reads the connected mice again (the answer comes as `MiceCenter.didChange`).
    var refresh: () -> Void
    var setLeftToMacOS: (MouseIdentity, Bool) -> Void
    var forget: (MouseIdentity) -> Void

    static let live = MiceSource(
        rows: { MiceCenter.shared.rows },
        refresh: { MiceCenter.shared.refresh() },
        setLeftToMacOS: { MiceCenter.shared.setLeftToMacOS($0, $1) },
        forget: { MiceCenter.shared.forget($0) }
    )

    /// No mice (renders and tests that are not about the list).
    static let none = MiceSource(rows: { [] }, refresh: {}, setLeftToMacOS: { _, _ in }, forget: { _ in })
}

extension MouseText {

    /// The pop-up's items, in order: their tags.
    enum MiceChoice: Int, CaseIterable {
        case useScrollio = 0
        case leftToMacOS = 1

        var titleKey: String {
            switch self {
            case .useScrollio: return "mouse-mice-use-scrollio"
            case .leftToMacOS: return "mouse-mice-left-to-macos"
            }
        }
    }

    /// The row's title: the name macOS has for the mouse.
    static func miceTitle(_ row: MiceRow) -> String {
        return row.identity.name.isEmpty ? text("mouse-mice-unnamed") : row.identity.name
    }

    /// The line under the row: how it is connected, or what "Left to macOS" means for it,
    /// or that it is not connected.
    static func miceExplanation(_ row: MiceRow) -> String? {
        guard row.isConnected else { return text("mouse-mice-not-connected") }
        if row.isLeftToMacOS {
            return text(row.identity.isFromLogitech ? "mouse-mice-left-logitech-hint" : "mouse-mice-left-hint")
        }
        switch row.connection {
        case .usb: return text("mouse-mice-usb")
        case .bluetooth: return text("mouse-mice-bluetooth")
        case nil: return nil
        }
    }
}
