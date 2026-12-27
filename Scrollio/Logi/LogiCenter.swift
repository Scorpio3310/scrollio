// Scrollio/Logi/LogiCenter.swift
import Foundation
import Cocoa

/// The single public facade for everything Logi. External code must NOT
/// reference any other Logi type by name (CI lint enforces this from Step 5).
final class LogiCenter {
    static let shared = LogiCenter()

    // MARK: - Internal collaborators (Step 2: facade only delegates to manager;
    //                                  Step 3: registry added; Step 4: bridge filled in)
    private let manager: LogiSessionManager
    internal let registry: UsageRegistry
    internal private(set) var externalBridge: LogiExternalBridge
    /// Which of Logitech's own apps run (Logi Options+, Logitech Options, G HUB).
    private let otherApps: LogiOtherAppWatch

    // MARK: - Production init
    private init() {
        self.manager = LogiSessionManager.shared
        self.otherApps = LogiOtherAppWatch.shared
        let mgr = self.manager  // capture for closure
        self.registry = UsageRegistry(sessionProvider: { [weak mgr] in
            return mgr?.activeSessions ?? []
        })
        self.externalBridge = LogiNoOpBridge.shared
    }

    // MARK: - Test-injectable init (Tier 2 harness)
    #if DEBUG
    internal init(manager: LogiSessionManager,
                  registry: UsageRegistry,
                  bridge: LogiExternalBridge = LogiNoOpBridge.shared,
                  otherApps: LogiOtherAppWatch = LogiOtherAppWatch()) {
        self.manager = manager
        self.registry = registry
        self.externalBridge = bridge
        self.otherApps = otherApps
    }
    #endif

    // MARK: - Bridge installation (DEBUG: precondition main thread)
    func installBridge(_ bridge: LogiExternalBridge) {
        #if DEBUG
        precondition(Thread.isMainThread, "installBridge must be called on main")
        #endif
        self.externalBridge = bridge
    }

