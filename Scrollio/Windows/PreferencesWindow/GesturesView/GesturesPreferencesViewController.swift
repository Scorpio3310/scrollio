//
//  GesturesPreferencesViewController.swift
//  Mos
//  "Gestures" preferences tab: everything about Gesture Navigation in one place, built in
//  code on PreferencesGroupedForm, in the boxes of System Settings like the Scrolling tab.
//
//  On top a preview that shows what a gesture does with the current settings (and the
//  gesture of the row under the pointer), on the connected mouse holding the button the
//  first row names first (`MouseGestureBindingSummary.picture`). Then a box with the mode
//  and, under it, the switch "Up and Down follow the hand too" (always there, used only in
//  "Follow the hand"; its line names what opens with the hand on this Mac, and the Up and
//  Down rows then say so in place of their action: `MouseGestureFollowPresentation`; the
//  pane shows it anew when the Dock's own gesture switches change), a box with the action
//  of every direction and of Click, a box with how a gesture behaves (invert, freeze,
//  swipe speed), a box with how fast desktops switch ("Desktops": for every button, key,
//  gesture, place of the ring and turn of the thumb wheel that switches them, so it does not
//  fold with the gestures; `DesktopSwitcher`) and, when a connected mouse can do it, a box
//  with what a Logitech mouse does itself; under it, while the mouse has its haptics off because the user switched
//  them off under Mouse, a muted line that says so and leads there ("Show in Mouse").
//  While that mouse tracks every button that runs the gestures, it holds the pointer
//  itself: "Freeze pointer during a gesture" then reads on, dimmed, with the reason
//  (`MouseGesturePointerHolder`; the stored value stays and shows again afterwards). Last,
//  "Reset to Defaults", as in the Scrolling pane (`PreferencesPaneReset`): every gesture
//  setting of a new installation; the button to hold is a binding of Buttons and stays.
//  Mode, actions, invert and freeze come from MouseGestureSettingsControls, the rows from
//  `MouseGestureRows` (an app's Gestures part shows the same rows for the app's own set).
//  The tab edits Options.shared.gesture. Which button runs Gesture Navigation is a binding
//  of the Buttons tab, and the first row ("Button to hold") names it and chooses it in
//  place: its pull-down (`TriggerChooser`) lists the connected mouse's buttons with what
//  each does now, "Record a Button…" and "Show in Buttons" (the Buttons pane with that
//  button's row selected), and a choice writes the binding Buttons would, with Undo.
//  While only an app's own button runs it, the row says where ("Only in Figma: Back
//  button.") and "Show in Buttons" shows that app's Buttons part (`ApplicationTriggerRule`).
//  A button can have gestures of its own (`ButtonGestures`) in place of the pane's: the row
//  says which have, and its pull-down's "Own Gestures for Back button…" opens the sheet that
//  edits them (`ButtonGesturesSheetViewController`), as "Own Gestures…" of Buttons does.
//  "Reset to Defaults" leaves them alone: they belong to the button.
//  While no button runs it at all, everything under the first box is folded under its
//  titles ("Directions ›", "Behavior ›", "Logitech mouse ›",
//  `PreferencesDisclosureSection`), each with the muted line that belongs to it: one click
//  opens a section and it can be edited as ever. Once a button runs the gestures the
//  sections show by themselves, with plain titles. "Directions" folds too while every
//  button that runs them has gestures of its own.
//

import Cocoa

final class GesturesPreferencesViewController: NSViewController {

    static let tabIdentifier = "gestures"

    /// As wide as the Scrolling tab: the pop-ups and switches sit on the right of their rows.
    static let paneWidth: CGFloat = 520
    static var boxWidth: CGFloat {
        return PreferencesGroupedForm.boxWidth(paneWidth: paneWidth)
    }
    /// All action pop-ups have this width, so they line up: wider than the Buttons pane's,
    /// for the sentence a row shows where its direction follows the hand.
    static let popUpWidth: CGFloat = ButtonActionPullDown.gestureWidth
    /// Room for the widest tracking speed ("2.75×"): the kit's value column, so the slider
    /// stands where the Scrolling pane's sliders stand.
    static let trackingSpeedValueWidth: CGFloat = PreferencesGroupedForm.sliderValueWidth

