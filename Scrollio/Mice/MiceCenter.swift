//
//  MiceCenter.swift
//  Scrollio
//  Mouse › Mice: which mice are connected, and which of them are left to macOS. A mouse
//  left to macOS is not smoothed or reversed, and its buttons run no binding, gesture or
//  Shortcut Ring: the scroll tap and the button taps let its events go on as they came
//  (`MouseEventGate`). A Logitech mouse left to macOS also gets its buttons back, and
//  Scrollio writes nothing to it (`LogiCenter.setLeavesToMacOS`).
//
//  The choice is remembered for the mouse (`MouseIdentity`) under `storeKey`, as a JSON
//  list of the mice left to macOS: only those are remembered, so a mouse that is not on
//  the list is Scrollio's, as every mouse was before. A remembered mouse that is not
//  connected is listed too, dimmed, and can be forgotten. The list stays on this Mac: a
//  settings file leaves it out (`SettingsFile.leftOut`).
//
//  It also tells the scroll tap which mice have their wheel in the high-resolution mode
//  (Mouse › Scroll wheel): the Logitech sessions say which device went into it or left it
//  (`LogiCenter.setFineWheels`), and which events are that device's is known here. A mouse
//  that goes away in the mode is remembered, only in memory, until it is back.
//
//  It watches the IO registry while the cores run (`AppRunController` starts and stops it
//  with them) and reads it again, off the main thread, when an event service comes or
//  goes. Everything else happens on the main thread. Under XCTest the shared center has no
//  source: it reads nothing and watches nothing.
//

import Foundation
import IOKit.hid

final class MiceCenter {

    static let shared = MiceCenter(
        source: AppRuntime.isRunningXCTest ? .none : .live,
        defaults: { Options.shared.defaults },
        writes: { Options.shared.writesToDefaults }
    )

    /// Posted on the main thread when the connected mice or the choices changed.
    static let didChange = Notification.Name("ScrollioMiceDidChange")

    /// The UserDefaults key of the mice left to macOS (a persisted identifier).
    static let storeKey = "miceLeftToMacOS"

    /// Where the mice come from.
    struct Source {
        /// The pointing services in the registry now. Slow: off the main thread.
        var read: () -> [HIDEventServiceRecord]
        /// Starts hearing services come and go (`changed` on the main thread); gives back
        /// what stops it.
        var watch: (_ changed: @escaping () -> Void) -> (() -> Void)
        /// Whether `read` runs on a queue of its own (the live registry) or right away (tests).
        var readsOnAQueue: Bool

        static let live = Source(
            read: HIDEventServiceRegistry.readPointingServices,
            watch: { changed in
                let watch = HIDEventServiceWatch(changed: changed)
                return { watch.cancel() }
            },
            readsOnAQueue: true
        )
        /// No mice, nothing watched (the shared center under XCTest).
        static let none = Source(read: { [] }, watch: { _ in {} }, readsOnAQueue: false)
    }

    // MARK: - State

    var source: Source
    private let defaults: () -> UserDefaults
    private let writes: () -> Bool
    /// Where the senders of the mice left to macOS go. The shared center: the event taps'
    /// gate. Tests give their own.
    var applySenders: (Set<UInt64>) -> Void = { MouseEventGate.setLeftOutSenders($0) }
    /// Called when the choices changed, after the senders: the Logitech sessions follow.
    var choicesChanged: () -> Void = {}
    /// Whether a product id is a receiver's that surely serves no mouse. Tests give their own.
    var receiverHasNoMouse: (Int) -> Bool = { LogiCenter.shared.receiverSurelyHasNoMouse(productID: $0) }
    /// Writes a line to the app's log. Tests give their own.
    var log: (String) -> Void = { AppSystemLog.note($0) }
    /// Where the wheels in their high-resolution mode go. The shared center: the taps' gate, and
    /// "Scrolling speed" is read for the arithmetic; the tap of the screen zoom is there while
    /// such a wheel is. Tests give their own.
    var applyFineWheels: (MouseEventGate.FineWheels) -> Void = { wheels in
        MouseEventGate.setFineWheels(wheels)
        if !wheels.isEmpty { ScrollCore.shared.fineWheel.readScaling() }
        ScreenZoomTap.shared.refresh()
    }
    /// Whether the counts of a wheel event can be read on this macOS. Tests give their own.
    var countsAreReadable: () -> Bool = { WheelCounts.isReadable }
    /// Called when `mayUseFineWheel` may answer otherwise than before: the Logitech sessions
    /// ask again.
    var fineWheelsMayHaveChanged: () -> Void = {}

