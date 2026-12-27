//
//  MiceTests.swift
//  ScrollioTests
//  Mouse › Mice: telling mice apart, which services are a mouse's, the events of a mouse
//  left to macOS going on as they came (scroll tap, buttons tap, the scroll keys), what is
//  remembered, and the rows of the Mouse pane. No device is read: the IO registry comes in
//  as records, and an event's sender is written into a synthetic CGEvent.
//

import XCTest
@testable import Scrollio_Debug

// MARK: - Fixtures

enum MiceFixtures {

    /// An MX Master 4 over Bluetooth, as this Mac's registry has it.
    static func master4(registryID: UInt64 = 4_296_404_853, serial: String? = "14D735CE") -> HIDEventServiceRecord {
        return HIDEventServiceRecord(
            registryID: registryID, className: "AppleUserHIDEventService", vendorID: 0x046D, productID: 0xB042,
            serialNumber: serial, product: "MX Master 4 M", transport: "Bluetooth Low Energy", builtIn: false,
            usages: [HIDUsage(page: 1, usage: 2), HIDUsage(page: 1, usage: 1), HIDUsage(page: 0xFF43, usage: 0x0202)]
        )
    }

    /// A wired mouse without a serial number.
    static func wired(registryID: UInt64 = 100, name: String = "USB Optical Mouse") -> HIDEventServiceRecord {
        return HIDEventServiceRecord(
            registryID: registryID, className: "IOHIDEventDriver", vendorID: 0x093A, productID: 0x2510,
            serialNumber: nil, product: name, transport: "USB", builtIn: false,
            usages: [HIDUsage(page: 1, usage: 2)]
        )
    }

    /// A Magic Trackpad's pointing service: a multitouch driver that declares a touch pad.
    static func magicTrackpad(registryID: UInt64 = 200) -> HIDEventServiceRecord {
        return HIDEventServiceRecord(
            registryID: registryID, className: "AppleMultitouchTrackpadHIDEventDriver", vendorID: 0x004C, productID: 0x0324,
            serialNumber: "80:12:42:99:A8:96", product: "Magic Trackpad", transport: "Bluetooth", builtIn: false,
            usages: [HIDUsage(page: 1, usage: 2), HIDUsage(page: 0x0D, usage: 0x05)]
        )
    }

    static func identity(_ record: HIDEventServiceRecord) -> MouseIdentity {
        return record.identity
    }

    /// A wheel event with `sender` in field 87, as the window server writes it.
    static func wheelEvent(sender: UInt64, lines: Int32 = 1) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(lines))
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(lines))
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: Double(lines) * 10)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
        event.setIntegerValueField(.eventTargetUnixProcessID, value: 1)
        event.setIntegerValueField(MouseEventGate.senderField, value: Int64(bitPattern: sender))
        return event
    }

    static func buttonEvent(_ type: CGEventType, button: Int64, sender: UInt64) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: 40, y: 40), mouseButton: .center))
        event.setIntegerValueField(.mouseEventButtonNumber, value: button)
        event.setIntegerValueField(MouseEventGate.senderField, value: Int64(bitPattern: sender))
        return event
    }
}

// MARK: - Identity

final class MouseIdentityTests: XCTestCase {

    func testTheSameMouse_isTheIdsAndTheSerialNumber_orTheNameWithoutOne() {
        let a = MouseIdentity(vendorID: 0x046D, productID: 0xB034, serialNumber: "ABC", name: "MX Master 3S")
        XCTAssertTrue(a.isSameMouse(as: MouseIdentity(vendorID: 0x046D, productID: 0xB034, serialNumber: "ABC", name: "Nik's mouse")),
                      "renamed in Bluetooth settings: the same mouse")
        XCTAssertFalse(a.isSameMouse(as: MouseIdentity(vendorID: 0x046D, productID: 0xB034, serialNumber: "XYZ", name: "MX Master 3S")),
                       "a second mouse of the model")
        XCTAssertFalse(a.isSameMouse(as: MouseIdentity(vendorID: 0x046D, productID: 0xB034, serialNumber: nil, name: "MX Master 3S")),
                       "one with a serial number and one without are two")
        XCTAssertFalse(a.isSameMouse(as: MouseIdentity(vendorID: 0x046D, productID: 0xC548, serialNumber: "ABC", name: "MX Master 3S")),
                       "over the receiver it is another product")

        let wired = MouseIdentity(vendorID: 0x093A, productID: 0x2510, serialNumber: nil, name: "USB Optical Mouse")
        XCTAssertTrue(wired.isSameMouse(as: MouseIdentity(vendorID: 0x093A, productID: 0x2510, serialNumber: "", name: " USB Optical Mouse ")),
                      "an empty serial number is none, and spaces around the name do not count")
        XCTAssertFalse(wired.isSameMouse(as: MouseIdentity(vendorID: 0x093A, productID: 0x2510, serialNumber: nil, name: "Other Mouse")))
    }

    /// The stored names are persisted identifiers: this is what a version reads back.
    func testTheStoredForm_keepsItsNames() throws {
        let identity = MouseIdentity(vendorID: 1133, productID: 45122, serialNumber: "14D735CE", name: "MX Master 4 M")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(identity)) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["vendorID", "productID", "serialNumber", "name"])
        XCTAssertEqual(object["vendorID"] as? Int, 1133)
        XCTAssertEqual(object["serialNumber"] as? String, "14D735CE")

        let wired = MouseIdentity(vendorID: 1, productID: 2, serialNumber: nil, name: "Mouse")
        let wiredObject = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(wired)) as? [String: Any])
        XCTAssertNil(wiredObject["serialNumber"], "no serial number: no key")
    }

    func testTheLogNamesTheIds_neverTheNameOrTheSerialNumber() {
        let identity = MouseIdentity(vendorID: 0x046D, productID: 0xB042, serialNumber: "14D735CE", name: "Nik's MX Master")
        XCTAssertEqual(identity.logLabel, "046D:B042")
    }
}

// MARK: - Which services are a mouse's

final class ConnectedMiceTests: XCTestCase {