    /// Identifiers for the views of the tab (tests and accessibility tooling). The shared
    /// controls have theirs in `MouseGestureSettingsControls.Identifier`.
    enum Identifier {
        static let preview = NSUserInterfaceItemIdentifier("gestures-preview")
        static let gestureButton = NSUserInterfaceItemIdentifier("gestures-gesture-button")
        static let directionsHint = NSUserInterfaceItemIdentifier("gestures-directions-hint")
        static let trackingSpeed = MouseGestureSettingsControls.Identifier.trackingSpeed
        static let deviceTracking = MouseGestureSettingsControls.Identifier.deviceTracking
        static let haptics = MouseGestureSettingsControls.Identifier.haptics
        static let desktopSpeed = NSUserInterfaceItemIdentifier("gestures-desktops-speed")
        static let hapticsOffNote = NSUserInterfaceItemIdentifier("gestures-haptics-off-note")
        static let openMouse = NSUserInterfaceItemIdentifier("gestures-open-mouse")
        static let reset = NSUserInterfaceItemIdentifier("gestures-reset")
    }

    typealias Slot = MouseGestureSettingsControls.Slot

    // MARK: - State

    /// What the connected mice can do; tests and screenshots replace it with fixtures.
    var deviceSource: MouseGestureDeviceSource = .live
    /// Which buttons use Gesture Navigation; tests and screenshots replace it with fixtures.
    var bindingSummary: () -> MouseGestureBindingSummary = { .current }
    /// What the pane shows of it now: "Show in Buttons" goes where the row says.
    private var shownSummary: MouseGestureBindingSummary?
    /// The bindings a press goes by wherever these gestures run (Buttons', and with each
    /// app's own merged over them): which of them the mouse tracks decides what "Freeze
    /// pointer" shows (`MouseGesturePointerHolder`). Tests and screenshots replace it.
    var gestureBindingSets: () -> [[ButtonBinding]] = { MouseGesturePointerHolder.paneBindingSets() }
    /// The keys of Scrolling › While you hold a key the mouse is asked for: such a button
    /// is never tracked. Tests and screenshots replace it.
    var holdKeysThatCatch: () -> [ScrollHotkey] = { ButtonDefaultOutcome.holdKeysThatCatch() }
    /// Who holds the pointer during a gesture, as the Freeze row shows it.
    private(set) var pointerHolder = MouseGesturePointerHolder.scrollio
    /// "Show in Buttons": shows the Buttons pane, with the row of the button that runs
    /// Gesture Navigation selected when one does. Tests replace it.
    var openButtonsPane: (() -> Void)?
    /// "Show in Buttons" while only an app's own button runs Gesture Navigation: shows that
    /// app's Buttons part, its row selected. Tests replace it.
    var openApplicationButtons: ((ApplicationTriggers) -> Void)?
    /// "Show in Mouse": shows the Mouse pane. Tests replace it.
    var openMousePane: (() -> Void)?
    /// Takes Undo and Redo of "Reset to Defaults"; the window's when nil.
    var paneUndoManager: UndoManager?

    /// As last read from `deviceSource`.
    private(set) var gestureSupport = MouseGestureDeviceSupport.none

    /// The direction row under the pointer, and the one whose pop-up has the keyboard focus.
    private(set) var hoveredSlot: Slot?
    private(set) var focusedSlot: Slot?

    private let isInteractiveAvailable: () -> Bool
    /// What can follow the hand up and down on this Mac now; tests and screenshots give
    /// their own (`MouseGestureSettingsControls.availability` is what the pane goes by).
    private let followAvailability: () -> DockFollowAvailability

    // MARK: - Views (read access for tests)

    private(set) var previewView: GesturePreviewView!
    /// Mode, action pop-ups, invert and freeze.
    private(set) var controls: MouseGestureSettingsControls!

