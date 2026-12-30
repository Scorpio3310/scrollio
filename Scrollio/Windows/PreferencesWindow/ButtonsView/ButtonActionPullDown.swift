//
//  ButtonActionPullDown.swift
//  Mos
//  The action of one button in the Buttons pane: a pull-down 240 pt wide that shows the
//  action as the pull-downs of the Gestures pane do (a symbol and a name), and opens the
//  menu of ShortcutManager. "Open App or File…", "Keyboard Shortcut…", "Own Gestures…",
//  "Show in Gestures" and "Show in Shortcut Ring" are handed to the pane (or recorded
//  here); every other item binds directly. The two "Show in" items stand under their action
//  while it is the row's; on an app's Buttons part they name the app's part ("Show in
//  Safari › Gestures", `showsInApplication`). "Own Gestures…" stands between Gesture
//  Navigation and its "Show in" item while a mouse button has that action, ticked while the
//  button has gestures of its own (`ButtonBinding.gestures`).
//  On every row of Buttons (`offersDefault`) "No Action" is "Default": the button or key
//  keeps doing what it does by itself (a press without an action is passed on), and the
//  pane removes the binding of a button of the connected mouse. Where what it then does is
//  certain the title and the item say it in parentheses, "Default (Back)" (`defaultEffect`,
//  the parenthesis in grey in the title), and the pull-down's tooltip has its sentence
//  ("Goes back in apps that support it.").
//
//  On an app's Buttons part the menu starts with "Same as Other Apps (Mission Control)"
//  (`sameAsOtherAppsTitle`, `onSameAsOtherApps`): the button follows Buttons there again.
//
//  "Keyboard Shortcut…" and a name: a recorded key combination can be called something
//  and given an icon (`ShortcutLabel`). One popover of one size has the keys, the name and
//  the icons (`KeyPopover(forShortcut:)`): it records first, and stays open once keys are
//  there (`takesPopover`); on a row that already holds some it opens with them, and a press
//  on the keys records others. The keys are stored when they are recorded, as ever; the
//  name and icon when the popover closes, in whatever way. Where the owner shows these
//  fields itself (`inlineKeys`), the recording runs in them.
//  Recording other keys keeps the name and icon, also keys that are a listed action's
//  (without a name they become that action); a listed action chosen from the menu, a mouse
//  button or an app in their place drops them.
//
//  While a row holds recorded keys, a small pencil stands before the pull-down and opens
//  the same popover (`editButton`). The pull-down keeps its width, so the name and the keys
//  have the room they always had; the row's title gives the 22 points.
//
//  The rows of the Shortcut Ring pane and of the Gestures pane use it too (`Use`): their
//  menus offer what a place or a direction can hold, and their recorder takes only what a
//  place of the ring can run (a key combination, the Back or the Forward button).
//  A direction's pull-down is wider (`gestureWidth`): in "Follow the hand" its title can
//  be a sentence in place of the action (`face`: "Mission Control follows the hand"), with
//  the menu, its tick and what is stored unchanged; a sentence that has no room in the
//  title is the tooltip and VoiceOver's help (`note`: "Runs once. …").
//
//  The open menu ticks what the row shows (`shownActionItem`), every time it opens: a
//  listed action inside its category, which gets the dash; "Keyboard Shortcut…" for
//  recorded keys, "Open App or File…" for an app or a file, "Open Web Address…" for an
//  address, "Run Shortcut" (the dash; its submenu ticks the shortcut) for a shortcut,
//  Gesture Navigation and the Shortcut Ring their own items, "Default" or "No Action"
//  without an action. Nothing else, "Same as Other Apps (…)" never. The order of the menu
//  stays.
//
//  "Open Web Address…" and "Run Shortcut" are the pull-down's own: the popover for the
//  address stands at it (`WebAddressPopover`), the shortcuts are the submenu
//  of the Shortcuts app's (`RunShortcutMenu`), and what is chosen goes to the owner as
//  what to open (`onOpenTargetChosen`), as "Open App or File…" does through the owner's
//  popover.
//
//  A row of Buttons, or of an app's Buttons, whose owner hears of it (`onPressKindChosen`)
//  ends the menu of a mouse button with how it is pressed: "Click", "Double Click",
//  "Hold", after a separator, the row's own ticked (`pressKindItems`). A key, and the left
//  and the right button, have Click alone: the items are hidden.
//
//  The owner of a row can end the menu with an item of its own, after a separator
//  (`trailingItem`: "Swap With" of a place of the ring).
//

import Cocoa

class ButtonActionPullDown: NSPopUpButton, NSMenuDelegate {

    /// What the pull-down chooses for: its menu, and what its recorder takes.
    enum Use: Equatable {
        /// A button's or a key's binding (the Buttons pane): every action.
        case binding
        /// A place of the Shortcut Ring: what a place can hold
        /// (`ShortcutManager.buildShortcutMenu(forRingPlace:)`).
        case ringPlace
        /// A direction or the click of Gesture Navigation: the one-shot actions of the
        /// Gestures pane (`MouseGestureSettingsControls.actionCategories`, with the
        /// Logitech ones while a Logitech button runs the gestures) and "Keyboard Shortcut…".
        case gesture(showsLogiActions: Bool)

        /// The recorder takes only what a place of the ring runs.
        var recordsWhatARingPlaceRuns: Bool {
            return self != .binding
        }
    }