    // MARK: - Lifecycle
    func start() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        // `kill` and `killall Scrollio` quit the ordinary way from now on, so that the mice
        // get their buttons back (LogiTerminationSignal). Not in the test host.
        if !AppRuntime.isRunningXCTest {
            LogiTerminationSignal.shared.install()
        }
        manager.start()
        otherApps.start()
    }
    func stop() {
        #if DEBUG
        precondition(Thread.isMainThread)
        #endif
        otherApps.stop()
        manager.stop()
    }

    // MARK: - Logitech's own apps (contract: Scrollio/Logi/Core/LogiOtherApps.swift)

    /// The names of Logitech's own apps for its mice that run now, app or agent: "Logi
    /// Options+", "Logitech Options", "Logitech G HUB", in that order. They divert the
    /// same buttons and write the same settings, so these may not work as set in
    /// Scrollio. Empty while the Logitech part is stopped (paused, asleep, another user's
    /// session). Reads nothing itself; `otherAppsChanged` says when it changed. Main
    /// thread only.
    func otherLogitechAppNames() -> [String] {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        return otherApps.running.map(\.name)
    }

    /// Looks again which of Logitech's own apps run, for a pane that names them and
    /// appears (an agent that started meanwhile told nobody); `otherAppsChanged` follows
    /// when that changed. Does nothing while the Logitech part is stopped. Main thread
    /// only.
    func lookForOtherLogitechApps() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        otherApps.refresh()
    }

    // MARK: - Mice left to macOS (Mouse › Mice)

    /// Which devices are left to macOS: such a device gets no session, so no button of it
    /// is diverted and nothing is written to it. Asked at every connection. Main thread.
    func setLeavesToMacOS(_ leavesToMacOS: @escaping (IOHIDDevice) -> Bool) {
        #if DEBUG
        precondition(Thread.isMainThread)
        #endif
        manager.leavesToMacOS = leavesToMacOS
    }

    /// The choices changed: a device now left to macOS gets its buttons back and loses its
    /// session (nothing is waited for: the event taps run), one taken back gets a session
    /// as at a connection. Main thread.
    func devicesLeftToMacOSChanged() {
        #if DEBUG
        precondition(Thread.isMainThread)
        #endif
        manager.applyDevicesLeftToMacOS()
    }

    // MARK: - CID directory (read-only)
    func isLogiCode(_ code: UInt16) -> Bool { LogiCIDDirectory.isLogitechCode(code) }
    func name(forScrollioCode code: UInt16) -> String? {
        let displayName = LogiCIDDirectory.name(forScrollioCode: code)
        return displayName.isEmpty ? nil : displayName
    }
    /// What a Logitech control is on the mouse, for the Buttons pane's drawing: the gesture
    /// button, the MX Master 4's thumb panel, the mode shift button behind the wheel, the
    /// MX Vertical's pointer speed button, or one of the buttons a standard mouse has too.
    /// nil for any other control and for codes that are not Logitech's.
    func controlRole(forScrollioCode code: UInt16) -> LogiControlRole? {
        guard let cid = LogiCIDDirectory.toCID(code) else { return nil }
        return LogiControlRole(cid: cid)
    }
    /// The code of the control with `role` on an MX Master (the control the role is named
    /// after: 0x52 middle, 0x53 back, 0x56 forward, 0xC3 gesture, 0xC4 mode shift, 0x1A0 the
    /// MX Master 4's thumb panel, 0xFD the MX Vertical's pointer speed button): what a press
    /// of it is recorded as while it is diverted.
    /// Read-only; touches no device.
    func scrollioCode(for role: LogiControlRole) -> UInt16 {
        let cid: UInt16
        switch role {
        case .middle: cid = 0x0052
        case .back: cid = 0x0053
        case .forward: cid = 0x0056
        case .gesture: cid = 0x00C3
        case .modeShift: cid = 0x00C4
        case .thumbPanel: cid = 0x01A0
        case .pointerSpeed: cid = 0x00FD
        }
        return LogiCIDDirectory.toScrollioCode(cid)
    }
    func nativeMouseButton(forScrollioCode code: UInt16) -> UInt16? {
        let nativeButton = LogiCIDDirectory.nativeMouseButton(forScrollioCode: code)
        #if DEBUG
        LogiTrace.log("[Mapping] nativeMouseButton scrollioCode=\(code) -> \(nativeButton.map(String.init) ?? "nil")")
        #endif
        return nativeButton
    }

    // MARK: - Conflict
    func buttonCaptureDiagnosis(forScrollioCode code: UInt16) -> LogiButtonCaptureDiagnosis {
        return manager.buttonCaptureDiagnosis(forScrollioCode: code)
    }
    func conflictStatus(forScrollioCode code: UInt16) -> ConflictStatus {
        return manager.conflictStatus(forScrollioCode: code)
    }
    func showBLEHIDPPUnstableToast(forScrollioCode code: UInt16) {
        guard let cid = LogiCIDDirectory.toCID(code) else { return }
        let message = LogiToastText.buttonToast(
            formatKey: "logi_ble_hidpp_unstable_toast",
            buttonName: toastButtonName(forCID: cid)
        )
        externalBridge.showLogiToast(message, severity: .warning)
    }

    /// What a toast calls a control: the Buttons pane's name for it (through the bridge), nil
    /// for a control without one (the toast then says "a button").
    func toastButtonName(forCID cid: UInt16) -> String? {
        return LogiToastText.buttonName(forCID: cid, paneName: externalBridge.logiButtonName(forScrollioCode:))
    }

    // MARK: - Recording
    var isRecording: Bool { manager.isRecording }
    func beginKeyRecording() { manager.temporarilyDivertAll() }
    func endKeyRecording() { manager.restoreDivertToBindings() }

    // MARK: - Feature actions
    func executeSmartShiftToggle() { manager.executeSmartShiftToggle() }
    func executeDPICycle(direction: Direction) { manager.executeDPICycle(direction: direction) }
    /// Runs one of the "Logitech Mouse" actions by its identifier (`logiSmartShiftToggle`,
    /// `logiHost2`, `logiPointerSpeedCycle`, …): the one entry point for an action the
    /// mouse's own session did not run at the press. `origin`: the mouse whose button was
    /// pressed, for a press that had to wait (Double Click, Hold); the action runs there or
    /// nowhere. Nil (a gesture, a standard button, a key, the Shortcut Ring): the mouse whose
    /// button was pressed last (`LogiSessionManager.actionTarget`). Does nothing without a
    /// mouse or for a name it does not know.
    func executeAction(named name: String, pressedOn origin: InputEventOrigin? = nil) {
        manager.executeLogiAction(named: name, pressedOn: origin)
    }
    /// Whether `name` is a "Logitech Mouse" action this version still runs: not one it
    /// never had, and not one of those that were removed (`LogiButtonAction.removedNames`).
    /// Asks no mouse.
    func runsAction(named name: String) -> Bool { LogiButtonAction(name: name) != nil }

    // MARK: - Reporting refresh

    /// The session manager starts a re-read of the buttons' state at most this often
    /// (`LogiSessionManager.reportingRefreshMinInterval`, private there; a test holds the
    /// two equal): a request sooner than this after the last one does nothing.
    static let reportingRefreshMinimumInterval: TimeInterval = 10
    /// When a re-read was last asked for here; nil before the first.
    private(set) var lastReportingRefreshRequest: Date?

    func refreshReportingStates() {
        lastReportingRefreshRequest = Date()
        manager.refreshReportingStates()
    }

    // MARK: - Scroll wheel hardware settings (contract: Scrollio/Logi/Wheel/LogiWheelTypes.swift)

    /// Connected Logitech mice that expose wheel settings (SmartShift 0x2110 / 0x2111, the
    /// high-resolution mode 0x2121).
    /// Values are the last ones read from each device. Main thread only.
    func wheelDeviceStates() -> [LogiWheelDeviceState] {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        return manager.wheelDeviceStates()
    }

    /// Re-reads wheel state from connected devices; posts `wheelStateChanged` when
    /// answers arrive (or right away when no device has a wheel feature).
    func refreshWheelStates() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.refreshWheelStates()
    }

    /// Remembers `settings` for devices that (re)connect later and writes them to every
    /// connected device that supports them. Never writes when `settings.managedByScrollio`
    /// is false. Main thread only.
    func applyWheelSettings(_ settings: LogiWheelSettings) {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.applyWheelSettings(settings)
    }

    // MARK: - High-resolution wheel (Scrollio/Logi/Wheel/LogiHiResWheelController.swift)

    /// The event taps have to read a wheel in its high-resolution mode by its counts. `mayUse`:
    /// whether they can, and can tell this device's events from every other's; asked before
    /// the mode is used. `changed`: a device's wheel is in the mode (the counts in one click),
    /// or no longer (nil). Main thread.
    func setFineWheels(mayUse: @escaping (IOHIDDevice) -> Bool, changed: @escaping (IOHIDDevice, Int?) -> Void) {
        #if DEBUG
        precondition(Thread.isMainThread)
        #endif
        manager.mayUseFineWheel = { $0.hidDevice.map(mayUse) ?? false }
        manager.fineWheelChanged = { session, multiplier in
            if let device = session.hidDevice { changed(device, multiplier) }
        }
    }

    /// `mayUse` may answer otherwise than before (the mice were read again). Main thread.
    func reconsiderFineWheels() {
        #if DEBUG
        precondition(Thread.isMainThread)
        #endif
        manager.reconsiderFineWheels()
    }

    // MARK: - Basic mouse settings (contract: Scrollio/Logi/Basics/LogiMouseBasicsTypes.swift)

    /// One entry per connected Logitech mouse with battery, pointer speed, haptics, press
    /// force or a wheel: what each reports (last read) and what the user set, the wheel state
    /// inside. Main thread only.
    func mouseDeviceStates() -> [LogiMouseDeviceState] {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        return manager.mouseDeviceStates()
    }

    /// Re-reads every connected mouse (the battery at most every few minutes; it also
    /// follows the mouse's own battery events). Posts `mouseStateChanged` when answers
    /// arrive, or right away when there is nothing to read. Main thread only.
    func refreshMouseStates() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.refreshMouseStates()
    }

    /// Remembers `settings` for mice that connect later and hands them to every connected
    /// mouse. Nothing is written unless `managed` ("Let Scrollio manage this mouse") is on;
    /// then a value is written only when the user set it and the mouse reports something
    /// else. Reading never needs `managed`. Main thread only.
    func applyMouseSettings(_ settings: LogiMouseSettings, managed: Bool) {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.applyMouseSettings(settings, managed: managed)
    }

    /// "Send Again" in the Mouse tab: every connected mouse is read again and then given the
    /// values the user set that it reports differently, the way a reconnect does it. Nothing
    /// is written unless "Let Scrollio manage this mouse" is on, and a value the user never
    /// set is never written. Posts `mouseStateChanged`. Main thread only.
    func sendMouseSettingsAgain() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.sendMouseSettingsAgain()
    }

    /// Plays one pulse at the current strength on every connected mouse whose haptics are
    /// on (the "feel it" pulse after the strength slider is let go). It waits briefly for
    /// the settings push of that slider, so it is felt at the new strength. Main thread only.
    func playHapticSample() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.playHapticSample()
    }

    // MARK: - Gesture Navigation hardware support (contract: Scrollio/Logi/Gesture/LogiGestureTypes.swift)

    /// Scrollio codes of the Logitech buttons whose holds the mouse should track itself (raw XY
    /// diversion) instead of moving the pointer. Remembered for mice that connect later and
    /// applied together with the button diverts. Pass an empty set to turn it off: armed
    /// controls are then put back to normal pointer movement. Main thread only.
    func setGestureTrackingCodes(_ codes: Set<UInt16>) {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        LogiTrace.log("[Center] setGestureTrackingCodes codes=\(LogiTrace.codes(codes))")
        #endif
        guard manager.setGestureTrackingCodes(codes) else { return }
        // Same coalesced pass that applies binding changes, so a control whose binding and
        // tracking change together gets one write.
        registry.scheduleReapply()
    }

    /// The user turned a "Let the mouse track the gesture" switch on: a control a mouse
    /// refused to track (it stays on the pointer path while that mouse is connected) is
    /// asked for once more, in the next pass. A switch of apps never asks again. Main
    /// thread only.
    func retryRefusedGestureTracking() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        LogiGestureController.retryRefusedControls()
        registry.scheduleReapply()
    }

    /// Plays a haptic cue on the mouse `code` was last pressed on. Does nothing unless that
    /// mouse has haptics and the user has them switched on; never changes the mouse's
    /// intensity or power saving. Main thread only.
    func playGestureHaptic(_ cue: MouseGestureHapticCue, forScrollioCode code: UInt16) {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.playGestureHaptic(cue, forScrollioCode: code)
    }

    /// A connected mouse has a control that can report movement itself.
    func supportsGestureDeviceTracking() -> Bool {
        return manager.supportsGestureDeviceTracking
    }

    /// A connected mouse has a haptic motor.
    func supportsGestureHaptics() -> Bool {
        return manager.supportsGestureHaptics
    }

    /// Asks the mice again whether their haptics are switched on.
    func refreshGestureStates() {
        #if DEBUG
        precondition(Thread.isMainThread, "LogiCenter is main-thread-only")
        #endif
        manager.refreshGestureStates()
    }

    // MARK: - Debug panel
    func showDebugPanel() {
        #if DEBUG
        precondition(Thread.isMainThread)
        #endif
        LogiDebugPanel.shared.show()
    }

    func logButtonCaptureDiagnostic(_ message: String) {
        #if DEBUG
        LogiDebugPanel.log(device: "Button Capture", type: .buttonEvent, message: message)
        #endif
    }

    // MARK: - Activity
    var isBusy: Bool { manager.isBusy }
    var currentActivitySummary: [SessionActivityStatus] { manager.currentActivitySummary }

    // MARK: - Usage registry
    func setUsage(source: UsageSource, codes: Set<UInt16>) {
        #if DEBUG
        LogiTrace.log("[Center] setUsage source=\(source) codes=\(LogiTrace.codes(codes))")
        #endif
        registry.setUsage(source: source, codes: codes)
    }
    func usages(of code: UInt16) -> [UsageSource] {
        return registry.usages(of: code)
    }

    /// Whether a device is a Logitech keyboard over Bluetooth, and nothing that points. Some
    /// say of themselves that they are a mouse too (MX Keys), and macOS lists them so.
    static func isBluetoothKeyboard(vendorID: Int, productID: Int) -> Bool {
        guard vendorID == LogiSessionManager.logitechVendorId, let pid = UInt16(exactly: productID) else { return false }
        return LogiBluetoothCatalog.isKeyboard(pid: pid) && !LogiBluetoothCatalog.hasTouchpad(pid: pid)
    }

    /// Whether the receivers of this product id that are connected surely serve no mouse, only
    /// a keyboard, say: macOS lists every receiver as a mouse. False while it is not certain
    /// (not asked yet, a slot asleep) and for a product that is no receiver. Main thread.
    func receiverSurelyHasNoMouse(productID: Int) -> Bool {
        let receivers = manager.activeSessions.filter {
            $0.connectionMode == .receiver && Int($0.deviceInfo.productId) == productID
        }
        return !receivers.isEmpty && receivers.allSatisfy(\.receiverSurelyHasNoMouse)
    }

    // MARK: - Snapshots
    func activeSessionsSnapshot() -> [LogiDeviceSessionSnapshot] {
        return manager.activeSessions.map { LogiDeviceSessionSnapshot(session: $0) }
    }

    // MARK: - Namespaced notifications
    static let sessionChanged        = LogiSessionManager.sessionChangedNotification
    static let reportingDidComplete  = LogiSessionManager.reportingQueryDidCompleteNotification
    static let activityChanged       = LogiSessionManager.activityStateDidChangeNotification
    /// The Logitech mice have to be opened anew: `AppRunController.startAnew()`. Main thread.
    static let needsStartingAnew     = LogiSessionManager.needsStartingAnewNotification
    static let conflictChanged       = LogiSessionManager.conflictChangedNotification
    static let buttonEventRelay      = LogiSessionManager.buttonEventNotification
    static let rawButtonEvent        = NSNotification.Name("LogiRawButtonEvent")  // Step 4 fills in posters
    /// A divert the mouse did not have (it did not take Scrollio's write, or it dropped it)
    /// was written again, in the pass that ends a re-read of the buttons' state
    /// (`LogiDivertLedger`). Main thread.
    static let divertWrittenAgain    = NSNotification.Name("LogiDivertWrittenAgain")
    /// `otherLogitechAppNames()` changed. Main thread.
    static let otherAppsChanged      = LogiOtherAppWatch.changedNotification
}

/// The role of a Logitech control on the mouse (`LogiCenter.controlRole(forScrollioCode:)`).
enum LogiControlRole: Equatable {
    /// The gesture button under the thumb (also its virtual twin).
    case gesture
    /// The MX Master 4's haptic sense panel under the thumb, where the MX Master 3 and 3S
    /// have their gesture button.
    case thumbPanel
    /// The small button behind the wheel that switches the wheel mode (SmartShift).
    case modeShift
    case middle
    case back
    case forward
    /// The button on the top of the MX Vertical that switches the pointer speed (Logitech's
    /// "DPI switch").
    case pointerSpeed

    init?(cid: UInt16) {
        switch cid {
        case 0x00C3, 0x00D7: self = .gesture
        case 0x01A0: self = .thumbPanel
        case 0x00C4: self = .modeShift
        case 0x0052: self = .middle
        case 0x0053, 0x0054, 0x0055: self = .back
        case 0x0056, 0x0057, 0x0058: self = .forward
        case 0x00FD: self = .pointerSpeed
        default: return nil
        }
    }
}
