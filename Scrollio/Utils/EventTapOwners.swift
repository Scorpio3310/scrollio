//
//  EventTapOwners.swift
//  Scrollio
//
//  Which other programs can take a mouse button before Scrollio sees it. An event tap at the
//  HID level comes before every tap of the login session, where Scrollio's are; an active
//  one that keeps an event ends it there. The key recorder asks once, after a button was
//  pressed that did not arrive (`KeyRecorder`), to name the program instead of waiting in
//  silence. Reading the list touches no event and takes well under a millisecond.
//

import AppKit

enum EventTapOwners {

    /// The programs with an active tap at the HID level that takes any event of `mask`, by
    /// name, each once, in the order of the list. Under XCTest: none.
    static func names(taking mask: CGEventMask) -> [String] {
        guard !AppRuntime.isRunningXCTest else { return [] }
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success, count > 0 else { return [] }
        // Room for a few that appear meanwhile.
        var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count) + 8)
        guard CGGetEventTapList(UInt32(taps.count), &taps, &count) == .success else { return [] }
        let owners = processes(of: Array(taps.prefix(Int(count))), taking: mask, own: getpid())
        var names: [String] = []
        for name in owners.compactMap(name(of:)) where !names.contains(name) {
            names.append(name)
        }
        return names
    }

    /// Pure: the processes of the active, enabled taps at the HID level that listen to an
    /// event of `mask` for every program, without `own`, each once.
    static func processes(of taps: [CGEventTapInformation], taking mask: CGEventMask, own: pid_t) -> [pid_t] {
        var result: [pid_t] = []
        for tap in taps where tap.enabled && tap.options == .defaultTap && tap.tapPoint == .cghidEventTap
            && tap.eventsOfInterest & mask != 0 && tap.processBeingTapped == 0
            && tap.tappingProcess != own && !result.contains(tap.tappingProcess) {
            result.append(tap.tappingProcess)
        }
        return result
    }

    /// The program as its user knows it: the application's name, else its executable's.
    private static func name(of process: pid_t) -> String? {
        if let name = NSRunningApplication(processIdentifier: process)?.localizedName, !name.isEmpty { return name }
        var buffer = [CChar](repeating: 0, count: 256)
        guard proc_name(process, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }
}
