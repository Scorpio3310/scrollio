//
//  PreferencesScrollingViewController.swift
//  Mos
//  "Scrolling" preferences tab. The same view edits one app's own scroll settings on that
//  app's page under Apps (a PreferencesScrollingContainer gives it a target application).
//  Built in code on PreferencesGroupedForm, in the boxes of System Settings; the storyboard
//  scene is a shell.
//
//  On top a preview, then a box with what most people need: smooth scrolling, its feel,
//  the speed and the direction (with "Reverse sideways scrolling too" under it, dimmed
//  while "Reverse wheel direction" is off). Under it "Thumb wheel": what the sideways wheel of a mouse
//  does, the chosen action's own "Reverse direction" (each action keeps its own), for
//  Switch Desktops "Follow the wheel", and the chosen action's own Speed (each action keeps
//  its own: choosing another action shows that action's), with a line under the box on which wheel that is
//  (VoiceOver hears it as a group of that name, so its "Speed" is not taken for the main
//  wheel's). On an app's page (which shows these settings only while the app has its own,
//  `ApplicationScrollingPartViewController`) the same box edits the app's own: its speed,
//  reverses and follow switch are scroll values of the app, its action is the app's own function, one
//  value with the thumb wheel's row of the app's Buttons part, which no switch governs
//  (it stays when the app uses the Scrolling settings again), and the line under the box
//  says so (`ApplicationThumbWheel.swift`). Then "While you hold a key" with the five
//  keys, three of which work from the first launch, so they always show; all but Zoom act
//  on a smoothed wheel only, so while "Smooth scrolling" is off a muted line under their
//  box says so. The last box starts with "Advanced" (closed by default), which opens the
//  exact glide time, the smallest step, trackpad-style scrolling and, on the tab only,
//  "Reverse screen zoom" in that box (the zoom is the screen's, not an app's). "Reset to
//  defaults" sits under the boxes; Edit › Undo takes a reset back, and for a few seconds
//  after a reset the button itself reads "Undo Reset" and does the same.
//  The tab edits scroll options (Options.shared.scroll, or the target application's own) and,
//  on the tab itself, Options.shared.reversesScreenZoom and Options.shared.thumbWheel. The
//  Buttons pane edits the thumb wheel too: a change made there shows here at once
//  (ThumbWheelSettingsChange). On an app's page the button is
//  "Copy from Scrolling": the app's settings become a copy of the Scrolling settings, its
//  thumb wheel's speed, reverses and follow switch those of Scrolling › Thumb wheel, and
//  its own action goes (so does what Undo and its offer say: "Undo", "Copy from Scrolling
//  in Figma").
//  For an app left to macOS ("Scrolling in Safari": Left to macOS) only what still acts
//  there shows: the Thumb wheel box, without its Speed while it scrolls sideways
//  (`isLeftToMacOS`).
//
//  Created by Caldis on 2017/1/26.
//  Copyright © 2017年 Caldis. All rights reserved.
//

import Cocoa

/// The five keys of "While you hold a key", in the order of their rows. The raw value is
/// the row's place only (a control's tag): nothing stores it.
enum ScrollHoldKey: Int, CaseIterable {
    /// `scroll.dash`
    case faster
    /// `scroll.slow`: no key until the user records one.
    case slower
    /// `scroll.toggle`
    case sideways
    /// `scroll.zoom`: no key until the user records one.
    case zoom
    /// `scroll.block`
    case pause

    /// Stable name, used in string keys and control identifiers.
    var name: String {
        switch self {
        case .faster: return "faster"
        case .slower: return "slower"
        case .sideways: return "sideways"
        case .zoom: return "zoom"
        case .pause: return "pause"
        }
    }

    var labelKey: String {
        return "scrolling-key-\(name)"
    }

    var hintKey: String {
        return "scrolling-key-\(name)-hint"
    }

    /// What the preview shows while the key's row is pointed at.
    var emphasis: ScrollPreviewView.Emphasis {
        switch self {
        case .faster: return .faster
        case .slower: return .slower
        case .sideways: return .sideways
        case .zoom: return .zoom
        case .pause: return .paused
        }
    }

    func hotkey(in scroll: OPTIONS_SCROLL_DEFAULT) -> ScrollHotkey? {
        switch self {
        case .faster: return scroll.dash
        case .slower: return scroll.slow
        case .sideways: return scroll.toggle
        case .zoom: return scroll.zoom
        case .pause: return scroll.block
        }
    }

    func store(_ hotkey: ScrollHotkey?, in scroll: OPTIONS_SCROLL_DEFAULT) {
        switch self {
        case .faster: scroll.dash = hotkey
        case .slower: scroll.slow = hotkey
        case .sideways: scroll.toggle = hotkey
        case .zoom: scroll.zoom = hotkey
        case .pause: scroll.block = hotkey
        }
    }
}

/// The tab's three sliders and how each shows its value. Speed writes its factor next to
/// the slider ("6.5×", as every factor: `FactorText`). Glide time (a scale of 1 to 5 that
/// reads like seconds but is not) and Smallest step write no number: the words under their
/// ends say which way is which, and VoiceOver reads where the knob is between them ("67%").
/// Numbers follow the user's locale ("6,5×" with a decimal comma). Display only: the
/// stored values do not change.
enum ScrollingSlider: CaseIterable {
    case speed, glideTime, smallestStep

    /// The range, the tick marks and the grid of the slider.
    var setting: ScrollSliderSetting {
        switch self {
        case .speed: return .speed
        case .glideTime: return .glideTime
        case .smallestStep: return .smallestStep
        }
    }

    /// What is written next to the slider; empty for none. A value off the grid keeps a
    /// second decimal (6.31 -> "6.31×"), so it is not shown as another.
    func shownText(for value: Double, locale: Locale = .current) -> String {
        switch self {
        case .speed:
            return FactorText.string(value, locale: locale)
        case .glideTime, .smallestStep:
            return ""
        }
    }

    /// What VoiceOver reads as the slider's value: the text next to it, or for a slider
    /// without one how far along its range the value lies, from the low end.
    func spokenValue(for value: Double, locale: Locale = .current) -> String {
        let shown = shownText(for: value, locale: locale)
        guard shown.isEmpty else { return shown }
        let range = setting.range
        let span = range.upperBound - range.lowerBound
        let fraction = span > 0 && value.isFinite ? (value - range.lowerBound) / span : 0
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .percent
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: min(1, max(0, fraction)))) ?? ""
    }
}

/// The button that records a key. It tells when it gains or loses the keyboard focus.
final class ScrollKeyRecorderButton: NSButton {
    var onFocusChange: ((Bool) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange?(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onFocusChange?(false) }
        return resigned
    }
}

class PreferencesScrollingViewController: NSViewController, ScrollOptionsContextProviding {

    /// Identifiers for the controls (tests and accessibility tooling).
    enum Identifier {
        static let preview = NSUserInterfaceItemIdentifier("scrolling-preview")
        static let smooth = NSUserInterfaceItemIdentifier("scrolling-smooth")
        static let feel = NSUserInterfaceItemIdentifier("scrolling-feel")
        static let feelHint = NSUserInterfaceItemIdentifier("scrolling-feel-hint")
        static let speed = NSUserInterfaceItemIdentifier("scrolling-speed")
        static let reverse = NSUserInterfaceItemIdentifier("scrolling-reverse")
        static let reverseSideways = NSUserInterfaceItemIdentifier("scrolling-reverse-sideways")
        static let advanced = NSUserInterfaceItemIdentifier("scrolling-advanced")
        static let glideTime = NSUserInterfaceItemIdentifier("scrolling-glide-time")
        static let smallestStep = NSUserInterfaceItemIdentifier("scrolling-smallest-step")
        static let trackpadEvents = NSUserInterfaceItemIdentifier("scrolling-trackpad-events")
        static let reverseScreenZoom = NSUserInterfaceItemIdentifier("scrolling-reverse-zoom")
        static let thumbWheelFunction = NSUserInterfaceItemIdentifier("scrolling-thumb-wheel-function")
        static let thumbWheelFunctionHint = NSUserInterfaceItemIdentifier("scrolling-thumb-wheel-function-hint")
        static let thumbWheelSpeed = NSUserInterfaceItemIdentifier("scrolling-thumb-wheel-speed")
        static let thumbWheelReverse = NSUserInterfaceItemIdentifier("scrolling-thumb-wheel-reverse")
        static let thumbWheelFollow = NSUserInterfaceItemIdentifier("scrolling-thumb-wheel-follow")
        static let thumbWheelNote = NSUserInterfaceItemIdentifier("scrolling-thumb-wheel-note")
        static let keysNote = NSUserInterfaceItemIdentifier("scrolling-keys-note")
        static let reset = NSUserInterfaceItemIdentifier("scrolling-reset")

        static func key(_ key: ScrollHoldKey) -> NSUserInterfaceItemIdentifier {
            return NSUserInterfaceItemIdentifier("scrolling-key-\(key.name)")
        }

