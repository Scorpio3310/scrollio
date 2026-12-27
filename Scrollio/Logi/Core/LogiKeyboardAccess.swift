//
//  LogiKeyboardAccess.swift
//  Scrollio
//  While the screen is locked, or an app has secure keyboard entry on (a password field),
//  macOS refuses every request to a device whose first usage is a keyboard
//  (kIOReturnNotPermitted, 0xe00002e2). An MX Master 3 over Bluetooth is such a device
//  (`LogiBluetoothCatalog`), and Scrollio starts its sessions at every wake, on the lock
//  screen. What was asked or written meanwhile is lost: a look-up, a button given back.
//  Afterwards that mouse, and only that one, gets a new session on a device opened anew
//  (`LogiSessionManager.renew`). One that goes on refusing even so, as an M720 opened on the
//  lock screen did until the HID manager was made anew (Caldis/Mos pull request 1064), has the
//  cores stopped and started, once for each time it connects.
//
//  A mouse that declares a mouse first (MX Master 4) is never refused. Nothing is asked of a
//  mouse while this waits: only the state of the screen and of the keyboard entry is looked
//  at, and only while something waits. Main thread.
//

import Carbon.HIToolbox
import CoreGraphics
import Foundation

final class LogiKeyboardAccess {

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
    var isBack: () -> Void = {}

    private(set) var isWaiting = false
    private var timer: Timer?

    /// Looks every two seconds until macOS withholds the devices no more, then says so once.
    func wait() {
        guard !isWaiting else { return }
        isWaiting = true
        timer = CommonModesTimer.scheduled(withTimeInterval: Self.interval, repeats: true, tolerance: Self.interval / 2) { [weak self] _ in
            self?.look()
        }
    }

    func look() {
        guard isWaiting, !isWithheld() else { return }
        cancel()
        isBack()
    }

    func cancel() {
        isWaiting = false
        timer?.invalidate()
        timer = nil
    }
}
