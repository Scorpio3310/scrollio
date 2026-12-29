//
//  KeyPopover.swift
//  Mos
//  录制按键时显示的 Popover UI 组件
//  Created by Claude on 2025/9/13.
//  Copyright © 2025年 Caldis. All rights reserved.
//

import Cocoa

/// The recorder's popover. From the moment it opens it says what to press (the waiting
/// hint), shows the key slot that fills in with what is held and then recorded, and under
/// it a small line: "Press Esc to cancel", replaced by why a press was refused, and gone
/// (its room kept) once a press is recorded: nothing is left to cancel then. It grows to fit
/// its texts, and VoiceOver hears the waiting hint when it opens.
///
/// Where nothing can be recorded at all (no Accessibility access) the same popover opens
/// to say so, with two lines and no key slot (`showNotice`).
///
/// For the "Keyboard Shortcut…" action (`forShortcut`) it shows the fields of a recorded
/// combination instead (`ShortcutLabelEditorView`): the keys, a name, the icons and "Done",
/// all in one popover of one size. The keys are recorded in their field while the rest is
/// dimmed, and what the recorder has to say stands over the icons; once they are there (or
/// when the row already holds some: `showDetails`) the name and the icon can be set, and a
/// press on the keys records others. Whoever uses the popover hears when it closes
/// (`onClose`) and reads `editedLabel`. While "Your Picture…" has its open panel up, a sheet
/// on the window under it, the popover does not close.
///
/// `InlineKeyPopover` is the same recording without a popover, in fields that stand in the
/// window (a place of the Shortcut Ring in Settings).
class KeyPopover: NSObject, NSPopoverDelegate {
    private enum RecordingHint {
        case escape
        case duplicate
        /// Refused for another reason, as the recorder's delegate says it.
        case refused(String)
        /// Recorded, and what taking it changes, as the recorder's delegate says it.
        case note(String)

        var localizedText: String {
            switch self {
            case .escape:
                return NSLocalizedString("Press ESC to cancel recording", comment: "ESC hint in key recording popover")
            case .duplicate:
                return NSLocalizedString("button-recording-duplicate-hint", comment: "Duplicate key hint in key recording popover")
            case .refused(let reason), .note(let reason):
                return reason
            }
        }
    }

    // MARK: - Properties
    private var popover: NSPopover?
    var keyPreview: KeyPreview!
    private var waitingLabel: NSTextField?
    private var hintLabel: NSTextField?
    private var contentView: NSView?
    /// Says `text` to VoiceOver. Tests replace it.
    var announce: (String) -> Void = KeyPopover.postAnnouncement

    // MARK: - The fields of a recorded combination
    /// The popover is for "Keyboard Shortcut…": it shows the keys, the name and the icons.
    let isForShortcut: Bool
    /// Those fields; nil in every other popover.
    var labelEditor: ShortcutLabelEditorView? { return fields }
    private var fields: ShortcutLabelEditorView?
    /// The keys are there and nothing is being recorded: the name and the icon can be set.
    fileprivate(set) var isShowingDetails = false
    /// The popover says why nothing can be recorded (`showNotice`), not a recording.
    fileprivate(set) var isShowingNotice = false
    private var recordingConstraints: [NSLayoutConstraint] = []
    private var noticeConstraints: [NSLayoutConstraint] = []
    /// What the popover's behaviour was before the open panel; nil: none is up.
    private var behaviorBeforePanel: NSPopover.Behavior?
    /// The keys were pressed: others are to be recorded.
    var onRecordAgain: (() -> Void)?
    /// The popover closed, in whatever way ("Done", a click elsewhere, Esc, `hide`). Told
    /// once, then forgotten: set it again for a popover that is used again.
    var onClose: (() -> Void)?
    /// The recording must end though nothing closed, and the recorder ends it: the red field
    /// was pressed, or nobody can see the recording any more (it swallows every key of the
    /// whole Mac; a real popover closes then).
    var onEndRecording: (() -> Void)?
    /// The recording shows in fields of the window: they stay when it ends.
    var staysInTheWindow: Bool { return false }

    init(forShortcut: Bool = false) {
        isForShortcut = forShortcut
        super.init()
    }

    /// The name and icon as the fields hold them now; nil: neither, or no fields.
    var editedLabel: ShortcutLabel? {
        return labelEditor?.label
    }

