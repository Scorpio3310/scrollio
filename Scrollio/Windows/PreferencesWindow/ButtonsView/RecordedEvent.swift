//
//  RecordedEvent.swift
//  Mos
//  按钮绑定数据结构, 包含三部分
//  - EventType: 事件类型枚举 (键盘/鼠标), 供 RecordedEvent 和 ScrollHotkey 共用
//  - ScrollHotkey: 滚动热键绑定, 仅存储类型和按键码
//  - RecordedEvent: 录制后的 CGEvent 事件的完整信息, 包含修饰键和展示组件
//  - ButtonBinding: 用于存储 RecordedEvent - SystemShortcut 的绑定关系
//  Created by Claude on 2025/9/27.
//  Copyright © 2025年 Caldis. All rights reserved.
//

import Cocoa

// MARK: - EventType
/// 事件类型枚举 - 键盘或鼠标
enum EventType: String, Codable {
    case keyboard = "keyboard"
    case mouse = "mouse"
}

// MARK: - ScrollHotkey
/// 滚动热键绑定 - 轻量结构，仅存储类型和按键码
/// 用于 ScrollingView 的 dash/toggle/block 热键配置
struct ScrollHotkey: Codable, Equatable {

    // MARK: - 数据字段
    let type: EventType
    let code: UInt16

    // MARK: - 初始化
    init(type: EventType, code: UInt16) {
        self.type = type
        self.code = code
    }

    init(from event: CGEvent) {
        // 键盘事件 (keyDown/keyUp) 或修饰键事件 (flagsChanged)
        if event.isKeyboardEvent || event.type == .flagsChanged {
            self.type = .keyboard
            self.code = event.keyCode
        } else {
            self.type = .mouse
            self.code = event.mouseCode
        }
    }

    // MARK: - 显示名称
    var displayName: String {
        switch type {
        case .keyboard:
            return KeyCode.name(of: code) ?? "Key \(code)"
        case .mouse:
            if LogiCenter.shared.isLogiCode(code) {
                return (LogiCenter.shared.name(forScrollioCode: code) ?? "")
            }
            return KeyCode.mouseName(of: code) ?? "🖱\(code)"
        }
    }

    // MARK: - 事件匹配
    func matches(_ event: CGEvent, keyCode: UInt16, mouseButton: UInt16, isMouseEvent: Bool) -> Bool {
        switch type {
        case .keyboard:
            // 键盘按键或修饰键
            guard !isMouseEvent else { return false }
            return code == keyCode
        case .mouse:
            // 鼠标按键
            guard isMouseEvent else { return false }
            return code == mouseButton
        }
    }

    /// 是否为修饰键
    var isModifierKey: Bool {
        return type == .keyboard && KeyCode.modifierKeys.contains(code)
    }

    /// 获取修饰键掩码 (仅对键盘修饰键有效)
    var modifierMask: CGEventFlags {
        guard type == .keyboard else { return CGEventFlags(rawValue: 0) }
        return KeyCode.getKeyMask(code)
    }
}

// MARK: - RecordedEvent
/// 录制的事件数据 - 可序列化的事件信息 (完整版，包含修饰键)
struct RecordedEvent: Codable, Equatable {

    // MARK: - 数据字段
    let type: EventType // 事件类型
    let code: UInt16 // 按键代码
    let modifiers: UInt // 修饰键
    let deviceFilter: DeviceFilter?
    /// Where on the mouse a button the Mac knows only by its number is, as the user said in
    /// the Buttons pane ("Which button is this?"); nil: not said. Display only: matching,
    /// execution and `==` ignore it. Stored under "mousePart" only when set, so a trigger
    /// without it is written as before; a value this version does not know reads as nil.
    let mousePart: PlacedMousePart?
    /// How the button is pressed for the binding (`ButtonPressKind`), nil for a Click: part
    /// of the trigger, as the modifier keys are ("Back button · Double Click" is another
    /// trigger than "Back button"). Stored under "pressKind" only when it is not a Click,
    /// and then under a "type" of its own (`StoredType`), so a Click is written as before; a
    /// value this version does not know fails the binding (it is kept as stored and never
    /// run).
    private let storedPressKind: ButtonPressKind?

