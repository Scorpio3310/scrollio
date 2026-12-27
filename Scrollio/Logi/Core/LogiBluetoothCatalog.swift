//
//  LogiBluetoothCatalog.swift
//  Scrollio
//  What a Logitech Bluetooth device is, by its product id. Its HID usages do not tell: over
//  Bluetooth one interface carries all of them, and an MX Master 3 (046D:B023) declares a
//  keyboard first and a mouse second (its thumb button types ⌘Tab when nobody asks for it
//  over HID++), as an MX Keys (046D:B35B) does. The product ids do: every mouse and trackball
//  of the Linux driver's list (hid-logitech-hidpp.c) and of Solaar's (descriptors.py) is in
//  0xB0xx, every keyboard in 0xB3xx.
//

import Foundation

enum LogiBluetoothCatalog {

    /// A mouse or a trackball (MX Master 3 0xB023, MX Vertical 0xB020, MX Ergo 0xB01D, …).
    static func isPointingDevice(pid: UInt16) -> Bool {
        return pid >> 8 == 0xB0
    }

    /// A keyboard (MX Keys 0xB35B, MX Mechanical, K380 0xB342, …).
    static func isKeyboard(pid: UInt16) -> Bool {
        return pid >> 8 == 0xB3
    }

    /// The K600 TV: a keyboard with a touchpad, which moves the pointer and scrolls.
    static func hasTouchpad(pid: UInt16) -> Bool {
        return pid == 0xB353
    }
}
