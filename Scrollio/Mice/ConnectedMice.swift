//
//  ConnectedMice.swift
//  Scrollio
//  Which mice are connected, and which events are theirs. Pure: the IO registry's answer
//  comes in as records (`HIDEventServiceRegistry` reads them), the list and the sender ids
//  go out.
//
//  How an event is tied to its mouse. Every event a device sends macOS comes from one HID
//  event service of that device (IOHIDEventService, a child of the device in the IO
//  registry), and the event carries that service's registry entry id as its sender:
//  IOHIDEventService::dispatchEvent sets it (`setSenderID(getRegistryEntryID())`, Apple's
//  IOHIDFamily sources), and the window server copies it into the CGEvent's field 87, a
//  field the headers do not name (`MouseEventGate`). Mac Mouse Fix reads its button and
//  scroll events' device the same way, and LinearMouse the same id from the event's
//  IOHIDEvent. An event a program posts has no sender (0), so it is tied to no mouse:
//  Scrollio treats it as it always did. Reading the registry needs no permission.
//
//  What is listed: a device whose services declare a mouse or a pointer (Generic Desktop
//  0x02 or 0x01), unless one of them is a touch surface: a trackpad, the Magic Mouse, a
//  drawing tablet, anything built into the Mac. Scrollio leaves those alone anyway (a
//  trackpad's events are let through by the scroll engine, `ScrollEvent.isTrackpad`). A
//  Logitech keyboard that declares a mouse beside its keys (MX Keys over Bluetooth) is in the
//  list here, and Mouse › Mice shows it only when it was left to macOS (`MiceRow.rows`).
//

import Foundation

/// One HID usage a service declares (`DeviceUsagePairs`).
struct HIDUsage: Hashable {
    let page: Int
    let usage: Int

    static let genericDesktopPage = 0x01
    static let mouse = HIDUsage(page: 0x01, usage: 0x02)
    static let pointer = HIDUsage(page: 0x01, usage: 0x01)
    static let digitizerPage = 0x0D
    /// The digitizer usages of a touch surface or a pen: pen 0x02, light pen 0x03, touch
    /// pad 0x05, multiple-point digitizer 0x0C. (A touch screen, 0x04, works as a pointer.)
    static let touchSurfaceDigitizerUsages: Set<Int> = [0x02, 0x03, 0x05, 0x0C]
}

/// What the IO registry says about one HID event service. Its registry entry id is the
/// sender id of every event it sends.
struct HIDEventServiceRecord: Equatable {
    let registryID: UInt64
    /// The service's class ("AppleUserHIDEventService", "AppleMultitouchTrackpadHIDEventDriver").
    let className: String
    let vendorID: Int
    let productID: Int
    let serialNumber: String?
    /// The device's name as macOS has it (the `Product` property).
    let product: String?
    /// "USB", "Bluetooth", "Bluetooth Low Energy", "SPU", …
    let transport: String?
    /// Part of the Mac (a MacBook's trackpad and keyboard, its sensors).
    let builtIn: Bool
    /// `DeviceUsagePairs`, or the primary usage when the service has no pairs.
    let usages: [HIDUsage]

    /// A mouse's or a pointer's service: it can send wheel and button events.
    var isPointing: Bool {
        return usages.contains(HIDUsage.mouse) || usages.contains(HIDUsage.pointer)
    }

    /// A trackpad, a Magic Mouse, a drawing tablet or something built into the Mac.
    var isTouchSurfaceOrBuiltIn: Bool {
        if builtIn { return true }
        if className.range(of: "Multitouch", options: .caseInsensitive) != nil { return true }
        if usages.contains(where: { $0.page == HIDUsage.digitizerPage && HIDUsage.touchSurfaceDigitizerUsages.contains($0.usage) }) {
            return true
        }
        return MouseIdentity.appleVendorIDs.contains(vendorID) && MouseIdentity.magicTouchProductIDs.contains(productID)
    }

    var identity: MouseIdentity {
        return MouseIdentity(vendorID: vendorID, productID: productID, serialNumber: serialNumber, name: product ?? "")
    }
}

extension MouseIdentity {
    /// A keyboard that says it is a mouse too.
    var isKeyboard: Bool {
        return LogiCenter.isBluetoothKeyboard(vendorID: vendorID, productID: productID)
    }

