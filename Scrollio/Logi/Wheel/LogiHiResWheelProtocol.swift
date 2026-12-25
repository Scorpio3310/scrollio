//
//  LogiHiResWheelProtocol.swift
//  Scrollio
//
//  HID++ 2.0 byte layouts of the high-resolution wheel (feature 0x2121). Pure functions
//  only, so every byte decision can be unit tested without a device.
//
//  Sources, which agree: the Linux kernel's hid-logitech-hidpp.c, Solaar (HiresWheel),
//  logiops (HiresScroll), LinearMouse (HiResWheel.swift).
//
//  Layouts (report = [reportId, devIdx, featureIdx, fn<<4|swid, payload...]):
//    fn0 getWheelCapability -> payload [multiplier, flags]: how many counts the wheel sends for
//                              one click in the high-resolution mode
//    fn1 getWheelMode       -> payload [mode]
//    fn2 setWheelMode       <- params  [mode], answered with the mode
//    event 0 wheelMovement (only while the wheel reports to HID++), event 1 ratchetSwitch
//
//  mode: bit 0 where the wheel reports (1: to HID++, and macOS hears nothing of it), bit 1 the
//  high-resolution mode, bit 2 the direction turned round. The older feature 0x2120 has other
//  functions and is not supported.
//

import Foundation

enum LogiHiResWheelProtocol {

    static let featureId: UInt16 = 0x2121

    static let capabilityFunction: UInt8 = 0
    static let readModeFunction: UInt8 = 1
    static let writeModeFunction: UInt8 = 2

    /// The wheel reports to HID++: some program reads it there, and macOS gets no wheel events.
    static let reportsToHIDPPBit: UInt8 = 0x01
    static let highResolutionBit: UInt8 = 0x02
    /// The three bits the mode has.
    static let modeBits: UInt8 = 0x07

    /// The counts in one click; nil for a short report or a multiplier of 0.
    static func parseMultiplier(_ report: [UInt8]) -> Int? {
        guard report.count >= 6, report[4] > 0 else { return nil }
        return Int(report[4])
    }

    /// The mode byte of an answer to fn1 or fn2.
    static func parseMode(_ report: [UInt8]) -> UInt8? {
        guard report.count >= 5 else { return nil }
        return report[4] & modeBits
    }

    static func isHighResolution(_ mode: UInt8) -> Bool {
        return mode & highResolutionBit != 0
    }

    static func reportsToHIDPP(_ mode: UInt8) -> Bool {
        return mode & reportsToHIDPPBit != 0
    }

    /// `mode` with the high-resolution bit set or cleared; the other two bits stay as read.
    static func mode(_ mode: UInt8, highResolution: Bool) -> UInt8 {
        let others = mode & modeBits & ~highResolutionBit
        return highResolution ? others | highResolutionBit : others
    }
}