    enum CodingKeys: String, CodingKey {
        case type, code, modifiers, deviceFilter, mousePart
        case storedPressKind = "pressKind"
    }

    /// The names "type" is stored under: persisted, never rename one. A Click has the names
    /// of `EventType`, as every version wrote it. A Double Click or a Hold has a name of its
    /// own, with "pressKind" beside it. Version 1.1.4 and earlier know Click alone and do not
    /// look at "pressKind": under "mouse" such a binding ran there at a single click, and
    /// became a Click for good at their next save. A type they do not know makes it a binding
    /// they cannot read: kept as stored, never run.
    private enum StoredType: String {
        case keyboard, mouse
        case keyboardPress, mousePress
    }

    /// Click, Double Click or Hold. Only a mouse button has another kind than Click.
    var pressKind: ButtonPressKind {
        return storedPressKind ?? .click
    }

    // MARK: - 计算属性

    /// NSEvent.ModifierFlags 格式的修饰键
    var modifierFlags: NSEvent.ModifierFlags {
        return NSEvent.ModifierFlags(rawValue: modifiers)
    }

    /// 展示用名称组件按当前命名规则动态计算, 不写入持久化配置.
    var displayComponents: [String] {
        let event = InputEvent(
            type: type,
            code: code,
            modifiers: CGEventFlags(rawValue: UInt64(modifiers)),
            phase: .down,
            source: .hidPP,
            device: nil
        )
        return event.displayComponents
    }

    // MARK: - INIT
    init(from event: CGEvent) {
        // 修饰键
        self.modifiers = UInt(event.flags.rawValue)
        // 根据事件类型匹配
        if event.isKeyboardEvent {
            self.type = .keyboard
            self.code = event.keyCode
        } else {
            self.type = .mouse
            self.code = event.mouseCode
        }
        self.deviceFilter = nil
        self.mousePart = nil
        self.storedPressKind = nil
    }

    /// 从 InputEvent 构造
    init(from event: InputEvent, deviceFilter: DeviceFilter? = nil) {
        self.type = event.type
        self.code = event.code
        self.modifiers = UInt(event.modifiers.rawValue)
        self.deviceFilter = deviceFilter
        self.mousePart = nil
        self.storedPressKind = nil
    }

    /// 便捷构造 - 直接指定事件字段
    init(
        type: EventType, code: UInt16, modifiers: UInt, deviceFilter: DeviceFilter?, mousePart: PlacedMousePart? = nil,
        pressKind: ButtonPressKind = .click
    ) {
        self.type = type
        self.code = code
        self.modifiers = modifiers
        self.deviceFilter = deviceFilter
        self.mousePart = mousePart
        self.storedPressKind = pressKind == .click ? nil : pressKind
    }

    /// 兼容旧调用点: displayComponents 已改为动态计算, 这里不再存储传入值.
    init(type: EventType, code: UInt16, modifiers: UInt, displayComponents: [String], deviceFilter: DeviceFilter?) {
        self.type = type
        self.code = code
        self.modifiers = modifiers
        self.deviceFilter = deviceFilter
        self.mousePart = nil
        self.storedPressKind = nil
    }

