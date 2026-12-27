//
//  LogiSessionManager.swift
//  Mos
//  Logitech HID 设备管理器 - 通过 IOKit 枚举和监控 Logitech 设备
//  Created by Mos on 2026/3/16.
//  Copyright © 2026 Caldis. All rights reserved.
//

import Foundation
import IOKit
import IOKit.hid

/// Cycle direction for DPI / SmartShift toggle helpers.
public enum Direction { case up, down }

/// Internal manager that orchestrates Logi HID device sessions. The only
/// supported public surface is `LogiCenter` (Step 5's lint script enforces
/// this against the rest of the app). Tests in `ScrollioTests/Logi*Tests.swift`
/// reference internal Logi symbols by design.
internal class LogiSessionManager {
    internal static let shared = LogiSessionManager()
    init() {}

    // MARK: - Constants
    static let logitechVendorId: Int = 0x046D
    static let buttonEventNotification = NSNotification.Name("LogiButtonEvent")

    // MARK: - State
    private var hidManager: IOHIDManager?
    private var sessions: [IOHIDDevice: LogiDeviceSession] = [:]
    /// Sessions of devices that were left to macOS while connected (Mouse › Mice), until
    /// the requests that give their buttons back went out and the device was closed. Such
    /// a device gets no new session before (a new one would open the device that the old
    /// one is about to close).
    private var retiring: [IOHIDDevice: LogiDeviceSession] = [:]
    /// Mice that connected while macOS withheld devices that type (`LogiKeyboardAccess`): no
    /// session before that is over.
    private var withheld: Set<IOHIDDevice> = []
    /// Mice that refused a request meanwhile: a new session afterwards.
    private var refusing: Set<IOHIDDevice> = []
    private var postponements = 0
    /// What was done for a mouse since it connected, by its registry entry id.
    private var renewed: Set<UInt64> = []
    private var startedAnew: Set<UInt64> = []
    private(set) lazy var keyboardAccess: LogiKeyboardAccess = {
        let access = LogiKeyboardAccess()
        access.isBack = { [weak self] in self?.keyboardAccessIsBack() }
        return access
    }()
    private(set) var isActive = false
    /// Whether a device is left to macOS (Mouse › Mice): then it gets no session, so none
    /// of its buttons is diverted and nothing is written to it. Set by the app through
    /// `LogiCenter.setLeavesToMacOS`.
    var leavesToMacOS: (IOHIDDevice) -> Bool = { _ in false }
    private let deliveryModes = LogiButtonDeliveryModeStore()

    /// 用户的滚轮设置 (由 Integration 层从 Options 推入). 新连接/重连的设备据此决定
    /// 是否写入; managedByScrollio == false 时任何设备都不会被写, 用户未设 (nil) 的值从不写入.
    /// 见 LogiSessionManager+Wheel.
    var wheelSettings = LogiWheelSettings.default
    /// wheelStateChanged 合并发送标志 (同一 runloop 内多次变化只 post 一次)
    var wheelStateNotificationScheduled = false

    /// The high-resolution mode of the wheel (LogiHiResWheelController). Whether the event taps
    /// can read a device's wheel in it, and where a device goes whose wheel is in it (the
    /// counts in one click) or no longer (nil). Set by the app through `LogiCenter.setFineWheels`,
    /// and by a test, whose session has no device.
    var mayUseFineWheel: (LogiDeviceSession) -> Bool = { _ in false }
    var fineWheelChanged: (LogiDeviceSession, Int?) -> Void = { _, _ in }
    /// The mice (`LogiDeviceSession.deviceId`) whose high-resolution mode Scrollio used and has
    /// not seen switched off since, and where their wheel is. In memory only: "Let Scrollio
    /// manage this mouse" may be switched off while such a mouse is away, or the mouse be let go
    /// right after it came back, and it still gets its ordinary mode back.
    var usedHighResolution: [String: LogiUsedHiResWheel] = [:]

    /// Basic mouse settings (battery, pointer speed, haptics, press force), pushed by the
    /// Integration layer; see Basics/LogiSessionManager+Basics.swift. Written to a mouse only
    /// while `mouseManaged` ("Let Scrollio manage this mouse", the wheel's managedByScrollio).
    var mouseSettings = LogiMouseSettings.default
    var mouseManaged = false
    var mouseStateNotificationScheduled = false
    /// A sample pulse asked for by the UI, waiting for the settings push that usually follows.
    var hapticSamplePending = false
    var hapticSampleToken = 0