    /// The popover is on screen. (A stand-in of the tests says so without a window.)
    var isOpen: Bool {
        return popover?.isShown ?? false
    }

    // MARK: - Constants
    /// The widest a text gets before it wraps.
    static let maxTextWidth: CGFloat = 260
    private static let minWidth: CGFloat = 165
    private static let insets = NSEdgeInsets(top: 12, left: 16, bottom: 10, right: 16)
    /// The small line under the keys: the small system font (11 pt), as every hint of the
    /// panes. At 10 pt in the secondary colour it was too faint to read.
    private static let hintFontSize: CGFloat = NSFont.smallSystemFontSize

    /// One spoken sentence from the popover's lines: line breaks become spaces, and a line
    /// without its own end mark ends with a full stop before the next.
    static func spokenText(_ lines: [String]) -> String {
        let sentences = lines
            .map { $0.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return LocalizedText.joined(sentences.enumerated().map { index, sentence in
            let isLast = index == sentences.count - 1
            return isLast || ".!?…。！？".contains(sentence.last!) ? sentence : sentence + LocalizedText.fullStop
        })
    }

    // MARK: - Visibility
    /// 显示录制 popover, asking for `waitingHint`. A popover that is open with the
    /// details (their keys were pressed) goes back to asking for keys where it is, without
    /// closing.
    func show(at sourceView: NSView, waitingHint: String) {
        if isOpen, contentView != nil, !isShowingNotice {
            turnToRecording(waitingHint: waitingHint)
        } else {
            hide() // 确保之前的 popover 被关闭
            setupPopover(waitingHint: waitingHint)
            popover?.show(relativeTo: sourceView.bounds, of: sourceView, preferredEdge: .maxY)
        }
        announce(Self.spokenText([waitingHint, RecordingHint.escape.localizedText]))
    }

    /// Opens the popover to say why nothing can be recorded (Scrollio has no Accessibility
    /// access: a click on "+" or "Record a Button…" did nothing at all then): `title` where
    /// it otherwise asks for a press, `detail` in the small line under it, no key slot.
    /// Nothing is recorded; it closes as any popover does, or with `hide`. A view without
    /// a window gets no popover (its content is still made, as for a test).
    func showNotice(at sourceView: NSView, title: String, detail: String) {
        hide()
        setupPopover(waitingHint: title, asFields: false)
        isShowingNotice = true
        keyPreview.isHidden = true
        hintLabel?.stringValue = detail
        NSLayoutConstraint.deactivate(recordingConstraints)
        NSLayoutConstraint.activate(noticeConstraints)
        contentView?.setAccessibilityLabel(Self.spokenText([title, detail]))
        updatePopoverContentSize()
        if sourceView.window != nil {
            popover?.show(relativeTo: sourceView.bounds, of: sourceView, preferredEdge: .maxY)
        }
        announce(Self.spokenText([title, detail]))
    }

    /// Opens the popover with keys that are already recorded: their name and icon can be
    /// changed, and a press on them asks for others.
    func showDetails(at sourceView: NSView, keys: [String], label: ShortcutLabel?) {
        hide()
        setupPopover(waitingHint: "")
        keyPreview.update(from: keys, status: .normal)
        turnToDetails(label: label)
        popover?.show(relativeTo: sourceView.bounds, of: sourceView, preferredEdge: .maxY)
        focusNameField()
    }

    /// 隐藏 popover
    func hide() {
        guard let closing = popover else { return }
        popover = nil
        // (Told here, not by the system: a popover that was never on screen closes
        // without a word.)
        closing.delegate = nil
        closing.close()
        tellClosed()
    }

    /// The user closed the popover: a click elsewhere, Esc, the window going away.
    func popoverDidClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPopover, closed === popover else { return }
        popover = nil
        tellClosed()
    }

    /// "Your Picture…" opens (or closed) its panel on the window under the popover: a click
    /// there must not close the popover, whose icon it chooses.
    private func openPanelChanged(isOpen: Bool) {
        guard let popover else { return }
        if isOpen, behaviorBeforePanel == nil {
            behaviorBeforePanel = popover.behavior
            popover.behavior = .applicationDefined
        } else if !isOpen, let behavior = behaviorBeforePanel {
            popover.behavior = behavior
            behaviorBeforePanel = nil
        }
    }

    fileprivate func tellClosed() {
        labelEditor?.iconChooser.forgetFile()
        let handler = onClose
        onClose = nil
        handler?()
    }