    /// The mice connected at the last read, in the order of their names.
    private(set) var connected: [ConnectedMouse] = []
    /// The mice left to macOS, connected or not, in the order they were left.
    private(set) var leftToMacOS: [MouseIdentity] = []
    /// Whether the registry is watched (the cores run).
    private(set) var isWatching = false
    /// Whether the registry was read once (the pane shows nothing before).
    private(set) var hasRead = false
    /// The mice whose wheel is in its high-resolution mode, with the counts in one click. A
    /// mouse that went away in the mode stays here: it may come back in it.
    private(set) var fineWheels: [MouseIdentity.Key: Double] = [:]
    /// The senders of every pointing device of the last read, a trackpad's too.
    private var knownSenders: Set<UInt64> = []
    /// Wheel events came without their counts: the mode is not used until the next start.
    private var countsAreMissing = false
#if DEBUG
    /// The debug build's preference for a VM, which has no such mouse: every mouse counts as
    /// one with this many counts to a click. Nothing writes it (`SettingsFile.leftOut`).
    static let fineWheelForEveryMouseKey = "fineWheelForEveryMouse"
    private var fineWheelForEveryMouse: Double?
#endif

    private var stopWatching: (() -> Void)?
    private let readQueue = DispatchQueue(label: "com.nikklemenc.Scrollio.mice.read", qos: .utility)
    private var readInFlight = false
    private var readAgain = false
    private var readScheduled = false
    /// Counts the starts and stops: a read that comes back after a stop is dropped.
    private var generation = 0
    /// The connected mice left to macOS, as the log last said them.
    private var lastLoggedLeftOut: [MouseIdentity]?

    /// How long after a service came or went the registry is read: a mouse brings several
    /// services at once.
    var settleTime: TimeInterval = 0.1

    init(source: Source, defaults: @escaping () -> UserDefaults, writes: @escaping () -> Bool) {
        self.source = source
        self.defaults = defaults
        self.writes = writes
        // Read only from a store it may write to: under XCTest the shared center neither
        // reads nor writes the app's real preferences.
        self.leftToMacOS = writes() ? Self.decode(defaults().data(forKey: Self.storeKey)) : []
    }

    // MARK: - Start and stop (AppRunController, with the cores)

    /// Reads the registry and watches it. The read comes back a moment later: until then the
    /// gate holds the mice of the last read (none at launch, where nothing was read yet), so
    /// that a mouse left to macOS stays so across a Pause or a sleep. Main thread.
    func start() {
        guard !isWatching else { return }
        isWatching = true
        // A read of the pane's that is still out is dropped (the generation): this one
        // goes ahead.
        generation += 1
        readInFlight = false
        readAgain = false
        readScheduled = false
        stopWatching = source.watch { [weak self] in self?.registryChanged() }
        countsAreMissing = false
#if DEBUG
        let every = writes() ? defaults().double(forKey: Self.fineWheelForEveryMouseKey) : 0
        fineWheelForEveryMouse = every > 0 ? every : nil
        if let every = fineWheelForEveryMouse {
            log("Mice: \(Self.fineWheelForEveryMouseKey) is set: every mouse counts as a wheel with \(every) counts to a click")
        }
#endif
        // (A sender that is gone holds nothing back: the ids are not given out again while
        // the Mac runs.)
        applySenders(ConnectedMice.senders(of: connected, leftToMacOS: leftToMacOS))
        updateFineWheels()
        read()
    }

    /// Stops watching. The event taps are off by now: the gate is emptied, and the next start
    /// fills it again. Main thread.
    func stop() {
        guard isWatching else { return }
        isWatching = false
        generation += 1
        stopWatching?()
        stopWatching = nil
        readInFlight = false
        readAgain = false
        readScheduled = false
        applySenders([])
        updateFineWheels()
    }

    /// Reads the registry once (the pane, also while Scrollio is paused). Main thread.
    func refresh() {
        read()
    }

    /// The Logitech sessions ask which devices are left to macOS, and follow a change of
    /// the choices. At launch, before the cores start.
    func connectToLogitech() {
        LogiCenter.shared.setLeavesToMacOS { [unowned self] device in
            self.leavesToMacOS(hidDevice: device)
        }
        choicesChanged = { LogiCenter.shared.devicesLeftToMacOSChanged() }
        LogiCenter.shared.setFineWheels(
            mayUse: { [unowned self] device in
                MouseIdentity(hidDevice: device).map(self.mayUseFineWheel(of:)) ?? false
            },
            changed: { [unowned self] device, multiplier in
                guard let identity = MouseIdentity(hidDevice: device) else { return }
                self.fineWheelChanged(of: identity, multiplier: multiplier)
            }
        )
        fineWheelsMayHaveChanged = { LogiCenter.shared.reconsiderFineWheels() }
        ScrollCore.shared.fineWheel.unreadable = { [unowned self] in self.fineWheelCountsAreMissing() }
    }