    func testAMouseIsListed_aTrackpadAMagicMouseATabletAndWhatIsBuiltInAreNot() {
        let magicMouse = HIDEventServiceRecord(
            registryID: 300, className: "AppleMultitouchMouseHIDEventDriver", vendorID: 0x004C, productID: 0x0269,
            serialNumber: "S", product: "Magic Mouse", transport: "Bluetooth", builtIn: false, usages: [HIDUsage(page: 1, usage: 2)]
        )
        let builtIn = HIDEventServiceRecord(
            registryID: 400, className: "IOHIDEventDriver", vendorID: 0x05AC, productID: 0x0340,
            serialNumber: nil, product: "Apple Internal Keyboard / Trackpad", transport: "SPI", builtIn: true,
            usages: [HIDUsage(page: 1, usage: 2)]
        )
        let tablet = HIDEventServiceRecord(
            registryID: 500, className: "IOHIDEventDriver", vendorID: 0x056A, productID: 0x0357,
            serialNumber: nil, product: "Intuos", transport: "USB", builtIn: false,
            usages: [HIDUsage(page: 1, usage: 1), HIDUsage(page: 0x0D, usage: 0x02)]
        )
        // A Magic Mouse under a class this version does not know: its ids still tell.
        let magicByIds = HIDEventServiceRecord(
            registryID: 600, className: "SomeFutureDriver", vendorID: 0x004C, productID: 0x0323,
            serialNumber: "T", product: "Magic Mouse", transport: "Bluetooth", builtIn: false, usages: [HIDUsage(page: 1, usage: 2)]
        )
        let keyboard = HIDEventServiceRecord(
            registryID: 700, className: "IOHIDEventDriver", vendorID: 0x046D, productID: 0xB35B,
            serialNumber: "K", product: "MX Keys", transport: "Bluetooth Low Energy", builtIn: false, usages: [HIDUsage(page: 1, usage: 6)]
        )
        let mice = ConnectedMice.mice(from: [
            MiceFixtures.magicTrackpad(), magicMouse, builtIn, tablet, magicByIds, keyboard, MiceFixtures.master4(), MiceFixtures.wired(),
        ])
        XCTAssertEqual(mice.map(\.identity.name), ["MX Master 4 M", "USB Optical Mouse"])
        XCTAssertEqual(mice.map(\.connection), [.bluetooth, .usb])
    }

    /// An MX Keys over Bluetooth declares a mouse beside its keys and was listed as one; an MX
    /// Master 3 declares a keyboard beside its mouse and is one (issue 14). A keyboard somebody
    /// left to macOS stays so, with its row; one with a touchpad does point.
    func testAKeyboardThatDeclaresAMouseIsListedOnlyWhenItWasLeftToMacOS() {
        func bluetooth(_ productID: Int, _ name: String, vendorID: Int = 0x046D) -> HIDEventServiceRecord {
            return HIDEventServiceRecord(
                registryID: UInt64(productID), className: "AppleUserHIDEventService", vendorID: vendorID, productID: productID,
                serialNumber: name, product: name, transport: "Bluetooth Low Energy", builtIn: false,
                usages: [HIDUsage(page: 1, usage: 6), .mouse, .pointer]
            )
        }
        let keyboard = bluetooth(0xB35B, "MX Keys")
        let mice = ConnectedMice.mice(from: [
            keyboard, bluetooth(0xB023, "MX Master 3"), bluetooth(0xB353, "K600 TV"), bluetooth(0xB35B, "Other", vendorID: 0x1532),
        ])
        func names(leftToMacOS: [MouseIdentity]) -> [String] {
            return MiceRow.rows(connected: mice, leftToMacOS: leftToMacOS).map(\.identity.name)
        }
        XCTAssertEqual(names(leftToMacOS: []), ["K600 TV", "MX Master 3", "Other"])
        XCTAssertEqual(names(leftToMacOS: [keyboard.identity]), ["K600 TV", "MX Keys", "MX Master 3", "Other"])
        XCTAssertEqual(ConnectedMice.senders(of: mice, leftToMacOS: [keyboard.identity]), [0xB35B])
    }

    /// A Magic Trackpad has several pointing services; one that declares no touch surface
    /// still makes the device no mouse here.
    func testOneServiceOfATouchSurface_takesTheWholeDeviceOut() {
        var plain = MiceFixtures.magicTrackpad(registryID: 201)
        plain = HIDEventServiceRecord(
            registryID: 201, className: "AppleDeviceManagementHIDEventService", vendorID: plain.vendorID, productID: plain.productID,
            serialNumber: plain.serialNumber, product: plain.product, transport: plain.transport, builtIn: false,
            usages: [HIDUsage(page: 1, usage: 2)]
        )
        XCTAssertEqual(ConnectedMice.mice(from: [plain, MiceFixtures.magicTrackpad()]), [])
    }

    func testTheServicesOfOneMouse_areOneRowWithEverySender() {
        let mice = ConnectedMice.mice(from: [MiceFixtures.master4(registryID: 9), MiceFixtures.master4(registryID: 3)])
        XCTAssertEqual(mice.count, 1)
        XCTAssertEqual(mice.first?.senderIDs, [3, 9])
    }

    func testSenders_areThoseOfTheConnectedMiceLeftToMacOS() {
        let mice = ConnectedMice.mice(from: [MiceFixtures.master4(registryID: 11), MiceFixtures.wired(registryID: 22)])
        XCTAssertEqual(ConnectedMice.senders(of: mice, leftToMacOS: []), [])
        XCTAssertEqual(ConnectedMice.senders(of: mice, leftToMacOS: [MiceFixtures.wired().identity]), [22])
        let renamed = MouseIdentity(vendorID: 0x046D, productID: 0xB042, serialNumber: "14D735CE", name: "Renamed")
        XCTAssertEqual(ConnectedMice.senders(of: mice, leftToMacOS: [renamed]), [11], "the serial number tells")
        let other = MouseIdentity(vendorID: 0x046D, productID: 0xB042, serialNumber: "OTHER", name: "MX Master 4 M")
        XCTAssertEqual(ConnectedMice.senders(of: mice, leftToMacOS: [other]), [], "a second mouse of the model")
    }

    func testConnection_readsTheTransport() {
        XCTAssertEqual(MouseConnection(transport: "USB"), .usb)
        XCTAssertEqual(MouseConnection(transport: "Bluetooth"), .bluetooth)
        XCTAssertEqual(MouseConnection(transport: "Bluetooth Low Energy"), .bluetooth)
        XCTAssertNil(MouseConnection(transport: "Virtual"))
        XCTAssertNil(MouseConnection(transport: nil))
    }
}

// MARK: - The event taps

final class MouseEventGateTests: XCTestCase {

    private var inputs: [ScrollPosterInput] = []
    private var reasons: [ScrollSystemLog.PassthroughReason] = []
    private var savedScroll: OPTIONS_SCROLL_DEFAULT!
    private var savedAllowlist = false
    private var savedApplication: Application?
    private var savedCurrentApplication: Application?

    private let leftOut: UInt64 = 4_296_404_853
    private let other: UInt64 = 4_296_400_001