    // MARK: - The two states of the fields

    /// The keys are recorded and stand in their field: the popover goes on to their name
    /// and icon, showing `label` (nil: none yet).
    func turnToDetails(label: ShortcutLabel?) {
        guard let editor = labelEditor else { return }
        isShowingDetails = true
        editor.show(label)
        editor.endRecording(keys: nil)
        if case .caught(let keys, _) = editor.keysField.content {
            editor.keysField.content = .keys(keys)
        }
        focusNameField()
        announce(Self.spokenText([NSLocalizedString("key-recorder-name", comment: "")]))
    }

    /// A recording brought nothing: `keys`, which the row still holds, stand in their field
    /// again, and the name and the icon as they were.
    func turnBackToDetails(keys: [String]) {
        guard let editor = labelEditor else { return }
        isShowingDetails = true
        keyPreview.update(from: keys, status: .normal)
        editor.endRecording(keys: nil)
    }

    /// Back to asking for keys, in the popover as it is open.
    private func turnToRecording(waitingHint: String) {
        isShowingDetails = false
        guard let editor = labelEditor else {
            waitingLabel?.stringValue = waitingHint
            hintLabel?.stringValue = RecordingHint.escape.localizedText
            keyPreview.update(from: [KeyPreview.WAITING_WORDING], status: .recording)
            contentView?.setAccessibilityLabel(Self.spokenText([waitingHint]))
            updatePopoverContentSize()
            return
        }
        // (The keyboard is the recording's now: nothing of the popover holds it.)
        editor.beginRecording()
    }

    /// The name field takes the keyboard, once the popover has its window.
    private func focusNameField() {
        guard popover?.isShown == true else { return }
        labelEditor?.focusName()
    }

    // MARK: - Public Methods
    /// 显示 ESC 退出提示 (on from the start: this keeps it)
    func showEscHint() {
        if let labelEditor {
            // (The keys' field says it: nothing over the icons.)
            labelEditor.say(nil)
            return
        }
        showHint(.escape)
    }

    /// A refused event: `reason` (already localized), or "Duplicate key" when nil.
    func showRefusalHint(_ reason: String?) {
        showHint(reason.map { .refused($0) } ?? .duplicate)
    }

    /// A recorded press: `note` (already localized, "Replaces: Copy") on the line under the
    /// keys, which a recorded press otherwise leaves empty; said to VoiceOver.
    func showRecordedNote(_ note: String) {
        guard let label = hintLabel else { return }
        label.alphaValue = 1
        label.setAccessibilityElement(true)
        showHint(.note(note))
    }

    /// The key slot shows a recorded press (green): the line under it goes, since
    /// "Press Esc to cancel" no longer holds. It keeps its room, so the popover does not
    /// jump in the moment it stays open. Any other status shows the line again.
    private func keyStatusDidChange(_ status: KeyPreview.Status) {
        guard let label = hintLabel else { return }
        let hidden = status == .recorded
        label.alphaValue = hidden ? 0 : 1
        label.setAccessibilityElement(!hidden)
    }

    /// The line under the key slot says `hint`; a new text grows the popover to fit and is
    /// said to VoiceOver.
    private func showHint(_ hint: RecordingHint) {
        if let labelEditor {
            labelEditor.say(hint.localizedText)
            announce(hint.localizedText)
            return
        }
        guard let label = hintLabel else { return }
        let text = hint.localizedText
        guard label.stringValue != text else { return }
        label.stringValue = text
        updatePopoverContentSize()
        announce(text)
    }

#if DEBUG
    func testingPrepareContent(waitingHint: String = KeyRecordingMode.combination.waitingHint) {
        hide()
        setupPopover(waitingHint: waitingHint)
    }

    var testingContentView: NSView? {
        contentView
    }

    var testingWaitingText: String? {
        waitingLabel?.stringValue
    }

    var testingHintText: String? {
        hintLabel?.stringValue
    }

    var testingHintIsVisible: Bool {
        guard let label = hintLabel else { return false }
        return !label.isHiddenOrHasHiddenAncestor && label.alphaValue > 0 && label.fittingSize.height > 0
    }

    var testingHintFontPointSize: CGFloat? {
        hintLabel?.font?.pointSize
    }

    var testingHintAlignment: NSTextAlignment? {
        hintLabel?.alignment
    }

    var testingContentSize: NSSize? {
        popover?.contentSize
    }

