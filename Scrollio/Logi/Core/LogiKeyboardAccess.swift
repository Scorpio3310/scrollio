//
//  LogiKeyboardAccess.swift
//  Scrollio
//  While the screen is locked, or an app has secure keyboard entry on (a password field),
//  macOS refuses every request to a device whose first usage is a keyboard
//  (kIOReturnNotPermitted, 0xe00002e2). An MX Master 3 over Bluetooth is such a device
//  (`LogiBluetoothCatalog`), and Scrollio starts its sessions at every wake, on the lock
//  screen. Two cases, measured on an M720 (Caldis/Mos pull request 1064):
//
//  - Opened while macOS withholds it: it goes on refusing after the screen is unlocked, until
//    the HID manager opens it anew.
//  - Opened before: macOS lets it answer again by itself. What was to be written meanwhile is
//    lost, so the buttons are read again.
//
//  A mouse that declares a mouse first (MX Master 4) is never refused. Nothing is asked of a
//  mouse while this waits: only the state of the screen and of the keyboard entry is looked
//  at, and only while something waits. Main thread.
//

import Carbon.HIToolbox
import CoreGraphics
import Foundation

final class LogiKeyboardAccess {

    enum Wait: Equatable {
        case readAgain
        case openAnew
    }

    static let interval: TimeInterval = 2

    /// Whether macOS withholds an interface with this first usage at times.
    static func isNeeded(usagePage: Int, usage: Int) -> Bool {
        return usagePage == 0x0001 && usage == 0x0006
    }

    /// Whether macOS withholds such devices now. Tests give their own.
    var isWithheld: () -> Bool = {
        guard !AppRuntime.isRunningXCTest else { return false }
        if IsSecureEventInputEnabled() { return true }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
    /// What waited may go on.
    var isBack: (Wait) -> Void = { _ in }

    private(set) var waiting: Wait?
    private var timer: Timer?

    /// Looks every two seconds until macOS withholds the devices no more, then says so once.
    func wait(_ wait: Wait) {
        if waiting != .openAnew { waiting = wait }
        guard timer == nil else { return }
        timer = CommonModesTimer.scheduled(withTimeInterval: Self.interval, repeats: true, tolerance: Self.interval / 2) { [weak self] _ in
            self?.look()
        }
    }

    func look() {
        guard let wait = waiting, !isWithheld() else { return }
        cancel()
        isBack(wait)
    }

    func cancel() {
        waiting = nil
        timer?.invalidate()
        timer = nil
    }
}