    override func setUp() {
        super.setUp()
        savedScroll = Options.shared.scroll
        savedAllowlist = Options.shared.application.allowlist
        savedApplication = ScrollCore.shared.application
        savedCurrentApplication = ScrollCore.shared.currentApplication
        let scroll = OPTIONS_SCROLL_DEFAULT()
        scroll.reverse = true
        scroll.dash = ScrollHotkey(type: .mouse, code: 50)
        Options.shared.scroll = scroll
        Options.shared.application.allowlist = false
        ScrollCore.shared.application = nil
        ScrollCore.shared.currentApplication = nil
        ScrollCore.shared.handover = ScrollHandover()
        ScrollCore.shared.toggleScroll = false
        ScrollCore.shared.blockSmooth = false
        ScrollCore.shared.dashKeyHeld = false
        ScrollCore.shared.dashScroll = false
        ScrollCore.shared.dashAmplification = 1.0
        ScrollUtils.shared.treatAsRemoteForTests(sourcePID: nil)
        inputs = []
        reasons = []
        ScrollCore.posterInputObserverForTests = { [unowned self] input in self.inputs.append(input) }
        ScrollSystemLog.resetPassthroughForTests()
        ScrollSystemLog.passthroughObserverForTests = { [unowned self] in self.reasons.append($0) }
        Options.shared.buttons.binding = []
        ButtonUtils.shared.invalidateCache()
        InputProcessor.shared.clearActiveBindings()
        ShortcutExecutor.shared.setTestingMouseEventObserver()
        MouseEventGate.setLeftOutSenders([leftOut])
    }

    override func tearDown() {
        MouseEventGate.setLeftOutSenders([])
        ScrollCore.posterInputObserverForTests = nil
        ScrollSystemLog.passthroughObserverForTests = nil
        ScrollSystemLog.resetPassthroughForTests()
        ScrollCore.shared.handover = ScrollHandover()
        ScrollCore.shared.dashKeyHeld = false
        ScrollCore.shared.dashScroll = false
        ScrollCore.shared.dashAmplification = 1.0
        ScrollCore.shared.application = savedApplication
        ScrollCore.shared.currentApplication = savedCurrentApplication
        Options.shared.scroll = savedScroll
        Options.shared.application.allowlist = savedAllowlist
        InputProcessor.shared.clearActiveBindings()
        ShortcutExecutor.shared.clearTestingMouseEventObserver()
        Options.shared.buttons.binding = []
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    private var proxy: CGEventTapProxy { return CGEventTapProxy(bitPattern: 1)! }

    func testTheGate_knowsTheSenderOfAMouseLeftToMacOS() throws {
        XCTAssertTrue(MouseEventGate.isLeftToMacOS(try MiceFixtures.wheelEvent(sender: leftOut)))
        XCTAssertFalse(MouseEventGate.isLeftToMacOS(try MiceFixtures.wheelEvent(sender: other)))
        XCTAssertFalse(MouseEventGate.isLeftToMacOS(try MiceFixtures.wheelEvent(sender: 0)), "posted by a program: no mouse")
        MouseEventGate.setLeftOutSenders([])
        XCTAssertFalse(MouseEventGate.isLeftToMacOS(try MiceFixtures.wheelEvent(sender: leftOut)), "no mouse is left to macOS")
    }

    /// Smoothing and reversing on: the left-out mouse's wheel event goes on as it came, and
    /// the other mouse's is smoothed.
    func testTheScrollTap_letsTheWheelOfAMouseLeftToMacOSGoOnAsItCame() throws {
        let event = try MiceFixtures.wheelEvent(sender: leftOut, lines: 1)
        let before = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let result = ScrollCore.shared.scrollEventCallBack(proxy, .scrollWheel, event, nil)
        XCTAssertTrue(result?.takeUnretainedValue() === event, "the event itself goes on")
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), before, "not reversed")
        XCTAssertEqual(inputs.count, 0, "not smoothed")
        XCTAssertEqual(reasons, [.mouseLeftToMacOS])