    /// The system popover's behaviour; nil: there is none (it closed).
    var testingBehavior: NSPopover.Behavior? {
        popover?.behavior
    }

    /// The details without a window: the keys, their name and icon.
    func testingPrepareDetails(keys: [String], label: ShortcutLabel?) {
        hide()
        setupPopover(waitingHint: "")
        keyPreview.update(from: keys, status: .normal)
        turnToDetails(label: label)
        updatePopoverContentSize()
    }

    /// As if the user closed the popover (a click elsewhere): what the system tells it.
    func testingCloseAsTheUserDoes() {
        guard let popover else { return }
        popoverDidClose(Notification(name: NSPopover.didCloseNotification, object: popover))
    }

    var testingWaitingIsVisible: Bool {
        guard let label = waitingLabel else { return false }
        return !label.isHidden
    }

    /// The waiting hint, the key slot and the line under it, laid out in the content: the
    /// rects the constraints place (a text field's frame is 2 pt wider on each side).
    var testingRowFrames: [NSRect] {
        guard let contentView else { return [] }
        contentView.layoutSubtreeIfNeeded()
        return ([waitingLabel, keyPreview, hintLabel] as [NSView?]).compactMap { row in
            row.map { $0.alignmentRect(forFrame: $0.frame) }
        }
    }
#endif

    // MARK: - Private Methods
    private func updatePopoverContentSize() {
        guard let contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let size = contentView.fittingSize
        contentView.setFrameSize(size)
        popover?.contentSize = size
    }