        static func keyClear(_ key: ScrollHoldKey) -> NSUserInterfaceItemIdentifier {
            return NSUserInterfaceItemIdentifier("scrolling-key-\(key.name)-clear")
        }
    }

    /// Where "Advanced" remembers whether it is open. Plain UI state, not a scroll option.
    static let advancedExpandedDefaultsKey = "scrollingAdvancedExpanded"

    /// The width of the Preferences window's column (`PreferencesWindowLayout.contentWidth`):
    /// the sliders and the key recorders sit on the right of their rows, and the
    /// explanations next to them still take one line.
    static let paneWidth: CGFloat = 520
    static var boxWidth: CGFloat {
        return PreferencesGroupedForm.boxWidth(paneWidth: paneWidth)
    }
    private static let keyButtonWidth: CGFloat = 150
    private static let keyClearButtonSize: CGFloat = 20
    /// The thumb wheel's pop-up: room for the longest function with its symbol; wider in a
    /// language that needs it.
    static let thumbWheelPopUpWidth: CGFloat = 180

    // MARK: - State

    /// Set while the view sits on an app's page under Apps.
    var currentTargetApplication: Application? {
        didSet { syncViewWithOptions() }
    }

    /// Keeps the state of "Advanced"; tests and screenshots give it a store of their own.
    var uiStateDefaults: UserDefaults = .standard

    /// Takes Undo and Redo of "Reset to Defaults"; the window's when nil.
    var paneUndoManager: UndoManager?

    /// On an app's page: the app's own thumb wheel function changed here (its action, or a
    /// reset and its Undo), which the app's Buttons part and the list's mark show. Given by
    /// the page so that it outlives it (an Undo can run after the page closed).
    var onApplicationThumbWheelChange: (() -> Void)?

    /// On an app's page: an Undo or Redo of "Reset to Defaults" changed the app's entry
    /// (found by its path when it runs): the page open now shows it, if it is that app's
    /// (`ApplicationScrollingPartViewController.partShowing`). Outlives the page that made
    /// the reset, as the reset's Undo does.
    var showUndoneResetOfApplication: ((Application) -> Void)?

    /// On an app's page: the app's own settings changed here, by hand in "Smooth scrolling",
    /// "Reverse wheel direction" or the sideways switch under it (true), or by "Copy from
    /// Scrolling" (false). The app's Scrolling part decides what "Scrolling in Safari" shows.
    var onApplicationScrollChange: ((_ byHand: Bool) -> Void)?

    /// On an app's page with Left to macOS: only what still acts shows, the Thumb wheel box.
    /// The main box (smoothing, feel, speed, direction), "While you hold a key" (its keys
    /// act on a smoothed wheel only), "Advanced", "Copy from Scrolling" and, while the thumb
    /// wheel scrolls sideways, its Speed (applied to a smoothed wheel only) are hidden; their
    /// values stay stored.
    var isLeftToMacOS = false {
        didSet {
            guard isLeftToMacOS != oldValue else { return }
            applyLeftToMacOS()
        }
    }

    /// How long "Reset to Defaults" reads "Undo Reset" after a reset. Tests shorten it.
    var undoOfferDuration: TimeInterval = 8
    /// The button offers to take the reset back (it reads "Undo Reset").
    private(set) var offersUndoOfReset = false
    private var undoOfferWork: DispatchWorkItem?

    private(set) var isAdvancedExpanded = false

    /// The key whose recorder is recording. Recording wins over the pointer and the focus.
    var recordingKey: ScrollHoldKey? {
        didSet { updatePreviewScene() }
    }
    /// The key of the recorder button that was just clicked, until the recorder has started.
    private var clickedKey: ScrollHoldKey?
    /// The key row under the pointer.
    private var hoveredKey: ScrollHoldKey?
    /// The key whose recorder button has the keyboard focus.
    private var focusedKey: ScrollHoldKey?
    /// Whether macOS's Natural scrolling is on, for the preview; read again each time the
    /// tab appears, and when Scrollio comes to the front (`applicationDidBecomeActive`).
    private lazy var macScrollsNaturally = Options.naturalScrollingIsOn()

    private let keyRecorder = KeyRecorder()

    // MARK: - Views (read access for tests)

    private(set) var previewView: ScrollPreviewView!
    private(set) var smoothSwitch: NSSwitch!
    private(set) var feelControl: NSSegmentedControl!
    /// The explanation of the Feel row: it says how the chosen preset feels.
    private(set) var feelHintLabel: NSTextField!
    private(set) var scrollSpeedSlider: NSSlider!
    private(set) var scrollSpeedValueLabel: NSTextField!
    private(set) var reverseSwitch: NSSwitch!
    private(set) var reverseSidewaysSwitch: NSSwitch!
    private(set) var advancedButton: NSButton!
    private(set) var glideTimeSlider: NSSlider!
    private(set) var glideTimeValueLabel: NSTextField!
    private(set) var smallestStepSlider: NSSlider!
    private(set) var smallestStepValueLabel: NSTextField!
    private(set) var trackpadEventsSwitch: NSSwitch!
    private(set) var reverseScreenZoomSwitch: NSSwitch!
    /// One recorder button and one "clear" button per `ScrollHoldKey`, in `allCases` order.
    private(set) var keyBindButtons: [NSButton] = []
    private(set) var keyClearButtons: [NSButton] = []
    private(set) var resetToDefaultsButton: NSButton!
    /// The line under the boxes that holds the reset button.
    private(set) var resetFooter: PreferencesGroupFooter!

    /// The rows of the first box: smooth scrolling, feel, speed, direction.
    private(set) var smoothRow: PreferencesSwitchRow!
    private(set) var feelRow: PreferencesGroupRow!
    private(set) var speedRow: PreferencesSliderRow!
    private(set) var reverseRow: PreferencesSwitchRow!
    /// "Reverse sideways scrolling too": under the direction's switch, set in, and on only
    /// while that is on.
    private(set) var reverseSidewaysRow: PreferencesSwitchRow!
    /// The last box: "Advanced" and what it opens in that box.
    private(set) var advancedSection: PreferencesGroupSection!
    private(set) var advancedRow: PreferencesDisclosureRow!
    private(set) var glideTimeRow: PreferencesSliderRow!
    private(set) var smallestStepRow: PreferencesSliderRow!
    private(set) var trackpadEventsRow: PreferencesSwitchRow!
    /// "Reverse screen zoom": on the tab only, never shown on an app's page.
    private(set) var reverseScreenZoomRow: PreferencesSwitchRow!
    /// "While you hold a key": its title and box, and the row of each key.
    private(set) var keysSection: PreferencesGroupSection!
    private(set) var keyRows: [PreferencesGroupRow] = []
    /// The line under the keys' box, shown while "Smooth scrolling" is off: the keys act on
    /// a smoothed wheel only (in a holder that insets it, which is what hides).
    private(set) var keysNote: NSTextField!
    /// The column of boxes: the gap under the keys' box follows its line.
    private var contentStack: NSStackView!
    /// `loadView` is through: a row or line that comes or goes now changes the pane's height.
    private var isBuilt = false
    /// "Thumb wheel": its title and box, the line under the box, and its rows (Action, the
    /// action's Reverse direction, Switch Desktops' Follow the wheel, Speed). On the tab and
    /// on an app's page (the app's own values, and another line under the box).
    private(set) var thumbWheelSection: PreferencesGroupSection!
    /// The line under the box (in a holder that insets it, which is what hides).
    private(set) var thumbWheelNote: NSTextField!
    /// The line's text, made again only when the app's name changes (nil: the tab's).
    private var thumbWheelNoteName: String?
    private lazy var thumbWheelNoteText = text("scrolling-thumb-wheel-note")
    private(set) var thumbWheelFunctionRow: PreferencesGroupRow!
    private(set) var thumbWheelFunctionPopUp: NSPopUpButton!
    private(set) var thumbWheelSpeedRow: PreferencesSliderRow!
    private(set) var thumbWheelSpeedSlider: NSSlider!
    private(set) var thumbWheelReverseRow: PreferencesSwitchRow!
    private(set) var thumbWheelReverseSwitch: NSSwitch!
    /// Shown only while the action is Switch Desktops.
    private(set) var thumbWheelFollowRow: PreferencesSwitchRow!
    private(set) var thumbWheelFollowSwitch: NSSwitch!
    /// The boxes (as sections), top to bottom: the main box, the thumb wheel, the keys,
    /// "Advanced".
    private(set) var sections: [PreferencesGroupSection] = []
    /// What "Advanced" shows and hides: the rows of its box under it, on an app's page
    /// without "Reverse screen zoom" (`syncAdvancedRows`).
    private(set) var advancedRows: [NSView] = []
    /// Hears of every change of the thumb wheel settings (the Buttons pane edits them too).
    private var thumbWheelObserver: NSObjectProtocol?

    // MARK: - Lifecycle