        reasons = []
        _ = ScrollCore.shared.scrollEventCallBack(proxy, .scrollWheel, try MiceFixtures.wheelEvent(sender: other, lines: 1), nil)
        XCTAssertEqual(inputs.count, 1, "the other mouse is smoothed")
        XCTAssertFalse(reasons.contains(.mouseLeftToMacOS))
    }

    func testTheButtonsTap_letsAPressOfAMouseLeftToMacOSGoOn() throws {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        Options.shared.buttons.binding = [ButtonBinding(triggerEvent: trigger, systemShortcutName: "mouseLeftClick", isEnabled: true)]
        ButtonUtils.shared.invalidateCache()
        var posted: [CGEventType] = []
        ShortcutExecutor.shared.setTestingMouseEventObserver { posted.append($0.type) }

        let down = try MiceFixtures.buttonEvent(.otherMouseDown, button: 3, sender: leftOut)
        let up = try MiceFixtures.buttonEvent(.otherMouseUp, button: 3, sender: leftOut)
        XCTAssertNotNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseDown, down, nil), "the press goes on")
        XCTAssertNotNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseUp, up, nil), "and its release")
        XCTAssertEqual(posted, [], "the binding did not run")

        let otherDown = try MiceFixtures.buttonEvent(.otherMouseDown, button: 3, sender: other)
        let otherUp = try MiceFixtures.buttonEvent(.otherMouseUp, button: 3, sender: other)
        XCTAssertNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseDown, otherDown, nil), "the other mouse's press is taken")
        XCTAssertNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseUp, otherUp, nil))
        XCTAssertEqual(posted, [.leftMouseDown, .leftMouseUp])
    }

    /// A press taken before the mouse was left to macOS: its release still ends it.
    func testAReleaseAfterTheMouseWasLeftToMacOS_endsThePressTakenBefore() throws {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        Options.shared.buttons.binding = [ButtonBinding(triggerEvent: trigger, systemShortcutName: "mouseLeftClick", isEnabled: true)]
        ButtonUtils.shared.invalidateCache()
        var posted: [CGEventType] = []
        ShortcutExecutor.shared.setTestingMouseEventObserver { posted.append($0.type) }
        MouseEventGate.setLeftOutSenders([])
        XCTAssertNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseDown, try MiceFixtures.buttonEvent(.otherMouseDown, button: 3, sender: leftOut), nil))
        MouseEventGate.setLeftOutSenders([leftOut])
        XCTAssertNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseUp, try MiceFixtures.buttonEvent(.otherMouseUp, button: 3, sender: leftOut), nil))
        XCTAssertEqual(posted, [.leftMouseDown, .leftMouseUp], "the click was let go")
    }

    func testTheScrollKeys_doNotHearAPressOfAMouseLeftToMacOS() throws {
        _ = ScrollCore.shared.hotkeyEventCallBack(proxy, .otherMouseDown, try MiceFixtures.buttonEvent(.otherMouseDown, button: 50, sender: leftOut), nil)
        XCTAssertFalse(ScrollCore.shared.dashKeyHeld, "\"Scroll faster\" is not held")
        _ = ScrollCore.shared.hotkeyEventCallBack(proxy, .otherMouseDown, try MiceFixtures.buttonEvent(.otherMouseDown, button: 50, sender: other), nil)
        XCTAssertTrue(ScrollCore.shared.dashKeyHeld, "the other mouse holds it")
        _ = ScrollCore.shared.hotkeyEventCallBack(proxy, .otherMouseUp, try MiceFixtures.buttonEvent(.otherMouseUp, button: 50, sender: other), nil)
        XCTAssertFalse(ScrollCore.shared.dashKeyHeld)
    }

    /// The old risk: the release of a mouse left to macOS went on to InputProcessor, which
    /// matches a release by its button alone. With two mice and the same button, the one
    /// left to macOS let go of what the other held (here a held click: its up was sent
    /// early, and the other mouse's own up later went to the app without a down).
    func testTheButtonsTap_aReleaseOfAMouseLeftToMacOSLetsGoOfNothingTheOtherHolds() throws {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
        Options.shared.buttons.binding = [ButtonBinding(triggerEvent: trigger, systemShortcutName: "mouseLeftClick", isEnabled: true)]
        ButtonUtils.shared.invalidateCache()
        var posted: [CGEventType] = []
        ShortcutExecutor.shared.setTestingMouseEventObserver { posted.append($0.type) }

        // The events are kept: a callback's result points at the event it was given.
        let otherDown = try MiceFixtures.buttonEvent(.otherMouseDown, button: 3, sender: other)
        let otherUp = try MiceFixtures.buttonEvent(.otherMouseUp, button: 3, sender: other)
        let down = try MiceFixtures.buttonEvent(.otherMouseDown, button: 3, sender: leftOut)
        let up = try MiceFixtures.buttonEvent(.otherMouseUp, button: 3, sender: leftOut)
        XCTAssertNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseDown, otherDown, nil))
        XCTAssertEqual(posted, [.leftMouseDown], "the other mouse holds the click")
        XCTAssertNotNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseDown, down, nil))
        XCTAssertNotNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseUp, up, nil), "its release goes on to the app")
        XCTAssertEqual(posted, [.leftMouseDown], "and lets go of nothing")
        XCTAssertNil(ButtonCore.shared.buttonEventCallBack(proxy, .otherMouseUp, otherUp, nil))
        XCTAssertEqual(posted, [.leftMouseDown, .leftMouseUp], "the other mouse's release lets go of its click")
    }

    func testTheScrollKeys_aReleaseOfAMouseLeftToMacOSLetsGoOfNothingTheOtherHolds() throws {
        _ = ScrollCore.shared.hotkeyEventCallBack(proxy, .otherMouseDown, try MiceFixtures.buttonEvent(.otherMouseDown, button: 50, sender: other), nil)
        XCTAssertTrue(ScrollCore.shared.dashKeyHeld)
        _ = ScrollCore.shared.hotkeyEventCallBack(proxy, .otherMouseDown, try MiceFixtures.buttonEvent(.otherMouseDown, button: 50, sender: leftOut), nil)
        _ = ScrollCore.shared.hotkeyEventCallBack(proxy, .otherMouseUp, try MiceFixtures.buttonEvent(.otherMouseUp, button: 50, sender: leftOut), nil)
        XCTAssertTrue(ScrollCore.shared.dashKeyHeld, "\"Scroll faster\" is still held by the other mouse")
        _ = ScrollCore.shared.hotkeyEventCallBack(proxy, .otherMouseUp, try MiceFixtures.buttonEvent(.otherMouseUp, button: 50, sender: other), nil)
        XCTAssertFalse(ScrollCore.shared.dashKeyHeld)
    }

    /// Its wheel is the way macOS does, and still ends Auto Scroll, as every wheel does.
    func testTheWheelOfAMouseLeftToMacOS_endsAutoScroll() throws {
        let world = PointerScrollTestWorld()
        let wheel = try MiceFixtures.wheelEvent(sender: leftOut, lines: 1)
        withExtendedLifetime(world) {
            let controller = PointerScrollController(environment: world.environment)
            PointerScrollController.setTestingShared(controller)
            defer { PointerScrollController.setTestingShared(nil) }
            controller.handle(.auto, isDown: true)
            controller.handle(.auto, isDown: false)
            XCTAssertTrue(controller.isAutoScrollOn)
            _ = ScrollCore.shared.scrollEventCallBack(proxy, .scrollWheel, wheel, nil)
            XCTAssertFalse(controller.isAutoScrollOn)
        }
        XCTAssertEqual(inputs.count, 0, "and is not smoothed")
    }

    // MARK: Wheels in their high-resolution mode

    func testTheGate_knowsAWheelInItsHighResolutionMode() throws {
        defer { MouseEventGate.setFineWheels(.init()) }
        XCTAssertFalse(MouseEventGate.hasFineWheels)
        XCTAssertNil(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: other)))
        MouseEventGate.setFineWheels(.init(senders: [other: 15]))
        XCTAssertTrue(MouseEventGate.hasFineWheels)
        XCTAssertEqual(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: other)), 15)
        XCTAssertNil(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: leftOut)), "another mouse")
        XCTAssertNil(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: 0)), "posted by a program")
        // Never an event with a phase, whoever sent it.
        for field in [CGEventField.scrollWheelEventScrollPhase, .scrollWheelEventMomentumPhase] {
            let event = try MiceFixtures.wheelEvent(sender: other)
            event.setIntegerValueField(field, value: 2)
            XCTAssertNil(MouseEventGate.fineMultiplier(event))
        }
    }

    /// A mouse that went away in the mode comes back under a sender nobody has seen: only
    /// a wheel's event of an unknown sender may be its. A trackpad's never is: divided by 15,
    /// its scrolling would stand still.
    func testTheGate_aMouseThatIsAway() throws {
        defer { MouseEventGate.setFineWheels(.init()) }
        let trackpad: UInt64 = 200, new: UInt64 = 9_999
        MouseEventGate.setFineWheels(.init(away: 15, known: [other, trackpad]))
        XCTAssertTrue(MouseEventGate.hasFineWheels)
        XCTAssertEqual(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: new)), 15)
        XCTAssertNil(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: other)), "known: another mouse")
        XCTAssertNil(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: trackpad)))
        XCTAssertNil(MouseEventGate.fineMultiplier(try MiceFixtures.wheelEvent(sender: 0)))
        for (field, value) in [(CGEventField.scrollWheelEventScrollPhase, Int64(1)), (.scrollWheelEventMomentumPhase, 2),
                               (.scrollWheelEventIsContinuous, 1)] {
            let event = try MiceFixtures.wheelEvent(sender: new)
            event.setIntegerValueField(field, value: value)
            XCTAssertNil(MouseEventGate.fineMultiplier(event), "a trackpad connected a moment ago")
        }
    }

    /// A mouse left to macOS stays macOS's, whatever is known of its wheel.
    func testAMouseLeftToMacOS_isNotReadByItsCounts() throws {
        defer { MouseEventGate.setFineWheels(.init()) }
        MouseEventGate.setFineWheels(.init(senders: [leftOut: 15]))
        let event = try MiceFixtures.wheelEvent(sender: leftOut, lines: 3)
        XCTAssertNotNil(ScrollCore.shared.scrollEventCallBack(proxy, .scrollWheel, event, nil))
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), 3)
        XCTAssertEqual(inputs.count, 0)
    }

    func testTheLogSaysWhy() {
        XCTAssertEqual(ScrollSystemLog.PassthroughReason.mouseLeftToMacOS.text, "the mouse is left to macOS")
    }
}