    /// The fields as the synthesized decoder read them, and `mousePart` only when it is a
    /// value this version knows (anything else, a wrong type included, reads as nil and
    /// does not fail the binding). `type` and `pressKind` are read strictly: a value this
    /// version does not know, or a type that says there is a kind without one, fails the
    /// trigger (and so its binding, which is then kept as stored and never matched);
    /// "click" reads as no kind. A kind beside "mouse" is read too: the builds between 1.1.4
    /// and the version after it wrote it so.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let storedType = StoredType(rawValue: try c.decode(String.self, forKey: .type)) else {
            throw DecodingError.dataCorruptedError(
                forKey: .type, in: c, debugDescription: "A type of trigger this version does not know"
            )
        }
        let saysItHasAKind = storedType == .keyboardPress || storedType == .mousePress
        self.type = storedType == .keyboard || storedType == .keyboardPress ? .keyboard : .mouse
        self.code = try c.decode(UInt16.self, forKey: .code)
        self.modifiers = try c.decode(UInt.self, forKey: .modifiers)
        self.deviceFilter = try c.decodeIfPresent(DeviceFilter.self, forKey: .deviceFilter)
        let stored = (try? c.decodeIfPresent(String.self, forKey: .mousePart)) ?? nil
        self.mousePart = stored.flatMap(PlacedMousePart.init(rawValue:))
        if let kind = try c.decodeIfPresent(String.self, forKey: .storedPressKind) {
            guard let known = ButtonPressKind(rawValue: kind) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .storedPressKind, in: c, debugDescription: "A kind of press this version does not know"
                )
            }
            self.storedPressKind = known == .click ? nil : known
        } else {
            guard !saysItHasAKind else {
                throw DecodingError.dataCorruptedError(
                    forKey: .storedPressKind, in: c, debugDescription: "The kind of press is missing"
                )
            }
            self.storedPressKind = nil
        }
    }

    /// The fields under their names, `deviceFilter`, `mousePart` and `pressKind` only when
    /// set: a Click as the synthesized encoder of the versions before wrote it, a Double
    /// Click or a Hold under a type of its own (`StoredType`).
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        let storedType: StoredType
        switch type {
        case .keyboard: storedType = storedPressKind == nil ? .keyboard : .keyboardPress
        case .mouse: storedType = storedPressKind == nil ? .mouse : .mousePress
        }
        try c.encode(storedType.rawValue, forKey: .type)
        try c.encode(code, forKey: .code)
        try c.encode(modifiers, forKey: .modifiers)
        try c.encodeIfPresent(deviceFilter, forKey: .deviceFilter)
        try c.encodeIfPresent(mousePart, forKey: .mousePart)
        try c.encodeIfPresent(storedPressKind, forKey: .storedPressKind)
    }

    /// The same trigger, said to be `part` of the mouse (nil: not said).
    func placed(at part: PlacedMousePart?) -> RecordedEvent {
        return RecordedEvent(
            type: type, code: code, modifiers: modifiers, deviceFilter: deviceFilter, mousePart: part, pressKind: pressKind
        )
    }

    /// The same trigger pressed as `kind` (Click: as every trigger was before).
    func pressed(as kind: ButtonPressKind) -> RecordedEvent {
        return RecordedEvent(
            type: type, code: code, modifiers: modifiers, deviceFilter: deviceFilter, mousePart: mousePart, pressKind: kind
        )
    }

    func standardMouseAliasTriggerIfAvailable() -> RecordedEvent? {
        return LogiStandardMouseButtonAlias.convertedRecordedEvent(from: self)
    }

    func normalizedForButtonBinding(diagnosis: LogiButtonCaptureDiagnosis) -> RecordedEvent {
        guard diagnosis.usesNativeEvents else { return self }
        return standardMouseAliasTriggerIfAvailable() ?? self
    }

    // MARK: - 匹配方法
    /// 检查是否与给定的 CGEvent 匹配
    func matches(_ event: CGEvent) -> Bool {
        // Guard: 修饰键匹配
        guard event.flags.rawValue == modifiers else { return false }
        // 根据类型匹配
        switch type {
            case .keyboard:
                // Guard: 键盘事件 (这里只匹配 keyDown)
                guard event.type == .keyDown else { return false }
                // 匹配 code
                return code == Int(event.getIntegerValueField(.keyboardEventKeycode))
            case .mouse:
                // Guard: 鼠标事件
                guard event.type != .keyDown && event.type != .keyUp else { return false }
                // 匹配 code
                return code == Int(event.getIntegerValueField(.mouseEventButtonNumber))
        }
    }

    /// 匹配优先级:
    /// - keyboard: 仅接受精确 modifiers 匹配
    /// - mouse: 允许额外 modifiers 存在, 返回绑定自身 modifiers 数量作为优先级
    func matchPriority(for event: InputEvent) -> Int? {
        guard event.type == type else { return nil }
        guard code == event.code else { return nil }
        if let filter = deviceFilter, !filter.matches(event.device) {
            return nil
        }

        let expectedModifiers = modifiers & UInt(KeyCode.modifiersMask)
        let actualModifiers = UInt(event.modifiers.rawValue) & UInt(KeyCode.modifiersMask)

        switch type {
        case .keyboard:
            guard actualModifiers == expectedModifiers else { return nil }
        case .mouse:
            guard actualModifiers & expectedModifiers == expectedModifiers else { return nil }
        }

        return expectedModifiers.nonzeroBitCount
    }

    /// Equatable: the same trigger, wherever it is said to be (`mousePart` is display only),
    /// pressed the same way.
    static func == (lhs: RecordedEvent, rhs: RecordedEvent) -> Bool {
        return lhs.type == rhs.type &&
               lhs.code == rhs.code &&
               lhs.modifiers == rhs.modifiers &&
               lhs.pressKind == rhs.pressKind
    }
}