    /// The first box: which button runs Gesture Navigation, and the mode.
    private(set) var gestureButtonRow: PreferencesGroupRow!
    /// "Button to hold"'s pull-down, and what it does.
    private(set) var triggerChooser: TriggerChooser!
    var gestureButtonButton: TriggerChoicePullDown {
        return triggerChooser.pullDown
    }
    private(set) var modeRow: PreferencesGroupRow!
    /// "Up and Down follow the hand too", under "Mode".
    private(set) var followRow: PreferencesGroupRow!
    /// Up, Down, Left, Right, Click, in `Slot.allCases` order, and the line under the title.
    private(set) var directionRows: [PreferencesGroupRow] = []
    private(set) var directionsHintLabel: NSTextField!
    /// "Directions": the line on how a gesture is made and the box of rows.
    private(set) var directionsSection: PreferencesDisclosureSection!
    /// "Behavior": invert, freeze and the swipe speed.
    private(set) var behaviourSection: PreferencesDisclosureSection!
    private(set) var invertRow: PreferencesGroupRow!
    private(set) var freezeRow: PreferencesGroupRow!
    private(set) var trackingSpeedRow: PreferencesSliderRow!
    /// "Desktops": "Switching speed", for whatever runs "Desktop on the Left" and "Desktop on
    /// the Right" (`DesktopSwitcher`), so it never folds with the gestures. Not there where
    /// macOS cannot be sent a swipe.
    private(set) var desktopsSection: PreferencesGroupSection!
    private(set) var desktopSpeedRow: PreferencesGroupRow!
    private(set) var desktopSpeedPopUp: NSPopUpButton!
    /// "Logitech mouse": shown when a connected mouse supports one of its options; without
    /// one the pane ends with "Desktops".
    private(set) var logitechSection: PreferencesDisclosureSection!
    private(set) var logitechBox: PreferencesGroupBox!
    private(set) var deviceTrackingRow: PreferencesSwitchRow!
    private(set) var hapticsRow: PreferencesSwitchRow!
    /// "Haptic feedback is off under Mouse." with "Show in Mouse", under the Logitech box.
    private(set) var hapticsOffNote: NSView!
    private(set) var hapticsOffLabel: NSTextField!
    private(set) var openMouseButton: NSButton!
    /// "Reset to Defaults" under everything else: all of `MouseGestureSettings` as a new
    /// installation has it. Not the button to hold.
    private(set) var resetToDefaults: PreferencesPaneReset!
    var resetToDefaultsButton: NSButton {
        return resetToDefaults.button
    }
    private(set) var footer: PreferencesGroupFooter!
    /// Everything in the content stack, top to bottom.
    private(set) var sections: [NSView] = []
    /// The sections whose titles fold them while no button runs Gesture Navigation.
    var foldingSections: [PreferencesDisclosureSection] {
        return [directionsSection, behaviourSection, logitechSection]
    }
    private var contentStack: NSStackView!

    var trackingSpeedSlider: NSSlider { return trackingSpeedRow.slider }
    var deviceTrackingSwitch: NSSwitch { return deviceTrackingRow.toggle }
    var hapticsSwitch: NSSwitch { return hapticsRow.toggle }

    // MARK: - Lifecycle

    init(
        isInteractiveAvailable: @escaping () -> Bool = { DockSwipeSynthesizer.shared.isAvailable },
        followAvailability: @escaping () -> DockFollowAvailability = { .live }
    ) {
        self.isInteractiveAvailable = isInteractiveAvailable
        self.followAvailability = followAvailability
        super.init(nibName: nil, bundle: nil)
        title = NSLocalizedString("gestures-tab-title", comment: "")
    }

