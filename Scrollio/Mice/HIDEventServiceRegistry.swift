//
//  HIDEventServiceRegistry.swift
//  Scrollio
//  Reads the IO registry's HID event services (`HIDEventServiceRecord`), and hears when
//  one comes or goes. Reading the registry needs no permission and opens no device: no
//  input report is read, nothing is written.
//
//  A full read looks at every event service of the Mac (a few hundred: keyboards, sensors,
//  buttons) and takes about 10 ms, so it runs on a queue of its own, never on the main
//  thread. Only the services that declare a mouse or a pointer are read further.
//

import Foundation
import IOKit
import IOKit.hid

enum HIDEventServiceRegistry {

    /// The registry class every HID event service of macOS is (AppleUserHIDEventService,
    /// IOHIDEventDriver and the multitouch drivers are kinds of it).
    static let serviceClass = "IOHIDEventService"

    /// Every pointing service in the registry now. Slow: not on the main thread.
    static func readPointingServices() -> [HIDEventServiceRecord] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(serviceClass), &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }
        var records: [HIDEventServiceRecord] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            if let record = record(of: service) {
                records.append(record)
            }
            IOObjectRelease(service)
        }
        return records
    }

    /// The record of one service, or nil when it is no mouse's or pointer's.
    private static func record(of service: io_registry_entry_t) -> HIDEventServiceRecord? {
        let usages = usages(of: service)
        guard usages.contains(HIDUsage.mouse) || usages.contains(HIDUsage.pointer) else { return nil }
        var registryID: UInt64 = 0
        guard IORegistryEntryGetRegistryEntryID(service, &registryID) == KERN_SUCCESS, registryID != 0 else { return nil }
        var className = [CChar](repeating: 0, count: 128)
        IOObjectGetClass(service, &className)
        return HIDEventServiceRecord(
            registryID: registryID,
            className: String(cString: className),
            vendorID: int(service, kIOHIDVendorIDKey) ?? 0,
            productID: int(service, kIOHIDProductIDKey) ?? 0,
            serialNumber: string(service, kIOHIDSerialNumberKey),
            product: string(service, kIOHIDProductKey),
            transport: string(service, kIOHIDTransportKey),
            builtIn: bool(service, kIOHIDBuiltInKey),
            usages: usages
        )
    }

    /// `DeviceUsagePairs`, or the primary usage.
    private static func usages(of service: io_registry_entry_t) -> [HIDUsage] {
        if let pairs = property(service, kIOHIDDeviceUsagePairsKey) as? [[String: Any]] {
            let usages = pairs.compactMap { pair -> HIDUsage? in
                guard let page = (pair[kIOHIDDeviceUsagePageKey] as? NSNumber)?.intValue,
                      let usage = (pair[kIOHIDDeviceUsageKey] as? NSNumber)?.intValue else { return nil }
                return HIDUsage(page: page, usage: usage)
            }
            if !usages.isEmpty { return usages }
        }
        guard let page = int(service, kIOHIDPrimaryUsagePageKey), let usage = int(service, kIOHIDPrimaryUsageKey) else { return [] }
        return [HIDUsage(page: page, usage: usage)]
    }

    /// The property on the service (an event service publishes its device's) or, when it
    /// has none, as the serial number of a Bluetooth mouse's service, on the device above.
    private static func property(_ service: io_registry_entry_t, _ key: String, searchesUp: Bool = true) -> Any? {
        if let own = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() {
            return own
        }
        guard searchesUp else { return nil }
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        return IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault, options)
    }

    private static func int(_ service: io_registry_entry_t, _ key: String) -> Int? {
        return (property(service, key) as? NSNumber)?.intValue
    }

    private static func string(_ service: io_registry_entry_t, _ key: String) -> String? {
        return property(service, key) as? String
    }

    /// Only the service's own value: an event service publishes "Built-In" when its device
    /// is, and a port or a hub above an external mouse can carry the key too.
    private static func bool(_ service: io_registry_entry_t, _ key: String) -> Bool {
        let value = property(service, key, searchesUp: false)
        if let flag = value as? Bool { return flag }
        return (value as? NSNumber)?.boolValue ?? false
    }
}

/// Hears the IO registry's HID event services come and go (a mouse connected, woken,
/// turned off), on the main run loop. Made and dropped by `MiceCenter.Source.live` with
/// the cores.
final class HIDEventServiceWatch {

    private var port: IONotificationPortRef?
    private var added: io_iterator_t = 0
    private var removed: io_iterator_t = 0
    private let changed: () -> Void

    /// Starts to listen; `changed` runs on the main thread after a service came or went.
    init(changed: @escaping () -> Void) {
        self.changed = changed
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOServiceMatchingCallback = { context, iterator in
            guard let context else { return }
            let watch = Unmanaged<HIDEventServiceWatch>.fromOpaque(context).takeUnretainedValue()
            HIDEventServiceWatch.drain(iterator)
            watch.changed()
        }
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching(HIDEventServiceRegistry.serviceClass),
                                         callback, context, &added)
        IOServiceAddMatchingNotification(port, kIOTerminatedNotification, IOServiceMatching(HIDEventServiceRegistry.serviceClass),
                                         callback, context, &removed)
        // The services there now: taken off so that the notifications are armed (the
        // first full read sees them).
        Self.drain(added)
        Self.drain(removed)
    }

    /// Stops listening. Main thread.
    func cancel() {
        if added != 0 { IOObjectRelease(added); added = 0 }
        if removed != 0 { IOObjectRelease(removed); removed = 0 }
        if let port {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
            IONotificationPortDestroy(port)
            self.port = nil
        }
    }

    deinit {
        cancel()
    }

    private static func drain(_ iterator: io_iterator_t) {
        guard iterator != 0 else { return }
        while case let service = IOIteratorNext(iterator), service != 0 {
            IOObjectRelease(service)
        }
    }
}