    private static func makeLabel(_ text: String, fontSize: CGFloat, color: NSColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.font = NSFont.systemFont(ofSize: fontSize)
        label.textColor = color
        label.alignment = .center
        label.preferredMaxLayoutWidth = maxTextWidth
        label.translatesAutoresizingMaskIntoConstraints = false
        // As wide and tall as its text: the popover grows instead.
        label.setContentHuggingPriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    private func getContentView(waitingHint: String) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        contentView = view

        // What to press, from the start
        let waitingLabel = Self.makeLabel(waitingHint, fontSize: NSFont.systemFontSize, color: .labelColor)
        self.waitingLabel = waitingLabel
        // 创建按键显示组件
        keyPreview = KeyPreview()
        keyPreview.onStatusChange = { [weak self] status in
            self?.keyStatusDidChange(status)
        }
        // 录制提示: "Press Esc to cancel" from the start, then why a press was refused
        let hintLabel = Self.makeLabel(RecordingHint.escape.localizedText, fontSize: Self.hintFontSize, color: .secondaryLabelColor)
        self.hintLabel = hintLabel

        // A column, each centred and kept off the sides; the popover is as wide as the
        // widest (at least `minWidth`) and as tall as all three.
        let insets = Self.insets
        recordingConstraints = [
            waitingLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: insets.top),
            keyPreview.topAnchor.constraint(equalTo: waitingLabel.bottomAnchor, constant: 8),
            hintLabel.topAnchor.constraint(equalTo: keyPreview.bottomAnchor, constant: 6),
            hintLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -insets.bottom),
        ]
        // A notice (`showNotice`): its two lines, no key slot between them.
        noticeConstraints = [
            waitingLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: insets.top),
            hintLabel.topAnchor.constraint(equalTo: waitingLabel.bottomAnchor, constant: 6),
            hintLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -insets.bottom),
            // (The key slot is hidden then; it still needs a place.)
            keyPreview.topAnchor.constraint(equalTo: view.topAnchor),
        ]
        isShowingNotice = false
        var constraints: [NSLayoutConstraint] = recordingConstraints + [
            // 内容视图宽度约束
            view.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.minWidth),
        ]
        for row in [waitingLabel, keyPreview!, hintLabel] as [NSView] {
            view.addSubview(row)
            // The margins size the popover (fitting honours them); not required, so a key
            // slot that grows while the popover is open does not break the layout.
            let leading = row.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: insets.left)
            let trailing = row.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -insets.right)
            leading.priority = .defaultHigh
            trailing.priority = .defaultHigh
            constraints += [row.centerXAnchor.constraint(equalTo: view.centerXAnchor), leading, trailing]
        }
        NSLayoutConstraint.activate(constraints)

        // VoiceOver: the popover is a group named by what it asks for.
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel(Self.spokenText([waitingHint]))

        view.setFrameSize(view.fittingSize)
        return view
    }

    /// The fields with the keys, the name and the icons, the popover's whole content.
    private func makeFields() -> NSView {
        let view = NSView()
        contentView = view
        waitingLabel = nil
        hintLabel = nil
        let editor = ShortcutLabelEditorView()
        editor.onChangeKeys = { [weak self] in
            guard let self, self.isShowingDetails else { return }
            self.onRecordAgain?()
        }
        editor.onEndRecording = { [weak self] in self?.onEndRecording?() }
        editor.onDone = { [weak self] in self?.hide() }
        // (Esc from the icons too, which take the key themselves.)
        editor.onCancel = { [weak self] in self?.hide() }
        editor.iconChooser.onPanel = { [weak self] in self?.openPanelChanged(isOpen: $0) }
        fields = editor
        keyPreview = editor.keysField.slot
        view.addSubview(editor)
        let inset: CGFloat = 12
        NSLayoutConstraint.activate([
            editor.topAnchor.constraint(equalTo: view.topAnchor, constant: inset),
            editor.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            editor.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            editor.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset),
        ])
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel(NSLocalizedString("custom-shortcut", comment: ""))
        view.setFrameSize(view.fittingSize)
        return view
    }

    private func setupPopover(waitingHint: String, asFields: Bool? = nil) {
        let newPopover = NSPopover()
        newPopover.contentViewController = NSViewController()
        isShowingDetails = false
        isShowingNotice = false
        fields = nil
        behaviorBeforePanel = nil
        let showsFields = asFields ?? isForShortcut
        let view = showsFields ? makeFields() : getContentView(waitingHint: waitingHint)
        if showsFields { labelEditor?.beginRecording() }
        newPopover.contentViewController?.view = view
        newPopover.contentSize = view.frame.size
        newPopover.behavior = .transient
        newPopover.delegate = self
        popover = newPopover
    }

    /// A high-priority VoiceOver announcement (nothing happens without VoiceOver).
    private static func postAnnouncement(_ text: String) {
        guard let app = NSApp else { return }
        NSAccessibility.post(element: app, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}

// MARK: - The same recording in fields of the window

/// A recording that shows in fields which stand in the window already (a place of the
/// Shortcut Ring in Settings), not in a popover: the recorder and the pull-down use it as
/// theirs. Where nothing can be recorded, a popover at the keys says why.
///
/// A popover closes when its window is no longer the key one; the fields stay. So the
/// recording is told to end (`onEndRecording`) as soon as the window loses the keyboard,
/// closes or goes into the Dock. What takes the fields away (another place, another pane)
/// ends it itself (`ButtonActionPullDown.cancelShortcutRecording`).
final class InlineKeyPopover: KeyPopover {

    let editor: ShortcutLabelEditorView
    /// A recording began in the fields, or ended.
    var onRecordingChange: ((_ isRecording: Bool) -> Void)?
    private(set) var isRecording = false
    private var notice: KeyPopover?
    private var observers: [NSObjectProtocol] = []

    init(editor: ShortcutLabelEditorView) {
        self.editor = editor
        super.init(forShortcut: true)
        keyPreview = editor.keysField.slot
        editor.onEndRecording = { [weak self] in self?.onEndRecording?() }
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    override var labelEditor: ShortcutLabelEditorView? { return editor }

    override var isOpen: Bool { return isRecording }

    override var staysInTheWindow: Bool { return true }

    override func show(at sourceView: NSView, waitingHint: String) {
        notice?.hide()
        isRecording = true
        editor.beginRecording()
        onRecordingChange?(true)
        watch(editor.window)
        announce(Self.spokenText([waitingHint, NSLocalizedString("Press ESC to cancel recording", comment: "")]))
    }

    override func hide() {
        notice?.hide()
        notice = nil
        isShowingNotice = false
        guard isRecording else { return }
        isRecording = false
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        editor.endRecording(keys: nil)
        onRecordingChange?(false)
        tellClosed()
    }

    override func showNotice(at sourceView: NSView, title: String, detail: String) {
        hide()
        let popover = KeyPopover()
        popover.announce = announce
        notice = popover
        isShowingNotice = true
        popover.showNotice(at: sourceView, title: title, detail: detail)
    }

    private func watch(_ window: NSWindow?) {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification].map {
            NotificationCenter.default.addObserver(forName: $0, object: window, queue: .main) { [weak self] _ in
                self?.onEndRecording?()
            }
        }
    }
}