    override func loadView() {
        let root = PreferencesForm.makeBackground()
        let content = PreferencesGroupedForm.installContentStack(in: root, paneWidth: Self.paneWidth)
        // The pane wants to be exactly as tall as its rows, more strongly than a window or
        // popover wants to keep its size: what hosts it shrinks again when "Advanced" closes.
        content.setHuggingPriority(.defaultHigh, for: .vertical)

        let preview = ScrollPreviewView()
        preview.identifier = Identifier.preview
        preview.translatesAutoresizingMaskIntoConstraints = false
        preview.heightAnchor.constraint(equalToConstant: ScrollPreviewView.preferredHeight).isActive = true
        previewView = preview

        let width = Self.boxWidth
        let basic = PreferencesGroupSection(width: width, rows: [
            makeSmoothRow(), makeFeelRow(), makeSpeedRow(), makeReverseRow(), makeReverseSidewaysRow(),
        ])
        let advanced = PreferencesGroupSection(width: width, rows: [
            makeAdvancedRow(), makeGlideTimeRow(), makeSmallestStepRow(), makeTrackpadEventsRow(),
            makeReverseScreenZoomRow(),
        ])
        advancedSection = advanced
        keyRows = ScrollHoldKey.allCases.map { makeKeyRow($0) }
        let keys = PreferencesGroupSection(title: text("scrolling-keys-header"), width: width, rows: keyRows)
        keysSection = keys
        let keysNoteHolder = makeKeysNote()
        let thumbWheel = PreferencesGroupSection(title: ThumbWheelPresentation.title, width: width, rows: [
            makeThumbWheelFunctionRow(), makeThumbWheelReverseRow(), makeThumbWheelFollowRow(), makeThumbWheelSpeedRow(),
        ])
        thumbWheelSection = thumbWheel
        let thumbWheelNoteHolder = makeThumbWheelNote()
        // For VoiceOver one group named "Thumb wheel": its "Speed" is not the main wheel's,
        // its "Action" is the thumb wheel's. The title is the group's name, not a text of its
        // own; the line under the box is the group's help.
        thumbWheel.setAccessibilityElement(true)
        thumbWheel.setAccessibilityRole(.group)
        thumbWheel.setAccessibilityLabel(ThumbWheelPresentation.title)
        thumbWheel.setAccessibilityHelp(thumbWheelNote.stringValue)
        thumbWheel.titleLabel?.setAccessibilityElement(false)
        sections = [basic, thumbWheel, keys, advanced]

        let reset = PreferencesGroupedForm.makePushButton(
            title: resetTitles.title,
            target: self,
            action: #selector(resetToDefaultClick(_:))
        )
        reset.identifier = Identifier.reset
        resetToDefaultsButton = reset

        // The thumb wheel above the keys, so the default window shows it.
        let footer = PreferencesGroupFooter(trailing: [reset])
        resetFooter = footer
        PreferencesGroupedForm.add(
            [preview, basic, thumbWheel, thumbWheelNoteHolder, keys, keysNoteHolder, advanced, footer],
            to: content
        )
        contentStack = content
        // The line about the thumb wheel sits close under its box, as the muted lines of the
        // other panes do.
        content.setCustomSpacing(PreferencesGroupedForm.noteSpacing, after: thumbWheel)

        keyRecorder.delegate = self
        view = root
        isAdvancedExpanded = uiStateDefaults.bool(forKey: Self.advancedExpandedDefaultsKey)
        applyAdvancedExpanded()
        syncViewWithOptions()
        applyLeftToMacOS()
        if currentTargetApplication == nil { DifferentInAppsLine.add(to: content, part: .scrolling, pane: self) }
        root.setFrameSize(root.fittingSize)
        isBuilt = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // On an app's page: the page takes its size from these settings.
        (parent as? PreferencesScrollingContainer)?.fitToContent()
        // The thumb wheel settings may change under Buttons while this tab exists.
        thumbWheelObserver = ThumbWheelSettingsChange.addObserver { [weak self] in
            self?.syncViewWithOptions()
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive(_:)),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    deinit {
        if let thumbWheelObserver {
            ThumbWheelSettingsChange.removeObserver(thumbWheelObserver)
        }
        undoOfferWork?.cancel()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // The options may have changed while the tab was not showing, and macOS's Natural
        // scrolling too.
        macScrollsNaturally = Options.naturalScrollingIsOn()
        syncViewWithOptions()
    }

    /// Back from System Settings, say, while the tab stayed on show: the preview moves
    /// the page as the wheel moves it now, and "Reset to Defaults" compares with this
    /// Mac's defaults as they are now. Nothing while Natural scrolling is as it was.
    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        guard isViewLoaded else { return }
        let natural = Options.naturalScrollingIsOn()
        guard natural != macScrollsNaturally else { return }
        macScrollsNaturally = natural
        syncViewWithOptions()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        previewView.setAnimating(!previewView.isHidden)
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        previewView.setAnimating(false)
        hoveredKey = nil
        updatePreviewScene()
        endUndoOffer()
    }

    // MARK: - Refresh

    /// Puts the scroll options (global, or the target application's) into every control.
    func syncViewWithOptions() {
        guard isViewLoaded else { return }
        // An app that inherits: its page keeps these settings out of sight. They show the
        // global values all the same, and take no click (one would change the Scrolling
        // settings, not the app's).
        let editable = !isTargetApplicationInheritOptions()
        let scroll = getTargetApplicationScrollOptions()
        // What only applies while the wheel is smoothed.
        let smoothEditable = editable && scroll.smooth

        // The preview belongs to the tab; an app's page stays short.
        previewView.isHidden = currentTargetApplication != nil

        smoothRow.isOn = scroll.smooth
        smoothRow.isEnabled = editable

        let feel = ScrollFeel.matching(duration: scroll.duration)
        feelControl.selectedSegment = feel?.rawValue ?? -1
        feelRow.explanation = ScrollFeel.hint(for: feel)
        feelRow.isEnabled = smoothEditable

        sync(speedRow, .speed, value: scroll.speed, enabled: smoothEditable)

        reverseRow.isOn = scroll.reversesWheel
        reverseRow.isEnabled = editable
        // "Reverse sideways scrolling too": dimmed while the wheel goes as macOS turns it, as
        // Feel and Speed are while it is not smoothed. Its value stays stored meanwhile.
        reverseSidewaysRow.isOn = scroll.reversesSideways
        reverseSidewaysRow.isEnabled = editable && scroll.reversesWheel

        sync(glideTimeRow, .glideTime, value: scroll.duration, enabled: smoothEditable)
        sync(smallestStepRow, .smallestStep, value: scroll.step, enabled: smoothEditable)

        trackpadEventsRow.isOn = scroll.smoothSimTrackpad
        trackpadEventsRow.isEnabled = smoothEditable && ScrollHardwareRecord.isTriedHere

        // Always on: neither smoothing nor an app has to do with the screen's zoom.
        reverseScreenZoomRow.isOn = Options.shared.reversesScreenZoom
        syncAdvancedRows()

        for key in ScrollHoldKey.allCases {
            keyRows[key.rawValue].isEnabled = editable
        }
        updateKeyButtons(in: scroll, enabled: editable)
        syncKeysNote(smoothing: scroll.smooth)
        syncThumbWheel()

        // A setting moved off the defaults again (or the reset was undone), or the app now
        // follows Scrolling: the button is "Reset to Defaults" again.
        if offersUndoOfReset, hasSettingsToReset || !editable {
            endUndoOffer()
        } else {
            updateResetButton()
        }
        updatePreviewScene()
    }

    /// What "Advanced" opens here: "Reverse screen zoom" belongs to the tab alone, and
    /// which of the two this is may be said before the view loads or after it. Setting the
    /// rows shows or hides them as "Advanced" is open or closed.
    private func syncAdvancedRows() {
        var rows: [NSView] = [glideTimeRow, smallestStepRow, trackpadEventsRow]
        if currentTargetApplication == nil {
            rows.append(reverseScreenZoomRow)
        }
        guard rows != advancedRows else { return }
        reverseScreenZoomRow.isHidden = true
        advancedRows = rows
        advancedRow.revealedViews = rows
        // Not while the view is still being built (`loadView` sizes it once at the end).
        if isBuilt {
            contentHeightDidChange()
        }
    }

    /// The line under the keys' box: there while the wheel is not smoothed, because all but
    /// Zoom (5× the distance, a fifth of it, sideways, pause) act on a smoothed wheel only.
    /// The keys stay editable: they apply again once smoothing is on. A line sits close
    /// under its box; without it the next box keeps the gap between boxes. The pane's height
    /// follows. Under Left to macOS the keys' box is out of sight, and its line with it.
    private func syncKeysNote(smoothing: Bool) {
        let shows = !smoothing && !isLeftToMacOS
        guard let holder = keysNote.superview, holder.isHidden == shows else { return }
        holder.isHidden = !shows
        contentStack.setCustomSpacing(
            shows ? PreferencesGroupedForm.noteSpacing : PreferencesGroupedForm.boxSpacing,
            after: keysSection
        )
        // Not while the view is still being built (`loadView` sizes it once at the end).
        if isBuilt {
            contentHeightDidChange()
        }
    }

