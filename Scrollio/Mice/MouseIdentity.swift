//
//  MouseIdentity.swift
//  Scrollio
//  A mouse as Scrollio remembers it from one connection to the next (Mouse › Mice): who
//  made it (vendor id), which model (product id), and its serial number where it reports
//  one. A mouse without a serial number is told apart by the name macOS has for it.
//
//  What one identity is: the same mouse over its receiver and over Bluetooth reports other
//  ids, so it is two mice here. Two mice of one model without a serial number, and every
//  device paired to one Logitech receiver, are one: macOS's events do not tell them apart
//  either (every event of a receiver comes from the receiver).
//
//  Stored (`miceLeftToMacOS`) as JSON under the names of `CodingKeys`, which are persisted
//  identifiers: never rename one.
//

import Foundation

struct MouseIdentity: Codable, Hashable {

    /// The USB or Bluetooth vendor id (Logitech: 0x046D).
    let vendorID: Int
    /// The vendor's id of the model.
    let productID: Int
    /// nil when the mouse reports none (many wired mice do not).
    let serialNumber: String?
    /// As macOS names it ("MX Master 3S", "USB Optical Mouse"). A Bluetooth mouse can have
    /// a name its owner gave it: shown in Settings, never written to the log.
    let name: String

    private enum CodingKeys: String, CodingKey {
        case vendorID, productID, serialNumber, name
    }

    init(vendorID: Int, productID: Int, serialNumber: String?, name: String) {
        self.vendorID = vendorID
        self.productID = productID
        self.serialNumber = Self.cleaned(serialNumber)
        self.name = Self.cleaned(name) ?? ""
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            vendorID: try container.decode(Int.self, forKey: .vendorID),
            productID: try container.decode(Int.self, forKey: .productID),
            serialNumber: try container.decodeIfPresent(String.self, forKey: .serialNumber),
            name: try container.decode(String.self, forKey: .name)
        )
    }

    /// Surrounding spaces taken off; nothing left is no value.
    private static func cleaned(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    /// What tells two mice apart: the ids, and the serial number, or the name when there
    /// is no serial number. A mouse renamed in Bluetooth settings stays the same mouse.
    struct Key: Hashable {
        let vendorID: Int
        let productID: Int
        let serialNumber: String?
        /// Only when there is no serial number.
        let name: String?
    }

    var key: Key {
        return Key(vendorID: vendorID, productID: productID, serialNumber: serialNumber,
                   name: serialNumber == nil ? name : nil)
    }

    func isSameMouse(as other: MouseIdentity) -> Bool {
        return key == other.key
    }

    /// How the log names it: the two ids ("046D:B034"), never the name (see `name`) and
    /// never the serial number.
    var logLabel: String {
        return String(format: "%04X:%04X", vendorID & 0xFFFF, productID & 0xFFFF)
    }
}