    /// "Edit", before the pull-down while the row holds recorded keys.
    let editButton = NSButton(
        image: NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)) ?? NSImage(),
        target: nil, action: nil
    )
    private static let editSide: CGFloat = 18
    private static let editSpacing: CGFloat = 4
    private var editEnd: NSLayoutConstraint?
    /// The room of what the row has right before the pull-down (the ⓘ of a problem): the
    /// pencil stands before it.
    var signRoom: CGFloat = 0 {
        didSet { editEnd?.constant = -Self.editSpacing - signRoom }
    }

    /// A width of the owner's own (the fields beside the ring), instead of `width(for:)`.
    private let ownWidth: CGFloat?

    /// 240 pt in English. In a language whose "Default (Scroll Sideways)" or whose actions
    /// need more room it is as wide as they are, up to 272: the name of the button beside it
    /// can spare the difference.
    static let width = width(
        forTitles: [ButtonsMousePart.back, .forward, .middle, .modeShift].map { ButtonsMousePart.defaultTitle(effect: $0) }
            + [ThumbWheelPresentation.buttonsTitle(for: .scroll)],
        actions: SystemShortcut.allShortcuts.values.map(\.localizedName),
        from: 240, to: 272
    )

    /// What of a pull-down's width is not its title's: of 240 pt a title has 199.5, and 178
    /// behind a symbol.
    private static let besidesTitle: CGFloat = 40.5
    private static let besidesTitleAndSymbol: CGFloat = 62

    /// The width that shows every one of `titles` whole, and every one of `actions`, which
    /// have a symbol before them, between two bounds. An action too long for the wider bound
    /// does not count: its title is cut anyway ("Screenshot and Recording Options" in English).
    static func width(forTitles titles: [String], actions: [String] = [], from narrowest: CGFloat, to widest: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        func needed(_ title: String, besides: CGFloat) -> CGFloat {
            return ceil(NSAttributedString(string: title, attributes: [.font: font]).size().width + besides)
        }
        let all = titles.map { needed($0, besides: besidesTitle) } + actions.map { needed($0, besides: besidesTitleAndSymbol) }.filter { $0 <= widest }
        return min(widest, max(narrowest, all.max() ?? 0))
    }

    /// A direction of the Gestures pane (and of an app's Gestures part): room for the
    /// longest sentence its title can be, "Mission Control follows the hand" (197 pt at
    /// 13 pt; a 240 pt pull-down has 199.5 pt for a title and AppKit asks for 245), up to
    /// 290 pt in a language that says it longer: the name of a direction is short.
    static let gestureWidth = width(
        forTitles: [SystemShortcut.missionControl, SystemShortcut.showDesktop].map {
            String(format: NSLocalizedString("gesture-follow-action-value", comment: ""), $0.localizedName)
        } + ["gesture-follow-apps-value", "gesture-follow-horizontal-value"].map { NSLocalizedString($0, comment: "") },
        from: 264, to: 290
    )

    /// How wide a pull-down is for what it chooses.
    static func width(for use: Use) -> CGFloat {
        if case .gesture = use { return gestureWidth }
        return width
    }
    /// Pictures before the title (an app's icon) are drawn this size.
    static let imageSize: CGFloat = 16

    // MARK: Callbacks

    /// A listed action was chosen, or No Action (nil).
    var onShortcutSelected: ((SystemShortcut.Shortcut?) -> Void)?
    /// A keyboard shortcut was recorded: its stored name, and the name and icon it has
    /// (nil: none). Also called when only the name or the icon of the recorded shortcut
    /// changed, with the same stored name.
    var onCustomShortcutRecorded: ((String, ShortcutLabel?) -> Void)?
    /// "Open App or File…" was chosen.
    var onOpenTargetSelectionRequested: (() -> Void)?
    /// An address to open ("Open Web Address…") or a shortcut to run ("Run Shortcut") was
    /// chosen: the row shows it already, the owner stores it.
    var onOpenTargetChosen: ((OpenTargetPayload) -> Void)?
    /// "Show in Gestures" was chosen.
    var onGestureSettingsRequested: (() -> Void)?
    /// "Own Gestures…" was chosen.
    var onOwnGesturesRequested: (() -> Void)?
    /// "Show in Shortcut Ring" was chosen.
    var onRingSettingsRequested: (() -> Void)?
    /// "Same as Other Apps (…)" was chosen (an app's Buttons part).
    var onSameAsOtherApps: (() -> Void)?
    /// "Click", "Double Click" or "Hold" was chosen: the owner gives the row's button that
    /// kind of press. Set (before the menu opens), the menu of a mouse button ends with the
    /// three; nil: it has none (the Shortcut Ring's places, the Gestures pane).
    var onPressKindChosen: ((ButtonPressKind) -> Void)? {
        didSet {
            guard (onPressKindChosen == nil) != (oldValue == nil) else { return }
            if let menu, onPressKindChosen != nil, trailingItem == nil {
                // At the end of the menu there is: every row of a list gets them right
                // after its (long) menu was built.
                appendPressKindItems(to: menu)
            } else {
                buildMenu()
            }
            showItemsOfTrigger()
        }
    }
    /// "Click", "Double Click", "Hold", in that order, while the owner hears of them; the
    /// separator before them is `pressKindSeparator`.
    private(set) var pressKindItems: [NSMenuItem] = []
    private var pressKindSeparator: NSMenuItem?

    // MARK: State

    private(set) var binding: ButtonBinding
    /// The pull-down reads "Default" without an action, and its menu offers "Default"
    /// where it offers "No Action" (nil, as "No Action"): every row of Buttons, and of an
    /// app's Buttons part. The Shortcut Ring's places and the Gestures pane's directions say
    /// "No Action".
    var offersDefault: Bool {
        return use == .binding
    }
    /// What a press does without an action (`ButtonDefaultOutcome`): "Default (Back)" or
    /// "Default" where it passes through, else "No Action" (another row's action runs, or
    /// nothing happens). The owner of the row works it out.
    var defaultOutcome: ButtonDefaultOutcome = .passes(nil) {
        didSet {
            guard defaultOutcome != oldValue else { return }
            applyNoActionTitle()
            refreshActionDisplay()
        }
    }

    /// What "Default" does where that is certain, named in its parentheses ("Default
    /// (Back)"); nil: "Default", or no default at all.
    var defaultEffect: ButtonsMousePart? {
        get { return defaultOutcome.effect }
        set { defaultOutcome = .passes(newValue) }
    }
    /// The title of "Same as Other Apps (Mission Control)", the first item of the menu (an
    /// app's Buttons part); nil: no such item.
    var sameAsOtherAppsTitle: String? {
        didSet {
            guard sameAsOtherAppsTitle != oldValue else { return }
            applySameAsOtherApps()
        }
    }
    /// The app whose page the "Show in" items lead to (its name): "Show in Safari ›
    /// Gestures". nil: the panes ("Show in Gestures").
    var showsInApplication: String? {
        didSet {
            guard showsInApplication != oldValue else { return }
            applyShowInTitles()
        }
    }
    /// A sentence the title shows in place of the action, without a picture ("Mission
    /// Control follows the hand" on a direction of the Gestures pane); nil: the action.
    /// The menu, its tick and what is stored stay the action's, and the pull-down itself
    /// keeps the sentence through its own refreshes (a menu opened and closed, a recording
    /// given up). While a recording waits for a key the title asks for it.
    var face: String? {
        didSet {
            guard face != oldValue else { return }
            refreshActionDisplay()
        }
    }
    /// A sentence about the row's action that has no room in the title ("Runs once. Its
    /// trackpad gesture is off in System Settings."): the pull-down's tooltip and
    /// VoiceOver's help; nil: none. The sentence of "Default" goes before it.
    var note: String? {
        didSet {
            guard note != oldValue else { return }
            refreshActionDisplay()
        }
    }
    /// The help VoiceOver has is `note` (and is taken away again with it).
    private var givesNoteAsHelp = false
    private var isCustomRecordingActive = false
    /// Counts the starts of the recorder that were asked for and those that were cancelled:
    /// one that waits runs only while it is the last.
    private var recorderStart = 0
    /// The recorder of "Keyboard Shortcut…" caught a key; it is stored after the recorder's
    /// moment of feedback.
    private var isShortcutCaught = false
    private let resolver = ActionDisplayResolver()

    /// Starts the recorder of "Keyboard Shortcut…" at the pull-down. Tests replace it: a
    /// real recorder taps the system's events.
    var startShortcutRecorder: ((ButtonActionPullDown) -> Void)?

    /// Made the first time a shortcut is recorded.
    private var customRecorder: KeyRecorder?

    /// The action a recording caught, until it is stored (after the recorder's moment of
    /// feedback, or when the recorder hands its popover on, whichever comes first).
    private var caughtAction: String?
    /// The recorder's popover while it shows the name and icon of the recorded shortcut.
    private(set) var detailsPopover: KeyPopover?
    /// Makes the popover for the name and icon of a shortcut the row already holds.
    /// Tests replace it with one that opens no window.
    var makeDetailsPopover: () -> KeyPopover = { KeyPopover(forShortcut: true) }
    /// The owner shows the keys, the name and the icon itself, beside the pull-down (a place
    /// of the ring in Settings): "Keyboard Shortcut…" records into its fields, and no
    /// popover opens. nil: a popover at the pull-down.
    var inlineKeys: KeyPopover?

    /// An item of the row's owner that ends the menu, after a separator ("Swap With" of a
    /// place of the ring); nil: none. It is never ticked and never the row's action.
    var trailingItem: NSMenuItem? {
        didSet {
            guard trailingItem !== oldValue, let menu else { return }
            if let oldValue, oldValue.menu === menu {
                // (With its separator.)
                let index = menu.index(of: oldValue)
                menu.removeItem(at: index)
                menu.removeItem(at: index - 1)
            }
            appendTrailingItem(to: menu)
        }
    }
    /// "Open Web Address", while it is open.
    private(set) var webAddressPopover: WebAddressPopover?
    /// "Open Web Address…" was chosen and the owner has a field for the address itself; nil:
    /// the popover asks for it.
    var onWebAddressRequested: (() -> Void)?
    /// Shows "Open Web Address" at the pull-down with the address the row
    /// opens now. Tests replace it: nothing opens.
    var presentWebAddress: (WebAddressPopover, NSView, String?) -> Void = { popover, anchor, existing in
        guard anchor.window != nil else { return }
        popover.show(at: anchor, existing: existing)
    }

    /// What the pull-down shows now.
    var actionState: CellActionState {
        if isCustomRecordingActive { return .recordingPrompt }
        return CellActionState(binding: binding)
    }

    /// What the pull-down chooses for. Changing it builds the menu anew.
    var use: Use {
        didSet {
            guard use != oldValue else { return }
            buildMenu()
            refreshActionDisplay()
        }
    }

    /// The pull-down of a place of the Shortcut Ring: its menu offers only what a place
    /// can hold (`ShortcutManager.buildShortcutMenu(forRingPlace:)`).
    var isForRingPlace: Bool {
        return use == .ringPlace
    }

    init(binding: ButtonBinding, use: Use, width ownWidth: CGFloat? = nil) {
        self.binding = binding
        self.use = use
        self.ownWidth = ownWidth
        super.init(frame: .zero, pullsDown: true)
        translatesAutoresizingMaskIntoConstraints = false
        let width = widthAnchor.constraint(equalToConstant: ownWidth ?? Self.width(for: use))
        width.isActive = true
        // The tick is the menu's own (`tickShownAction`), not the item AppKit last chose.
        (cell as? NSPopUpButtonCell)?.altersStateOfSelectedItem = false
        configure(with: binding)
    }

    convenience init(binding: ButtonBinding, forRingPlace: Bool = false) {
        self.init(binding: binding, use: forRingPlace ? .ringPlace : .binding)
    }

    required init?(coder: NSCoder) {
        fatalError("ButtonActionPullDown is built in code")
    }

    deinit {
        customRecorder?.stopRecording()
        detailsPopover?.onClose = nil
        detailsPopover?.hide()
        webAddressPopover?.onCancel = nil
        webAddressPopover?.hide()
    }

    /// Shows `binding`'s action. The menu is built for the trigger once (again only when
    /// the trigger changes), so choosing an item never replaces the menu it came from.
    func configure(with binding: ButtonBinding) {
        let rebuild = menu?.delegate !== self || self.binding.triggerEvent.type != binding.triggerEvent.type
            || self.binding.triggerEvent.code != binding.triggerEvent.code
        self.binding = binding
        if rebuild {
            buildMenu()
        }
        showItemsOfTrigger()
    }

    /// The items that depend on the binding's trigger and action, shown or hidden; then the
    /// action shown.
    private func showItemsOfTrigger() {
        gestureSettingsItem?.isHidden = !isGestureNavigationBound
        // (Only a mouse button runs the gestures.)
        ownGesturesItem?.isHidden = !isGestureNavigationBound || binding.triggerEvent.type != .mouse
        ringSettingsItem?.isHidden = !isShortcutRingBound
        // Gesture Navigation is held while the mouse moves: a key cannot run it (the input
        // side passes such a binding through), so a key is not offered it. A key that
        // already has it keeps the item, so the menu still shows what is set.
        gestureNavigationItem?.isHidden = binding.triggerEvent.type == .keyboard && !isGestureNavigationBound
        let offersKinds = ButtonPressKind.isOffered(for: binding.triggerEvent)
        pressKindSeparator?.isHidden = !offersKinds
        for item in pressKindItems {
            item.isHidden = !offersKinds
        }
        refreshActionDisplay()
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        switch use {
        case .gesture(let showsLogiActions):
            ShortcutManager.buildGestureActionMenu(
                into: menu,
                target: self,
                action: #selector(shortcutSelected(_:)),
                categories: MouseGestureSettingsControls.actionCategories(showLogiActions: showsLogiActions)
            )
        case .binding, .ringPlace:
            ShortcutManager.buildShortcutMenu(
                into: menu,
                target: self,
                action: #selector(shortcutSelected(_:)),
                showLogiActions: isLogitechTrigger,
                showsGestureSettings: true,
                forRingPlace: isForRingPlace
            )
        }
        // Item 0 is the title of a pull-down; the separator after it would open the menu.
        if menu.items.count > 1, menu.items[1].isSeparatorItem {
            menu.items[1].isHidden = true
        }
        appendPressKindItems(to: menu)
        appendTrailingItem(to: menu)
        // Key equivalents only show while the menu is open: a shortcut a button sends
        // must never pick an item of a closed menu.
        disableKeyEquivalents(in: menu)
        self.menu = menu
        runShortcutMenu?.chosenName = { [weak self] in self?.shortcutName }
        applyNoActionTitle()
        applySameAsOtherApps()
        applyShowInTitles()
    }

    /// "Click", "Double Click", "Hold" after a separator, when the owner hears of them (a
    /// row of Buttons or of an app's Buttons). Hidden for a trigger without kinds.
    private func appendPressKindItems(to menu: NSMenu) {
        pressKindItems = []
        pressKindSeparator = nil
        guard onPressKindChosen != nil, use == .binding else { return }
        let offersKinds = ButtonPressKind.isOffered(for: binding.triggerEvent)
        let separator = NSMenuItem.separator()
        separator.isHidden = !offersKinds
        menu.addItem(separator)
        pressKindSeparator = separator
        for (index, kind) in ButtonPressKind.allCases.enumerated() {
            let item = NSMenuItem(title: kind.localizedName, action: #selector(pressKindSelected(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.isHidden = !offersKinds
            menu.addItem(item)
            pressKindItems.append(item)
        }
    }

    @objc func pressKindSelected(_ sender: NSMenuItem) {
        let kinds = ButtonPressKind.allCases
        guard kinds.indices.contains(sender.tag) else { return }
        refreshActionDisplay()
        onPressKindChosen?(kinds[sender.tag])
    }

    private func appendTrailingItem(to menu: NSMenu) {
        guard let trailingItem else { return }
        trailingItem.menu?.removeItem(trailingItem)
        menu.addItem(.separator())
        menu.addItem(trailingItem)
    }

    /// "Show in Gestures" (`paneKey`), or on an app's page that app's part: "Show in
    /// Safari › Gestures" (`application`: the app's name). Places are named as the sidebar
    /// and the page's segments name them.
    static func showInTitle(paneKey: String, part: ApplicationPagePart, application: String?) -> String {
        guard let application else { return NSLocalizedString(paneKey, comment: "") }
        return String(format: NSLocalizedString("buttons-show-in-app-part", comment: ""), application, part.title)
    }

    private func applyShowInTitles() {
        gestureSettingsItem?.title = Self.showInTitle(
            paneKey: "buttons-show-gesture-settings", part: .gestures, application: showsInApplication
        )
        ringSettingsItem?.title = Self.showInTitle(
            paneKey: "buttons-show-ring-settings", part: .ring, application: showsInApplication
        )
    }

    /// The item that clears the action ("No Action", or "Default").
    var noActionItem: NSMenuItem? {
        return menu?.items.dropFirst().first {
            $0.action == #selector(shortcutSelected(_:)) && $0.representedObject == nil
        }
    }

    /// What the pull-down and its item say without an action: "Default (Back)", "Default",
    /// or "No Action" (`defaultOutcome`).
    var defaultTitle: String {
        return defaultOutcome.title
    }

    private func applyNoActionTitle() {
        noActionItem?.title = offersDefault ? defaultTitle : NSLocalizedString("unbound", comment: "")
    }

    /// What the "Same as Other Apps (…)" item carries.
    static let sameAsOtherAppsMarker = "same-as-other-apps"

    /// "Same as Other Apps (…)", while there is one.
    var sameAsOtherAppsItem: NSMenuItem? {
        return menu?.items.first { $0.representedObject as? String == Self.sameAsOtherAppsMarker }
    }

    /// Puts "Same as Other Apps (…)" and a separator before "Default", or takes them away.
    private func applySameAsOtherApps() {
        guard let menu else { return }
        if let item = sameAsOtherAppsItem {
            let index = menu.index(of: item)
            if let title = sameAsOtherAppsTitle {
                item.title = title
                return
            }
            menu.removeItem(at: index + 1)  // (its separator)
            menu.removeItem(at: index)
            return
        }
        guard let title = sameAsOtherAppsTitle, let noAction = noActionItem else { return }
        let item = NSMenuItem(title: title, action: #selector(sameAsOtherAppsChosen(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = Self.sameAsOtherAppsMarker
        let index = menu.index(of: noAction)
        menu.insertItem(.separator(), at: index)
        menu.insertItem(item, at: index)
    }

    @objc func sameAsOtherAppsChosen(_ sender: NSMenuItem) {
        // (The row goes; until then it shows what it had.)
        refreshActionDisplay()
        onSameAsOtherApps?()
    }

    /// "Default (Back)" with the parenthesis in grey, in `font`; nil for a title without
    /// one. The plain text is the same, for VoiceOver.
    static func defaultAttributedTitle(_ title: String, font: NSFont) -> NSAttributedString? {
        let base = NSLocalizedString("buttons-default", comment: "")
        guard title.count > base.count, title.hasPrefix(base) else { return nil }
        let text = NSMutableAttributedString(string: title, attributes: [.font: font])
        let rest = NSRange(title.index(title.startIndex, offsetBy: base.count)..<title.endIndex, in: title)
        text.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: rest)
        return text
    }

    /// The "Gesture Navigation" item of the menu.
    var gestureNavigationItem: NSMenuItem? {
        return menu?.items.first {
            ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == SystemShortcut.mouseGestureNavigation.identifier
        }
    }

    /// "Show in Gestures", shown while Gesture Navigation is the action.
    var gestureSettingsItem: NSMenuItem? {
        return menu?.items.first { $0.representedObject as? String == ShortcutManager.MenuMarker.gestureSettings }
    }

    /// "Own Gestures…", shown while Gesture Navigation is a mouse button's action.
    var ownGesturesItem: NSMenuItem? {
        return menu?.items.first { $0.representedObject as? String == ShortcutManager.MenuMarker.ownGestures }
    }

    /// "Show in Shortcut Ring", shown while the Shortcut Ring is the action.
    var ringSettingsItem: NSMenuItem? {
        return menu?.items.first { $0.representedObject as? String == ShortcutManager.MenuMarker.ringSettings }
    }

    /// "Run Shortcut", the item whose submenu lists the shortcuts.
    var runShortcutItem: NSMenuItem? {
        return menu?.items.first { $0.representedObject as? String == ShortcutManager.MenuMarker.runShortcut }
    }

    /// The submenu of "Run Shortcut".
    var runShortcutMenu: RunShortcutMenu? {
        return runShortcutItem?.submenu as? RunShortcutMenu
    }

    /// The name of the shortcut the row runs; nil when it runs none.
    var shortcutName: String? {
        guard let target = binding.openTarget, target.kind == .shortcut else { return nil }
        return target.path
    }

    /// The address the row opens; nil when it opens none.
    var webAddress: String? {
        guard let target = binding.openTarget, target.kind == .url else { return nil }
        return target.path
    }

    private var isLogitechTrigger: Bool {
        return binding.triggerEvent.type == .mouse && LogiCenter.shared.isLogiCode(binding.triggerEvent.code)
    }

    var isGestureNavigationBound: Bool {
        guard case .namedShortcut(let shortcut) = CellActionState(binding: binding) else { return false }
        return shortcut.identifier == SystemShortcut.mouseGestureNavigation.identifier
    }

    var isShortcutRingBound: Bool {
        guard case .namedShortcut(let shortcut) = CellActionState(binding: binding) else { return false }
        return shortcut.identifier == SystemShortcut.shortcutRing.identifier
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        editButton.removeFromSuperview()
        guard ownWidth == nil, let row = superview as? PreferencesGroupRow else { return }
        editButton.isBordered = false
        editButton.imagePosition = .imageOnly
        editButton.contentTintColor = .secondaryLabelColor
        editButton.target = self
        editButton.action = #selector(editPressed(_:))
        // (At the press: the popover that is open closes for the same click.)
        editButton.sendAction(on: .leftMouseDown)
        editButton.translatesAutoresizingMaskIntoConstraints = false
        // (Before the pull-down for VoiceOver and Tab, as it stands.)
        row.addSubview(editButton, positioned: .below, relativeTo: self)
        let editEnd = editButton.trailingAnchor.constraint(equalTo: leadingAnchor, constant: -Self.editSpacing - signRoom)
        self.editEnd = editEnd
        NSLayoutConstraint.activate([
            editEnd,
            editButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            editButton.widthAnchor.constraint(equalToConstant: Self.editSide),
            editButton.heightAnchor.constraint(equalToConstant: Self.editSide),
        ])
        showEditButton()
    }

    override var isEnabled: Bool {
        didSet { editButton.isEnabled = isEnabled }
    }

    /// "Edit" is there while the row holds recorded keys and says so.
    private func showEditButton() {
        guard let row = editButton.superview as? PreferencesGroupRow else { return }
        let shows = holdsRecordedKeys && face == nil
        editButton.isHidden = !shows
        let name = String(format: NSLocalizedString("buttons-edit-row", comment: ""), row.title)
        editButton.toolTip = name
        editButton.setAccessibilityLabel(name)
        // (The title gives the room, the pull-down keeps its width: the name and the keys.)
        row.controlReserve = shows ? Self.editSide + Self.editSpacing : 0
    }

    @objc private func editPressed(_ sender: NSButton) {
        if let detailsPopover {
            detailsPopover.hide()
        } else {
            openShortcutDetails()
        }
    }

    /// Puts the action into the title (item 0).
    func refreshActionDisplay() {
        showEditButton()
        guard let titleItem = menu?.items.first else { return }
        if let face, !isCustomRecordingActive || inlineKeys != nil {
            // A sentence in place of the action: no picture, nothing in grey.
            titleItem.attributedTitle = nil
            titleItem.title = face
            titleItem.image = nil
            toolTip = note
            applyNoteAsHelp()
            synchronizeTitleAndSelectedItem()
            return
        }
        var presentation = resolver.resolve(state: actionState)
        let font = self.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let showsDefault = offersDefault && presentation.kind == .unbound
        if showsDefault {
            presentation = ActionPresentation(kind: .unbound, title: defaultTitle)
        }
        // (A named keyboard shortcut: its name, then its keys in grey; "Default (Back)": the
        // parenthesis in grey. The plain title holds it all, for VoiceOver.)
        titleItem.title = presentation.plainTitle
        titleItem.attributedTitle = showsDefault
            ? Self.defaultAttributedTitle(presentation.title, font: font)
            : presentation.attributedTitle(font: font)
        // What "Default" does, in a sentence, where that is certain: the line under the row
        // said it before.
        let defaultSentence = showsDefault ? defaultEffect.map { NSLocalizedString($0.defaultExplanationKey, comment: "") } : nil
        toolTip = defaultSentence ?? note ?? wholeTitleIfCut(titleItem)
        applyNoteAsHelp()
        if let image = presentation.image {
            let sized = image.copy() as? NSImage ?? image
            sized.size = NSSize(width: Self.imageSize, height: Self.imageSize)
            titleItem.image = sized
        } else if let glyph = presentation.glyph {
            titleItem.image = ShortcutIconSet.image(of: .character(glyph), side: Self.imageSize)
        } else {
            titleItem.image = presentation.symbolName.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        }
        synchronizeTitleAndSelectedItem()
    }

    /// The whole title, where the pull-down has no room for it; nil where it has.
    private func wholeTitleIfCut(_ item: NSMenuItem) -> String? {
        let font = self.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let title = item.attributedTitle ?? NSAttributedString(string: item.title, attributes: [.font: font])
        let room = (ownWidth ?? Self.width(for: use)) - (item.image == nil ? Self.besidesTitle : Self.besidesTitleAndSymbol)
        return title.size().width > room ? item.title : nil
    }

    /// VoiceOver's help is the note while there is one. Set at every refresh: the row the
    /// pull-down sits in gives its controls the row's line as help, and none for a row
    /// without a line, whenever its texts are set. Without a note the row's help stays.
    private func applyNoteAsHelp() {
        if let note {
            setAccessibilityHelp(note)
            givesNoteAsHelp = true
        } else if givesNoteAsHelp {
            setAccessibilityHelp(nil)
            givesNoteAsHelp = false
        }
    }

    /// "Keyboard Shortcut…": the title asks for a key, and the recorder starts.
    /// With `openPopover` (the details, whose keys were pressed) the recording uses that
    /// popover where it is open.
    func beginCustomShortcutSelection(startRecorder: Bool = true, in openPopover: KeyPopover? = nil) {
        let openPopover = openPopover ?? inlineKeys
        isCustomRecordingActive = true
        refreshActionDisplay()
        guard startRecorder else { return }
        // (After a menu the recorder waits a moment for it to close. What cancels the
        // recording meanwhile, or asks for another one, takes this start with it.)
        recorderStart += 1
        let start = recorderStart
        DispatchQueue.main.asyncAfter(deadline: .now() + (openPopover == nil || openPopover === inlineKeys ? 0.15 : 0)) { [weak self] in
            guard let self, self.isCustomRecordingActive, self.recorderStart == start else { return }
            // (Nothing is recorded after all: the prompt goes, the action shows again.)
            guard self.window != nil, self.startRecorder(in: openPopover) else {
                self.isCustomRecordingActive = false
                self.refreshActionDisplay()
                return
            }
        }
    }

    /// False: nothing is recorded (`KeyRecorder.startRecording`).
    private func startRecorder(in openPopover: KeyPopover?) -> Bool {
        if let startShortcutRecorder {
            startShortcutRecorder(self)
            return true
        }
        let recorder = customRecorder ?? KeyRecorder()
        recorder.delegate = self
        recorder.makePopover = { [weak self] in self?.makeDetailsPopover() ?? KeyPopover(forShortcut: true) }
        customRecorder = recorder
        return recorder.startRecording(from: self, mode: .adaptive, in: openPopover)
    }

    /// Ends a "Keyboard Shortcut…" recording that still waits for a key (the pane went
    /// away): the recorder closes and the action shows again. A key already caught is
    /// kept, and so are a name and an icon that were being set. "Open Web Address" closes
    /// as Cancel.
    func cancelShortcutRecording() {
        recorderStart += 1
        customRecorder?.stopRecording()
        detailsPopover?.hide()
        // ("Open Web Address" goes too, as Cancel.)
        if let popover = webAddressPopover {
            webAddressPopover = nil
            popover.onCancel = nil
            popover.hide()
        }
        guard isCustomRecordingActive, !isShortcutCaught else { return }
        isCustomRecordingActive = false
        refreshActionDisplay()
    }

    // MARK: The name and icon of a recorded shortcut

    /// The row holds a recorded key combination, which can have a name and an icon.
    var holdsRecordedKeys: Bool {
        return ShortcutLabel.takes(action: binding.systemShortcutName)
    }

    /// The keys of a recorded combination as the key slot shows them.
    static func keyComponents(of action: String) -> [String] {
        guard let recorded = ButtonBinding.normalizedCustomBindingDescriptor(from: action) else { return [] }
        return InputEvent(
            type: recorded.type, code: recorded.code, modifiers: CGEventFlags(rawValue: recorded.modifiers),
            phase: .down, source: .hidPP, device: nil
        ).displayComponents
    }

    /// "Keyboard Shortcut…" on a row that already holds a recorded key combination: the
    /// popover with its keys, its name and its icon. Nothing is recorded until the keys
    /// are pressed there ("Change").
    func openShortcutDetails() {
        guard holdsRecordedKeys, detailsPopover == nil else { return }
        let popover = makeDetailsPopover()
        adoptDetails(popover)
        presentShortcutDetails(popover, self, Self.keyComponents(of: binding.systemShortcutName), binding.label)
    }

    /// Shows the details at the pull-down. Tests replace it: nothing opens.
    var presentShortcutDetails: (KeyPopover, NSView, [String], ShortcutLabel?) -> Void = { popover, anchor, keys, label in
        guard anchor.window != nil else { return }
        popover.showDetails(at: anchor, keys: keys, label: label)
    }

    private func adoptDetails(_ popover: KeyPopover) {
        detailsPopover = popover
        popover.onRecordAgain = { [weak self, weak popover] in
            guard let self, let popover, self.detailsPopover === popover else { return }
            // What was typed so far stays with the row, whatever the recording brings.
            self.storeLabel(popover.editedLabel)
            self.beginCustomShortcutSelection(in: popover)
        }
        popover.onClose = { [weak self, weak popover] in
            guard let self, let popover, self.detailsPopover === popover else { return }
            self.detailsPopover = nil
            // (A popover that closes while keys are recorded into it has nothing new.)
            guard popover.isShowingDetails else { return }
            self.storeLabel(popover.editedLabel)
        }
    }

    /// Gives the recorded shortcut `label` (nil: none) and tells the pane, when that is a
    /// change.
    private func storeLabel(_ label: ShortcutLabel?) {
        guard holdsRecordedKeys, label != binding.label else { return }
        configure(with: binding.labelled(label))
        onCustomShortcutRecorded?(binding.systemShortcutName, binding.label)
    }

    /// Stores the shortcut a recording caught, once: the row shows it and the pane hears
    /// of it. Other keys keep the name and icon the row had; anything else drops them.
    private func storeCaughtShortcut() {
        guard let actionName = caughtAction else { return }
        caughtAction = nil
        isCustomRecordingActive = false
        isShortcutCaught = false
        let old = binding
        let recorded = ButtonBinding(
            id: old.id,
            triggerEvent: old.triggerEvent,
            systemShortcutName: actionName,
            isEnabled: true,
            createdAt: old.createdAt,
            label: old.label
        )
        configure(with: recorded)
        onCustomShortcutRecorded?(actionName, recorded.label)
    }

    // MARK: Menu

    @objc func shortcutSelected(_ sender: NSMenuItem) {
        // A shortcut of "Run Shortcut".
        if let choice = sender.representedObject as? RunShortcutChoice {
            choose(.shortcut(named: choice.name))
            return
        }
        switch sender.representedObject as? String {
        case ShortcutManager.MenuMarker.openTarget?:
            refreshActionDisplay()
            onOpenTargetSelectionRequested?()
            return
        case ShortcutManager.MenuMarker.openAddress?:
            refreshActionDisplay()
            if let onWebAddressRequested {
                onWebAddressRequested()
            } else {
                beginWebAddress()
            }
            return
        case ShortcutManager.MenuMarker.runShortcut?:
            // (The item only holds the submenu.)
            refreshActionDisplay()
            return
        case ShortcutManager.MenuMarker.keyboardShortcut?:
            // Keys that are there already: their name and icon first, other keys from there.
            if holdsRecordedKeys {
                refreshActionDisplay()
                // (Fields that are in sight already are all there is to open.)
                if inlineKeys == nil { openShortcutDetails() }
            } else {
                beginCustomShortcutSelection()
            }
            return
        case ShortcutManager.MenuMarker.gestureSettings?:
            refreshActionDisplay()
            onGestureSettingsRequested?()
            return
        case ShortcutManager.MenuMarker.ownGestures?:
            refreshActionDisplay()
            onOwnGesturesRequested?()
            return
        case ShortcutManager.MenuMarker.ringSettings?:
            refreshActionDisplay()
            onRingSettingsRequested?()
            return
        default:
            break
        }
        // A listed action, or nil: No Action.
        let shortcut = sender.representedObject as? SystemShortcut.Shortcut
        let old = binding
        configure(with: ButtonBinding(
            id: old.id,
            triggerEvent: old.triggerEvent,
            systemShortcutName: shortcut?.identifier ?? "",
            isEnabled: shortcut != nil,
            createdAt: old.createdAt,
            // (Gesture Navigation chosen again keeps the button's own; any other action has none.)
            gestures: old.gestures
        ))
        onShortcutSelected?(shortcut)
    }

    // MARK: Open Web Address and Run Shortcut

    /// "Open Web Address…": the popover at the pull-down, with the address the row opens
    /// now. Done stores the address it shows.
    func beginWebAddress() {
        webAddressPopover?.onCancel = nil
        webAddressPopover?.hide()
        let popover = WebAddressPopover()
        webAddressPopover = popover
        popover.onCommit = { [weak self, weak popover] url in
            guard let self, let popover, self.webAddressPopover === popover else { return }
            self.webAddressPopover = nil
            self.choose(.address(url))
        }
        popover.onCancel = { [weak self, weak popover] in
            guard let self, let popover, self.webAddressPopover === popover else { return }
            self.webAddressPopover = nil
        }
        presentWebAddress(popover, self, webAddress)
    }

    /// The row shows `payload` and the owner hears of it.
    private func choose(_ payload: OpenTargetPayload) {
        let old = binding
        configure(with: ButtonBinding(
            id: old.id, triggerEvent: old.triggerEvent, openTarget: payload, isEnabled: true, createdAt: old.createdAt
        ))
        onOpenTargetChosen?(payload)
    }

    func menuWillOpen(_ menu: NSMenu) {
        ShortcutManager.addSymbols(to: menu)
        tickShownAction(in: menu)
        enableKeyEquivalents(in: menu)
    }

    // MARK: The tick

    /// The item of what the row shows, and the category it sits in (nil: the menu's own
    /// level); nil when the menu has none. A listed action is its item; recorded keys
    /// "Keyboard Shortcut…", unless they read as a listed action (no name of their own);
    /// an app or a file "Open App or File…", an address "Open Web Address…", a shortcut
    /// "Run Shortcut" (which gets the dash: its submenu ticks the shortcut); Gesture
    /// Navigation and the Shortcut Ring their own items; no action "Default" or "No
    /// Action". "Same as Other Apps (…)" never.
    var shownActionItem: (item: NSMenuItem, category: NSMenuItem?)? {
        guard let menu else { return nil }
        // (What is stored: a recording that waits for a key changes nothing yet.)
        let state = CellActionState(binding: binding)
        if resolver.resolve(state: state).kind == .unbound {
            return noActionItem.map { ($0, nil) }
        }
        switch state {
        case .unbound, .recordingPrompt:
            return noActionItem.map { ($0, nil) }
        case .namedShortcut(let shortcut):
            return Self.item(of: shortcut.identifier, in: menu)
        case .customBinding(let name, let label):
            if label == nil, let shortcut = SystemShortcut.action(shownForBindingName: name),
               let listed = Self.item(of: shortcut.identifier, in: menu) {
                return listed
            }
            return Self.item(marked: ShortcutManager.MenuMarker.keyboardShortcut, in: menu)
        case .openTarget(let target):
            switch target.kind {
            case .url:
                return Self.item(marked: ShortcutManager.MenuMarker.openAddress, in: menu)
            case .shortcut:
                return Self.item(marked: ShortcutManager.MenuMarker.runShortcut, in: menu)
            case .application, .script, .file:
                return Self.item(marked: ShortcutManager.MenuMarker.openTarget, in: menu)
            }
        }
    }

    /// Clears every state, then ticks what the row shows and puts the dash on its category.
    /// An item that holds a submenu ("Run Shortcut") gets the dash, not the tick.
    private func tickShownAction(in menu: NSMenu) {
        Self.clearStates(in: menu)
        // How the row's button is pressed: its own kind of the three.
        let kind = binding.triggerEvent.pressKind
        for (item, itemKind) in zip(pressKindItems, ButtonPressKind.allCases) {
            item.state = itemKind == kind ? .on : .off
        }
        ownGesturesItem?.state = binding.gestures == nil ? .off : .on
        guard let shown = shownActionItem else { return }
        shown.item.state = shown.item.submenu == nil ? .on : .mixed
        shown.category?.state = .mixed
    }

    private static func clearStates(in menu: NSMenu) {
        for item in menu.items {
            item.state = .off
            if let submenu = item.submenu {
                clearStates(in: submenu)
            }
        }
    }

    /// The first item that binds `identifier` (after the title), at the menu's level or in
    /// a category.
    private static func item(of identifier: String, in menu: NSMenu) -> (item: NSMenuItem, category: NSMenuItem?)? {
        for item in menu.items.dropFirst() {
            if (item.representedObject as? SystemShortcut.Shortcut)?.identifier == identifier {
                return (item, nil)
            }
            if let found = item.submenu?.items.first(where: {
                ($0.representedObject as? SystemShortcut.Shortcut)?.identifier == identifier
            }) {
                return (found, item)
            }
        }
        return nil
    }

    private static func item(marked marker: String, in menu: NSMenu) -> (item: NSMenuItem, category: NSMenuItem?)? {
        return menu.items.first { $0.representedObject as? String == marker }.map { ($0, nil) }
    }

    func menuDidClose(_ menu: NSMenu) {
        disableKeyEquivalents(in: menu)
    }

    private func enableKeyEquivalents(in menu: NSMenu) {
        for item in menu.items {
            if let shortcut = item.representedObject as? SystemShortcut.Shortcut {
                let keyEquivalent = shortcut.keyEquivalent
                item.keyEquivalent = keyEquivalent.keyEquivalent
                item.keyEquivalentModifierMask = keyEquivalent.modifierMask
            }
            if let submenu = item.submenu {
                enableKeyEquivalents(in: submenu)
            }
        }
    }

    private func disableKeyEquivalents(in menu: NSMenu) {
        for item in menu.items {
            item.keyEquivalent = ""
            item.keyEquivalentModifierMask = []
            if let submenu = item.submenu {
                disableKeyEquivalents(in: submenu)
            }
        }
    }
}