    /// The thumb wheel group. It shows Options.shared.thumbWheel on the tab, and on an app's
    /// page what a turn runs with while the app is in front (`thumbWheelThatRuns`); it writes
    /// nothing. On the tab the speed slider is always on: with "Smooth scrolling" off an app
    /// with its own settings may still smooth the wheel at this speed, and the line says so.
    /// On an app's page the speed, the reverse and the follow switch are on while the app's
    /// own settings are (as every other scroll value), and the action always: it is the
    /// app's own either way. "Reverse direction" is the chosen action's own, its line says
    /// what it does for that action; so is the Speed (`ThumbWheelSettings.speed`: the speed
    /// of the action that runs), with the action's own line under it; "Follow the wheel"
    /// shows for Switch Desktops only.
    private func syncThumbWheel() {
        let general = Options.shared.thumbWheel
        let settings = currentTargetApplication?.thumbWheelThatRuns(general: general) ?? general
        let editable = !isTargetApplicationInheritOptions()
        let name = currentTargetApplication?.getName()
        if thumbWheelNoteName != name {
            thumbWheelNoteName = name
            thumbWheelNoteText = name.map(Self.applicationThumbWheelNote(name:)) ?? text("scrolling-thumb-wheel-note")
        }
        let note = thumbWheelNoteText
        if thumbWheelNote.stringValue != note {
            thumbWheelNote.stringValue = note
            thumbWheelSection.setAccessibilityHelp(note)
        }

        let function = settings.function
        if let index = ThumbWheelFunction.allCases.firstIndex(of: function),
           thumbWheelFunctionPopUp.indexOfSelectedItem != index {
            thumbWheelFunctionPopUp.selectItem(at: index)
        }
        if thumbWheelFunctionRow.explanation != function.localizedHint {
            thumbWheelFunctionRow.explanation = function.localizedHint
        }

        let speedRow = thumbWheelSpeedRow!
        if !speedRow.isTracking {
            speedRow.showValue(settings.speed)
        }
        speedRow.valueText = ThumbWheelPresentation.speedText(settings.speed)
        // (The app's own smoothing on its page: the Scrolling settings' while it uses them.)
        let smoothing = getTargetApplicationScrollOptions().smooth
        let speedHint = text(ThumbWheelPresentation.speedHintKey(for: function, smoothing: smoothing, follows: settings.followsWheel))
        if speedRow.explanation != speedHint {
            speedRow.explanation = speedHint
        }
        speedRow.isEnabled = editable
        // Left to macOS: Scroll Sideways' speed applies to a smoothed wheel only, so it acts
        // nowhere there; the stepped actions use it all the same.
        let showsSpeed = !(isLeftToMacOS && function == .scroll)
        if speedRow.isHidden == showsSpeed {
            speedRow.isHidden = !showsSpeed
            if isBuilt {
                contentHeightDidChange()
            }
        }

        thumbWheelReverseRow.isOn = settings.swapsDirection
        let reverseHint = ThumbWheelPresentation.reverseHint(for: function)
        if thumbWheelReverseRow.explanation != reverseHint {
            thumbWheelReverseRow.explanation = reverseHint
        }
        thumbWheelReverseRow.isEnabled = editable

        thumbWheelFollowRow.isOn = settings.followsWheel
        thumbWheelFollowRow.isEnabled = editable
        let showsFollow = function == .desktops
        if thumbWheelFollowRow.isHidden == showsFollow {
            thumbWheelFollowRow.isHidden = !showsFollow
            // Not while the view is still being built (`loadView` sizes it once at the end).
            if isBuilt {
                contentHeightDidChange()
            }
        }
    }

    /// "You can also set the action in Safari › Buttons. …", a long name cut short where the line
    /// would take more than two lines (the whole name is in the app's box).
    static func applicationThumbWheelNote(name: String) -> String {
        let format = NSLocalizedString("apps-detail-thumb-wheel-shared", comment: "")
        let width = boxWidth - 2 * PreferencesGroupedForm.rowHorizontalInset
        let fitting = ApplicationPagePart.name(name, fittingTwoLinesOf: width) { [String(format: format, $0)] }
        return String(format: format, fitting)
    }

    /// A slider row and its value. A refresh arriving while the user drags this knob must
    /// not move it; every other knob follows. A stored value off the slider's grid is shown
    /// as it is, not snapped.
    private func sync(
        _ row: PreferencesSliderRow,
        _ slider: ScrollingSlider,
        value: Double,
        enabled: Bool
    ) {
        if !row.isTracking {
            row.showValue(value)
        }
        row.valueText = slider.shownText(for: value)
        row.slider.setAccessibilityValueDescription(slider.spokenValue(for: value))
        row.isEnabled = enabled
    }

    /// True while the options differ from the defaults (an app that inherits has none of its
    /// own), on an app's page from a copy of the Scrolling settings. The thumb wheel counts
    /// too: on the tab its settings (every action's speed and reverse, also of an action
    /// that is not shown), on an app's page the speeds, reverses and follow switch a turn
    /// runs with there (against Scrolling › Thumb wheel's) and the app's own action. So does
    /// "Reverse screen zoom", on the tab.
    var hasSettingsToReset: Bool {
        guard !isTargetApplicationInheritOptions() else { return false }
        if let application = currentTargetApplication {
            let general = Options.shared.thumbWheel
            let running = application.thumbWheelThatRuns(general: general)
            if application.thumbWheel != nil || ApplicationThumbWheelScrolling(running) != ApplicationThumbWheelScrolling(general) {
                return true
            }
            return application.scroll != Options.shared.scroll
        } else if Options.shared.thumbWheel != .default || Options.shared.reversesScreenZoom {
            return true
        }
        return getTargetApplicationScrollOptions() != OPTIONS_SCROLL_DEFAULT.installationDefaults()
    }

    // MARK: - Preview

    /// What the preview points out: the key whose row is recording, under the pointer or
    /// focused, in that order; otherwise the wheel.
    var previewEmphasis: ScrollPreviewView.Emphasis {
        return (recordingKey ?? hoveredKey ?? focusedKey)?.emphasis ?? .wheel
    }

    private func updatePreviewScene() {
        guard isViewLoaded else { return }
        let scroll = getTargetApplicationScrollOptions()
        var scene = ScrollPreviewView.Scene()
        scene.smoothing = scroll.smooth
        scene.duration = scroll.duration
        scene.trackpadStyle = scroll.smoothSimTrackpad && ScrollHardwareRecord.isTriedHere
        scene.speed = scroll.speed
        scene.emphasis = previewEmphasis
        // The preview turns the wheel and moves the page as it really moves on this Mac:
        // macOS's Natural scrolling turns the wheel, and the engine turns the axis the page
        // moves on back while it reverses it: the vertical one (the switch is also on when
        // only the horizontal one is), and the horizontal one while "Scroll sideways" is
        // pointed at ("Reverse sideways scrolling too").
        let reversesAxis = scene.emphasis == .sideways ? scroll.reverseHorizontal : scroll.reverseVertical
        scene.reversed = (scroll.reverse && reversesAxis) != macScrollsNaturally
        if previewView.scene != scene {
            previewView.scene = scene
        }
    }

    /// The pointer entered or left the row of `key`.
    func keyRowHoverChanged(_ key: ScrollHoldKey, inside: Bool) {
        if inside {
            hoveredKey = key
        } else if hoveredKey == key {
            hoveredKey = nil
        }
        updatePreviewScene()
    }

    /// The recorder button of `key` gained or lost the keyboard focus.
    func keyFocusChanged(_ key: ScrollHoldKey, focused: Bool) {
        if focused {
            focusedKey = key
        } else if focusedKey == key {
            focusedKey = nil
        }
        updatePreviewScene()
    }

    private static let hoverKeyInfo = "scrollHoldKey"

    private static func holdKey(of event: NSEvent) -> ScrollHoldKey? {
        guard let raw = event.trackingArea?.userInfo?[hoverKeyInfo] as? Int else { return nil }
        return ScrollHoldKey(rawValue: raw)
    }

    override func mouseEntered(with event: NSEvent) {
        guard let key = Self.holdKey(of: event) else { return super.mouseEntered(with: event) }
        keyRowHoverChanged(key, inside: true)
    }

    override func mouseExited(with event: NSEvent) {
        guard let key = Self.holdKey(of: event) else { return super.mouseExited(with: event) }
        keyRowHoverChanged(key, inside: false)
    }

    // MARK: - Advanced

    /// Opens or closes "Advanced", remembers it, and lets the window (or popover) follow.
    func setAdvancedExpanded(_ expanded: Bool) {
        guard expanded != isAdvancedExpanded else { return }
        isAdvancedExpanded = expanded
        uiStateDefaults.set(expanded, forKey: Self.advancedExpandedDefaultsKey)
        applyAdvancedExpanded()
        contentHeightDidChange()
    }

    private func applyAdvancedExpanded() {
        advancedRow.isExpanded = isAdvancedExpanded
    }