    required init?(coder: NSCoder) {
        isInteractiveAvailable = { DockSwipeSynthesizer.shared.isAvailable }
        followAvailability = { .live }
        super.init(coder: coder)
        title = NSLocalizedString("gestures-tab-title", comment: "")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func loadView() {
        let root = PreferencesForm.makeBackground()
        let content = PreferencesGroupedForm.installContentStack(in: root, paneWidth: Self.paneWidth)
        // The pane wants to be exactly as tall as its rows: the window shrinks again when
        // the Logitech box goes away.
        content.setHuggingPriority(.defaultHigh, for: .vertical)

        controls = MouseGestureSettingsControls(
            showLogiActions: bindingSummary().hasLogitechGestureButton,
            isInteractiveAvailable: isInteractiveAvailable,
            followAvailability: followAvailability
        )
        controls.onChange = { [weak self] in self?.reload() }
        controls.onFocusChange = { [weak self] slot, focused in self?.slotFocusChanged(slot, focused: focused) }

        let preview = GesturePreviewView()
        preview.identifier = Identifier.preview
        preview.translatesAutoresizingMaskIntoConstraints = false
        preview.heightAnchor.constraint(equalToConstant: GesturePreviewView.preferredHeight).isActive = true
        previewView = preview

        let width = Self.boxWidth
        let first = PreferencesGroupSection(width: width, rows: [makeGestureButtonRow(), makeModeRow(), makeFollowRow()])
        directionRows = Slot.allCases.map { makeDirectionRow($0) }
        let directions = makeDirectionsSection(rows: directionRows)
        directionsSection = directions
        let behaviour = PreferencesDisclosureSection(
            title: text("gestures-behaviour-header"),
            body: PreferencesGroupBox(width: width, rows: [makeInvertRow(), makeFreezeRow(), makeTrackingSpeedRow()])
        )
        behaviourSection = behaviour
        let desktops = PreferencesGroupSection(title: text("gestures-desktops-header"), width: width, rows: [makeDesktopSpeedRow()])
        desktops.isHidden = !isInteractiveAvailable()
        desktopsSection = desktops
        logitechBox = PreferencesGroupBox(width: width, rows: [makeDeviceTrackingRow(), makeHapticsRow()])
        let logitech = PreferencesDisclosureSection(title: text("gestures-logitech-header"), body: logitechBox)
        logitechSection = logitech
        for section in [directions, behaviour, logitech] {
            // (The muted line and the spacing follow the section: `reload`.)
            section.onExpandedChange = { [weak self] _ in self?.reload() }
        }
        hapticsOffNote = makeHapticsOffNote()
        resetToDefaults = makeReset()
        footer = PreferencesGroupFooter(trailing: [resetToDefaults.button])

        sections = [preview, first, directions, behaviour, desktops, logitech, hapticsOffNote, footer]
        PreferencesGroupedForm.add(sections, to: content)
        contentStack = content
        // The titled sections keep a section's room above them (`add`): without the Logitech
        // box that is the footer's room under "Desktops". The muted line sits close under
        // the Logitech box and folds with it. The footer keeps its room above whichever
        // view shows last: the muted line (here) or a section (`reload`).
        content.setCustomSpacing(PreferencesGroupedForm.sectionSpacing, after: first)
        content.setCustomSpacing(PreferencesGroupedForm.sectionSpacing, after: hapticsOffNote)

        view = root
        reload()
        DifferentInAppsLine.add(to: content, part: .gestures, pane: self)
        root.setFrameSize(root.fittingSize)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // A mouse that can track gestures or has haptics connected or left.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(deviceStateDidChange(_:)),
            name: LogiCenter.gestureStateChanged,
            object: nil
        )
        // A mouse reported its haptics switched on or off.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(deviceStateDidChange(_:)),
            name: LogiCenter.mouseStateChanged,
            object: nil
        )
        // The Dock's own switches for its trackpad gestures were read again and differ
        // (System Settings › Trackpad › More Gestures), or macOS gave or took the right to
        // post events: what opens with the hand on this Mac changed.
        for name in [DockGestureSwitches.didChangeNotification, ScrollPoster.postEventAccessDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(deviceStateDidChange(_:)), name: name, object: nil)
        }
        // Edit › Undo or Redo of a change in Buttons or an app's Buttons part can change
        // which button runs the gestures while the pane shows.
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(undoDidRun(_:)), name: name, object: nil)
        }
    }

    /// An Undo or Redo ran: the pane on screen shows which button runs the gestures now,
    /// when that changed (an Undo of typing elsewhere changes nothing here).
    @objc private func undoDidRun(_ notification: Notification) {
        guard isViewLoaded, view.window != nil, bindingSummary() != shownSummary else { return }
        reload()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // Show what is known right away (a button may have been bound under Buttons),
        // then ask the mice again; the answer arrives as `gestureStateChanged`.
        reload()
        deviceSource.refresh()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        previewView.setAnimating(true)
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        previewView.setAnimating(false)
        hoveredSlot = nil
        focusedSlot = nil
        updatePreviewScene()
        // A recording that still waits for a key, and the popover, go with the pane.
        controls.endEditing()
        triggerChooser.endEditing()
        resetToDefaults.endUndoOffer()
    }

    @objc private func deviceStateDidChange(_ notification: Notification) {
        if Thread.isMainThread {
            reload()
        } else {
            DispatchQueue.main.async { [weak self] in self?.reload() }
        }
    }

    // MARK: - Refresh

    /// Puts the stored settings, the bindings and the device rules into the rows, then
    /// refits the window if the height changed.
    func reload() {
        guard isViewLoaded, controls != nil else { return }
        let summary = bindingSummary()
        shownSummary = summary
        controls.showLogiActions = summary.hasLogitechGestureButton
        controls.sync()
        let gesture = Options.shared.gesture
        let presentation = controls.modePresentation

        // The preview's mouse holds the first button the row names.
        previewView.picture = summary.picture
        // The pull-down names what the row names first, and offers the mouse's buttons;
        // "Show in Buttons" says where it goes (`showInButtons`).
        triggerChooser.update(
            triggerTitles: summary.buttonTitles,
            showsInApplication: summary.hasGestureButton ? nil : summary.onlyInApps?.applicationNames.first
        )
        // One button: the pull-down names it, the line says what to do with it. Two or more
        // (the pull-down says "Multiple"), only an app's own, none: the line says which, in
        // the room the pull-down leaves it as it is titled now. Then which of them have
        // gestures of their own, or for two or more that the menu can give them some.
        gestureButtonRow.explanation = summary.gestureButtonLine(fittingTwoLinesOf: gestureButtonLineWidth)
        modeRow.explanation = text(presentation.descriptionKey)
        MouseGestureRows.show(controls.followPresentation, in: followRow, toggle: controls.followToggle)
        // No button runs these gestures (none at all, or only in apps that run their own):
        // what is under the first box waits, folded.
        let runsThese = summary.hasGestureButton || summary.onlyInApps?.usesGeneralSettings == true
        for section in foldingSections {
            // The directions wait too while every button that runs the gestures has its own.
            // (Set once: a section that becomes foldable starts folded, also one the user opened.)
            section.isCollapsible = !runsThese || (section === directionsSection && !summary.runsPaneDirections)
        }

        for slot in Slot.allCases where slot.isHorizontal {
            directionRows[slot.rawValue].isEnabled = presentation.areHorizontalActionsEditable
        }

        // A refresh arriving while the user drags the knob must not snap it back. A stored
        // speed between two ticks shows on the nearer one and stays as stored until the
        // slider is moved.
        MouseGestureRows.show(gesture, presentation: presentation, buttonFollows: summary.buttonFollowsTheHand, in: trackingSpeedRow)

        desktopSpeedPopUp.selectItem(withTag: Options.shared.desktopSwitchSpeed.rawValue)

        gestureSupport = deviceSource.support()
        // While the mouse tracks every button that runs the gestures, it holds the pointer
        // itself: the switch reads on, dimmed, with the reason. The stored value stays.
        pointerHolder = MouseGesturePointerHolder.make(
            deviceTracking: gesture.deviceTracking, mouseCanTrack: gestureSupport.deviceTracking,
            bindingSets: gestureBindingSets(), holdKeys: holdKeysThatCatch()
        )
        MouseGestureRows.show(
            pointerHolder, stored: gesture.freezePointer, keepsRoom: gestureSupport.deviceTracking,
            in: freezeRow, toggle: controls.freezeToggle
        )
        let rules = MouseGestureControlRules(support: gestureSupport, hapticsOnUnderMouse: Options.shared.logiMouse.hapticsOn)
        logitechSection.isHidden = !rules.showsOptions
        // The muted line shows with the box it follows, and folds with it.
        let showsHapticsOffNote = rules.showsOptions && rules.showsHapticsOffNote && logitechSection.showsBody
        hapticsOffNote.isHidden = !showsHapticsOffNote
        // The muted line sits close under its box; the footer keeps the room above it.
        contentStack.setCustomSpacing(
            showsHapticsOffNote ? PreferencesGroupedForm.noteSpacing : PreferencesGroupedForm.sectionSpacing,
            after: logitechSection
        )
        MouseGestureRows.show(gesture, rules: rules, deviceTracking: deviceTrackingRow, haptics: hapticsRow)

        updatePreviewScene()
        resetToDefaults?.settingsDidChange()
        PreferencesForm.fitToContent(self)
    }

    /// The room of the first row's line: the box's width without the row's margins, the
    /// pull-down as it is titled now and the space before it (`PreferencesGroupRow.titleColumnWidth`,
    /// which follows only at the next layout).
    private var gestureButtonLineWidth: CGFloat {
        let row = PreferencesGroupedForm.boxWidth(paneWidth: Self.paneWidth) - 2 * PreferencesGroupedForm.rowHorizontalInset
        return row - triggerChooser.pullDown.intrinsicContentSize.width - PreferencesGroupedForm.controlSpacing
    }

    // MARK: - Preview

    /// What the preview shows: the settings in effect and the row pointed at. Its pointer
    /// stays still as the Freeze switch shows it (also while the mouse holds it). What
    /// follows the hand in the picture is what the rows say follows (the same availability).
    var previewScene: GesturePreviewScene {
        var gesture = Options.shared.gesture
        if let controls {
            gesture.mode = controls.modePresentation.selectedMode
        }
        gesture.freezePointer = pointerHolder.showsFreeze(stored: gesture.freezePointer)
        return GesturePreviewScene(
            gesture: gesture,
            focus: hoveredSlot ?? focusedSlot,
            availability: controls?.availability ?? followAvailability()
        )
    }

    private func updatePreviewScene() {
        guard isViewLoaded, let previewView else { return }
        let scene = previewScene
        if previewView.scene != scene {
            previewView.scene = scene
        }
    }

    /// The pointer entered or left the row of `slot`.
    func slotHoverChanged(_ slot: Slot, inside: Bool) {
        if inside {
            hoveredSlot = slot
        } else if hoveredSlot == slot {
            hoveredSlot = nil
        }
        updatePreviewScene()
    }

    /// The pop-up of `slot` gained or lost the keyboard focus.
    func slotFocusChanged(_ slot: Slot, focused: Bool) {
        if focused {
            focusedSlot = slot
        } else if focusedSlot == slot {
            focusedSlot = nil
        }
        updatePreviewScene()
    }

    private static let hoverSlotInfo = "gestureSlot"

    private static func slot(of event: NSEvent) -> Slot? {
        guard let raw = event.trackingArea?.userInfo?[hoverSlotInfo] as? Int else { return nil }
        return Slot(rawValue: raw)
    }

    override func mouseEntered(with event: NSEvent) {
        guard let slot = Self.slot(of: event) else { return super.mouseEntered(with: event) }
        slotHoverChanged(slot, inside: true)
    }

    override func mouseExited(with event: NSEvent) {
        guard let slot = Self.slot(of: event) else { return super.mouseExited(with: event) }
        slotHoverChanged(slot, inside: false)
    }

    // MARK: - Actions

    @objc func trackingSpeedChanged(_ sender: NSSlider) {
        let value = MouseGestureTrackingSpeed.snapped(sender.doubleValue)
        trackingSpeedRow.valueText = MouseGestureTrackingSpeed.text(value)
        controls.setTrackingSpeed(value)
        updatePreviewScene()
        resetToDefaults.settingsDidChange()
    }

    @objc func desktopSpeedChanged(_ sender: NSPopUpButton) {
        guard let speed = DesktopSwitchSpeed(rawValue: sender.selectedTag()) else { return }
        if Options.shared.desktopSwitchSpeed != speed {
            Options.shared.desktopSwitchSpeed = speed
        }
        resetToDefaults.settingsDidChange()
    }

    @objc func deviceTrackingToggled(_ sender: NSSwitch) {
        controls.setDeviceTracking(sender.state == .on)
        reload()
    }

    @objc func hapticsToggled(_ sender: NSSwitch) {
        controls.setHapticFeedback(sender.state == .on)
        reload()
    }

    @objc func openMouseClicked(_ sender: NSButton) {
        if let openMousePane {
            openMousePane()
            return
        }
        PreferencesButtonsViewController.splitViewController(of: self)?
            .selectPane(withIdentifier: MousePreferencesViewController.tabIdentifier)
    }

    // MARK: - Reset

    /// Where a reset registers its Undo: the window's undo manager while the pane is in
    /// the window.
    var undoTarget: UndoManager? {
        return paneUndoManager ?? view.window?.undoManager
    }

    /// Everything the pane's rows set, for its reset.
    private struct PaneSettings: Equatable {
        var gesture: MouseGestureSettings
        var desktopSwitchSpeed: DesktopSwitchSpeed

        /// The stored settings; only what differs is written, so each group is told of its
        /// own changes alone.
        static var stored: PaneSettings {
            get { PaneSettings(gesture: Options.shared.gesture, desktopSwitchSpeed: Options.shared.desktopSwitchSpeed) }
            set {
                if Options.shared.gesture != newValue.gesture { Options.shared.gesture = newValue.gesture }
                if Options.shared.desktopSwitchSpeed != newValue.desktopSwitchSpeed {
                    Options.shared.desktopSwitchSpeed = newValue.desktopSwitchSpeed
                }
            }
        }
    }

    /// "Reset to Defaults": the gesture settings of a new installation, all of them (the
    /// mode, the action of every direction and of Click, invert, freeze, the swipe speed,
    /// the desktops' switching speed, and the two switches of a Logitech mouse, also while
    /// their box does not show). The
    /// button to hold is a binding of the Buttons pane and is not touched; "Haptic feedback"
    /// under Mouse is the Mouse pane's. Edit › Undo ("Undo Reset Gestures") brings back the
    /// settings that were there.
    private func makeReset() -> PreferencesPaneReset {
        let reset = PreferencesPaneReset(
            store: PreferencesPaneReset.Store(
                defaults: PaneSettings(gesture: .default, desktopSwitchSpeed: .defaultValue),
                read: { PaneSettings.stored },
                write: { PaneSettings.stored = $0 },
                undoActionNameKey: "gestures-undo-reset"
            ),
            undoManager: { [weak self] in self?.undoTarget },
            comeForward: { [weak self] in self?.comeForward() },
            didChange: { [weak self] in self?.reload() }
        )
        reset.willReset = { [weak self] in self?.controls.endEditing() }
        reset.button.identifier = Identifier.reset
        return reset
    }

    /// An Undo or Redo of a step of the whole pane (its reset, the choice of the button to
    /// hold) shows where it acts, as one of a direction does: the pane comes forward while
    /// another one shows.
    private func comeForward() {
        PreferencesUndoPlace(of: self).bringForward(pane: Self.tabIdentifier)
    }

    // MARK: - Rows

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    /// "Button to hold": the buttons that run Gesture Navigation, or none yet, and the
    /// pull-down that chooses one (`TriggerChooser`): a choice shows at once in the row, the
    /// preview and the sections, which no longer fold.
    private func makeGestureButtonRow() -> PreferencesGroupRow {
        let chooser = TriggerChooser(rule: .gestureNavigation)
        chooser.undoManager = { [weak self] in self?.undoTarget }
        chooser.showInButtons = { [weak self] in self?.showInButtons() }
        chooser.showOwnGestures = { [weak self] id in self?.showOwnGestures(of: id) }
        chooser.didChange = { [weak self] in self?.reload() }
        chooser.comeForward = { [weak self] in self?.comeForward() }
        chooser.pullDown.identifier = Identifier.gestureButton
        triggerChooser = chooser
        let row = PreferencesGroupRow(
            title: text("gestures-gesture-button"),
            explanation: text("gestures-gesture-button-none"),
            accessory: chooser.pullDown
        )
        gestureButtonRow = row
        return row
    }

    /// Shows the sheet of "Own Gestures for Back button…". Tests replace it.
    var presentOwnGestures: (ButtonGesturesSheetViewController, NSViewController) -> Void = ButtonGesturesSheetViewController.present

    /// "Own Gestures for Back button…": the sheet, as "Own Gestures…" of the button's row in
    /// Buttons; "Done" stores what it shows in the button's binding, with Undo here.
    func showOwnGestures(of id: UUID) {
        guard let binding = triggerChooser.bindings().first(where: { $0.id == id }) else { return }
        let sheet = ButtonGesturesSheetViewController(
            binding: binding, title: ButtonTriggerNaming.title(for: binding.triggerEvent), shared: Options.shared.gesture
        )
        sheet.onDone = { [weak self] gestures in self?.triggerChooser.setOwnGestures(gestures, of: id) }
        presentOwnGestures(sheet, self)
    }

    /// "Show in Buttons": the Buttons pane with the row of the button that runs the
    /// gestures selected (and lit on its card); while only an app's own button runs them,
    /// that app's Buttons part (the item then says "Show in Notes › Buttons").
    func showInButtons() {
        // (What the row says, which an Undo keeps up to date.)
        let summary = shownSummary ?? bindingSummary()
        if !summary.hasGestureButton, let apps = summary.onlyInApps {
            if let openApplicationButtons {
                openApplicationButtons(apps)
            } else {
                PreferencesApplicationViewController.showButtons(of: apps, from: self)
            }
            return
        }
        if let openButtonsPane {
            openButtonsPane()
            return
        }
        guard let split = PreferencesButtonsViewController.splitViewController(of: self),
              split.selectPane(withIdentifier: PANEL_IDENTIFIER.buttons) else { return }
        guard summary.hasGestureButton,
              let buttons = split.controller(for: PANEL_IDENTIFIER.buttons) as? PreferencesButtonsViewController else { return }
        // The user sees which row it is: it is selected and its button lit on the card.
        buttons.selectGestureButton()
    }

    /// "Mode": what the selected mode does under the title, the two modes across the box.
    private func makeModeRow() -> PreferencesGroupRow {
        let row = MouseGestureRows.mode(controls.modeControl)
        modeRow = row
        return row
    }

    /// "Up and Down follow the hand too", under "Mode".
    private func makeFollowRow() -> PreferencesGroupRow {
        let row = MouseGestureRows.followActions(controls.followToggle, reserving: controls.followHints)
        followRow = row
        return row
    }

    /// One direction (or Click) with its action pop-up. The row tells the preview when the
    /// pointer is over it.
    private func makeDirectionRow(_ slot: Slot) -> PreferencesGroupRow {
        // (The pull-down is `popUpWidth` wide by itself.)
        let popup = controls.actionPopUp(for: slot)
        let row = PreferencesGroupRow(title: text(slot.labelKey), accessory: popup)
        row.addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
            owner: self,
            userInfo: [Self.hoverSlotInfo: slot.rawValue]
        ))
        return row
    }

    /// "Directions": its title, one line on how a gesture is made, and the box of rows. The
    /// title folds the line and the box while no button runs the gestures (`reload`).
    private func makeDirectionsSection(rows: [PreferencesGroupRow]) -> PreferencesDisclosureSection {
        let inset = PreferencesGroupedForm.rowHorizontalInset
        let hint = NSTextField(wrappingLabelWithString: text("gestures-directions-hint"))
        hint.identifier = Identifier.directionsHint
        hint.font = PreferencesGroupedForm.explanationFont
        hint.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        hint.isSelectable = false
        hint.preferredMaxLayoutWidth = Self.boxWidth - 2 * inset
        hint.translatesAutoresizingMaskIntoConstraints = false
        directionsHintLabel = hint
        let box = PreferencesGroupBox(width: Self.boxWidth, rows: rows)

        let body = NSView()
        body.translatesAutoresizingMaskIntoConstraints = false
        for view in [hint, box] as [NSView] {
            body.addSubview(view)
        }
        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: body.topAnchor),
            hint.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: inset),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: body.trailingAnchor, constant: -inset),
            box.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: PreferencesGroupedForm.sectionTitleSpacing + 2),
            box.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            box.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            box.bottomAnchor.constraint(equalTo: body.bottomAnchor),
        ])
        return PreferencesDisclosureSection(
            title: text("gestures-directions-header"), body: body, spacing: PreferencesGroupedForm.explanationSpacing
        )
    }

    private func makeInvertRow() -> PreferencesGroupRow {
        let row = MouseGestureRows.invert(controls.invertToggle)
        invertRow = row
        return row
    }

    private func makeFreezeRow() -> PreferencesGroupRow {
        let row = MouseGestureRows.freeze(controls.freezeToggle)
        freezeRow = row
        return row
    }

    private func makeTrackingSpeedRow() -> PreferencesGroupRow {
        let row = MouseGestureRows.trackingSpeed(target: self, action: #selector(trackingSpeedChanged(_:)))
        trackingSpeedRow = row
        return row
    }

    /// "Switching speed": what it is for under the title, the four speeds on the right.
    private func makeDesktopSpeedRow() -> PreferencesGroupRow {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.identifier = Identifier.desktopSpeed
        popUp.target = self
        popUp.action = #selector(desktopSpeedChanged(_:))
        for speed in DesktopSwitchSpeed.allCases {
            popUp.addItem(withTitle: speed.localizedName)
            popUp.lastItem?.tag = speed.rawValue
        }
        desktopSpeedPopUp = popUp
        let row = PreferencesGroupRow(
            title: text("gestures-desktops-speed"), explanation: text("gestures-desktops-speed-hint"), accessory: popUp
        )
        desktopSpeedRow = row
        return row
    }

    private func makeDeviceTrackingRow() -> PreferencesGroupRow {
        let row = MouseGestureRows.deviceTracking(target: self, action: #selector(deviceTrackingToggled(_:)))
        deviceTrackingRow = row
        return row
    }

    /// "Haptic feedback is off under Mouse." at the rows' inset, "Show in Mouse" (small) at the
    /// right edge of the box above, in the column of its switches.
    private func makeHapticsOffNote() -> NSView {
        let note = MouseGestureRows.hapticsOffNote(boxWidth: Self.boxWidth, target: self, action: #selector(openMouseClicked(_:)))
        note.label.identifier = Identifier.hapticsOffNote
        note.button.identifier = Identifier.openMouse
        hapticsOffLabel = note.label
        openMouseButton = note.button
        return note.holder
    }

    private func makeHapticsRow() -> PreferencesGroupRow {
        let row = MouseGestureRows.haptics(target: self, action: #selector(hapticsToggled(_:)))
        hapticsRow = row
        return row
    }
}