// MARK: - ButtonBinding
/// 按钮绑定 - 将录制的事件与系统快捷键关联
struct ButtonBinding: Codable, Equatable {

    static let customBindingRelevantModifierMask: UInt64 =
        KeyCode.modifiersMask | CGEventFlags.maskSecondaryFn.rawValue

    /// "打开应用" 动作 sentinel; systemShortcutName 取此值时, openTarget 字段为权威载荷.
    static let openTargetSentinel = "openTarget"

    // MARK: - 持久化字段

    /// 唯一标识符
    let id: UUID

    /// 录制的触发事件
    let triggerEvent: RecordedEvent

    /// 绑定的系统快捷键名称
    /// 自定义快捷键格式: "custom::<keyCode>:<modifierFlags>" 或 "custom::mouse:<buttonCode>:<modifierFlags>"
    /// "打开应用" 动作: "openTarget" (此时 openTarget 字段非 nil)
    let systemShortcutName: String

    /// 是否启用
    var isEnabled: Bool

    /// 创建时间
    let createdAt: Date

    /// "打开应用" 动作的结构化载荷; 仅当 systemShortcutName == openTargetSentinel 时非 nil.
    let openTarget: OpenTargetPayload?

    /// The name and icon the user gave the recorded key combination this binding sends
    /// (`ShortcutLabel`); nil for every other action. Display only: matching and
    /// execution never read it. Stored under "label" only when set, so a binding without
    /// one is written as before, and an older version reads the binding without it.
    let label: ShortcutLabel?

    /// The gestures of the button's own (`ButtonGestures`); nil: it uses the shared ones, or
    /// it does not run Gesture Navigation. Stored under "gestures" only when set, so a
    /// binding without one is written as before, and an older version reads the binding
    /// without it.
    let gestures: ButtonGestures?

    // MARK: - 瞬态缓存字段 (不参与编解码)

    /// 缓存的自定义按键码
    private(set) var cachedCustomCode: UInt16? = nil

    /// 缓存的自定义修饰键标志
    private(set) var cachedCustomModifiers: UInt64? = nil

    /// 缓存的自定义输入类型; 旧格式按 code 推断, 与展示和执行路径保持一致.
    private(set) var cachedCustomType: EventType? = nil

    // MARK: - CodingKeys (仅编码持久化字段)

    enum CodingKeys: String, CodingKey {
        case id, triggerEvent, systemShortcutName, isEnabled, createdAt, openTarget, label, gestures
    }