// MARK: - MiceCenter

final class MiceCenterTests: XCTestCase {

    private var records: [HIDEventServiceRecord] = []
    private var senders: [Set<UInt64>] = []
    private var choices = 0
    private var lines: [String] = []
    private var watching = 0
    private var changed: (() -> Void)?

    private func makeCenter(defaults: UserDefaults? = nil) -> (MiceCenter, UserDefaults) {
        let store = defaults ?? TestDefaults.make(for: self)
        let source = MiceCenter.Source(
            read: { [unowned self] in self.records },
            watch: { [unowned self] changed in
                self.watching += 1
                self.changed = changed
                return { [unowned self] in self.watching -= 1 }
            },
            readsOnAQueue: false
        )
        let center = MiceCenter(source: source, defaults: { store }, writes: { true })
        center.applySenders = { [unowned self] in self.senders.append($0) }
        center.choicesChanged = { [unowned self] in self.choices += 1 }
        center.log = { [unowned self] in self.lines.append($0) }
        center.settleTime = 0
        return (center, store)
    }

    /// What the line about Logi Options+ asks: a mouse or a receiver of Logitech's, not left
    /// to macOS. Another brand's mouse is none.
    func testALogitechMouseIsConnectedAsLongAsItIsNotLeftToMacOS() {
        records = [MiceFixtures.wired(registryID: 22)]
        let (center, _) = makeCenter()
        XCTAssertFalse(center.hasLogitechMouse, "nothing read yet")
        center.refresh()
        XCTAssertEqual(center.connected.count, 1)
        XCTAssertFalse(center.hasLogitechMouse)

        records.append(MiceFixtures.master4(registryID: 11))
        center.refresh()
        XCTAssertTrue(center.hasLogitechMouse)
        center.setLeftToMacOS(MiceFixtures.master4().identity, true)
        XCTAssertFalse(center.hasLogitechMouse)
        center.forget(MiceFixtures.master4().identity)
        XCTAssertTrue(center.hasLogitechMouse)
        records.removeLast()
        center.refresh()
        XCTAssertFalse(center.hasLogitechMouse)
    }

    /// With an MX Keys over Bluetooth alone nobody is warned about Logi Options+.
    func testAKeyboardIsNoLogitechMouse() {
        let keyboard = MouseIdentity(vendorID: 0x046D, productID: 0xB35B, serialNumber: "K", name: "MX Keys")
        records = [HIDEventServiceRecord(
            registryID: 700, className: "AppleUserHIDEventService", vendorID: keyboard.vendorID, productID: keyboard.productID,
            serialNumber: keyboard.serialNumber, product: keyboard.name, transport: "Bluetooth Low Energy", builtIn: false,
            usages: [HIDUsage(page: 1, usage: 6), .mouse]
        )]
        let (center, _) = makeCenter()
        center.refresh()
        XCTAssertFalse(center.hasLogitechMouse)
        XCTAssertEqual(center.rows, [])
    }

    /// macOS lists a receiver as a mouse also when only a keyboard is paired with it.
    func testAReceiverThatSurelyServesNoMouseIsNoLogitechMouse() {
        records = [MiceFixtures.master4(registryID: 11)]
        let (center, _) = makeCenter()
        var asked: [Int] = []
        var hasNoMouse = false
        center.receiverHasNoMouse = { asked.append($0); return hasNoMouse }
        center.refresh()
        XCTAssertTrue(center.hasLogitechMouse, "not certain: it counts")
        hasNoMouse = true
        XCTAssertFalse(center.hasLogitechMouse)
        XCTAssertEqual(Set(asked), [MiceFixtures.master4().identity.productID])
        XCTAssertFalse(LogiCenter.shared.receiverSurelyHasNoMouse(productID: 0xC52B), "no session: nothing is certain")
    }

    func testStartReadsAndWatches_stopEmptiesTheGate() {
        records = [MiceFixtures.master4(registryID: 11), MiceFixtures.wired(registryID: 22)]
        let (center, _) = makeCenter()
        center.setLeftToMacOS(MiceFixtures.wired().identity, true)
        XCTAssertEqual(senders.last, [], "not watching: the gate stays empty")
        center.start()
        XCTAssertEqual(watching, 1)
        XCTAssertEqual(center.connected.count, 2)
        XCTAssertEqual(senders.last, [22])
        center.stop()
        XCTAssertEqual(watching, 0)
        XCTAssertEqual(senders.last, [])
        center.start()
        XCTAssertEqual(senders.last, [22], "the same mice after a start: the gate has them again")
        center.stop()
    }

    /// The registry is read on a queue and the taps start before it answers (Resume, a wake):
    /// a mouse left to macOS was Scrollio's until then.
    func testAStart_holdsTheLastKnownMiceUntilTheReadComesBack() {
        records = [MiceFixtures.master4(registryID: 11), MiceFixtures.wired(registryID: 22)]
        let (center, _) = makeCenter()
        center.setLeftToMacOS(MiceFixtures.wired().identity, true)
        center.start()
        center.stop()
        XCTAssertEqual(senders.last, [])

        // The next read stays out until the test lets it go.
        let letGo = DispatchSemaphore(value: 0)
        let later = [MiceFixtures.wired(registryID: 77)]
        center.source = MiceCenter.Source(
            read: { letGo.wait(); return later }, watch: { _ in {} }, readsOnAQueue: true
        )
        center.start()
        XCTAssertEqual(senders.last, [22], "the read is still out")
        letGo.signal()
        let deadline = Date().addingTimeInterval(5)
        while senders.last != [77], Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(senders.last, [77], "the read says what is connected now")
        center.stop()
    }

    func testAMouseThatComesBack_hasNewSenders() {
        records = [MiceFixtures.wired(registryID: 22)]
        let (center, _) = makeCenter()
        center.setLeftToMacOS(MiceFixtures.wired().identity, true)
        center.start()
        XCTAssertEqual(senders.last, [22])
        records = [MiceFixtures.wired(registryID: 77)]
        changed?()
        // Read again a moment later (`settleTime`), on the main thread.
        let deadline = Date().addingTimeInterval(5)
        while senders.last != [77], Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(senders.last, [77])
        center.stop()
    }

    func testAChoice_isStoredLoggedAndPassedOn() throws {
        records = [MiceFixtures.master4(registryID: 11)]
        let (center, store) = makeCenter()
        center.start()
        let master = MiceFixtures.master4().identity
        center.setLeftToMacOS(master, true)
        XCTAssertTrue(center.isLeftToMacOS(master))
        XCTAssertEqual(senders.last, [11])
        XCTAssertEqual(choices, 1)
        center.setLeftToMacOS(master, true)
        XCTAssertEqual(choices, 1, "no change, nothing passed on")
        XCTAssertNotNil(store.data(forKey: MiceCenter.storeKey))
        XCTAssertFalse(lines.contains { $0.contains("MX Master") || $0.contains("14D735CE") }, "the log names no mouse: \(lines)")
        XCTAssertTrue(lines.contains { $0.contains("046D:B042") }, "\(lines)")

        // Read back as the next launch does.
        let (again, _) = makeCenter(defaults: store)
        XCTAssertEqual(again.leftToMacOS, [master])

        center.setLeftToMacOS(master, false)
        XCTAssertEqual(senders.last, [])
        XCTAssertNil(store.data(forKey: MiceCenter.storeKey), "nothing left to macOS: no key")
        center.stop()
    }