// MARK: - Recording a keyboard shortcut

extension ButtonActionPullDown: KeyRecorderDelegate {

    func onRecordingStarted(_ recorder: KeyRecorder) {
        isCustomRecordingActive = true
        isShortcutCaught = false
        refreshActionDisplay()
    }

    func onRecordingStopped(_ recorder: KeyRecorder, didRecord: Bool) {
        guard !didRecord else { return }
        isCustomRecordingActive = false
        refreshActionDisplay()
    }

    func onEventRecorded(_ recorder: KeyRecorder, didRecordEvent event: InputEvent, isDuplicate: Bool) {
        guard !isDuplicate else {
            // The button itself: the prompt stays while the recorder says so, then the
            // action shows again.
            DispatchQueue.main.asyncAfter(deadline: .now() + KeyRecorder.recordingFeedbackDelay(isDuplicate: true)) { [weak self] in
                self?.isCustomRecordingActive = false
                self?.refreshActionDisplay()
            }
            return
        }
        caughtAction = Self.bindingName(forRecorded: event, keepsKeys: binding.label?.name != nil)
        isShortcutCaught = true
        DispatchQueue.main.asyncAfter(deadline: .now() + KeyRecorder.recordingFeedbackDelay(isDuplicate: false)) { [weak self] in
            self?.storeCaughtShortcut()
        }
    }

