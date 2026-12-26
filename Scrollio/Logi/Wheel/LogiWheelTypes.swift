//
//  LogiWheelTypes.swift
//  Mos
//
//  Public surface for Logitech scroll-wheel hardware settings (SmartShift mode,
//  SmartShift sensitivity, ratchet force). UI and Options use only these types and
//  the LogiCenter methods below; the HID++ work stays inside Scrollio/Logi. The
//  high-resolution mode of the wheel (0x2121, LogiHiResWheelController) goes with them.
//
//  Writing follows the rule of the basic mouse settings (LogiMouseBasicsTypes): a value is
//  written only when "Let Scrollio manage this mouse" (`managedByScrollio`) is on, the user has set
//  that value (non-nil here) and the value freshly read from the mouse differs. A value the
//  user never set is never written; the mouse keeps its own.
//
//  CONTRACT (shared by several work packages): do not rename or remove these
//  types, cases, fields or method signatures without updating every consumer.
//

import Foundation

/// How the wheel behaves, matching Logi Options+ "Scroll mode".
enum LogiWheelMode: String, Codable, CaseIterable, Equatable {
    /// Ratchet that switches to free-spin automatically above the sensitivity threshold.
    case smartShift
    /// Always ratchet (auto-shift off).
    case ratchet
    /// Always free-spin.
    case freeSpin
}

/// User preference, stored in Options (group `.logiWheel`, UserDefaults key
/// "logiWheelSettings") and applied to every connected Logitech mouse that supports it, but
/// only while `managedByScrollio` is true. The wheel values are optional: nil means "not set by the
/// user, leave the mouse's own value", and a value is set only when the user moves that control.
///
/// Stored format: `{"managedByScrollio": Bool}` plus the keys of the values the user set
/// (`mode`, `smartShiftSensitivity`, `scrollForce`, `highResolution`); an unset value has no key.
/// Settings stored before the values were optional always carry the first three keys and so load
/// as set by the user.
struct LogiWheelSettings: Codable, Equatable {
    /// "Let Scrollio manage this mouse": the one switch for everything Scrollio writes to a
    /// Logitech mouse, the wheel settings here and the basic settings of LogiMouseSettings
    /// (pointer speed, haptics, press force). Off by default: nothing is written to a device
    /// unless the user opts in.
    var managedByScrollio: Bool
    var mode: LogiWheelMode?
    /// 1...100 %, like Logi Options+ "Sensitivity": higher switches to free-spin sooner.
    /// Applies only while the wheel is in SmartShift.
    var smartShiftSensitivity: Int?
    /// 1...100 %, like Logi Options+ "Scrolling force" (MX Master 4 class devices only).
    var scrollForce: Int?
    /// "High-resolution wheel": the wheel reports small turns and the page follows them. Unlike
    /// the other values it does not stay on the mouse: the mode is given back whenever Scrollio
    /// lets the mouse go (LogiHiResWheelController).
    var highResolution: Bool?

    static let sensitivityRange: ClosedRange<Int> = 1...100
    static let scrollForceRange: ClosedRange<Int> = 1...100

    /// The mouse keeps SmartShift sensitivity in coarse steps (up to 6 % at the sensitive end),
    /// so a value within this many percent of the user's is the same choice: not written again,
    /// and no "On the mouse" line.
    static let sensitivityTolerance = 3

    /// The sensitivity a wheel gets when the user chooses SmartShift while the mouse has no
    /// threshold of its own (it was always ratchet) and no sensitivity is set: Logitech's
    /// factory default (4 wheel turns per second). Also what the Mouse tab shows then.
    static let defaultSmartShiftSensitivity = 50

    /// Not managed, nothing set: Scrollio leaves the wheel as the mouse has it.
    static let `default` = LogiWheelSettings()

    init(
        managedByScrollio: Bool = false,
        mode: LogiWheelMode? = nil,
        smartShiftSensitivity: Int? = nil,
        scrollForce: Int? = nil,
        highResolution: Bool? = nil
    ) {
        self.managedByScrollio = managedByScrollio
        self.mode = mode
        self.smartShiftSensitivity = smartShiftSensitivity.map { Self.clamp($0, Self.sensitivityRange) }
        self.scrollForce = scrollForce.map { Self.clamp($0, Self.scrollForceRange) }
        self.highResolution = highResolution
    }