    // MARK: Wheels in their high-resolution mode

    /// The Logitech sessions name the device, the center knows its events: connected, asleep
    /// in the mode, back under another sender, and given back.
    func testAWheelInItsHighResolutionMode_isFollowedThroughASleep() {
        records = [MiceFixtures.master4(registryID: 11), MiceFixtures.wired(registryID: 22), MiceFixtures.magicTrackpad(registryID: 33)]
        let (center, _) = makeCenter()
        var wheels: [MouseEventGate.FineWheels] = []
        var asked = 0
        center.applyFineWheels = { wheels.append($0) }
        center.fineWheelsMayHaveChanged = { asked += 1 }
        let master = MiceFixtures.master4().identity
        XCTAssertFalse(center.mayUseFineWheel(of: master), "the mice were not read yet")
        center.start()
        XCTAssertEqual(asked, 1, "after every read")
        XCTAssertTrue(center.mayUseFineWheel(of: master))
        XCTAssertFalse(center.mayUseFineWheel(of: MiceFixtures.master4(serial: "ANOTHER").identity))
        XCTAssertEqual(wheels.last, .init())

        center.fineWheelChanged(of: master, multiplier: 15)
        XCTAssertEqual(wheels.last, .init(senders: [11: 15]))
        let count = wheels.count
        center.fineWheelChanged(of: master, multiplier: 15)
        XCTAssertEqual(wheels.count, count, "no change, nothing passed on")

        // Asleep: whoever comes under a new sender may be the mouse. A trackpad is known.
        records = [MiceFixtures.wired(registryID: 22), MiceFixtures.magicTrackpad(registryID: 33)]
        center.refresh()
        XCTAssertEqual(wheels.last, .init(away: 15, known: [22, 33]))
        records.append(MiceFixtures.master4(registryID: 44))
        center.refresh()
        XCTAssertEqual(wheels.last, .init(senders: [44: 15]))

        // Paused: the taps are off, and the gate is empty.
        center.stop()
        XCTAssertEqual(wheels.last, .init())
        center.start()
        XCTAssertEqual(wheels.last, .init(senders: [44: 15]))
        center.fineWheelChanged(of: master, multiplier: nil)
        XCTAssertEqual(wheels.last, .init())
        center.stop()
    }

    /// The tap of the screen zoom follows such a wheel (the shared one, a double here): it is
    /// there while the wheel is connected, and goes with it.
    func testTheScreenZoomsTapFollowsTheWheel() {
        records = [MiceFixtures.master4(registryID: 11)]
        let (center, _) = makeCenter()
        let master = MiceFixtures.master4().identity
        ScreenZoomTap.shared.start()
        defer {
            ScreenZoomTap.shared.stop()
            MouseEventGate.setFineWheels(.init())
        }
        center.start()
        XCTAssertNil(ScreenZoomTap.shared.tap, "nobody pays for it")
        center.fineWheelChanged(of: master, multiplier: 15)
        XCTAssertEqual(ScreenZoomTap.shared.tap?.isRunning(), true)
        records = []
        center.refresh()
        XCTAssertNil(ScreenZoomTap.shared.tap, "it went away in the mode")
        records = [MiceFixtures.master4(registryID: 44)]
        center.refresh()
        XCTAssertNotNil(ScreenZoomTap.shared.tap)
        center.fineWheelChanged(of: master, multiplier: nil)
        XCTAssertNil(ScreenZoomTap.shared.tap, "an ordinary wheel again")
        center.fineWheelChanged(of: master, multiplier: 15)
        center.stop()
        XCTAssertNil(ScreenZoomTap.shared.tap, "paused")
    }

    func testTwoSuchMice_andTheOneThatIsAwayWithTheMoreCounts() {
        let mice = ConnectedMice.mice(from: [MiceFixtures.master4(registryID: 11), MiceFixtures.wired(registryID: 22)])
        let master = MiceFixtures.master4().identity.key, wired = MiceFixtures.wired().identity.key
        XCTAssertEqual(ConnectedMice.fineWheels(of: mice, multipliers: [master: 15, wired: 8], known: [11, 22]), .init(senders: [11: 15, 22: 8]))
        XCTAssertEqual(ConnectedMice.fineWheels(of: [], multipliers: [master: 15, wired: 8], known: [1]), .init(away: 15, known: [1]))
        XCTAssertEqual(ConnectedMice.fineWheels(of: mice, multipliers: [:], known: [11, 22]), .init())
    }

    /// The events carry no counts: the mode is given back and not used again before a start.
    func testCountsThatAreMissing() {
        records = [MiceFixtures.master4(registryID: 11)]
        let (center, _) = makeCenter()
        center.applyFineWheels = { _ in }
        var asked = 0
        center.start()
        center.fineWheelsMayHaveChanged = { asked += 1 }
        let master = MiceFixtures.master4().identity
        center.fineWheelCountsAreMissing()
        center.fineWheelCountsAreMissing()
        XCTAssertEqual(asked, 1)
        XCTAssertFalse(center.mayUseFineWheel(of: master))
        XCTAssertEqual(lines.filter { $0.contains("carry no counts") }.count, 1)
        center.stop()
        center.start()
        XCTAssertTrue(center.mayUseFineWheel(of: master))
        // A macOS without the functions: never.
        center.countsAreReadable = { false }
        XCTAssertFalse(center.mayUseFineWheel(of: master))
        center.stop()
    }

    /// The debug build's switch for a VM: read at a start, from the preferences, never written.
    func testTheTestSwitchForEveryMouse() {
        let store = TestDefaults.make(for: self)
        let (center, _) = makeCenter(defaults: store)
        var wheels = MouseEventGate.FineWheels()
        center.applyFineWheels = { wheels = $0 }
        center.start()
        XCTAssertNil(wheels.every)
        center.stop()
        store.set(120, forKey: "fineWheelForEveryMouse")
        center.start()
        XCTAssertEqual(wheels.every, 120)
        XCTAssertFalse(wheels.isEmpty)
        center.stop()
        XCTAssertTrue(wheels.isEmpty)
        XCTAssertEqual(MiceCenter.fineWheelForEveryMouseKey, "fineWheelForEveryMouse")
    }