    /// The recording is over and caught something. A key combination that can have a
    /// name and an icon keeps the popover: it goes on to ask for them. Everything else (a
    /// listed action, a mouse button) lets it close. A popover that is gone already (the
    /// user clicked elsewhere during the moment of feedback) is not brought back.
    func takesPopover(_ recorder: KeyRecorder, _ popover: KeyPopover) -> Bool {
        storeCaughtShortcut()
        guard popover !== inlineKeys, popover.isOpen, holdsRecordedKeys else { return false }
        adoptDetails(popover)
        popover.turnToDetails(label: binding.label)
        return true
    }

    /// Other keys were asked for and none came: the popover of the row's keys stays with
    /// them. (One that is closed already is not brought back.)
    func keepsPopover(_ recorder: KeyRecorder, _ popover: KeyPopover) -> Bool {
        guard popover !== inlineKeys, detailsPopover === popover, popover.isOpen, holdsRecordedKeys else { return false }
        popover.turnBackToDetails(keys: Self.keyComponents(of: binding.systemShortcutName))
        return true
    }

    /// What a place of the Shortcut Ring cannot run is refused when it is pressed, not
    /// taken and then dropped: a mouse button other than Back and Forward, a modifier key
    /// by itself. The same for a direction of Gesture Navigation, which runs what a place
    /// runs.
    private func isRefused(_ event: InputEvent) -> Bool {
        return use.recordsWhatARingPlaceRuns && !ShortcutRingPlace(action: Self.bindingName(forRecorded: event)).runs
    }

