//
//  InputMonitoringAccess.swift
//  Scrollio
//  Whether macOS keeps Scrollio from listening to keys and Logitech mice.
//
//  The Accessibility access (System & App Protection Override) normally covers this. But an
//  app that is switched off in Privacy & Security › Input Monitoring has the first and not
//  the second: the wheel and the buttons work, while keys do nothing as soon as another app
//  is in front, and macOS opens no Logitech mouse for it (IOHIDManagerOpen says "not
//  permitted", every write is refused). Seen on macOS 27.3, on a Mac and in a virtual
//  machine. Nothing said so: General showed "Allowed" and Mouse no mouse.
//
//  General has a row for it under Permissions, with the way to that list, and Mouse and
//  Buttons a line under their card, only while it is so. Scrollio never asks macOS for this
//  access (`CGRequestListenEventAccess` is called nowhere); it reads it and says it.
//

import Foundation

/// Main thread, except where the right is read.
final class InputMonitoringAccess {

    static let shared = InputMonitoringAccess()

    /// Posted on the main queue, object nil, when `isOff` changed.
    static let didChangeNotification = Notification.Name("ScrollioInputMonitoringAccessDidChange")

    /// Read off the main thread: the answer comes from another process.
    var canListen: () -> Bool = EventTapSystem.live.canListen
    var hasAccess: () -> Bool = EventTapSystem.live.isTrusted

    /// Scrollio has the Accessibility access, and macOS does not let it listen all the same.
    /// Without the first the second is missing too, and General asks for the first.
    private(set) var isOff = false

    /// Reads it again; `didChangeNotification` follows when it changed. Called when a place
    /// that shows it appears, and when Scrollio comes back to the front (from System
    /// Settings, say).
    func refresh() {
        let canListen = self.canListen
        Interceptor.listenAccessQueue.async { [weak self] in
            let listens = canListen()
            DispatchQueue.main.async { self?.apply(canListen: listens) }
        }
    }

    func apply(canListen: Bool) {
        let isOff = !canListen && hasAccess()
        guard isOff != self.isOff else { return }
        self.isOff = isOff
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    /// The line under the card of Mouse and Buttons.
    static var sentence: String {
        return NSLocalizedString("general-input-monitoring-off-line", comment: "")
    }
}
