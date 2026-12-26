//
//  LogiButtonsReport.swift
//  Scrollio
//
//  What the `logi` log says about the buttons of one mouse, so that a report of a button
//  that is not detected can be settled from a log alone: after each discovery one line with
//  the link, every control the mouse has, how each reaches Scrollio and what the mouse said
//  about it (diverted or remapped by another app); at the start of each recording one line
//  with what the mouse was asked for. What the recording then caught is the recorder's line
//  (`KeyRecorder`, category `app`). Pure: the session hands in what it knows.
//

import Foundation

struct LogiButtonsReport {

    /// "over Bluetooth", "through a Unifying Receiver".
    let link: String
    let transport: LogiTransportIdentity
    let controls: [LogiDeviceSession.ControlInfo]
    /// How many controls the mouse said it has (GetControlCount): more than `controls` when
    /// an answer got lost.
    let reported: Int
    /// The index of the buttons feature (0x1B04), nil without it.
    let featureIndex: UInt8?
    var policy = LogiButtonDeliveryPolicy.default

    /// "0x0053 Back, 0x0056 Forward".
    static func list(_ cids: Set<UInt16>) -> String {
        return cids.sorted().map { String(format: "0x%04X ", $0) + LogiCIDDirectory.name(forCID: $0) }.joined(separator: ", ")
    }

    private var divertable: Set<UInt16> {
        return LogiButtonDeliveryPolicy.divertCandidates(Set(controls.filter(\.isDivertable).map(\.cid)))
    }

    /// The controls that come over HID++ when Scrollio asks for them.
    var asked: Set<UInt16> {
        return divertable.filter { policy.shouldUseHIDPPDelivery(transport: transport, cid: $0, phase: .normal) }
    }

    /// The controls Scrollio leaves to arrive as ordinary mouse buttons.
    var ordinary: Set<UInt16> {
        return divertable.subtracting(asked)
    }

    /// The line after a discovery.
    var line: String {
        let feature = featureIndex.map { String(format: "0x%02X", $0) } ?? "none"
        var text = "Buttons \(link): \(controls.count) of \(reported) read, buttons feature at index \(feature)"
        func add(_ title: String, _ cids: Set<UInt16>) {
            if !cids.isEmpty { text += "; \(title): \(Self.list(cids))" }
        }
        add("come from the mouse itself when Scrollio asks", asked)
        add("arrive as ordinary buttons", ordinary)
        add("cannot be asked for", Set(controls.map(\.cid)).subtracting(divertable))
        // As GetControlReporting answers: bit 0 diverted, bit 2 diverted for good.
        add("found diverted", Set(controls.filter { $0.reportingFlags & 0x01 != 0 }.map(\.cid)))
        add("found diverted for good", Set(controls.filter { $0.reportingFlags & 0x04 != 0 }.map(\.cid)))
        let remapped = controls.filter { $0.targetCID != 0 && $0.targetCID != $0.cid }.sorted { $0.cid < $1.cid }
        if !remapped.isEmpty {
            text += "; found remapped: " + remapped.map { "\(Self.list([$0.cid])) to \(Self.list([$0.targetCID]))" }.joined(separator: ", ")
        }
        add("state not read", Set(controls.filter { !$0.reportingQueried }.map(\.cid)))
        return text
    }

    /// The line at the start of a recording. `asked` nil: the mouse was not asked at all.
    static func recordingLine(asked: Set<UInt16>?, report: LogiButtonsReport) -> String {
        guard let asked else {
            return "Recording a button \(report.link): this mouse was not asked for its buttons (not connected, or its buttons are not read yet)"
        }
        return "Recording a button \(report.link): asked the mouse for \(asked.isEmpty ? "none" : list(asked))"
            + (report.ordinary.isEmpty ? "" : "; \(list(report.ordinary)) arrive as ordinary buttons")
    }
}
