//
//  Constants.swift
//  Mos
//  常量
//  Created by Caldis on 2019/3/4.
//  Copyright © 2019 Caldis. All rights reserved.
//

import Cocoa

// 动画
struct ANIMATION {
    static let duration = 0.3
}

// 窗口
struct WINDOW_IDENTIFIER {
    static let introductionWindowController = "introductionWindowController"
    static let monitorWindowController = "monitorWindowController"
    static let preferencesWindowController = "preferencesWindowController"
}

// 视图
struct PANEL_IDENTIFIER {
    static let general = "general"
    static let scrolling = "scrolling"
    static let buttons = "buttons"
    static let application = "application"
    static let list = [general, scrolling, buttons, application]
}

// 合成事件标记 (用于 eventSourceUserData 字段, 区分 Mos 合成事件与物理事件)
enum ScrollioEventMarker {
    /// ShortcutExecutor.executeCustom 发出的合成键盘/修饰键事件
    static let syntheticCustom: Int64 = 0x4D6F73  // ASCII "Mos": the original app's value, kept as it is
}

// 事件处理应用
struct SPECIAL_EVENT_SOURCE_APPLICATION {
    static let logitechOptions = "com.logitech.manager.daemon"
}

// 远程桌面应用标识列表（用于检测 VNC 等远程滚动事件）
struct REMOTE_CONTROL_APPLICATION {
    // 可执行文件路径关键字（用于系统守护进程）
    static let executableKeywords = [
        "screensharingd",          // macOS 屏幕共享守护进程
        "ScreensharingAgent",     // macOS 屏幕共享用户会话代理
        "ARDAgent",                // Apple Remote Desktop
    ]
    // Bundle Identifier（用于第三方应用）
    static let bundleIdentifiers = [
        "com.teamviewer.TeamViewer",
        "com.teamviewer.TeamViewerHost",
        "com.anydesk.anydesk",
        "com.parsec.www",
        "com.rustdesk.RustDesk",
        "com.microsoft.rdc.macos",  // Microsoft Remote Desktop
        "com.realvnc.vncviewer",
        "com.tigervnc.vncviewer",
        "com.netease.uuremote",  // UU 远程桌面
    ]
}

/// 默认设置项
// 常规
class OPTIONS_GENERAL_DEFAULT {
    // 自启
    var autoLaunch = false {
        willSet {Utils.launchAtStartup(on: newValue)}
        didSet {Options.shared.markChanged(.general)}
    }
    // 隐藏
    var hideStatusItem = false {
        willSet {newValue ? StatusItemManager.hideStatusItem() : StatusItemManager.showStatusItem()}
        didSet {Options.shared.markChanged(.general)}
    }
}

// 按键
class OPTIONS_BUTTONS_DEFAULT: Codable {
    var binding:[ButtonBinding] = [] {
        // 容器被全局/per-app 复用, 由 Options 按引用身份路由归属组
        didSet { Options.shared.markChanged(buttonsContainer: self) }
    }

    init() {}

    /// A container that holds `binding` from the start (no change is reported): an app's
    /// own buttons (`Application.setOwnButtonBindings`).
    init(binding: [ButtonBinding]) {
        self.binding = binding
    }
}