    // MARK: - 计算属性

    /// 获取系统快捷键对象
    var systemShortcut: SystemShortcut.Shortcut? {
        return SystemShortcut.getShortcut(named: systemShortcutName)
    }

    /// 是否为自定义绑定
    var isCustomBinding: Bool {
        return systemShortcutName.hasPrefix("custom::")
    }

    // MARK: - 初始化

    init(id: UUID = UUID(),
         triggerEvent: RecordedEvent,
         systemShortcutName: String,
         isEnabled: Bool = true,
         createdAt: Date = Date(),
         label: ShortcutLabel? = nil,
         gestures: ButtonGestures? = nil) {
        self.id = id
        self.triggerEvent = triggerEvent
        self.systemShortcutName = systemShortcutName
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.openTarget = nil
        self.label = ShortcutLabel.kept(label, for: systemShortcutName)
        self.gestures = ButtonGestures.kept(gestures, for: systemShortcutName)
    }

    /// "打开应用" 动作专用初始化器, 强制保证 sentinel 与 payload 一致.
    init(id: UUID = UUID(),
         triggerEvent: RecordedEvent,
         openTarget: OpenTargetPayload,
         isEnabled: Bool = true,
         createdAt: Date = Date()) {
        self.id = id
        self.triggerEvent = triggerEvent
        self.systemShortcutName = Self.openTargetSentinel
        self.openTarget = openTarget
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.label = nil
        self.gestures = nil
    }

    func standardMouseAliasBindingIfAvailable() -> ButtonBinding? {
        return LogiStandardMouseButtonAlias.convertedBinding(from: self)
    }

    func replacingTriggerEvent(_ triggerEvent: RecordedEvent) -> ButtonBinding {
        if let payload = openTarget {
            return ButtonBinding(
                id: id,
                triggerEvent: triggerEvent,
                openTarget: payload,
                isEnabled: isEnabled,
                createdAt: createdAt
            )
        }

        return ButtonBinding(
            id: id,
            triggerEvent: triggerEvent,
            systemShortcutName: systemShortcutName,
            isEnabled: isEnabled,
            createdAt: createdAt,
            label: label,
            gestures: gestures
        )
    }

    /// The same binding with `label` for its recorded key combination (nil: none).
    /// A binding with another kind of action stays as it is.
    func labelled(_ label: ShortcutLabel?) -> ButtonBinding {
        guard openTarget == nil else { return self }
        return ButtonBinding(
            id: id,
            triggerEvent: triggerEvent,
            systemShortcutName: systemShortcutName,
            isEnabled: isEnabled,
            createdAt: createdAt,
            label: label,
            gestures: gestures
        )
    }

    /// The same binding with `gestures` of its button's own (nil: it uses the shared ones).
    /// A binding with another action stays as it is.
    func withGestures(_ gestures: ButtonGestures?) -> ButtonBinding {
        guard openTarget == nil else { return self }
        return ButtonBinding(
            id: id, triggerEvent: triggerEvent, systemShortcutName: systemShortcutName, isEnabled: isEnabled,
            createdAt: createdAt, label: label, gestures: gestures
        )
    }

