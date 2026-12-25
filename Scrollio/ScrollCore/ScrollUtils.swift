//
//  ScrollUtils.swift
//  Mos
//  滚动事件截取与判断核心工具方法
//  Created by Caldis on 2018/2/19.
//  Copyright © 2018年 Caldis. All rights reserved.
//

import Cocoa

class ScrollUtils {
    
    // 单例
    static let shared = ScrollUtils()
    init() {}
    private let syntheticSmoothEventMarker: Int64 = 0x4D4F53534D4F4F54
    
    func markSyntheticSmoothEvent(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: syntheticSmoothEventMarker)
    }

    func isSyntheticSmoothEvent(_ event: CGEvent) -> Bool {
        return event.getIntegerValueField(.eventSourceUserData) == syntheticSmoothEventMarker
    }
    
    // 从 CGEvent 中携带的 PID 获取应用信息
    private var lastEventTargetPID: pid_t = 1  // 事件的目标进程 PID (先前)
    private var currEventTargetPID: pid_t = 1  // 事件的目标进程 PID (当前)
    private var cachedRunningApplication: NSRunningApplication?
    /// The app of a process, as macOS knows it (nil: none, or not yet). A test puts its own here.
    var runningApplicationOfProcess: (pid_t) -> NSRunningApplication? = { NSRunningApplication(processIdentifier: $0) }
    /// When the app of the current target was looked up last (`ScrollPoster.monotonicNow`).
    private var lastRunningApplicationLookup: CFTimeInterval = -.infinity
    /// A process macOS knew no app for is looked up again after this long, while it is scrolled.
    static let runningApplicationRetry: CFTimeInterval = 1
    /// `now` is read only when an app is looked up, and while none was found.
    func getRunningApplication(from event: CGEvent, now: @autoclosure () -> CFTimeInterval = ScrollPoster.monotonicNow()) -> NSRunningApplication? {
        // Guard
        let pid = pid_t(event.getIntegerValueField(.eventTargetUnixProcessID))
        if pid == pid_t(1) { return nil }
        // 保存上次 PID
        lastEventTargetPID = currEventTargetPID
        // 更新当前 PID
        currEventTargetPID = pid
        // 使用 PID 获取 BID
        // 如果目标 PID 变化, 则重新获取一次窗口 BID
        // (And while none was found: an app that was still launching at its first wheel event
        // went without its own settings until another app was scrolled.)
        if lastEventTargetPID != currEventTargetPID
            || (cachedRunningApplication == nil && now() - lastRunningApplicationLookup >= Self.runningApplicationRetry) {
            lastRunningApplicationLookup = now()
            cachedRunningApplication = runningApplicationOfProcess(pid)
        }
        return cachedRunningApplication
    }
    
    // MARK: - Apps that get no gestures

    /// Whether a wheel event goes to an app where a wheel has to stay a wheel
    /// (`wheelOnlyBundleIdentifiers`): "Trackpad-style scrolling" sends it no gestures. Main
    /// thread, inside the scroll tap's callback; no disk.
    func isLeftAWheel(_ event: CGEvent) -> Bool {
        guard let identifier = getRunningApplication(from: event)?.bundleIdentifier else { return false }
        return Self.wheelOnlyBundleIdentifiers.contains(identifier)
    }

    /// Apps where a wheel has to stay a wheel: they tell a mouse from a trackpad by the
    /// phase on a scroll event and do something else with a trackpad's scroll, or do not
    /// follow phased events that do not come from a trackpad. Known from the trackers of
    /// other mouse tools (Mac Mouse Fix, LinearMouse, Mos), where people report it for a
    /// wheel that is sent with phases; none of it was seen with Scrollio on a screen.
    ///
    /// - Maps `com.apple.Maps`: the wheel pans the map instead of zooming (Mac Mouse Fix
    ///   #436, #610).
    /// - Find My `com.apple.findmy`: the same (LinearMouse #1503, on macOS 27.2).
    /// - Calendar `com.apple.iCal`: the month view does not scroll by phased scroll events
    ///   alone, or stutters and runs backwards (LinearMouse #1217, #1290).
    /// - iPhone Mirroring `com.apple.ScreenContinuity`: phased events that do not come from
    ///   a trackpad are not followed (Mos #1045, Mac Mouse Fix #1015).
    /// - Blender `org.blenderfoundation.blender`: the wheel orbits the view instead of
    ///   zooming (Mac Mouse Fix #523).
    /// - The Godot editor `org.godotengine.godot`: the wheel pans instead of zooming (it
    ///   reads the phase to tell the devices apart).
    ///
    /// Where each id comes from: the four Apple apps from their own `Info.plist` on macOS
    /// 27.2 (`/System/Applications/…`); Blender from its source, blender/blender
    /// `release/darwin/Blender.app/Contents/Info.plist`; Godot from godotengine/godot
    /// `misc/dist/macos_tools.app/Contents/Info.plist` (the editor: a game made with Godot
    /// has an id of its own). Autodesk Fusion and Rhino are reported the same way (Mac
    /// Mouse Fix #868, LinearMouse #1502), but their ids could not be confirmed from a
    /// source that can be named, so they are not listed: such an app gets gestures until
    /// its user gives it its own settings in the Apps pane with the switch off.
    static let wheelOnlyBundleIdentifiers: Set<String> = [
        "com.apple.Maps", "com.apple.findmy", "com.apple.iCal", "com.apple.ScreenContinuity",
        "org.blenderfoundation.blender", "org.godotengine.godot",
    ]

    /// Whether an app's bundle may be looked into: only inside /Applications, /System (with
    /// /System/Applications) and the user's own Applications folder. None of them is a
    /// folder macOS guards with a privacy prompt (Documents, Desktop, Downloads, iCloud
    /// Drive, removable and network volumes are). /System/Volumes is left out: the data
    /// volume, and so every user's folders, can be reached through it. Pure: the path as it
    /// is given, no disk.
    static func mayLookIntoBundle(atPath path: String, homeDirectory: String = ScrollUtils.homeDirectory) -> Bool {
        guard path.hasPrefix("/"), !path.contains("/../"), !path.hasSuffix("/..") else { return false }
        if path.hasPrefix("/System/") {
            return !path.hasPrefix("/System/Volumes/")
        }
        return path.hasPrefix("/Applications/") || path.hasPrefix(homeDirectory + "/Applications/")
    }
    private static let homeDirectory = NSHomeDirectory()

    // 判断目标是否为 Chrome
    func isEventTargetingChrome(_ event: CGEvent?) -> Bool {
        guard let validEvent = event else {
            return false
        }
        guard let targetRunningApplication = getRunningApplication(from: validEvent) else {
            return false
        }
        if let targetBundleIdentifier = targetRunningApplication.bundleIdentifier, targetBundleIdentifier == "com.google.Chrome" {
            return true
        }
        return false
    }
    
    // 判断 LaunchPad 是否激活
    static let dockExecutablePath = "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock"
    func getLaunchpadActivity(withRunningApplication runningApplication: NSRunningApplication?) -> Bool {
        guard let validRunningApplication = runningApplication else {
            return false
        }
        // macOS 26+ LaunchPad 已无分页功能, 平滑滚动是预期行为, 无需特殊处理
        if #available(macOS 26.0, *) {
            return false
        }
        return Self.isLaunchpadHost(executablePath: validRunningApplication.executableURL?.path)
    }
    /// Before macOS 26, Launchpad lives in the Dock process: a scroll aimed at the Dock is
    /// treated as a scroll in Launchpad.
    /// (The window-list scan that macOS 10.14 and earlier needed is gone with the 14.0 target.)
    // FIXME: 当 Dock 的目录设置为 "叠放" 时, 应用对 Dock 的目录预览无法平滑, 且发送平滑后的滚动事件无法被识别, 需要找别的方式
    static func isLaunchpadHost(executablePath: String?) -> Bool {
        return executablePath == dockExecutablePath
    }

    // 从 Applications 中取回符合传入的 key 的 Application 对象
    // Key 在 applications 初始化时指定于 Application 中
    /// By the bundle's path, the program's, else the identifier (`ApplicationIdentity`).
    func getTargetApplication(from runningApplication: NSRunningApplication?) -> Application? {
        guard let runningApplication else { return nil }
        return Options.shared.application.applications.entry(
            bundlePath: runningApplication.bundleURL?.path,
            executablePath: runningApplication.executableURL?.path,
            bundleID: runningApplication.bundleIdentifier
        )
    }

    // MARK: - 远程桌面事件检测
    // 远程桌面事件检测缓存
    private var lastSourcePID: pid_t = 0
    private var lastSourceIsRemoteControl: Bool = false

    /// 检测事件来源是否为远程桌面应用
    func isFromRemoteApplication(_ event: CGEvent) -> Bool {
        let sourcePID = pid_t(event.getIntegerValueField(.eventSourceUnixProcessID))
        if sourcePID == 0 { return false }

        if sourcePID != lastSourcePID {
            lastSourcePID = sourcePID
            lastSourceIsRemoteControl = false

            if let app = NSRunningApplication(processIdentifier: sourcePID) {
                // 检查可执行文件路径（系统守护进程）
                if let path = app.executableURL?.path {
                    for keyword in REMOTE_CONTROL_APPLICATION.executableKeywords {
                        if path.contains(keyword) {
                            lastSourceIsRemoteControl = true
                            break
                        }
                    }
                }
                // 检查 Bundle Identifier（第三方应用）
                if !lastSourceIsRemoteControl, let bundleId = app.bundleIdentifier {
                    lastSourceIsRemoteControl = REMOTE_CONTROL_APPLICATION.bundleIdentifiers.contains(bundleId)
                }
            }
        }
        return lastSourceIsRemoteControl
    }