    /// Gesture Navigation (见 Gesture/LogiSessionManager+Gesture.swift).
    /// Scrollio codes of the Logitech buttons the mouse should track itself (raw XY). Pushed by
    /// the Integration layer; empty while "let the mouse track the gesture" is off.
    var gestureTrackingCodes: Set<UInt16> = []
    /// Scrollio code -> the device its button was last pressed on (target of haptic cues).
    var gestureHoldOwners: [UInt16: LogiGestureHoldOwner] = [:]
    var gestureStateNotificationScheduled = false

    // MARK: - Lifecycle

    func start() {
        guard !isActive else { return }
        LogiDebugPanel.log("[LogitechHID] Starting")

        hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        guard let manager = hidManager else {
            LogiDebugPanel.log("[LogitechHID] Failed to create IOHIDManager")
            LogiSystemLog.note("IOHIDManagerCreate failed; Logitech devices are not watched")
            return
        }

        // 只匹配 Logitech 设备
        let matchDict: [String: Any] = [
            kIOHIDVendorIDKey as String: LogiSessionManager.logitechVendorId
        ]
        IOHIDManagerSetDeviceMatching(manager, matchDict as CFDictionary)

        // 注册回调 (使用 C 函数指针 + context)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, Self.deviceMatchedCallback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, Self.deviceRemovedCallback, context)

        // Schedule 到 main RunLoop (HID++ 事件低频, 避免线程同步)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)

        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if let line = Self.openFailureLogLine(result: result) {
            // Kept and counted as started (see openFailureLogLine): stop() then closes this
            // manager, and a later start() does not make a second one beside it.
            LogiDebugPanel.log("[LogitechHID] \(line)")
            LogiSystemLog.note(line)
        }

        isActive = true
        LogiDebugPanel.log("[LogitechHID] Started")
    }

    /// The system-log line for an IOHIDManagerOpen result, nil for success.
    ///
    /// A failed open used to leave the manager scheduled but uncounted: stop() skipped it
    /// and the next start() (wake, Resume) scheduled a second one beside it, so every device
    /// could get two sessions. The manager is kept, as before, and now counted as started:
    /// IOHIDManagerOpen opens every matched device and reports the error of any one it
    /// could not open (a keyboard interface without Input Monitoring, a device another app
    /// holds) while it stays open and keeps matching the others, so dropping it on an error
    /// could take a working mouse away.
    static func openFailureLogLine(result: IOReturn) -> String? {
        guard result != kIOReturnSuccess else { return nil }
        return String(format: "IOHIDManagerOpen returned 0x%08x; the manager stays open for the devices it could open", result)
    }

    func stop() {
        guard isActive else { return }
        LogiDebugPanel.log("[LogitechHID] Stopping")

        // 清理所有设备会话
        for (_, session) in sessions {
            session.teardown()
        }
        sessions.removeAll()
        withheld.removeAll()
        refusing.removeAll()
        postponements = 0
        keyboardAccess.cancel()
        // A device left to macOS a moment ago: its buttons go back before the manager closes
        // it. (Its session stays in `retiring` until the device was closed.)
        for (_, session) in retiring {
            session.waitForRetirement()
        }

        if let manager = hidManager {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        }
        hidManager = nil
        isActive = false
        // sessions 被清空后重算一次, 把 lastKnownBusy 归位并让 UI 同步关闭 spinner.
        recomputeAndNotifyActivityState()
        // Whoever lists the sessions (the Buttons pane, the diagnostics window) must drop
        // them now: the window used to keep showing the stopped ones, device still open.
        NotificationCenter.default.post(name: Self.sessionChangedNotification, object: nil)
        notifyWheelStateChanged()
        gestureHoldOwners.removeAll()
        notifyGestureStateChanged()
        // "Taken over by another app" is a finding about one connection. It used to outlive
        // Pause and sleep, so one wrong count kept a button undiverted until the mouse was
        // switched off and on.
        if deliveryModes.removeAll() {
            notifyConflictChanged()
        }
        LogiDebugPanel.log("[LogitechHID] Stopped")
    }

    // MARK: - Device Callbacks (C function pointers)

    private static let deviceMatchedCallback: IOHIDDeviceCallback = { context, result, sender, device in
        guard let context = context else { return }
        let manager = Unmanaged<LogiSessionManager>.fromOpaque(context).takeUnretainedValue()
        manager.deviceConnected(device)
    }