    // MARK: - Wheels in their high-resolution mode

    /// Whether a mouse's wheel may go into its high-resolution mode: its counts can be read,
    /// and its events can be told from every other device's. Main thread.
    func mayUseFineWheel(of identity: MouseIdentity) -> Bool {
        return !countsAreMissing && countsAreReadable()
            && connected.contains { $0.identity.isSameMouse(as: identity) }
    }

    /// A mouse's wheel is in its high-resolution mode (the counts in one click), or no longer
    /// (nil). Main thread.
    func fineWheelChanged(of identity: MouseIdentity, multiplier: Int?) {
        let multiplier = multiplier.map(Double.init)
        guard fineWheels[identity.key] != multiplier else { return }
        fineWheels[identity.key] = multiplier
        updateFineWheels()
    }

    /// The events of such a wheel carry no counts (`FineWheelReader.unreadable`): the mode is
    /// given back, and stays off until Scrollio starts handling the mice again.
    func fineWheelCountsAreMissing() {
        guard !countsAreMissing else { return }
        countsAreMissing = true
        log("Mice: the wheel events carry no counts: the high-resolution mode of the wheel is not used")
        fineWheelsMayHaveChanged()
    }

    private func updateFineWheels() {
        // (The taps are off while nothing is watched; the next start fills the gate again.)
        guard isWatching else { return applyFineWheels(MouseEventGate.FineWheels()) }
        let wheels = ConnectedMice.fineWheels(of: connected, multipliers: fineWheels, known: knownSenders)
#if DEBUG
        var counted = wheels
        counted.every = fineWheelForEveryMouse
        applyFineWheels(counted)
#else
        applyFineWheels(wheels)
#endif
    }

    // MARK: - Choices

    func isLeftToMacOS(_ identity: MouseIdentity) -> Bool {
        return leftToMacOS.contains { $0.isSameMouse(as: identity) }
    }