    /// The stored form a version reads (canary): a list of the identities' JSON. An entry
    /// it cannot read is skipped, not the whole list.
    func testTheStoredList_readsAsWrittenAndSkipsWhatItCannotRead() throws {
        let store = TestDefaults.make(for: self)
        let json = """
        [{"vendorID":1133,"productID":45122,"serialNumber":"14D735CE","name":"MX Master 4 M"},
         {"vendorID":"bad"},
         {"vendorID":2362,"productID":9488,"name":"USB Optical Mouse","later":"a field of a later version"},
         {"vendorID":1133,"productID":45122,"serialNumber":"14D735CE","name":"The same, twice"}]
        """
        store.set(Data(json.utf8), forKey: MiceCenter.storeKey)
        let (center, _) = makeCenter(defaults: store)
        XCTAssertEqual(center.leftToMacOS, [
            MouseIdentity(vendorID: 1133, productID: 45122, serialNumber: "14D735CE", name: "MX Master 4 M"),
            MouseIdentity(vendorID: 2362, productID: 9488, serialNumber: nil, name: "USB Optical Mouse"),
        ])
        store.set(Data("not json".utf8), forKey: MiceCenter.storeKey)
        XCTAssertEqual(makeCenter(defaults: store).0.leftToMacOS, [])
        XCTAssertEqual(MiceCenter.storeKey, "miceLeftToMacOS")
    }

    func testTheRows_connectedFirstThenTheRememberedOnes() {
        records = [MiceFixtures.wired(registryID: 22), MiceFixtures.master4(registryID: 11)]
        let (center, _) = makeCenter()
        let away = MouseIdentity(vendorID: 0x046D, productID: 0xC548, serialNumber: nil, name: "USB Receiver")
        center.setLeftToMacOS(away, true)
        center.setLeftToMacOS(MiceFixtures.wired().identity, true)
        center.refresh()
        XCTAssertEqual(center.rows.map(\.identity.name), ["MX Master 4 M", "USB Optical Mouse", "USB Receiver"])
        XCTAssertEqual(center.rows.map(\.isConnected), [true, true, false])
        XCTAssertEqual(center.rows.map(\.isLeftToMacOS), [false, true, true])
        XCTAssertEqual(senders.last, [], "refresh while not watching: the gate stays empty")

        center.forget(away)
        XCTAssertEqual(center.rows.map(\.identity.name), ["MX Master 4 M", "USB Optical Mouse"])
    }

    /// The shared center under XCTest: no registry, no real preferences.
    func testTheSharedCenter_readsNothingUnderXCTest() {
        XCTAssertTrue(MiceCenter.shared.source.read().isEmpty)
        XCTAssertFalse(MiceCenter.shared.source.readsOnAQueue)
    }
}

// MARK: - Logitech

final class MiceLogitechTests: XCTestCase {

    /// The predicate goes to the sessions' manager; with the manager stopped a change of the
    /// choices does nothing.
    func testTheChoiceReachesTheSessionManager() {
        let manager = LogiSessionManager()
        let center = LogiCenter(manager: manager, registry: UsageRegistry(sessionProvider: { [] }))
        center.setLeavesToMacOS { _ in true }
        XCTAssertFalse(manager.isActive)
        center.devicesLeftToMacOSChanged()
        XCTAssertTrue(manager.activeSessions.isEmpty)
    }

    /// Until the app says so, no wheel may use its high-resolution mode.
    func testWithoutTheAppsWord_noWheelUsesItsHighResolutionMode() {
        let manager = LogiSessionManager()
        XCTAssertTrue(manager.usedHighResolution.isEmpty)
        let center = LogiCenter(manager: manager, registry: UsageRegistry(sessionProvider: { [] }))
        center.setFineWheels(mayUse: { _ in true }, changed: { _, _ in })
        center.reconsiderFineWheels()
        XCTAssertTrue(manager.activeSessions.isEmpty)
    }

    func testALogitechMouse_isToldApart() {
        XCTAssertTrue(MiceFixtures.master4().identity.isFromLogitech)
        XCTAssertFalse(MiceFixtures.wired().identity.isFromLogitech)
    }
}

// MARK: - Mouse › Mice

final class MousePreferencesMiceTests: XCTestCase {

    private var rows: [MiceRow] = []
    private var calls: [String] = []
    private var refreshes = 0
    /// Kept for the test: its settings hold it unowned.
    private let mac = FakeMacPointer()

    private func makeController(_ rows: [MiceRow]) -> MousePreferencesViewController {
        self.rows = rows
        let controller = MousePreferencesViewController()
        controller.deviceSource = MouseDeviceSource(deviceStates: { [] }, refresh: {})
        controller.pointerSettings = mac.settings
        controller.miceSource = MiceSource(
            rows: { [unowned self] in self.rows },
            refresh: { [unowned self] in self.refreshes += 1 },
            setLeftToMacOS: { [unowned self] identity, leftOut in
                self.calls.append("\(identity.name)=\(leftOut)")
                self.rows = self.rows.map {
                    $0.identity == identity
                        ? MiceRow(identity: $0.identity, isConnected: $0.isConnected, connection: $0.connection, isLeftToMacOS: leftOut)
                        : $0
                }
            },
            forget: { [unowned self] identity in
                self.calls.append("forget \(identity.name)")
                self.rows.removeAll { $0.identity == identity }
            }
        )
        _ = controller.view
        controller.reloadDevices()
        return controller
    }

    private func row(_ name: String, connected: Bool = true, connection: MouseConnection? = .usb, left: Bool = false,
                     vendor: Int = 0x093A) -> MiceRow {
        return MiceRow(identity: MouseIdentity(vendorID: vendor, productID: 1, serialNumber: nil, name: name),
                       isConnected: connected, connection: connection, isLeftToMacOS: left)
    }

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    func testNoMice_noBox() {
        let controller = makeController([])
        XCTAssertTrue(controller.miceSection.isHidden)
        XCTAssertTrue(controller.miceNote.isHidden)
    }

    func testOneRowPerMouse_withItsChoice() throws {
        let controller = makeController([
            row("USB Optical Mouse"),
            row("MX Master 4 M", connection: .bluetooth, left: true, vendor: 0x046D),
            row("Old Mouse", connected: false, connection: nil, left: true),
        ])
        XCTAssertFalse(controller.miceSection.isHidden)
        XCTAssertFalse(controller.miceNote.isHidden)
        XCTAssertEqual(controller.miceRowViews.map(\.title), ["USB Optical Mouse", "MX Master 4 M", "Old Mouse"])
        XCTAssertEqual(controller.miceRowViews.map(\.explanation), [
            text("mouse-mice-usb"), text("mouse-mice-left-logitech-hint"), text("mouse-mice-not-connected"),
        ])
        let first = try XCTUnwrap(controller.micePopUps[0])
        XCTAssertEqual(first.itemTitles, [text("mouse-mice-use-scrollio"), text("mouse-mice-left-to-macos")])
        XCTAssertEqual(first.selectedTag(), MouseText.MiceChoice.useScrollio.rawValue)
        XCTAssertEqual(controller.micePopUps[1]?.selectedTag(), MouseText.MiceChoice.leftToMacOS.rawValue)
        XCTAssertNil(controller.micePopUps[2], "one that is not connected has Forget instead")
        XCTAssertEqual(refreshes, 0, "read again when the pane appears, not when it loads")
    }