    private static let deviceRemovedCallback: IOHIDDeviceCallback = { context, result, sender, device in
        guard let context = context else { return }
        let manager = Unmanaged<LogiSessionManager>.fromOpaque(context).takeUnretainedValue()
        manager.deviceDisconnected(device)
    }

    // MARK: - Device Management

    private func deviceConnected(_ device: IOHIDDevice) {
        // 读取设备信息
        let vendorId = IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? Int ?? 0
        let productId = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int ?? 0
        let productName = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Unknown"
        let usagePage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? 0
        let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int ?? 0

        LogiDebugPanel.log("[LogitechHID] Device connected: \(productName) (VID: \(String(format: "0x%04X", vendorId)), PID: \(String(format: "0x%04X", productId)))")

        // 避免重复会话
        guard sessions[device] == nil else { return }
        // Left to macOS a moment ago: it comes back through `retired` once it was let go.
        guard retiring[device] == nil else { return }

        // 键盘接口跳过: Mos 对键盘没有 HID++ 用途, 一旦创建会话会在接口上注册
        // input-report 回调, 使键盘无法进入休眠, 导致背光常亮 (issue #948)。
        // 不创建 LogiDeviceSession 即可完全不触碰该 HID 接口。
        let transport = IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String ?? ""
        guard Self.shouldAttachSession(
            usagePage: usagePage, usage: usage,
            isBluetooth: LogiDeviceSession.isBluetooth(transport: transport), productId: UInt16(truncatingIfNeeded: productId)
        ) else {
            LogiDebugPanel.log("[LogitechHID] Skipping keyboard interface (keeps device awake): \(productName)")
            LogiSystemLog.note(String(format: "%04X:%04X (usage %04X/%04X) is a keyboard: no session",
                                      vendorId & 0xFFFF, productId & 0xFFFF, usagePage & 0xFFFF, usage & 0xFFFF))
            return
        }

        // Left to macOS (Mouse › Mice): Scrollio does not talk to it at all.
        if leavesToMacOS(device) {
            LogiSystemLog.note(String(format: "%04X:%04X (usage %04X/%04X) is left to macOS: no session",
                                      vendorId & 0xFFFF, productId & 0xFFFF, usagePage & 0xFFFF, usage & 0xFFFF))
            return
        }

        // The screen is locked, or a password is being typed: this mouse would refuse every
        // request, also afterwards.
        if LogiKeyboardAccess.isNeeded(usagePage: usagePage, usage: usage), keyboardAccess.isWithheld() {
            withheld.insert(device)
            LogiSystemLog.note(String(format: "%04X:%04X connected while the screen is locked or a password is typed: opened when that is over",
                                      vendorId & 0xFFFF, productId & 0xFFFF))
            keyboardAccess.wait()
            return
        }

        // (It may have waited, and be connected by another way than the end of that wait.)
        withheld.remove(device)
        // 创建会话
        let session = LogiDeviceSession(hidDevice: device)
        sessions[device] = session
        session.setup()
        NotificationCenter.default.post(name: Self.sessionChangedNotification, object: nil)
        notifyWheelStateChanged()
    }

    /// 决定 Mos 是否应为某条 Logitech HID 接口创建会话。
    ///
    /// 键盘接口 (Generic Desktop `0x0001` / Keyboard `0x0006`) 永远不是 HID++ 候选
    /// (`isHIDPPCandidate` 已为 false), 但 `setup()` 仍会在非候选接口上注册
    /// input-report 回调。该回调对键盘毫无用处 (`handleInputReport` 只处理
    /// HID++ 报文 `0x10/0x11`, 键盘不发), 却会让键盘 HID 端点保持活跃, 使其
    /// 无法休眠、背光常亮。因此对键盘接口整条跳过, 不创建会话。见 issue #948。
    ///
    /// Over Bluetooth the first usage does not tell a keyboard from a mouse: an MX Master 3
    /// declares a keyboard first, so it was skipped as one and Scrollio showed it as a plain
    /// mouse. There the product id decides (`LogiBluetoothCatalog`), and the usage only for
    /// an id of neither kind.
    static func shouldAttachSession(usagePage: Int, usage: Int, isBluetooth: Bool, productId: UInt16) -> Bool {
        if isBluetooth {
            if LogiBluetoothCatalog.isPointingDevice(pid: productId) { return true }
            if LogiBluetoothCatalog.isKeyboard(pid: productId) { return false }
        }
        // Generic Desktop (0x0001) Keyboard (0x0006)
        if usagePage == 0x0001 && usage == 0x0006 { return false }
        return true
    }