    /// Hides or shows what Left to macOS leaves out (`isLeftToMacOS`); the pane's height
    /// follows. A reset's "Undo Reset" is not offered for a button out of sight. The keys of
    /// "While you hold a key" act on a smoothed wheel only, so their box goes too (with its
    /// line), and so does the thumb wheel's Speed while it scrolls sideways.
    private func applyLeftToMacOS() {
        guard isViewLoaded else { return }
        let hidden = isLeftToMacOS
        for view: NSView in [sections[0], advancedSection, resetFooter, keysSection] where view.isHidden != hidden {
            view.isHidden = hidden
        }
        if hidden {
            endUndoOffer()
        }
        // (Each measures again only while built, and only for what it changed.)
        syncKeysNote(smoothing: getTargetApplicationScrollOptions().smooth)
        syncThumbWheel()
        if isBuilt {
            contentHeightDidChange()
        }
    }

    private func contentHeightDidChange() {
        if let container = parent as? PreferencesScrollingContainer {
            container.fitToContent()
        } else {
            PreferencesForm.fitToContent(self)
        }
    }

    // MARK: - Actions

    @objc func scrollSmoothClick(_ sender: NSSwitch) {
        getTargetApplicationScrollOptions().smooth = sender.state == .on
        syncViewWithOptions()
        if currentTargetApplication != nil {
            onApplicationScrollChange?(true)
        }
    }

    /// A preset is a value of Duration: picking one moves the glide time slider with it.
    @objc func feelChanged(_ sender: NSSegmentedControl) {
        guard let feel = ScrollFeel(rawValue: sender.selectedSegment) else { return }
        feel.apply(to: getTargetApplicationScrollOptions())
        syncViewWithOptions()
    }

    @objc func scrollSpeedSliderChange(_ sender: NSSlider) {
        let scroll = getTargetApplicationScrollOptions()
        let value = ScrollSliderSetting.speed.snapped(sender.doubleValue)
        if scroll.speed != value {
            scroll.speed = value
        }
        syncViewWithOptions()
    }

    @objc func scrollReverseClick(_ sender: NSSwitch) {
        getTargetApplicationScrollOptions().reversesWheel = sender.state == .on
        syncViewWithOptions()
        if currentTargetApplication != nil {
            onApplicationScrollChange?(true)
        }
    }

    @objc func scrollReverseSidewaysClick(_ sender: NSSwitch) {
        getTargetApplicationScrollOptions().reversesSideways = sender.state == .on
        syncViewWithOptions()
        if currentTargetApplication != nil {
            onApplicationScrollChange?(true)
        }
    }

    @objc func advancedClick(_ sender: NSButton) {
        setAdvancedExpanded(!isAdvancedExpanded)
    }

    /// The exact Duration. Off a preset's value, "Feel" shows nothing selected.
    @objc func glideTimeSliderChange(_ sender: NSSlider) {
        setDuration(ScrollSliderSetting.glideTime.snapped(sender.doubleValue))
    }

    private func setDuration(_ value: Double) {
        let scroll = getTargetApplicationScrollOptions()
        if scroll.duration != value {
            scroll.duration = value
        }
        syncViewWithOptions()
    }

    @objc func smallestStepSliderChange(_ sender: NSSlider) {
        let scroll = getTargetApplicationScrollOptions()
        let value = ScrollSliderSetting.smallestStep.snapped(sender.doubleValue)
        if scroll.step != value {
            scroll.step = value
        }
        syncViewWithOptions()
    }

    /// A plain switch: it leaves Duration alone.
    @objc func trackpadEventsClick(_ sender: NSSwitch) {
        getTargetApplicationScrollOptions().smoothSimTrackpad = sender.state == .on
        syncViewWithOptions()
    }

    /// "Reverse screen zoom", the tab's alone. The tap that does it follows the setting
    /// (`ScreenZoomTap.followSettings`).
    @objc func reverseScreenZoomClick(_ sender: NSSwitch) {
        let reverses = sender.state == .on
        if Options.shared.reversesScreenZoom != reverses {
            Options.shared.reversesScreenZoom = reverses
        }
        syncViewWithOptions()
    }

    /// Starts recording the key of the clicked row. The recorder ignores a click that comes
    /// while it is still busy, so the row only counts as recording once it has started.
    @objc func keyBindClick(_ sender: NSButton) {
        guard let key = ScrollHoldKey(rawValue: sender.tag) else { return }
        clickedKey = key
        keyRecorder.startRecording(from: sender, mode: .singleKey)
        clickedKey = nil
    }

    @objc func keyClearClick(_ sender: NSButton) {
        guard let key = ScrollHoldKey(rawValue: sender.tag) else { return }
        key.store(nil, in: getTargetApplicationScrollOptions())
        syncViewWithOptions()
    }

    /// The thumb wheel's function. Written only when it changes; the tab (and the Buttons
    /// pane) then follow through ThumbWheelSettingsChange. On an app's page: the app's own
    /// function, the value of the thumb wheel's row of its Buttons part (`ApplicationThumbWheel`):
    /// one the app has is changed, as that row's pull-down does; an app without one gets it
    /// only for another function than the one that runs there now (the general one).
    @objc func thumbWheelFunctionChanged(_ sender: NSPopUpButton) {
        guard let function = ThumbWheelPresentation.function(of: sender.selectedItem) else { return }
        if let application = currentTargetApplication {
            let running = application.thumbWheelThatRuns(general: Options.shared.thumbWheel).function
            if application.ownThumbWheelFunction != nil || function != running {
                let before = application.ownThumbWheelFunction
                application.setOwnThumbWheelFunction(function)
                if application.ownThumbWheelFunction != before {
                    onApplicationThumbWheelChange?()
                }
            }
        } else if Options.shared.thumbWheel.function != function {
            Options.shared.thumbWheel.function = function
        }
        syncViewWithOptions()
    }

    /// The Speed of the action shown (the one that runs), on the slider's grid of 0.05: the
    /// other actions keep theirs. The slider sends nothing for a press that does not move
    /// its knob, and a value it already has is not written again. On an app's page the
    /// app's own speed of that action (with every action's speed, the reverses and the
    /// follow switch it runs with: all of them become its own).
    @objc func thumbWheelSpeedChanged(_ sender: NSSlider) {
        let value = ThumbWheelPresentation.speedSetting.snapped(sender.doubleValue)
        if let application = currentTargetApplication {
            setOwnThumbWheelScrolling(of: application) { $0.speed = value }
        } else if Options.shared.thumbWheel.speed != value {
            Options.shared.thumbWheel.speed = value
        }
        syncViewWithOptions()
    }

    /// "Reverse direction" of the action shown (the one that runs): the other actions keep
    /// theirs.
    @objc func thumbWheelReverseClick(_ sender: NSSwitch) {
        let reverses = sender.state == .on
        if let application = currentTargetApplication {
            setOwnThumbWheelScrolling(of: application) { $0.swapsDirection = reverses }
        } else if Options.shared.thumbWheel.swapsDirection != reverses {
            Options.shared.thumbWheel.swapsDirection = reverses
        }
        syncViewWithOptions()
    }

    /// Switch Desktops' "Follow the wheel".
    @objc func thumbWheelFollowClick(_ sender: NSSwitch) {
        let follows = sender.state == .on
        if let application = currentTargetApplication {
            setOwnThumbWheelScrolling(of: application) { $0.followsWheel = follows }
        } else if Options.shared.thumbWheel.followsWheel != follows {
            Options.shared.thumbWheel.followsWheel = follows
        }
        syncViewWithOptions()
    }

    /// The app's own speeds, reverses and follow switch, changed by `change` from what a turn
    /// runs with there now. Only while the app's own settings are in use (the page shows the
    /// rows only then).
    private func setOwnThumbWheelScrolling(of application: Application, _ change: (inout ThumbWheelSettings) -> Void) {
        guard !application.inherit else { return }
        var settings = application.thumbWheelThatRuns(general: Options.shared.thumbWheel)
        change(&settings)
        application.setOwnThumbWheelScrolling(settings)
    }

    /// Brings the Thumb wheel box into view: "Show in Scrolling" of a thumb wheel row opened
    /// this pane ("Show in Safari › Scrolling": an app's Scrolling part).
    func revealThumbWheel() {
        guard isViewLoaded else { return }
        view.layoutSubtreeIfNeeded()
        thumbWheelSection.scrollToVisible(thumbWheelSection.bounds)
    }