    // MARK: - Decode-time 一致性校验 (UI 与 executor 必须看到同一个真相)
    //
    // 不变量: systemShortcutName == openTargetSentinel ⇔ openTarget != nil
    //
    // 没有这层校验时, 手改 / AI 改写的 JSON 可能写出 mismatch 状态:
    //   - {"systemShortcutName":"copy", "openTarget":{...}}  → UI 显 "打开 Safari", 执行却跑 Copy
    //   - {"systemShortcutName":"openTarget", openTarget 缺}  → UI 显 unbound, 执行 no-op
    // decode 时 throw, 让 Options.decodeButtonBindingsWithUnknowns 把这条 binding 收到
    // preservedUnknownBindings, save 时再 round-trip 回去 (用户改 JSON 改坏了一条不会被静默吞掉).

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.triggerEvent = try c.decode(RecordedEvent.self, forKey: .triggerEvent)
        let name = try c.decode(String.self, forKey: .systemShortcutName)
        self.systemShortcutName = name
        self.isEnabled = try c.decode(Bool.self, forKey: .isEnabled)
        self.createdAt = try c.decode(Date.self, forKey: .createdAt)
        let payload = try c.decodeIfPresent(OpenTargetPayload.self, forKey: .openTarget)
        self.openTarget = payload
        // A label that cannot be read, or one on an action that takes none, is no label:
        // it never fails the binding.
        let label = (try? c.decodeIfPresent(ShortcutLabel.self, forKey: .label)) ?? nil
        self.label = ShortcutLabel.kept(label, for: name)
        let gestures = (try? c.decodeIfPresent(ButtonGestures.self, forKey: .gestures)) ?? nil
        self.gestures = ButtonGestures.kept(gestures, for: name)

        // 强制一致性: sentinel 与 payload 同时存在或同时不存在.
        let nameIsSentinel = (name == Self.openTargetSentinel)
        let payloadIsPresent = (payload != nil)
        if nameIsSentinel != payloadIsPresent {
            throw DecodingError.dataCorruptedError(
                forKey: .openTarget,
                in: c,
                debugDescription: "Inconsistent OpenTarget binding: systemShortcutName=\"\(name)\" but openTarget \(payloadIsPresent ? "present" : "missing")"
            )
        }
    }

    // MARK: - 自定义缓存

    /// 解析 custom:: 格式并填充缓存字段
    mutating func prepareCustomCache() {
        guard let payload = Self.normalizedCustomBindingDescriptor(from: systemShortcutName) else {
            cachedCustomCode = nil
            cachedCustomModifiers = nil
            cachedCustomType = nil
            return
        }
        cachedCustomCode = payload.code
        cachedCustomModifiers = payload.modifiers
        cachedCustomType = payload.type
    }

    static func normalizedCustomBindingName(code: UInt16, modifiers: UInt64) -> String {
        let payload = normalizeCustomBindingPayload(type: .keyboard, code: code, modifiers: modifiers)
        return "custom::\(payload.code):\(payload.modifiers)"
    }

    static func normalizedCustomBindingName(type: EventType, code: UInt16, modifiers: UInt64) -> String {
        let payload = normalizeCustomBindingPayload(type: type, code: code, modifiers: modifiers)
        switch payload.type {
        case .keyboard:
            return "custom::\(payload.code):\(payload.modifiers)"
        case .mouse:
            return "custom::mouse:\(payload.code):\(payload.modifiers)"
        }
    }

    static func normalizedCustomBindingName(from event: InputEvent) -> String {
        return normalizedCustomBindingName(
            type: event.type,
            code: event.code,
            modifiers: UInt64(event.modifiers.rawValue)
        )
    }

    static func normalizedCustomBindingDescriptor(from customBindingName: String) -> (type: EventType, code: UInt16, modifiers: UInt64)? {
        guard let payload = customBindingPayload(from: customBindingName) else { return nil }
        let inferredType = payload.explicitType ?? legacyCustomBindingType(forCode: payload.code)
        return (inferredType, payload.code, payload.modifiers)
    }

    private static func customBindingPayload(from customBindingName: String) -> (explicitType: EventType?, code: UInt16, modifiers: UInt64)? {
        guard customBindingName.hasPrefix("custom::") else { return nil }
        let payload = String(customBindingName.dropFirst("custom::".count))
        let parts = payload.split(separator: ":")

        if parts.count == 2,
           let code = UInt16(parts[0]),
           let modifiers = UInt64(parts[1]) {
            let normalized = normalizeCustomBindingPayload(type: .keyboard, code: code, modifiers: modifiers)
            return (nil, normalized.code, normalized.modifiers)
        }

        guard parts.count == 3,
              let type = EventType(rawValue: String(parts[0])),
              let code = UInt16(parts[1]),
              let modifiers = UInt64(parts[2]) else {
            return nil
        }
        let normalized = normalizeCustomBindingPayload(type: type, code: code, modifiers: modifiers)
        return (normalized.type, normalized.code, normalized.modifiers)
    }

    static func normalizeCustomBindingPayload(code: UInt16, modifiers: UInt64) -> (code: UInt16, modifiers: UInt64) {
        let payload = normalizeCustomBindingPayload(type: .keyboard, code: code, modifiers: modifiers)
        return (payload.code, payload.modifiers)
    }

    static func normalizeCustomBindingPayload(type: EventType, code: UInt16, modifiers: UInt64) -> (type: EventType, code: UInt16, modifiers: UInt64) {
        var normalizedModifiers = modifiers & customBindingRelevantModifierMask
        if type == .keyboard && KeyCode.modifierKeys.contains(code) {
            normalizedModifiers &= ~KeyCode.getKeyMask(code).rawValue
        }
        return (type, code, normalizedModifiers)
    }

    private static func legacyCustomBindingType(forCode code: UInt16) -> EventType {
        return code >= 0x100 ? .mouse : .keyboard
    }

    // MARK: - Equatable (仅比较持久化字段, 忽略瞬态缓存)

    static func == (lhs: ButtonBinding, rhs: ButtonBinding) -> Bool {
        return lhs.id == rhs.id &&
               lhs.triggerEvent == rhs.triggerEvent &&
               lhs.systemShortcutName == rhs.systemShortcutName &&
               lhs.isEnabled == rhs.isEnabled &&
               lhs.createdAt == rhs.createdAt &&
               lhs.openTarget == rhs.openTarget &&
               lhs.label == rhs.label &&
               lhs.gestures == rhs.gestures
    }
}