    private func deviceDisconnected(_ device: IOHIDDevice) {
        withheld.remove(device)
        refusing.remove(device)
        if let id = Self.registryID(of: device) {
            renewed.remove(id)
            startedAnew.remove(id)
        }
        // One that was being let go: nothing more to give back (its writer closes it).
        retiring.removeValue(forKey: device)
        guard let session = sessions.removeValue(forKey: device) else { return }
        LogiDebugPanel.log("[LogitechHID] Device disconnected: \(session.deviceInfo.name)")
        deliveryModes.removeModes(ofSession: ObjectIdentifier(session))
        // The device is gone: nothing can be given back, and nothing is waited for (the
        // event taps are running; see LogiDeviceSession.teardown).
        session.teardown(deviceGone: true)
        NotificationCenter.default.post(name: Self.sessionChangedNotification, object: nil)
        notifyWheelStateChanged()
        notifyGestureStateChanged()
        // 断开的 session 可能曾处于 busy 状态, 重新聚合一次防止 spinner 卡住.
        recomputeAndNotifyActivityState()
    }

    // MARK: - Mice that macOS withholds while the screen is locked

    /// The HID manager has to be made anew: the app stops and starts the event taps and the
    /// sessions (`AppRunController`, the only one that does). Main thread.
    static let needsStartingAnewNotification = NSNotification.Name("LogiNeedsStartingAnew")
    /// How often a renewal is put off while a button is down or being recorded. Not for good:
    /// macOS also swallows the release of a button that was down when the screen was locked.
    private static let postponementLimit = 5

    /// A session's request was refused. Anything but "not permitted" to a mouse that types too
    /// (a device that is gone, a mouse that is only a mouse) is none of this.
    func requestWasRefused(by session: LogiDeviceSession, result: IOReturn) {
        guard result == kIOReturnNotPermitted,
              LogiKeyboardAccess.isNeeded(usagePage: session.usagePage, usage: session.usage) else { return }
        // (A mouse that was known: also when that is over by now, since the answer of a write
        // comes later than the write.)
        guard !keyboardAccess.isWithheld(), !session.debugReprogInitComplete else {
            if let device = session.hidDevice { refusing.insert(device) }
            keyboardAccess.wait()
            return
        }
        // Withheld no more, and a new session is refused all the same: it was opened a moment
        // too early. The next larger step, each once for a connection.
        guard let device = session.hidDevice, sessions[device] === session, let id = Self.registryID(of: device) else { return }
        if renewed.insert(id).inserted {
            renew(device)
        } else if startedAnew.insert(id).inserted {
            LogiSystemLog.note(String(format: "046D:%04X goes on refusing: every Logitech mouse is opened anew", Int(session.deviceInfo.productId)))
            NotificationCenter.default.post(name: Self.needsStartingAnewNotification, object: nil)
        }
    }

    private func keyboardAccessIsBack() {
        guard isActive else { return }
        let isBusy = isRecording || refusing.contains { sessions[$0]?.hasButtonDown == true }
        if isBusy, postponements < Self.postponementLimit {
            postponements += 1
            keyboardAccess.wait()
            return
        }
        postponements = 0
        let connected = connectedDevices, waited = withheld, refused = refusing
        withheld.removeAll()
        refusing.removeAll()
        for device in waited where connected.contains(device) {
            // The manager opened it when it came, too early.
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
            Self.registryID(of: device).map { _ = renewed.insert($0) }
            deviceConnected(device)
        }
        refused.forEach(renew)
    }

    /// Gives a mouse a new session on a device opened anew; the other mice and the event taps
    /// go on. The buttons it had are given back first.
    private func renew(_ device: IOHIDDevice) {
        refusing.remove(device)
        guard let session = sessions[device] else { return }
        Self.registryID(of: device).map { _ = renewed.insert($0) }
        LogiSystemLog.note(String(format: "046D:%04X: requests were refused (the screen was locked, or a password was typed); opened anew",
                                  Int(session.deviceInfo.productId)))
        letGo(device, session)
        sessionsWereLetGo()
    }