    /// Back to the scroll options of a new installation on this Mac
    /// (`OPTIONS_SCROLL_DEFAULT.installationDefaults`): the "Smooth" feel, the default
    /// speed and step, the three default keys, trackpad-style scrolling off, the wheel in
    /// the classic direction for this Mac ("Reverse wheel direction" on only while macOS's
    /// Natural scrolling is); on the tab "Reverse screen zoom" off; also the
    /// thumb wheel: on the tab it scrolls sideways at 1×, nothing reversed, desktops in
    /// steps. On an app's page ("Copy from Scrolling") a copy of the Scrolling settings
    /// instead, the thumb wheel's speed, reverses and follow switch those of Scrolling ›
    /// Thumb wheel, and its action the general one again (no function of its own, as "−"
    /// on its Buttons part's row gives). "Advanced" stays as it is. One click, no
    /// question: Edit › Undo ("Undo Reset Scrolling", "Undo Copy from Scrolling in Figma")
    /// brings back every value it changed.
    @objc func resetToDefaultClick(_ sender: NSButton) {
        // "Undo Reset": while the button offers it and the settings are still the defaults.
        if offersUndoOfReset, !hasSettingsToReset {
            undoReset()
            return
        }
        // (The page's hook outlives this controller: an Undo after the page closed still
        // tells the list.)
        let thumbWheelChange = currentTargetApplication == nil ? nil : onApplicationThumbWheelChange
        let showOnOpenPage = currentTargetApplication == nil ? nil : showUndoneResetOfApplication
        Self.resetScrollOptions(
            of: currentTargetApplication, undoManager: undoTarget,
            didChange: { [weak self] in
                self?.syncViewWithOptions()
                thumbWheelChange?()
            },
            showOnOpenPage: showOnOpenPage,
            place: PreferencesUndoPlace(of: self)
        )
        beginUndoOffer()
        // (What the copy gives shows at once on the app's part: it may be Left to macOS.)
        if currentTargetApplication != nil {
            onApplicationScrollChange?(false)
        }
    }

    // MARK: - "Undo Reset", offered after a reset