    func testAChoice_isSentAndTheRowSaysWhatItMeans() throws {
        let controller = makeController([row("USB Optical Mouse")])
        let popUp = try XCTUnwrap(controller.micePopUps[0])
        let rowView = controller.miceRowViews[0]
        popUp.selectItem(withTag: MouseText.MiceChoice.leftToMacOS.rawValue)
        XCTAssertTrue(popUp.sendAction(popUp.action, to: popUp.target))
        XCTAssertEqual(calls, ["USB Optical Mouse=true"])
        XCTAssertTrue(controller.miceRowViews[0] === rowView, "the row stays: it is not rebuilt under its pop-up")
        XCTAssertEqual(rowView.explanation, text("mouse-mice-left-hint"))

        popUp.selectItem(withTag: MouseText.MiceChoice.useScrollio.rawValue)
        XCTAssertTrue(popUp.sendAction(popUp.action, to: popUp.target))
        XCTAssertEqual(calls, ["USB Optical Mouse=true", "USB Optical Mouse=false"])
        XCTAssertEqual(rowView.explanation, text("mouse-mice-usb"))
    }

    func testForget_takesTheRowAway() throws {
        let controller = makeController([row("USB Optical Mouse"), row("Old Mouse", connected: false, connection: nil, left: true)])
        let rowView = controller.miceRowViews[1]
        let button = try XCTUnwrap(rowView.accessory as? NSButton)
        XCTAssertEqual(button.title, text("mouse-mice-forget"))
        XCTAssertTrue(button.sendAction(button.action, to: button.target))
        XCTAssertEqual(calls, ["forget Old Mouse"])
        XCTAssertTrue(rowView.isHidden, "gone at once")
        let rebuilt = expectation(description: "the list after the click")
        DispatchQueue.main.async { rebuilt.fulfill() }
        wait(for: [rebuilt], timeout: 5)
        XCTAssertEqual(controller.miceRowViews.map(\.title), ["USB Optical Mouse"])
    }

    /// A mouse comes while another's pop-up is open: the list is made again behind the menu,
    /// and what is chosen in it is still for the pop-up's own mouse (it went to the mouse
    /// that had its place in the new list). So does a click on "Forget".
    func testAChoice_isForItsOwnMouse_alsoWhenTheListChangedMeanwhile() throws {
        let away = row("Old Mouse", connected: false, connection: nil, left: true)
        let controller = makeController([row("First Mouse"), away])
        let popUp = try XCTUnwrap(controller.micePopUps[0])
        let forget = try XCTUnwrap(controller.miceRowViews[1].accessory as? NSButton)
        rows = [row("Another Mouse"), row("First Mouse"), row("Second Mouse"), away]
        controller.syncControls()
        XCTAssertFalse(controller.micePopUps.contains { $0 === popUp }, "another list, other rows")

        popUp.selectItem(withTag: MouseText.MiceChoice.leftToMacOS.rawValue)
        XCTAssertTrue(popUp.sendAction(popUp.action, to: popUp.target))
        XCTAssertEqual(calls, ["First Mouse=true"])
        XCTAssertEqual(controller.micePopUps.map { $0?.selectedTag() }, [
            MouseText.MiceChoice.useScrollio.rawValue, MouseText.MiceChoice.leftToMacOS.rawValue,
            MouseText.MiceChoice.useScrollio.rawValue, nil,
        ])

        XCTAssertTrue(forget.sendAction(forget.action, to: forget.target))
        XCTAssertEqual(calls, ["First Mouse=true", "forget Old Mouse"])
        XCTAssertFalse(controller.miceRowViews.contains(where: \.isHidden), "no other mouse's row goes")
    }

    /// A mouse with a serial number that was renamed in Bluetooth settings is the same mouse:
    /// its row stays and has the new name (it kept the old one until the window was opened
    /// again).
    func testARenamedMouse_keepsItsRowAndHasItsNewName() throws {
        func mouse(_ name: String) -> MiceRow {
            return MiceRow(
                identity: MouseIdentity(vendorID: 0x046D, productID: 0xB034, serialNumber: "14D735CE", name: name),
                isConnected: true, connection: .bluetooth, isLeftToMacOS: false
            )
        }
        let controller = makeController([mouse("MX Master 3S")])
        let rowView = controller.miceRowViews[0]
        rows = [mouse("Desk Mouse")]
        controller.syncControls()
        XCTAssertTrue(controller.miceRowViews[0] === rowView)
        XCTAssertEqual(rowView.title, "Desk Mouse")

        let popUp = try XCTUnwrap(controller.micePopUps[0])
        popUp.selectItem(withTag: MouseText.MiceChoice.leftToMacOS.rawValue)
        XCTAssertTrue(popUp.sendAction(popUp.action, to: popUp.target))
        XCTAssertEqual(calls, ["Desk Mouse=true"], "remembered under the name it has now")
    }

    func testAMouseThatComes_getsARow() {
        let controller = makeController([row("USB Optical Mouse")])
        rows.append(row("Second Mouse", connection: .bluetooth))
        controller.syncControls()
        XCTAssertEqual(controller.miceRowViews.map(\.title), ["USB Optical Mouse", "Second Mouse"])
        XCTAssertEqual(controller.miceSection.box.rows.count, 2)
        rows = []
        controller.syncControls()
        XCTAssertTrue(controller.miceSection.isHidden)
    }

    func testRender() throws {
        let directory = try RenderShots.directory(for: "Mouse › Mice", subfolder: "mice")
        let controller = makeController([
            row("USB Optical Mouse"),
            row("MX Master 4 M", connection: .bluetooth, left: true, vendor: 0x046D),
            row("Office Mouse", connected: true, connection: nil, left: true),
            row("Old Mouse", connected: false, connection: nil, left: true),
        ])
        try MiceRender.render(controller.view, name: "mice", into: directory)
    }
}

/// Writes `<name>-light.png` and `<name>-dark.png`, as the Mouse tab's render test does.
enum MiceRender {
    static func render(_ view: NSView, name: String, into directory: URL) throws {
        let host = NSView(frame: view.frame)
        host.addSubview(view)
        defer { view.removeFromSuperview() }
        for (suffix, appearanceName) in RenderShots.appearances {
            let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
            host.appearance = appearance
            view.layoutSubtreeIfNeeded()
            view.display()
            let bounds = view.bounds
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: bounds))
            view.cacheDisplay(in: bounds, to: rep)
            let image = NSImage(size: bounds.size)
            image.addRepresentation(try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            )))
            let canvas = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            canvas.size = bounds.size
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: canvas))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            appearance.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                bounds.fill()
            }
            rep.draw(in: bounds)
            NSGraphicsContext.restoreGraphicsState()
            let png = try XCTUnwrap(canvas.representation(using: .png, properties: [:]))
            try png.write(to: directory.appendingPathComponent("\(name)-\(suffix).png"))
        }
    }
}