    /// Stays the same while the device is connected, also when the manager is made anew.
    private static func registryID(of device: IOHIDDevice) -> UInt64? {
        var id: UInt64 = 0
        return IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &id) == KERN_SUCCESS ? id : nil
    }

    /// Ends a session of a device that stays connected. `retired` gives the device a new one.
    private func letGo(_ device: IOHIDDevice, _ session: LogiDeviceSession) {
        sessions.removeValue(forKey: device)
        deliveryModes.removeModes(ofSession: ObjectIdentifier(session))
        retiring[device] = session
        // No cue of a gesture may go to it any more.
        gestureHoldOwners = gestureHoldOwners.filter { $0.value.session !== session }
        session.retire { [weak self] in
            self?.retired(device)
        }
    }

    private func sessionsWereLetGo() {
        NotificationCenter.default.post(name: Self.sessionChangedNotification, object: nil)
        notifyWheelStateChanged()
        notifyGestureStateChanged()
        recomputeAndNotifyActivityState()
    }

    // MARK: - Mice left to macOS

    /// Follows a change of the choices in Mouse › Mice: the sessions of devices now left to
    /// macOS give their buttons back and go, devices taken back get a session as at a
    /// connection. Nothing is waited for: the event taps run.
    func applyDevicesLeftToMacOS() {
        guard isActive else { return }
        var letGo = false
        for (device, session) in sessions where leavesToMacOS(device) {
            LogiSystemLog.note(String(format: "046D:%04X is left to macOS: its buttons are given back and its session ends",
                                      Int(session.deviceInfo.productId)))
            self.letGo(device, session)
            letGo = true
        }
        for device in connectedDevices where sessions[device] == nil && retiring[device] == nil && !leavesToMacOS(device) {
            // (Posts what a connection posts.)
            deviceConnected(device)
        }
        guard letGo else { return }
        sessionsWereLetGo()
    }

    /// A device was let go: closed, its last requests sent. Not left to macOS (or taken back
    /// meanwhile), and still there, it gets its session now.
    private func retired(_ device: IOHIDDevice) {
        guard retiring.removeValue(forKey: device) != nil else { return }
        guard isActive, sessions[device] == nil, !leavesToMacOS(device), connectedDevices.contains(device) else { return }
        deviceConnected(device)
    }

    /// The devices the manager has now.
    private var connectedDevices: Set<IOHIDDevice> {
        guard let manager = hidManager, let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return [] }
        return devices
    }

    // MARK: - Query

    /// Debug: 暴露活跃的设备会话
    var activeSessions: [LogiDeviceSession] {
        return Array(sessions.values)
    }

    static let sessionChangedNotification = NSNotification.Name("LogiSessionChanged")

    /// 某个 session 的 discovery 握手流程开始或结束时触发; UI 据此切换 spinner.
    static let discoveryStateDidChangeNotification = NSNotification.Name("LogiDiscoveryStateDidChange")

    /// 某个 session 完成 reporting 查询后触发, UI 可据此刷新冲突指示.
    static let reportingQueryDidCompleteNotification = NSNotification.Name("LogiReportingQueryDidComplete")

    /// 任一 HID++ session 的活动状态 (discovery / reporting query) 发生变化时触发;
    /// 聚合后只在 "全局是否忙碌" 翻转的瞬间 post, UI 订阅后用来驱动 activity spinner.
    static let activityStateDidChangeNotification = NSNotification.Name("LogiActivityStateDidChange")

    /// 冲突状态变化通知: notifyConflictChanged() posts it when a control's delivery mode
    /// leaves .hidpp (recordExternalClear), so that the conflict indicators refresh.
    static let conflictChangedNotification = NSNotification.Name("LogiConflictChanged")

    // MARK: - Activity State Aggregation

    /// 最近一次已广播的聚合忙碌状态. 仅用于去抖 (transition-only post).
    private var lastKnownBusy: Bool = false

    /// 当前是否有任一 Logi session 正在执行 HID++ 交互 (discovery 或 reporting query).
    /// UI 在 main thread 同步读此值, 零阻塞.
    var isBusy: Bool { lastKnownBusy }

    /// 由 session 在活动状态变化的关键位置调用 (setDiscoveryInFlight / startReportingQuery /
    /// advanceReportingQuery 完成分支 / session 增删). Manager 聚合所有 session, 仅在全局
    /// 忙碌状态翻转时广播 `activityStateDidChangeNotification`.
    /// 调用链完全在 main thread (IOHIDManager 调度到 main RunLoop), 无需额外同步.
    func recomputeAndNotifyActivityState() {
        let newBusy = sessions.values.contains(where: { $0.isActivityInProgress })
        guard newBusy != lastKnownBusy else { return }
        lastKnownBusy = newBusy
        NotificationCenter.default.post(name: Self.activityStateDidChangeNotification, object: nil)
    }

    /// UI hover popover 的数据源: 所有当前活跃 session 的状态快照.
    /// popover 在可见时以低频 (~250ms) 拉取此快照而非订阅细粒度通知, 避免
    /// reporting query 每次 advance 都产生 post 导致通知风暴.
    var currentActivitySummary: [SessionActivityStatus] {
        return sessions.values.compactMap { $0.activityStatus }
    }

    // MARK: - Reporting Refresh Throttle

    /// 最小刷新间隔:避免 UI 事件频繁触发导致 HID++ 协议压力.
    /// 用户的预期场景 (打开面板 / 切分页 / App 激活) 在 10s 内几乎不会产生新的冲突变化,
    /// 取 10s 是响应性 vs HID link 稳定性的折中.
    private static let reportingRefreshMinInterval: TimeInterval = 10

    private var lastReportingRefresh: Date?

    /// Coalesced 入口:刷新所有 HID++ session 的 reporting 状态 (重跑 GetControlReporting).
    /// 调用方决定时机 (例如 UI 想看冲突图标), manager 只负责执行 + 节流.
    ///
    /// 节流: `reportingRefreshMinInterval` (10 s) 内重复调用直接返回, 防 UI 抖动.
    /// 没 Logi 候选会话时自然 no-op (sessions filter 后为空集合).
    /// 同步返回, 不阻塞 UI — 实际 HID++ 请求在各自 session 的 input-report 回调里
    /// 异步处理, 完成后通过 `reportingQueryDidCompleteNotification` 刷新 indicator.
    func refreshReportingStates() {
        // Not while a button is being recorded: the recorder holds every button diverted,
        // and the re-read is only for the conflict marks of the pane (it is asked for again
        // the next time the pane or the window comes to the front).
        guard Self.reportingRefreshMayStart(recording: isRecording) else {
            #if DEBUG
            LogiTrace.log("[Manager] refreshReportingStates skipped: recording")
            #endif
            return
        }
        if let last = lastReportingRefresh,
           Date().timeIntervalSince(last) < Self.reportingRefreshMinInterval {
            #if DEBUG
            LogiTrace.log("[Manager] refreshReportingStates throttled")
            #endif
            return
        }
        lastReportingRefresh = Date()
        #if DEBUG
        LogiTrace.log("[Manager] refreshReportingStates sessions=\(sessions.count)")
        #endif
        for session in sessions.values where session.isHIDPPCandidate {
            session.refreshReportingState()
        }
    }

    static func reportingRefreshMayStart(recording: Bool) -> Bool {
        return !recording
    }

    /// 查询某 Logi ScrollioCode 当前是否被第三方 (如 Logitech Options+) 接管.
    /// 未连接设备 / 未完成 reporting 查询 / 非 Logi code -> unknown.
    func conflictStatus(forScrollioCode scrollioCode: UInt16) -> ConflictStatus {
        return buttonCaptureDiagnosis(forScrollioCode: scrollioCode).ownership
    }

    func buttonCaptureDiagnosis(forScrollioCode scrollioCode: UInt16) -> LogiButtonCaptureDiagnosis {
        guard let cid = LogiCIDDirectory.toCID(scrollioCode) else {
            return .unknown(nativeMouseButton: nil)
        }
        let nativeMouseButton = LogiCIDDirectory.nativeMouseButton(forCID: cid)
        var diagnoses: [LogiButtonCaptureDiagnosis] = []

        for session in sessions.values.sorted(by: Self.prefersDiagnosisSession) where session.isHIDPPCandidate {
            if let control = session.control(forCID: cid) {
                let scrollioOwns = session.debugDivertedCIDs.contains(cid)
                let ownership = LogiConflictDetector.status(
                    reportingFlags: control.reportingFlags,
                    targetCID: control.targetCID,
                    cid: cid,
                    reportingQueried: control.reportingQueried,
                    scrollioOwnsDivert: scrollioOwns
                )
                let key = session.ownershipKey(forCID: cid)
                let delivery = deliveryModes.mode(for: key)
                let usesNativeEvents = !LogiButtonDeliveryPolicy.default.shouldUseHIDPPDelivery(
                    transport: key.transport,
                    cid: cid,
                    phase: .normal
                )
                let diagnosis = LogiButtonCaptureDiagnosis(
                    ownership: ownership,
                    delivery: delivery,
                    ownershipKey: key,
                    nativeMouseButton: nativeMouseButton,
                    usesNativeEvents: usesNativeEvents
                )
                diagnoses.append(diagnosis)
            }
        }
        return diagnoses.first ?? .unknown(nativeMouseButton: nativeMouseButton)
    }

    private static func prefersDiagnosisSession(_ lhs: LogiDeviceSession, _ rhs: LogiDeviceSession) -> Bool {
        return diagnosisSessionRank(lhs) < diagnosisSessionRank(rhs)
    }

    private static func diagnosisSessionRank(_ session: LogiDeviceSession) -> Int {
        return diagnosisSessionRank(
            transport: LogiTransportIdentity(session.connectionMode),
            receiverTargetConnected: session.debugCurrentReceiverTargetIsConnected
        )
    }

    private static func diagnosisSessionRank(
        transport: LogiTransportIdentity,
        receiverTargetConnected: Bool
    ) -> Int {
        switch transport {
        case .receiver:
            return receiverTargetConnected ? 0 : 3
        case .bleDirect:
            return 1
        case .unsupported:
            return 4
        }
    }

    #if DEBUG
    internal static func diagnosisSessionRankForTests(
        transport: LogiTransportIdentity,
        receiverTargetConnected: Bool
    ) -> Int {
        return diagnosisSessionRank(
            transport: transport,
            receiverTargetConnected: receiverTargetConnected
        )
    }
    #endif

    func deliveryMode(forScrollioCode scrollioCode: UInt16) -> LogiButtonDeliveryMode? {
        return deliveryModes.deliveryMode(forScrollioCode: scrollioCode, matching: activeOwnershipKeys)
    }

    func notifyConflictChanged() {
        NotificationCenter.default.post(name: Self.conflictChangedNotification, object: nil)
    }

    private var activeOwnershipKeys: [LogiOwnershipKey] {
        return sessions.values.flatMap { $0.ownershipKeysForKnownControls() }
    }

    func deliveryMode(for key: LogiOwnershipKey) -> LogiButtonDeliveryMode {
        return deliveryModes.mode(for: key)
    }

    @discardableResult
    func recordExternalClear(for key: LogiOwnershipKey, at now: Date = Date()) -> LogiButtonDeliveryMode {
        let previousMode = deliveryModes.mode(for: key)
        let mode = deliveryModes.recordExternalClear(for: key, at: now)
        #if DEBUG
        LogiTrace.log("[Manager] recordExternalClear key=\(key.name) cid=\(String(format: "0x%04X", key.cid)) transport=\(key.transport) previous=\(previousMode.debugLabel) current=\(mode.debugLabel)")
        #endif
        if mode != previousMode {
            LogiDebugPanel.log(
                device: key.name,
                type: .buttonEvent,
                message: "[DeliveryMode] changed cid=\(String(format: "0x%04X", key.cid)) scrollioCode=\(LogiCIDDirectory.toScrollioCode(key.cid)) transport=\(key.transport) previous=\(previousMode.debugLabel) current=\(mode.debugLabel)"
            )
            if mode == .contended {
                showDeliveryContentionToast(for: key)
            }
        }
        if mode != .hidpp {
            notifyConflictChanged()
        }
        return mode
    }

    private func showDeliveryContentionToast(for key: LogiOwnershipKey) {
        let messageKey: String
        if key.transport == .bleDirect,
           LogiCIDDirectory.nativeMouseButton(forCID: key.cid) != nil {
            messageKey = "logi_ble_contention_standard_mouse_alias_toast"
        } else {
            messageKey = "logi_hidpp_contention_toast"
        }
        let message = LogiToastText.buttonToast(
            formatKey: messageKey,
            buttonName: LogiCenter.shared.toastButtonName(forCID: key.cid)
        )
        LogiCenter.shared.externalBridge.showLogiToast(message, severity: .warning)
    }

    // MARK: - Divert Control

    /// 录制模式标志: 录制期间跳过动作执行, 只转发事件给 KeyRecorder
    private(set) var isRecording = false

    /// 录制模式: 临时 divert 所有按键
    func temporarilyDivertAll() {
        isRecording = true
        #if DEBUG
        LogiTrace.log("[Manager] beginRecording sessions=\(sessions.count) candidates=\(sessions.values.filter { $0.isHIDPPCandidate }.count)")
        #endif
        for (_, session) in sessions where session.isHIDPPCandidate {
            session.temporarilyDivertAll()
        }
    }

    /// 录制结束: 恢复到只 divert 有绑定的按键
    func restoreDivertToBindings() {
        isRecording = false
        #if DEBUG
        LogiTrace.log("[Manager] endRecording sessions=\(sessions.count) candidates=\(sessions.values.filter { $0.isHIDPPCandidate }.count)")
        #endif
        for (_, session) in sessions where session.isHIDPPCandidate {
            session.restoreDivertToBindings()
        }
    }

    /// The diagnostics window was closed: every receiver's cursor goes back to a mouse
    /// (LogiDeviceSession.endSlotInspection).
    func endSlotInspection() {
        for session in sessions.values where session.isHIDPPCandidate {
            session.endSlotInspection()
        }
    }

    // MARK: - Logi Action Execution

    /// The mouse a Logitech button was last pressed on (`noteButtonPress`).
    var lastButtonPress: InputEventOrigin?

    /// What `actionTarget` compares of a session.
    struct ActionCandidate {
        let session: ObjectIdentifier
        /// Its buttons are set up.
        let isReady: Bool
        let isBluetooth: Bool
        /// The same at every connection: the order between equals.
        let order: String
        /// Whether a mouse is connected on the slot (always, over Bluetooth).
        let hasMouse: (UInt8) -> Bool
    }

    /// Which mouse a "Logitech Mouse" action runs on. The press of a Logitech button
    /// (`pressed`): that mouse, or none when it is gone. Any other action (a key, a gesture,
    /// the Shortcut Ring, a standard button): the mouse whose button was pressed last, else
    /// one that is ready, one on Bluetooth, any, always the same one of several. `slot` nil:
    /// the one the session is on.
    static func actionTarget(
        pressed: InputEventOrigin?, last: InputEventOrigin?, candidates: [ActionCandidate]
    ) -> (session: ObjectIdentifier, slot: UInt8?)? {
        func isThere(_ mouse: InputEventOrigin) -> Bool {
            return candidates.contains { $0.session == mouse.session && $0.hasMouse(mouse.slot) }
        }
        if let pressed {
            return isThere(pressed) ? (pressed.session, pressed.slot) : nil
        }
        if let last, isThere(last) {
            return (last.session, last.slot)
        }
        let sorted = candidates.sorted { $0.order < $1.order }
        let best = sorted.first { $0.isReady } ?? sorted.first { $0.isBluetooth } ?? sorted.first
        return best.map { ($0.session, nil) }
    }

    /// SmartShift 切换: 读取当前模式, 取反
    func executeSmartShiftToggle() {
        executeLogiAction(named: "logiSmartShiftToggle")
    }

    /// DPI 循环
    func executeDPICycle(direction: Direction) {
        executeLogiAction(named: direction == .up ? "logiDPICycleUp" : "logiDPICycleDown")
    }

    /// Any of the "Logitech Mouse" actions by its identifier, on the mouse `actionTarget`
    /// names (`LogiCenter.executeAction(named:pressedOn:)`).
    func executeLogiAction(named name: String, pressedOn pressed: InputEventOrigin? = nil) {
        let mice = sessions.values.filter { $0.isHIDPPCandidate }
        let target = Self.actionTarget(pressed: pressed, last: lastButtonPress, candidates: mice.map { mouse in
            ActionCandidate(
                session: ObjectIdentifier(mouse), isReady: mouse.debugReprogInitComplete, isBluetooth: mouse.debugIsBLE,
                order: "\(mouse.deviceInfo.name) \(mouse.twinOrderKey)", hasMouse: { mouse.hasMouse(onSlot: $0) }
            )
        })
        guard let target, let session = mice.first(where: { ObjectIdentifier($0) == target.session }) else { return }
        if let slot = target.slot {
            session.executeLogiAction(name, slot: slot)
        } else {
            session.executeLogiAction(name)
        }
    }
}