    /// After a reset the button reads "Undo Reset" for `undoOfferDuration`: Edit › Undo takes
    /// a reset back, but nobody looks there. Only where that Undo exists (an undo manager).
    private func beginUndoOffer() {
        guard undoTarget != nil else { return }
        offersUndoOfReset = true
        updateResetButton()
        undoOfferWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endUndoOffer() }
        undoOfferWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + undoOfferDuration, execute: work)
    }

    /// The button is "Reset to Defaults" again (the time is up, a setting changed, the pane
    /// went away). The reset stays on the Undo stack: Edit › Undo still takes it back.
    func endUndoOffer() {
        undoOfferWork?.cancel()
        undoOfferWork = nil
        guard offersUndoOfReset else { return }
        offersUndoOfReset = false
        updateResetButton()
    }

    /// "Undo Reset": what Edit › Undo Reset Scrolling does. Only the reset itself is taken
    /// back: with anything else on top of the Undo stack the button does nothing.
    private func undoReset() {
        let undo = undoTarget
        endUndoOffer()
        guard let undo, undo.canUndo, undo.undoActionName == Self.resetActionName(of: currentTargetApplication) else { return }
        undo.undo()
    }

    /// The button's two titles: "Reset to Defaults" and "Undo Reset" on the tab, "Copy
    /// from Scrolling" and "Undo" on an app's page.
    private var resetTitles: (title: String, undo: String) {
        guard currentTargetApplication != nil else { return (text("scrolling-reset"), text("scrolling-reset-undo")) }
        return (text("apps-scrolling-copy"), text("apps-part-undo"))
    }

    /// What Edit › Undo calls a reset: "Reset Scrolling", on an app's page "Copy from
    /// Scrolling in Figma" (its own, so that "Undo" never takes back the tab's or another
    /// app's).
    static func resetActionName(of application: Application?) -> String {
        guard let application else { return NSLocalizedString("scrolling-undo-reset", comment: "") }
        return String(format: NSLocalizedString("apps-undo-copy-scrolling", comment: ""), application.getName())
    }

    /// The button's title and whether it can be clicked: "Undo Reset" while that is offered,
    /// else "Reset to Defaults", on only while something differs from the defaults.
    private func updateResetButton() {
        let title = offersUndoOfReset ? resetTitles.undo : resetTitles.title
        if resetToDefaultsButton.title != title {
            resetToDefaultsButton.title = title
            NSAccessibility.post(element: resetToDefaultsButton as Any, notification: .titleChanged)
        }
        resetToDefaultsButton.isEnabled = offersUndoOfReset || hasSettingsToReset
    }

    // MARK: - Reset, with Undo

    /// Where a reset registers its Undo: the window's undo manager while the tab (or the
    /// app's page) is in the window. Undo and Redo stay with the manager the reset used.
    var undoTarget: UndoManager? {
        return paneUndoManager ?? view.window?.undoManager
    }

    /// What a reset replaces: the scroll options (on an app's page with the app's thumb
    /// wheel values in them), on the tab the thumb wheel settings and "Reverse screen zoom"
    /// (nil on an app's page: they are not the app's and are left alone), and on an app's
    /// page the app's own thumb wheel function (its entry's "thumbWheel", stored as it is).
    private struct ResettableSettings {
        var scroll: OPTIONS_SCROLL_DEFAULT
        var thumbWheel: ThumbWheelSettings?
        var reversesScreenZoom: Bool?
        var ownThumbWheel: ApplicationThumbWheel?

        /// Where a reset leads for the app (nil: the tab, its defaults): a copy of the
        /// Scrolling settings, the thumb wheel's values of Scrolling › Thumb wheel.
        static func defaults(for application: Application?) -> ResettableSettings {
            guard application != nil else {
                return ResettableSettings(
                    scroll: .installationDefaults(), thumbWheel: .default, reversesScreenZoom: false, ownThumbWheel: nil
                )
            }
            let scroll = Application.scrollingCopy(of: Options.shared.scroll, thumbWheel: Options.shared.thumbWheel)
            return ResettableSettings(scroll: scroll, thumbWheel: nil, reversesScreenZoom: nil, ownThumbWheel: nil)
        }
    }

    /// Gives the app (nil: the Scrolling tab) new default scroll options, and the tab default
    /// thumb wheel settings; Undo gives back the ones it had. The undo target is the
    /// settings, not this controller: an app's page and its controller are gone once the
    /// list shows again, and its Undo still works. Undo and Redo find the app's entry by its
    /// path when they run (`currentEntry`, as the other parts' resets do), come forward
    /// (`place`: the Scrolling tab, or the app's page on its Scrolling part, as a row's Undo
    /// shows where it acts) and show it on the page
    /// open then (`showOnOpenPage`), besides `didChange` (this controller, while it lives,
    /// and the list).
    private static func resetScrollOptions(
        of application: Application?,
        undoManager undo: UndoManager?,
        didChange: @escaping () -> Void,
        showOnOpenPage: ((Application) -> Void)?,
        place: PreferencesUndoPlace,
        isRedo: Bool = false
    ) {
        let previous = replaceSettings(of: application, with: .defaults(for: application))
        if isRedo { comeForward(place, for: application) }
        didChange()
        if isRedo, let application { showOnOpenPage?(application) }
        guard let undo else { return }
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            Self.restoreScrollOptions(
                previous, of: currentEntry(of: application), undoManager: undo, didChange: didChange,
                showOnOpenPage: showOnOpenPage, place: place
            )
        }
        undo.setActionName(resetActionName(of: application))
    }

    /// Undo of a reset: the settings from before it, every value as it was. Redo resets again.
    private static func restoreScrollOptions(
        _ settings: ResettableSettings,
        of application: Application?,
        undoManager undo: UndoManager?,
        didChange: @escaping () -> Void,
        showOnOpenPage: ((Application) -> Void)?,
        place: PreferencesUndoPlace
    ) {
        replaceSettings(of: application, with: settings)
        comeForward(place, for: application)
        didChange()
        if let application { showOnOpenPage?(application) }
        guard let undo else { return }
        undo.registerUndo(withTarget: Options.shared) { [weak undo] _ in
            Self.resetScrollOptions(
                of: currentEntry(of: application), undoManager: undo, didChange: didChange,
                showOnOpenPage: showOnOpenPage, place: place, isRedo: true
            )
        }
        undo.setActionName(resetActionName(of: application))
    }

    /// An Undo or Redo of a reset shows where it acts: the Scrolling tab comes forward, or
    /// Apps with the app's page on its Scrolling part. Not for an app that follows the
    /// Scrolling settings again: its own values are kept for later, and its part would
    /// show the choice alone.
    private static func comeForward(_ place: PreferencesUndoPlace, for application: Application?) {
        guard let application else {
            place.bringForward(pane: PANEL_IDENTIFIER.scrolling)
            return
        }
        guard !application.inherit else { return }
        place.bringForward(pageOf: application, part: .scrolling)
    }

    /// Whose settings an Undo or Redo of a reset changes: nil, the tab's; else the entry the
    /// list holds now for the app (an app removed and added again is a new entry), or the
    /// one the reset changed when the list has none for it (nothing stores that one).
    private static func currentEntry(of application: Application?) -> Application? {
        guard let application else { return nil }
        return PreferencesApplicationViewController.existingApplication(
            forPaths: PreferencesApplicationViewController.knownPaths(forStoredPath: application.path)
        ) ?? application
    }

    /// Puts `settings` in place of the app's (nil: the global) scroll options, and of the
    /// thumb wheel settings and "Reverse screen zoom" when it has them, and returns the ones
    /// it replaced. A reset only ever swaps the whole scroll container, so the replaced one
    /// keeps every value it had. The thumb wheel settings and "Reverse screen zoom" are
    /// written only when they differ; so is an app's function.
    @discardableResult
    private static func replaceSettings(
        of application: Application?,
        with settings: ResettableSettings
    ) -> ResettableSettings {
        if let application {
            let previous = ResettableSettings(
                scroll: application.scroll, thumbWheel: nil, reversesScreenZoom: nil, ownThumbWheel: application.thumbWheel
            )
            application.scroll = settings.scroll
            if application.thumbWheel != settings.ownThumbWheel {
                application.thumbWheel = settings.ownThumbWheel
            }
            return previous
        }
        let previous = ResettableSettings(
            scroll: Options.shared.scroll, thumbWheel: Options.shared.thumbWheel,
            reversesScreenZoom: Options.shared.reversesScreenZoom, ownThumbWheel: nil
        )
        Options.shared.scroll = settings.scroll
        if let thumbWheel = settings.thumbWheel, Options.shared.thumbWheel != thumbWheel {
            Options.shared.thumbWheel = thumbWheel
        }
        if let reversesScreenZoom = settings.reversesScreenZoom, Options.shared.reversesScreenZoom != reversesScreenZoom {
            Options.shared.reversesScreenZoom = reversesScreenZoom
        }
        return previous
    }

    // MARK: - Rows

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    private func makeSmoothRow() -> PreferencesGroupRow {
        let row = PreferencesSwitchRow(
            title: text("scrolling-smooth"),
            explanation: text("scrolling-smooth-hint"),
            target: self,
            action: #selector(scrollSmoothClick(_:))
        )
        row.toggle.identifier = Identifier.smooth
        smoothRow = row
        smoothSwitch = row.toggle
        return row
    }

    /// The title and the line that says how the chosen preset feels, the five presets
    /// under them across the box.
    private func makeFeelRow() -> PreferencesGroupRow {
        let control = NSSegmentedControl(
            labels: ScrollFeel.allCases.map(\.localizedName),
            trackingMode: .selectOne,
            target: self,
            action: #selector(feelChanged(_:))
        )
        control.identifier = Identifier.feel
        control.segmentDistribution = .fillEqually
        feelControl = control

        let row = PreferencesGroupRow(
            title: text("scrolling-feel-label"),
            explanation: ScrollFeel.smooth.localizedHint,
            accessory: control,
            placement: .below
        )
        // Room for the longest line, so picking another preset never changes the height.
        row.reservedExplanations = ScrollFeel.allCases.map(\.localizedHint) + [ScrollFeel.customHint]
        row.explanationLabel.identifier = Identifier.feelHint
        feelRow = row
        feelHintLabel = row.explanationLabel
        return row
    }

    private func makeSpeedRow() -> PreferencesGroupRow {
        let row = makeSliderRow(
            titleKey: "scrolling-speed-label",
            hintKey: "scrolling-speed-hint",
            setting: .speed,
            ends: (low: text("scrolling-speed-shorter"), high: text("scrolling-speed-farther")),
            identifier: Identifier.speed,
            action: #selector(scrollSpeedSliderChange(_:))
        )
        speedRow = row
        scrollSpeedSlider = row.slider
        scrollSpeedValueLabel = row.valueLabel
        return row
    }

    private func makeReverseRow() -> PreferencesGroupRow {
        let row = PreferencesSwitchRow(
            title: text("scrolling-reverse"),
            explanation: text("scrolling-reverse-hint"),
            target: self,
            action: #selector(scrollReverseClick(_:))
        )
        row.toggle.identifier = Identifier.reverse
        reverseRow = row
        reverseSwitch = row.toggle
        return row
    }

    /// Depends on the switch above it: set in by the indent of a dependent row.
    private func makeReverseSidewaysRow() -> PreferencesGroupRow {
        let row = PreferencesSwitchRow(
            title: text("scrolling-reverse-sideways"),
            explanation: text("scrolling-reverse-sideways-hint"),
            target: self,
            action: #selector(scrollReverseSidewaysClick(_:)),
            leadingInset: PreferencesGroupedForm.rowHorizontalInset + PreferencesGroupedForm.dependentRowIndent
        )
        row.toggle.identifier = Identifier.reverseSideways
        reverseSidewaysRow = row
        reverseSidewaysSwitch = row.toggle
        return row
    }

    /// "Advanced": the first row of the last box; it opens the rest of that box.
    private func makeAdvancedRow() -> PreferencesGroupRow {
        let row = PreferencesDisclosureRow(
            title: text("scrolling-advanced"),
            target: self,
            action: #selector(advancedClick(_:))
        )
        row.button.identifier = Identifier.advanced
        advancedRow = row
        advancedButton = row.button
        return row
    }

    private func makeGlideTimeRow() -> PreferencesGroupRow {
        let row = makeSliderRow(
            titleKey: "scrolling-glide-time-label",
            hintKey: "scrolling-glide-time-hint",
            setting: .glideTime,
            ends: (low: text("scrolling-glide-time-shorter"), high: text("scrolling-glide-time-longer")),
            identifier: Identifier.glideTime,
            action: #selector(glideTimeSliderChange(_:))
        )
        glideTimeRow = row
        glideTimeSlider = row.slider
        glideTimeValueLabel = row.valueLabel
        return row
    }

    private func makeSmallestStepRow() -> PreferencesGroupRow {
        let row = makeSliderRow(
            titleKey: "scrolling-step-label",
            hintKey: "scrolling-step-hint",
            setting: .smallestStep,
            ends: (low: text("scrolling-step-smaller"), high: text("scrolling-step-larger")),
            identifier: Identifier.smallestStep,
            action: #selector(smallestStepSliderChange(_:))
        )
        smallestStepRow = row
        smallestStepSlider = row.slider
        smallestStepValueLabel = row.valueLabel
        return row
    }

    private func makeTrackpadEventsRow() -> PreferencesGroupRow {
        let row = PreferencesSwitchRow(
            title: text("scrolling-trackpad-events"),
            explanation: text(ScrollHardwareRecord.isTriedHere ? "scrolling-trackpad-events-hint" : "scrolling-trackpad-events-old-macos-hint"),
            target: self,
            action: #selector(trackpadEventsClick(_:))
        )
        row.toggle.identifier = Identifier.trackpadEvents
        trackpadEventsRow = row
        trackpadEventsSwitch = row.toggle
        return row
    }

    private func makeReverseScreenZoomRow() -> PreferencesGroupRow {
        let row = PreferencesSwitchRow(
            title: text("scrolling-reverse-zoom"),
            explanation: text("scrolling-reverse-zoom-hint"),
            target: self,
            action: #selector(reverseScreenZoomClick(_:))
        )
        row.toggle.identifier = Identifier.reverseScreenZoom
        reverseScreenZoomRow = row
        reverseScreenZoomSwitch = row.toggle
        return row
    }

    // MARK: Thumb wheel

    /// "Action": the six functions in a pop-up, each with its symbol; the line under the
    /// title says what the chosen one does.
    private func makeThumbWheelFunctionRow() -> PreferencesGroupRow {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.identifier = Identifier.thumbWheelFunction
        popUp.target = self
        popUp.action = #selector(thumbWheelFunctionChanged(_:))
        popUp.translatesAutoresizingMaskIntoConstraints = false
        let menu = NSMenu()
        menu.autoenablesItems = false
        for function in ThumbWheelFunction.allCases {
            // The pop-up sends its own action; the items only carry the function.
            menu.addItem(ThumbWheelPresentation.menuItem(for: function, target: nil, action: nil))
        }
        // macOS 27 hides menu item images unless asked: every function keeps its symbol.
        menu.keepItemImagesVisible()
        popUp.menu = menu
        // (AppKit asks for 8 pt more than the longest title takes.)
        let width = max(Self.thumbWheelPopUpWidth, ceil(popUp.intrinsicContentSize.width) - 8)
        popUp.widthAnchor.constraint(equalToConstant: width).isActive = true
        thumbWheelFunctionPopUp = popUp

        let row = PreferencesGroupRow(
            title: text("scrolling-thumb-wheel-function"),
            explanation: ThumbWheelFunction.scroll.localizedHint,
            accessory: popUp
        )
        // Room for the longest line, so picking another function never changes the height.
        row.reservedExplanations = ThumbWheelFunction.allCases.map(\.localizedHint)
        row.explanationLabel.identifier = Identifier.thumbWheelFunctionHint
        thumbWheelFunctionRow = row
        return row
    }

    /// "Speed": 0.25× to 3× in steps of 0.05, its value next to it ("1.25×"). What it
    /// changes depends on the function: the line under the title says which.
    private func makeThumbWheelSpeedRow() -> PreferencesGroupRow {
        let setting = ThumbWheelPresentation.speedSetting
        let row = PreferencesSliderRow(
            title: text("scrolling-thumb-wheel-speed"),
            explanation: text(ThumbWheelPresentation.speedHintKey(for: .scroll, smoothing: true)),
            range: setting.range,
            scale: setting.scale,
            ends: (low: text("scrolling-speed-shorter"), high: text("scrolling-speed-farther")),
            target: self,
            action: #selector(thumbWheelSpeedChanged(_:))
        )
        row.slider.identifier = Identifier.thumbWheelSpeed
        row.reservedExplanations = ThumbWheelPresentation.speedHintKeys.map(text)
        thumbWheelSpeedRow = row
        thumbWheelSpeedSlider = row.slider
        return row
    }

    /// "Reverse direction" of the chosen action; its line says what that is for the action,
    /// and keeps room for the tallest, so picking another action never changes the height.
    private func makeThumbWheelReverseRow() -> PreferencesGroupRow {
        let row = PreferencesSwitchRow(
            title: text("scrolling-thumb-wheel-reverse"),
            explanation: ThumbWheelPresentation.reverseHint(for: .scroll),
            target: self,
            action: #selector(thumbWheelReverseClick(_:))
        )
        row.reservedExplanations = ThumbWheelFunction.allCases.map(ThumbWheelPresentation.reverseHint(for:))
        row.toggle.identifier = Identifier.thumbWheelReverse
        thumbWheelReverseRow = row
        thumbWheelReverseSwitch = row.toggle
        return row
    }

    /// Switch Desktops' "Follow the wheel"; hidden for the other actions.
    private func makeThumbWheelFollowRow() -> PreferencesGroupRow {
        let row = PreferencesSwitchRow(
            title: text("scrolling-thumb-wheel-follow"),
            explanation: text("scrolling-thumb-wheel-follow-hint"),
            target: self,
            action: #selector(thumbWheelFollowClick(_:))
        )
        row.toggle.identifier = Identifier.thumbWheelFollow
        row.isHidden = true
        thumbWheelFollowRow = row
        thumbWheelFollowSwitch = row.toggle
        return row
    }

    /// The muted line under the thumb wheel's box: which wheel that is.
    private func makeThumbWheelNote() -> NSView {
        let (holder, label) = makeNote(text("scrolling-thumb-wheel-note"), identifier: Identifier.thumbWheelNote)
        thumbWheelNote = label
        return holder
    }

    /// The muted line under the keys' box, hidden until "Smooth scrolling" is off.
    private func makeKeysNote() -> NSView {
        let (holder, label) = makeNote(text("scrolling-keys-smoothing-off"), identifier: Identifier.keysNote)
        holder.isHidden = true
        keysNote = label
        return holder
    }

    /// A muted line under a box, in a holder that insets it like the text of the rows above.
    private func makeNote(_ string: String, identifier: NSUserInterfaceItemIdentifier) -> (holder: NSView, label: NSTextField) {
        let inset = PreferencesGroupedForm.rowHorizontalInset
        let label = NSTextField(wrappingLabelWithString: string)
        label.identifier = identifier
        label.font = PreferencesGroupedForm.explanationFont
        label.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        label.isSelectable = false
        label.preferredMaxLayoutWidth = Self.boxWidth - 2 * inset
        label.translatesAutoresizingMaskIntoConstraints = false
        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: holder.topAnchor),
            label.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            label.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: inset),
            label.trailingAnchor.constraint(lessThanOrEqualTo: holder.trailingAnchor, constant: -inset),
        ])
        return (holder, label)
    }

    /// A slider with the words for its ends under it, the setting's tick marks and, on the
    /// right, the column of its value (`ScrollingSlider`). All of the tab's sliders have the
    /// same width and keep that column, also when they write no value, so they line up.
    private func makeSliderRow(
        titleKey: String,
        hintKey: String,
        setting: ScrollSliderSetting,
        ends: (low: String, high: String),
        identifier: NSUserInterfaceItemIdentifier,
        action: Selector
    ) -> PreferencesSliderRow {
        let row = PreferencesSliderRow(
            title: text(titleKey),
            explanation: text(hintKey),
            range: setting.range,
            scale: setting.scale,
            ends: ends,
            target: self,
            action: action
        )
        row.slider.identifier = identifier
        return row
    }

    /// The recorder of one key with its "clear" button on the right, what the key does
    /// under its name. The row tells the preview when the pointer is over it.
    private func makeKeyRow(_ key: ScrollHoldKey) -> PreferencesGroupRow {
        let bind = ScrollKeyRecorderButton(
            title: text("scrolling-key-none"),
            target: self,
            action: #selector(keyBindClick(_:))
        )
        bind.identifier = Identifier.key(key)
        bind.tag = key.rawValue
        bind.bezelStyle = .push
        bind.alignment = .left
        bind.lineBreakMode = .byTruncatingTail
        bind.translatesAutoresizingMaskIntoConstraints = false
        bind.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        bind.widthAnchor.constraint(equalToConstant: Self.keyButtonWidth).isActive = true
        bind.onFocusChange = { [weak self] focused in
            self?.keyFocusChanged(key, focused: focused)
        }

        let clear = NSButton(
            image: NSImage(named: NSImage.stopProgressFreestandingTemplateName) ?? NSImage(),
            target: self,
            action: #selector(keyClearClick(_:))
        )
        clear.identifier = Identifier.keyClear(key)
        clear.tag = key.rawValue
        clear.isBordered = false
        clear.imageScaling = .scaleProportionallyDown
        clear.contentTintColor = .secondaryLabelColor
        clear.setAccessibilityLabel(String(format: text("scrolling-key-clear-for"), text(key.labelKey)))
        clear.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            clear.widthAnchor.constraint(equalToConstant: Self.keyClearButtonSize),
            clear.heightAnchor.constraint(equalToConstant: Self.keyClearButtonSize),
        ])

        let line = NSStackView(views: [bind, clear])
        line.orientation = .horizontal
        line.alignment = .centerY
        line.spacing = 4

        let row = PreferencesGroupRow(
            title: text(key.labelKey),
            explanation: text(key.hintKey),
            accessory: line,
            centeredOn: bind,
            controls: [bind]
        )
        row.addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
            owner: self,
            userInfo: [Self.hoverKeyInfo: key.rawValue]
        ))

        keyBindButtons.append(bind)
        keyClearButtons.append(clear)
        return row
    }
}