    /// Apple over Bluetooth (0x004C) and over USB (0x05AC).
    static let appleVendorIDs: Set<Int> = [0x004C, 0x05AC]
    /// The Magic Mouse (0x030D, 0x0269, 0x0323) and the Magic Trackpad (0x030E, 0x0265,
    /// 0x0324), each from the first to the USB-C model: from the Linux kernel's hid-ids.h;
    /// 0x0324 was seen here on a Magic Trackpad over Bluetooth. A second check only: their
    /// services are multitouch ones and declare a touch surface.
    static let magicTouchProductIDs: Set<Int> = [0x030D, 0x0269, 0x0323, 0x030E, 0x0265, 0x0324]
}

/// How a mouse is connected, as far as the list says it.
enum MouseConnection: Equatable {
    case usb
    case bluetooth

    init?(transport: String?) {
        guard let transport else { return nil }
        if transport.range(of: "Bluetooth", options: .caseInsensitive) != nil {
            self = .bluetooth
        } else if transport.caseInsensitiveCompare("USB") == .orderedSame {
            self = .usb
        } else {
            return nil
        }
    }
}

/// A mouse that is connected now, with the services its events come from.
struct ConnectedMouse: Equatable {
    let identity: MouseIdentity
    let connection: MouseConnection?
    /// The registry entry ids of its pointing services: the senders of its events.
    let senderIDs: [UInt64]
}

enum ConnectedMice {

    /// The mice among `services`: one per mouse (`MouseIdentity.key`), with every pointing
    /// service of it, in the order of their names. A mouse of which any service is a touch
    /// surface or built in is no mouse here.
    static func mice(from services: [HIDEventServiceRecord]) -> [ConnectedMouse] {
        var order: [MouseIdentity.Key] = []
        var byKey: [MouseIdentity.Key: (identity: MouseIdentity, connection: MouseConnection?, senders: [UInt64], excluded: Bool)] = [:]
        for service in services where service.isPointing {
            let identity = service.identity
            let key = identity.key
            var entry = byKey[key] ?? (identity, MouseConnection(transport: service.transport), [], false)
            if byKey[key] == nil { order.append(key) }
            entry.senders.append(service.registryID)
            entry.excluded = entry.excluded || service.isTouchSurfaceOrBuiltIn
            if entry.connection == nil { entry.connection = MouseConnection(transport: service.transport) }
            byKey[key] = entry
        }
        let mice = order.compactMap { key -> ConnectedMouse? in
            guard let entry = byKey[key], !entry.excluded else { return nil }
            return ConnectedMouse(identity: entry.identity, connection: entry.connection, senderIDs: entry.senders.sorted())
        }
        return mice.sorted { lhs, rhs in
            let byName = lhs.identity.name.localizedStandardCompare(rhs.identity.name)
            if byName != .orderedSame { return byName == .orderedAscending }
            return (lhs.senderIDs.first ?? 0) < (rhs.senderIDs.first ?? 0)
        }
    }

    /// The sender ids of the connected mice that are left to macOS.
    static func senders(of mice: [ConnectedMouse], leftToMacOS: [MouseIdentity]) -> Set<UInt64> {
        guard !leftToMacOS.isEmpty else { return [] }
        let keys = Set(leftToMacOS.map(\.key))
        var senders = Set<UInt64>()
        for mouse in mice where keys.contains(mouse.identity.key) {
            senders.formUnion(mouse.senderIDs)
        }
        return senders
    }

    /// What the scroll tap has to know of the wheels in their high-resolution mode.
    /// - Parameters:
    ///   - multipliers: the counts in one click, for each mouse in the mode, connected or away
    ///   - known: the senders of every pointing device of the last read
    static func fineWheels(
        of mice: [ConnectedMouse], multipliers: [MouseIdentity.Key: Double], known: Set<UInt64>
    ) -> MouseEventGate.FineWheels {
        var wheels = MouseEventGate.FineWheels()
        guard !multipliers.isEmpty else { return wheels }
        var away = multipliers
        for mouse in mice {
            guard let multiplier = away.removeValue(forKey: mouse.identity.key) else { continue }
            for sender in mouse.senderIDs { wheels.senders[sender] = multiplier }
        }
        // (Two away with other multipliers: the larger one. Too slow a turn beats a race.)
        wheels.away = away.values.max()
        if wheels.away != nil { wheels.known = known }
        return wheels
    }

    /// The connected mice that are left to macOS (for the log).
    static func leftOut(_ mice: [ConnectedMouse], leftToMacOS: [MouseIdentity]) -> [MouseIdentity] {
        let keys = Set(leftToMacOS.map(\.key))
        return mice.map(\.identity).filter { keys.contains($0.key) }
    }
}