    /// For a place of the ring, or a direction, the recorder asks for what it takes.
    func waitingHint(_ recorder: KeyRecorder, mode: KeyRecordingMode) -> String? {
        switch use {
        case .binding: return nil
        case .ringPlace: return NSLocalizedString("ring-recorder-waiting", comment: "")
        case .gesture: return NSLocalizedString("gesture-recorder-waiting", comment: "")
        }
    }

    /// Why a press is refused: what a place or a direction cannot run; or the row's own
    /// button or key, which cannot be its own shortcut (the popover's "Already has an
    /// action" is not the reason, and not true of a row that has none).
    func refusalHint(_ recorder: KeyRecorder, event: InputEvent) -> String? {
        if isRefused(event) {
            return NSLocalizedString(use == .ringPlace ? "ring-recorder-refused" : "gesture-recorder-refused", comment: "")
        }
        guard !validateRecordedEvent(recorder, event: event) else { return nil }
        let isKey = binding.triggerEvent.type == .keyboard
        return NSLocalizedString(isKey ? "buttons-recorder-own-key" : "buttons-recorder-own-button", comment: "")
    }

    /// The button cannot be its own shortcut.
    func validateRecordedEvent(_ recorder: KeyRecorder, event: InputEvent) -> Bool {
        if isRefused(event) { return false }
        let recorded = RecordedEvent(from: event)
        let trigger = binding.triggerEvent
        return (recorded.standardMouseAliasTriggerIfAvailable() ?? recorded)
            != (trigger.standardMouseAliasTriggerIfAvailable() ?? trigger)
    }

    /// The stored name of a recorded shortcut: a listed action when it is one in every app
    /// (`SystemShortcut.action(shownForBindingName:)`), else the keys. `keepsKeys`: the
    /// shortcut has a name of the user's own, which a listed action could not have; other keys
    /// for it stay keys, and the name and the icon stay with them.
    static func bindingName(forRecorded event: InputEvent, keepsKeys: Bool = false) -> String {
        let customName = ButtonBinding.normalizedCustomBindingName(from: event)
        if keepsKeys, ShortcutLabel.takes(action: customName) { return customName }
        if let shortcut = SystemShortcut.action(shownForBindingName: customName) {
            return shortcut.identifier
        }
        return customName
    }
}