    /// Leaves a mouse to macOS, or gives it back to Scrollio. Main thread.
    func setLeftToMacOS(_ identity: MouseIdentity, _ leftOut: Bool) {
        guard leftOut != isLeftToMacOS(identity) else { return }
        if leftOut {
            leftToMacOS.append(identity)
        } else {
            leftToMacOS.removeAll { $0.isSameMouse(as: identity) }
        }
        store()
        log("Mice: \(identity.logLabel) is \(leftOut ? "left to macOS" : "Scrollio's") now")
        choicesDidChange()
    }

    /// Forgets a remembered mouse: it is Scrollio's again when it comes back.
    func forget(_ identity: MouseIdentity) {
        setLeftToMacOS(identity, false)
    }

    /// Whether a HID device belongs to a mouse that is left to macOS (the Logitech sessions
    /// ask at every connection). Main thread.
    func leavesToMacOS(hidDevice device: IOHIDDevice) -> Bool {
        guard !leftToMacOS.isEmpty, let identity = MouseIdentity(hidDevice: device) else { return false }
        return isLeftToMacOS(identity)
    }

    /// A mouse or a receiver of Logitech's is connected, by what macOS lists, and not left to
    /// macOS: also one that has not answered over HID++, or that never does (a wired one). A
    /// receiver counts until it is certain that only a keyboard, say, is paired with it.
    /// Main thread.
    var hasLogitechMouse: Bool {
        return connected.contains {
            $0.identity.isFromLogitech && !$0.identity.isKeyboard
                && !isLeftToMacOS($0.identity) && !receiverHasNoMouse($0.identity.productID)
        }
    }

    /// What Mouse › Mice lists.
    var rows: [MiceRow] {
        return MiceRow.rows(connected: connected, leftToMacOS: leftToMacOS)
    }

    // MARK: - Reading the registry

    private func registryChanged() {
        guard isWatching, !readScheduled else { return }
        readScheduled = true
        let generation = self.generation
        DispatchQueue.main.asyncAfter(deadline: .now() + settleTime) { [weak self] in
            guard let self, self.generation == generation else { return }
            self.readScheduled = false
            self.read()
        }
    }

    private func read() {
        guard source.readsOnAQueue else {
            took(source.read())
            return
        }
        guard !readInFlight else {
            readAgain = true
            return
        }
        readInFlight = true
        let generation = self.generation
        let read = source.read
        readQueue.async { [weak self] in
            let records = read()
            DispatchQueue.main.async {
                guard let self, self.generation == generation else { return }
                self.readInFlight = false
                self.took(records)
                if self.readAgain {
                    self.readAgain = false
                    self.read()
                }
            }
        }
    }

    private func took(_ records: [HIDEventServiceRecord]) {
        let mice = ConnectedMice.mice(from: records)
        let changed = mice != connected || !hasRead
        connected = mice
        hasRead = true
        knownSenders = Set(records.map(\.registryID))
        // (The start filled the gate from the read before; this is what is connected now.)
        updateSenders()
        updateFineWheels()
        fineWheelsMayHaveChanged()
        guard changed else { return }
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    private func choicesDidChange() {
        updateSenders()
        choicesChanged()
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    /// The gate takes the senders of the connected mice left to macOS. While nothing is
    /// watched it stays empty (the taps are off; the next start fills it).
    private func updateSenders() {
        let senders = isWatching ? ConnectedMice.senders(of: connected, leftToMacOS: leftToMacOS) : []
        applySenders(senders)
        guard isWatching else { return }
        let leftOut = ConnectedMice.leftOut(connected, leftToMacOS: leftToMacOS)
        if leftOut != lastLoggedLeftOut {
            lastLoggedLeftOut = leftOut
            if !leftOut.isEmpty || !leftToMacOS.isEmpty {
                let names = leftOut.isEmpty ? "none" : leftOut.map(\.logLabel).joined(separator: ", ")
                log("Mice: \(connected.count) connected, left to macOS: \(names) (\(senders.count) event sources)")
            }
        }
    }

    // MARK: - Store

    private func store() {
        guard writes() else { return }
        if leftToMacOS.isEmpty {
            defaults().removeObject(forKey: Self.storeKey)
        } else if let data = try? JSONEncoder().encode(leftToMacOS) {
            defaults().set(data, forKey: Self.storeKey)
        }
    }

    /// The stored list. An entry this version cannot read is skipped, not the whole list.
    static func decode(_ data: Data?) -> [MouseIdentity] {
        guard let data, let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        var mice: [MouseIdentity] = []
        for case let identity? in entries.map(\.identity) where !mice.contains(where: { $0.isSameMouse(as: identity) }) {
            mice.append(identity)
        }
        return mice
    }

    private struct Entry: Decodable {
        let identity: MouseIdentity?
        init(from decoder: Decoder) throws {
            identity = try? MouseIdentity(from: decoder)
        }
    }
}

/// One row of Mouse › Mice.
struct MiceRow: Equatable {
    let identity: MouseIdentity
    /// False: remembered (left to macOS), not connected now.
    let isConnected: Bool
    let connection: MouseConnection?
    let isLeftToMacOS: Bool

    /// Which mouse the row is, and whether it is connected: what decides whether the list
    /// is another one (the pane keeps its rows while this stays).
    var listKey: String {
        let key = identity.key
        return "\(key.vendorID):\(key.productID):\(key.serialNumber ?? ""):\(key.name ?? ""):\(isConnected)"
    }

    /// The connected mice first, then the remembered ones that are not connected, each in
    /// the order of their names.
    static func rows(connected: [ConnectedMouse], leftToMacOS: [MouseIdentity]) -> [MiceRow] {
        let leftKeys = Set(leftToMacOS.map(\.key))
        let connectedKeys = Set(connected.map(\.identity.key))
        // A keyboard is no mouse. (One was listed until 1.3.0, and its owner may have left it to
        // macOS: that stays, with the way to change it.)
        let present = connected.filter { !$0.identity.isKeyboard || leftKeys.contains($0.identity.key) }.map {
            MiceRow(identity: $0.identity, isConnected: true, connection: $0.connection,
                    isLeftToMacOS: leftKeys.contains($0.identity.key))
        }
        let away = leftToMacOS
            .filter { !connectedKeys.contains($0.key) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { MiceRow(identity: $0, isConnected: false, connection: nil, isLeftToMacOS: true) }
        return present + away
    }
}

extension MouseIdentity {
    /// The identity of a HID device (the Logitech sessions' devices), from the same
    /// properties as a service's.
    init?(hidDevice device: IOHIDDevice) {
        guard let vendorID = IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? Int,
              let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int else { return nil }
        self.init(
            vendorID: vendorID,
            productID: productID,
            serialNumber: IOHIDDeviceGetProperty(device, kIOHIDSerialNumberKey as CFString) as? String,
            name: IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? ""
        )
    }

    /// Logitech's vendor id: a Logitech mouse left to macOS also gets its buttons back.
    var isFromLogitech: Bool {
        return vendorID == 0x046D
    }
}
