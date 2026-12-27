import Foundation
import IOKit
import XCTest
@testable import Scrollio_Debug

/// A Logitech mouse on the other end of a real `LogiDeviceSession`: it answers the session's
/// HID++ requests as the mouse does and keeps what the session set, so a test can follow a
/// button from the discovery to the recorder without a device. Over Bluetooth it is the
/// device itself (index 0xFF); on a receiver it sits in a slot, and the receiver's own
/// answers (register 0x00, the pings of the empty slots) come from here too.
///
/// The tables are the published ones (Solaar, docs/devices). Main thread only: requests
/// arrive from the session's write queue and are handled on the next turn of the main queue.
final class FakeLogiMouse {

    enum Link { case bluetooth, receiver(product: UInt16, slot: UInt8) }

    struct Control {
        let cid: UInt16
        let task: UInt16
        /// Byte 8 of the answer: 0x01 mouse button, 0x10 reprogrammable, 0x20 divertable.
        var flags: UInt8
    }

    /// What the mouse does with a press.
    enum Press: Equatable {
        /// It told the session over HID++ (the control is diverted).
        case hidpp
        /// It sent an ordinary mouse button, by its number for macOS.
        case ordinary(UInt16)
        /// Nothing left the mouse that macOS turns into a mouse button.
        case nothing
    }

    let link: Link
    let name: String
    /// What macOS says of it over Bluetooth: the product id, the name and the first usage
    /// (Generic Desktop: 2 a mouse, 6 a keyboard).
    var bluetooth: (productId: UInt16, name: String, usage: Int) = (0xB019, "MX Master 2S", 0x0002)
    /// Feature id -> index.
    var features: [UInt16: UInt8]
    var controls: [Control]
    /// Controls diverted until the mouse is switched off (bit 0), whoever asked for it.
    var diverted: Set<UInt16> = []
    var remapped: [UInt16: UInt16] = [:]
    /// Controls whose GetControlInfo the mouse does not answer.
    var silent: Set<UInt16> = []
    /// How many of the next look-ups of a feature (IRoot getFeature) get no answer.
    var lostLookUps: [UInt16: Int] = [:]
    /// Every request it got, feature index and function.
    private(set) var requests: [(feature: UInt8, function: UInt8)] = []
    /// SetControlReporting requests in the order they came: control, flags.
    private(set) var writes: [(cid: UInt16, flags: UInt8)] = []
    /// The wheel's mode (0x2121: bit 1 the high-resolution mode); it stays until the mouse is
    /// switched off. Only a mouse with the feature in `features` has it.
    var wheelMode: UInt8 = 0
    /// How many counts its wheel sends for one click in the high-resolution mode.
    var wheelCounts: UInt8 = 15
    /// Every request to the wheel and to the buttons, in the order they came.
    private(set) var asked: [Asked] = []
    enum Asked: Equatable {
        case wheelCapability, wheelMode, buttonCount
        case setWheelMode(UInt8)
        /// SetControlReporting that ends a divert.
        case giveBack(UInt16)
    }
    /// macOS refuses what is sent to it (the screen is locked).
    var isWithheld = false
    /// The session listens no more (it was torn down): what the mouse says goes nowhere.
    var isUnheard = false
    /// Another mouse of the same receiver, in a slot of its own. It talks to this one's session.
    var neighbour: FakeLogiMouse?
    /// On a receiver: awake and in reach. (`receiverTellsOfTheLink` when it changes.)
    var isConnected = true
    private(set) var session: LogiDeviceSession!