enum ButtonBindingReplacement {
    static func replacing(_ replacement: ButtonBinding, in bindings: [ButtonBinding]) -> [ButtonBinding] {
        guard bindings.contains(where: { $0.id == replacement.id }) else {
            return bindings
        }

        let mergedReplacement = replacement.mergingActionFromDuplicateIfNeeded(in: bindings)
        var result = bindings.filter { binding in
            binding.id == replacement.id || binding.triggerEvent != replacement.triggerEvent
        }
        guard let index = result.firstIndex(where: { $0.id == replacement.id }) else {
            return bindings
        }
        result[index] = mergedReplacement
        return result
    }
}

private extension ButtonBinding {
    var hasPersistentAction: Bool {
        return openTarget != nil || !systemShortcutName.isEmpty
    }

    func mergingActionFromDuplicateIfNeeded(in bindings: [ButtonBinding]) -> ButtonBinding {
        guard !hasPersistentAction else { return self }
        guard let donor = bindings.first(where: { binding in
            binding.id != id &&
            binding.triggerEvent == triggerEvent &&
            binding.hasPersistentAction
        }) else {
            return self
        }
        return replacingAction(from: donor)
    }

    func replacingAction(from donor: ButtonBinding) -> ButtonBinding {
        if let payload = donor.openTarget {
            return ButtonBinding(
                id: id,
                triggerEvent: triggerEvent,
                openTarget: payload,
                isEnabled: donor.isEnabled,
                createdAt: createdAt
            )
        }

        return ButtonBinding(
            id: id,
            triggerEvent: triggerEvent,
            systemShortcutName: donor.systemShortcutName,
            isEnabled: donor.isEnabled,
            createdAt: createdAt,
            label: donor.label,
            gestures: donor.gestures
        )
    }
}

// MARK: - ScrollHotkey + InputEvent
extension ScrollHotkey {
    /// 从 InputEvent 构造
    init(from event: InputEvent) {
        self.type = event.type
        self.code = event.code
    }
}