// MARK: - Key names

extension PreferencesScrollingViewController {

    /// What the recorder buttons say, in the order of `hotkeys`: each key as the Buttons pane
    /// names its triggers ("⌥", "K", "Back button", "Button 5", a Logitech control's name,
    /// "Back button (Logitech)" next to a standard Back button), "None" for a row without a
    /// key. Display only: the stored keys are not touched.
    static func holdKeyTitles(
        for hotkeys: [ScrollHotkey?],
        logitech: ButtonTriggerNaming.Logitech = .live
    ) -> [String] {
        let events = hotkeys.compactMap { $0 }.map {
            RecordedEvent(type: $0.type, code: $0.code, modifiers: 0, deviceFilter: nil)
        }
        var names = ButtonTriggerNaming.titles(for: events, logitech: logitech).makeIterator()
        return hotkeys.map { hotkey in
            guard hotkey != nil, let name = names.next() else {
                return NSLocalizedString("scrolling-key-none", comment: "A hold key that is not set")
            }
            return name
        }
    }

    /// The recorder buttons' titles and whether there is a key to clear.
    private func updateKeyButtons(in scroll: OPTIONS_SCROLL_DEFAULT, enabled: Bool) {
        let hotkeys = ScrollHoldKey.allCases.map { $0.hotkey(in: scroll) }
        let titles = Self.holdKeyTitles(for: hotkeys)
        for key in ScrollHoldKey.allCases {
            let button = keyBindButtons[key.rawValue]
            button.title = titles[key.rawValue]
            // For VoiceOver: the key alone ("⌘") does not say what it is the key of.
            button.setAccessibilityLabel([text(key.labelKey), button.title].joined(separator: ", "))
            button.isEnabled = enabled

            // The clear button only shows while there is a key to clear. Hidden by its alpha,
            // so the recorder keeps its place; out of the accessibility tree while hidden.
            // (Its cell is the element there, a button with its press. Asked of the button
            // itself, it had neither role nor press while shown, and stayed while hidden.)
            let canClear = hotkeys[key.rawValue] != nil && enabled
            let clear = keyClearButtons[key.rawValue]
            clear.alphaValue = canClear ? 1.0 : 0.0
            clear.isEnabled = canClear
            clear.cell?.setAccessibilityElement(canClear)
        }
    }
}

// MARK: - KeyRecorderDelegate

extension PreferencesScrollingViewController: KeyRecorderDelegate {

    func onRecordingStarted(_ recorder: KeyRecorder) {
        recordingKey = clickedKey
    }

    func onEventRecorded(_ recorder: KeyRecorder, didRecordEvent event: InputEvent, isDuplicate: Bool) {
        guard let key = recordingKey else { return }
        key.store(ScrollHotkey(from: event), in: getTargetApplicationScrollOptions())
        recordingKey = nil
        syncViewWithOptions()
    }

    func onRecordingStopped(_ recorder: KeyRecorder, didRecord: Bool) {
        recordingKey = nil
    }
}