    /// The MX Master 2S as Solaar prints it: 8 controls, the same over Bluetooth
    /// (046d:B019) and through a receiver (wpid 4069), HID++ 4.5, buttons feature at 0x0A.
    static func mxMaster2S(_ link: Link) -> FakeLogiMouse {
        return FakeLogiMouse(
            link: link, name: "Wireless Mouse MX Master 2S",
            features: [0x0001: 1, 0x0003: 2, 0x0005: 3, 0x1B04: 0x0A],
            controls: [
                Control(cid: 0x0050, task: 0x0038, flags: 0x01), Control(cid: 0x0051, task: 0x0039, flags: 0x01),
                Control(cid: 0x0052, task: 0x003A, flags: 0x31), Control(cid: 0x0053, task: 0x003C, flags: 0x31),
                Control(cid: 0x0056, task: 0x003E, flags: 0x31), Control(cid: 0x00C3, task: 0x00A9, flags: 0x31),
                Control(cid: 0x00C4, task: 0x009D, flags: 0x31), Control(cid: 0x00D7, task: 0x00B4, flags: 0xA0),
            ]
        )
    }

    /// An MX Master 3 over Bluetooth as macOS lists it (the registry dump in Chromium's "How
    /// to file WebHID bugs"): 046D:B023, a keyboard first (usages 1/6, 1/2, 1/1 and
    /// FF43/0202). It has the same eight buttons as the 2S.
    static func mxMaster3OverBluetooth() -> FakeLogiMouse {
        let mouse = FakeLogiMouse(link: .bluetooth, name: "MX Master 3", features: mxMaster2S(.bluetooth).features, controls: mxMaster2S(.bluetooth).controls)
        mouse.features[0x2201] = 0x12  // pointer speed
        mouse.bluetooth = (0xB023, "MX Master 3", 0x0006)
        return mouse
    }

    init(link: Link, name: String, features: [UInt16: UInt8], controls: [Control]) {
        self.link = link
        self.name = name
        self.features = features
        self.controls = controls
    }

    private var index: UInt8 {
        if case .receiver(_, let slot) = link { return slot }
        return 0xFF
    }

    /// Makes the session and lets it discover the mouse.
    func connect(featureCache: UserDefaults) -> LogiDeviceSession {
        asked = []
        isUnheard = false
        let send: LogiReportWriter.Send = { [weak self] report in
            if self?.isWithheld == true { return kIOReturnNotPermitted }
            DispatchQueue.main.async { self?.receive(report) }
            return kIOReturnSuccess
        }
        switch link {
        case .bluetooth:
            session = LogiDeviceSession(
                testing: InputDevice(vendorId: 0x046D, productId: bluetooth.productId, name: bluetooth.name),
                transport: "Bluetooth Low Energy", usagePage: 0x0001, usage: bluetooth.usage, featureCache: featureCache, send: send
            )
        case .receiver(let product, _):
            session = LogiDeviceSession(
                testing: InputDevice(vendorId: 0x046D, productId: product, name: "USB Receiver"),
                transport: "USB", usagePage: 0xFF00, usage: 0x0001, featureCache: featureCache, send: send
            )
        }
        neighbour?.session = session
        session.setup()
        return session
    }

    /// A keyboard with Easy-Switch (0x1814) on a receiver: no left and no right click.
    static func keyboard(product: UInt16, slot: UInt8) -> FakeLogiMouse {
        return FakeLogiMouse(
            link: .receiver(product: product, slot: slot), name: "MX Keys",
            features: [0x0001: 1, 0x0003: 2, 0x0005: 3, 0x1B04: 0x0A, 0x1814: 0x0B],
            controls: [Control(cid: 0x00C7, task: 0x00A8, flags: 0x30), Control(cid: 0x00C8, task: 0x00A9, flags: 0x30)]
        )
    }

    /// The receiver's notification that the device was taken off it (sub-ID 0x40).
    func receiverTellsItWasUnpaired() {
        report([0x10, index, 0x40, 0x02])
    }

    /// The receiver's notification that the mouse connected or went away.
    func receiverTellsOfTheLink() {
        report([0x10, index, 0x41, 0x04, isConnected ? 0x02 : 0x42])
    }