// 滚动
// 容器被全局配置与 per-app (Application.scroll) 复用, didSet 经 Options 按引用身份路由归属组
class OPTIONS_SCROLL_DEFAULT: Codable {
    var smooth = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var reverse = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var reverseVertical = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var reverseHorizontal = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var dash: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.optionL) {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    /// "Scroll slower": a fifth of the distance while held. No key until the user records
    /// one (⌥, ⇧ and ⌘ are the other three; ⌃ with the wheel is macOS's own screen zoom).
    /// Stored only when set, so options without it read and write as they always did.
    var slow: ScrollHotkey? = nil {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var toggle: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.shiftL) {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    /// "Zoom": the wheel pinches while held. No key until the user records one (⌥ is "Scroll
    /// faster"). Stored only when set, as `slow`.
    var zoom: ScrollHotkey? = nil {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var block: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.commandL) {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var step = 33.6 {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var speed = 6.50 {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    // The "Smooth" feel (ScrollFeel.default)
    var duration = 3.69 {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var durationTransition: Double {
        OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)
    }
    var deadZone = OPTIONS_SCROLL_DEFAULT.defaultDeadZone {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var smoothSimTrackpad = false {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var smoothVertical = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var smoothHorizontal = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    /// An app's own thumb wheel speeds, reverses and follow switch (`ApplicationThumbWheel.swift`),
    /// stored inside the app's "scroll" as "thumbWheel" once it has them; nil: the general
    /// ones. Always nil in the global container: the general values are
    /// `Options.thumbWheel`, stored under a key of their own. Not part of `==`, which says
    /// whether the scroll values were edited (`adoptScrollOptionsIfUnedited`).
    var thumbWheel: ApplicationThumbWheelScrolling? = nil {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }

    init() {}

    /// Options with the main direction flag `reverse` from the start (no change is
    /// reported): those of a new installation (`installationDefaults`). With `speed`: the
    /// values of a new entry as an older release stored them
    /// (`Application.newEntrySpeeds`).
    init(reverse: Bool, speed: Double? = nil) {
        self.reverse = reverse
        if let speed {
            self.speed = speed
        }
    }

    /// The scroll options a new installation starts with on this Mac: the defaults, the
    /// wheel in the classic direction for this Mac (`reverse` as macOS's Natural scrolling,
    /// the axes' flags at their defaults, as the switch leaves them when turned off). What
    /// "Reset to Defaults" gives back and what it compares with.
    static func installationDefaults() -> OPTIONS_SCROLL_DEFAULT {
        return OPTIONS_SCROLL_DEFAULT(reverse: Options.naturalScrollingIsOn())
    }
    // 工具
    static func generateDurationTransition(with duration: Double) -> Double {
        // 上界, 此处需要与界面的 Slider 上界保持同步, 并添加 0.2 的偏移令结果不为 0
        let upperLimit = 5.0 + 0.2
        // 生成数据 (https://www.wolframalpha.com/input/?i=1+-+(sqrt+x%2F5)+%3D+y)
        let val = 1-(duration/upperLimit).squareRoot()
        // 三位小数
        let transition = Double(round(1000 * val)/1000)
        // A stored Duration the slider cannot give (5.2 or more, negative, not a number) made
        // this 0 or less, or NaN: nothing moved and the display link never stopped. It glides
        // like the slider's longest Duration instead; the stored value stays as it is.
        guard transition.isFinite, transition >= minimumDurationTransition else {
            return minimumDurationTransition
        }
        return transition
    }
    /// The factor of the glide time slider's longest Duration (5.0): the least any Duration
    /// gets. Every Duration on the slider (1.0...5.0) gets its own factor unchanged.
    static let minimumDurationTransition = 0.019

    /// The dead zone of new settings.
    static let defaultDeadZone = 1.0
    /// The dead zone ScrollPoster works with for a stored one. A dead zone that is not
    /// positive (or not a number) kept the display link running forever: the distance left
    /// never got below it. The default is used instead; the stored value stays as it is.
    static func usableDeadZone(_ stored: Double) -> Double {
        guard stored.isFinite, stored > 0 else { return defaultDeadZone }
        return stored
    }
}
extension OPTIONS_SCROLL_DEFAULT: Equatable {
    static func == (l: OPTIONS_SCROLL_DEFAULT, r: OPTIONS_SCROLL_DEFAULT) -> Bool {
        return (
            l.smooth == r.smooth &&
            l.reverse == r.reverse &&
            l.reverseVertical == r.reverseVertical &&
            l.reverseHorizontal == r.reverseHorizontal &&
            l.dash == r.dash &&
            l.slow == r.slow &&
            l.toggle == r.toggle &&
            l.zoom == r.zoom &&
            l.block == r.block &&
            l.step == r.step &&
            l.speed == r.speed &&
            l.duration == r.duration &&
            l.deadZone == r.deadZone &&
            l.smoothSimTrackpad == r.smoothSimTrackpad &&
            l.smoothVertical == r.smoothVertical &&
            l.smoothHorizontal == r.smoothHorizontal
        )
    }
}

// Legacy: the Duration lock of "Trackpad-style events".
// Older builds forced Duration to 4.75 while "Trackpad-style events" was on without momentum and
// kept the Duration from before in `durationBeforeSimTrackpadLock`. The lock is gone. Only per-app
// scroll options ever stored that key (inside the applications JSON); the global ones kept it in
// memory. Decoding ignores the key, `Application.init(from:)` reads it once through
// `LegacySimTrackpadLock`, and nothing writes it again.
extension OPTIONS_SCROLL_DEFAULT {
    /// The remembered Duration of the old lock, as stored per-app scroll options carry it.
    struct LegacySimTrackpadLock: Decodable {
        /// The Duration the lock forced.
        static let lockedDuration = 4.75
        var durationBeforeSimTrackpadLock: Double?
    }

    /// Gives back the Duration from before the old lock, when trackpad-style events are on and
    /// Duration still is the locked 4.75. Anything else stays as stored.
    func restoreDuration(from legacy: LegacySimTrackpadLock) {
        guard let remembered = legacy.durationBeforeSimTrackpadLock,
              smoothSimTrackpad,
              duration == LegacySimTrackpadLock.lockedDuration else { return }
        duration = remembered
    }
}

// 例外应用
class OPTIONS_APPLICATION_DEFAULT {
    var allowlist = false {
        didSet {Options.shared.markChanged(.application)}
    }
    var applications = EnhanceArray<Application>(
        matchKey: "path",
        forObserver: {() in Options.shared.markChanged(.application)}
    )
}

// MARK: - Notification Names
extension Notification.Name {
    /// 辅助功能权限在运行时被撤销
    static let scrollioAccessibilityPermissionLost = Notification.Name("scrollioAccessibilityPermissionLost")
}