    /// Missing, unreadable or wrongly typed values fall back to nil one by one (the others are
    /// kept); a missing switch is off; out-of-range values are clamped; unknown keys are ignored.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let managed = (try? c.decodeIfPresent(Bool.self, forKey: .managedByScrollio)) ?? nil
        let mode = (try? c.decodeIfPresent(LogiWheelMode.self, forKey: .mode)) ?? nil
        let sensitivity = (try? c.decodeIfPresent(Int.self, forKey: .smartShiftSensitivity)) ?? nil
        let force = (try? c.decodeIfPresent(Int.self, forKey: .scrollForce)) ?? nil
        let highResolution = (try? c.decodeIfPresent(Bool.self, forKey: .highResolution)) ?? nil
        self.init(
            managedByScrollio: managed ?? false, mode: mode, smartShiftSensitivity: sensitivity,
            scrollForce: force, highResolution: highResolution
        )
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

/// What one connected Logitech mouse reports, for display in the Mouse tab. Each value has
/// the shape of the basic settings (`LogiMouseDeviceState.Value`): what the mouse reports
/// (nil until read) and what the user set (nil = never set).
struct LogiWheelDeviceState: Equatable {
    typealias Value = LogiMouseDeviceState.Value

    /// Stable within a run; use it to match rows between refreshes.
    let id: String
    let deviceName: String
    /// SmartShift mode / sensitivity can be read and written.
    let supportsSmartShift: Bool
    /// Ratchet force can be tuned (SmartShift enhanced with tunable torque).
    let supportsScrollForce: Bool
    let mode: Value<LogiWheelMode>
    /// The mouse's value is nil while it has no threshold (always ratchet). The user's is as
    /// the mouse would take it (the mouse keeps coarse steps).
    let smartShiftSensitivity: Value<Int>
    /// The mouse's value is nil when it cannot tune the force (or has not said yet).
    let scrollForce: Value<Int>
    /// The wheel has a high-resolution mode (0x2121).
    let supportsHighResolution: Bool
    let highResolution: Value<Bool>

    init(
        id: String,
        deviceName: String,
        supportsSmartShift: Bool,
        supportsScrollForce: Bool,
        mode: Value<LogiWheelMode>,
        smartShiftSensitivity: Value<Int>,
        scrollForce: Value<Int>,
        supportsHighResolution: Bool = false,
        highResolution: Value<Bool> = Value(onMouse: nil, setByYou: nil)
    ) {
        self.id = id
        self.deviceName = deviceName
        self.supportsSmartShift = supportsSmartShift
        self.supportsScrollForce = supportsScrollForce
        self.mode = mode
        self.smartShiftSensitivity = smartShiftSensitivity
        self.scrollForce = scrollForce
        self.supportsHighResolution = supportsHighResolution
        self.highResolution = highResolution
    }
}

extension LogiCenter {
    /// Posted on the main thread whenever `wheelDeviceStates()` may have changed.
    static let wheelStateChanged = Notification.Name("LogiWheelStateChanged")

    // The wheel methods live in LogiCenter.swift (they need the private session manager):
    //   func wheelDeviceStates() -> [LogiWheelDeviceState]
    //   func refreshWheelStates()
    //   func applyWheelSettings(_ settings: LogiWheelSettings)
}

extension LogiWheelSettings {
    /// Scrollio's sensitivity for the percent Logi Options+ shows for SmartShift. The two
    /// scales differ (Options+ spreads its percent evenly over the mouse's thresholds 50 to
    /// 4, Scrollio puts the factory default in the middle), so the number changes and the
    /// wheel behaves about the same: 83 is 75 here, 50 is 34. Options+'s rule was read from
    /// what it writes for the mouse's own memory; that it holds for its other settings too is
    /// an assumption. Nil for no percent.
    static func sensitivity(ofOptionsPlusPercent percent: Int) -> Int? {
        guard sensitivityRange.contains(percent) else { return nil }
        let threshold = min(50, max(4, 50 - Int((Double(percent) * 0.46).rounded())))
        return LogiWheelProtocol.sensitivity(forAutoDisengage: UInt8(threshold))
    }
}