    /// The button goes down.
    @discardableResult
    func press(_ cid: UInt16) -> Press {
        if diverted.contains(cid) {
            report([0x11, index, features[0x1B04]!, 0x00, UInt8(cid >> 8), UInt8(cid & 0xFF)])
            return .hidpp
        }
        let sent = remapped[cid] ?? cid
        return LogiCIDDirectory.nativeMouseButton(forCID: sent).map(Press.ordinary) ?? .nothing
    }

    func release() {
        report([0x11, index, features[0x1B04]!, 0x00, 0x00, 0x00])
    }

    // MARK: - The other end of the wire

    private func report(_ bytes: [UInt8]) {
        guard !isUnheard else { return }
        let padded = bytes + [UInt8](repeating: 0, count: max(0, (bytes[0] == 0x10 ? 7 : 20) - bytes.count))
        padded.withUnsafeBufferPointer { session.handleInputReport($0) }
    }

    private func receive(_ request: [UInt8]) {
        guard session != nil else { return }
        if case .receiver(_, let slot) = link {
            if request[1] == 0xFF {
                // Register 0x00: the connection reports are on. Any other register: refused.
                report(request[2] == 0x81 && request[3] == 0x00
                    ? [0x10, 0xFF, 0x81, 0x00, 0x00, 0x01, 0x00]
                    : [0x10, 0xFF, 0x8F, request[2], request[3], 0x02])
                return
            }
            if let neighbour, request[1] == neighbour.index { return neighbour.receive(request) }
            guard request[1] == slot, isConnected else {
                report([0x10, request[1], 0x8F, request[2], request[3], 0x08])
                return
            }
        }
        let echo = request[3], function = request[3] >> 4
        requests.append((request[2], function))
        if request[2] == 0x00 {
            if function == 1 {
                report([0x11, index, 0x00, echo, 4, 5, request.count > 6 ? request[6] : 0])
            } else {
                let feature = UInt16(request[4]) << 8 | UInt16(request[5])
                if let lost = lostLookUps[feature], lost > 0 {
                    lostLookUps[feature] = lost - 1
                    return
                }
                report([0x11, index, 0x00, echo, features[feature] ?? 0])
            }
            return
        }
        if let wheel = features[0x2121], request[2] == wheel {
            switch function {
            case 0:
                asked.append(.wheelCapability)
                report([0x11, index, wheel, echo, wheelCounts, 0x0C])
            case 1:
                asked.append(.wheelMode)
                report([0x11, index, wheel, echo, wheelMode])
            case 2:
                asked.append(.setWheelMode(request[4]))
                wheelMode = request[4]
                report([0x11, index, wheel, echo, wheelMode])
            default:
                report([0x11, index, 0xFF, wheel, echo, 0x07])
            }
            return
        }
        guard request[2] == features[0x1B04] else {
            report([0x11, index, 0xFF, request[2], echo, 0x07])
            return
        }
        let cid = UInt16(request[4]) << 8 | UInt16(request[5])
        switch function {
        case 0:
            asked.append(.buttonCount)
            report([0x11, index, request[2], echo, UInt8(controls.count)])
        case 1:
            let control = controls[Int(request[4])]
            guard !silent.contains(control.cid) else { return }
            report([0x11, index, request[2], echo, UInt8(control.cid >> 8), UInt8(control.cid & 0xFF),
                    UInt8(control.task >> 8), UInt8(control.task & 0xFF), control.flags, 0, 2, 0x07, 0x01])
        case 2:
            let target = remapped[cid] ?? cid
            report([0x11, index, request[2], echo, request[4], request[5], diverted.contains(cid) ? 0x01 : 0x00,
                    UInt8(target >> 8), UInt8(target & 0xFF)])
        case 3:
            writes.append((cid, request[6]))
            if request[6] & 0x03 == 0x02 { asked.append(.giveBack(cid)) }
            if request[6] & 0x02 != 0 {
                if request[6] & 0x01 != 0 { diverted.insert(cid) } else { diverted.remove(cid) }
            }
            report([0x11, index, request[2], echo] + request[4...8])
        default:
            break
        }
    }
}