#if DEBUG
    /// Tests: events from this source process count as a remote desktop's (until another
    /// source is seen, or `nil` forgets it).
    func treatAsRemoteForTests(sourcePID: pid_t?) {
        lastSourcePID = sourcePID ?? 0
        lastSourceIsRemoteControl = sourcePID != nil
    }
#endif

    /// 检测事件是否来自已被平滑的远程源
    /// 返回 true 表示应跳过平滑处理
    func isRemoteSmoothedEvent(_ event: CGEvent) -> Bool {
        if !isFromRemoteApplication(event) { return false }
        // 检查 isContinuous 字段判断是否为连续的
        let isContinuous = event.getDoubleValueField(.scrollWheelEventIsContinuous)
        return isContinuous == 1.0  // 1.0 表示主控端已平滑
    }

    // MARK: - 滚动参数: 热键
    /// Whether one of the five hold keys that count in this app is `key`.
    func optionsHaveHoldKey(_ key: ScrollHotkey, application: Application?) -> Bool {
        if let targetApplication = application, !targetApplication.inherit {
            return targetApplication.scroll.hasHoldKey(key)
        }
        return Options.shared.scroll.hasHoldKey(key)
    }
    // 返回 ScrollHotkey? 供 ScrollCore 使用
    func optionsDashKey(application: Application?) -> ScrollHotkey? {
        if let targetApplication = application {
            return targetApplication.inherit ? Options.shared.scroll.dash : targetApplication.scroll.dash
        } else {
            return Options.shared.scroll.dash
        }
    }
    func optionsSlowKey(application: Application?) -> ScrollHotkey? {
        if let targetApplication = application {
            return targetApplication.inherit ? Options.shared.scroll.slow : targetApplication.scroll.slow
        } else {
            return Options.shared.scroll.slow
        }
    }
    func optionsToggleKey(application: Application?) -> ScrollHotkey? {
        if let targetApplication = application {
            return targetApplication.inherit ? Options.shared.scroll.toggle : targetApplication.scroll.toggle
        } else {
            return Options.shared.scroll.toggle
        }
    }
    func optionsZoomKey(application: Application?) -> ScrollHotkey? {
        if let targetApplication = application {
            return targetApplication.inherit ? Options.shared.scroll.zoom : targetApplication.scroll.zoom
        } else {
            return Options.shared.scroll.zoom
        }
    }
    func optionsBlockKey(application: Application?) -> ScrollHotkey? {
        if let targetApplication = application {
            return targetApplication.inherit ? Options.shared.scroll.block : targetApplication.scroll.block
        } else {
            return Options.shared.scroll.block
        }
    }
}

extension OPTIONS_SCROLL_DEFAULT {
    /// Whether one of the five keys of "While you hold a key" is `key`.
    func hasHoldKey(_ key: ScrollHotkey) -> Bool {
        return dash == key || slow == key || toggle == key || zoom == key || block == key
    }
}
