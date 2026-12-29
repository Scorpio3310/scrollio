//
//  ShortcutRingCardView.swift
//  Scrollio
//  The Shortcut Ring's card in Settings, in its pane and on an app's page: the ring as it
//  opens at the pointer (`ShortcutRingArtwork`), the name of each shortcut beside its drop,
//  a line that says what can be done, and the row of colors under a hairline. It is where
//  the ring is edited: a click on a drop, or Return or Space while it has the keyboard, and
//  that place opens beside the ring (`RingPlaceEditorView`): the ring slides to the left,
//  its names go, the fields come. Dragging a drop onto another swaps the two; the secondary
//  click offers "Swap With" and "Clear" (`RingPlaceMenu`).
//
//  Every drop is an element of its own for the keyboard and VoiceOver (`RingDropView`): the
//  place, what it holds, and the arrows go round. A place that is pointed at grows and moves
//  outwards, as in the ring on the screen; an empty one is a dashed circle with a plus.
//
//  An app that uses the general ring shows that one, still and not to be edited, and the
//  footer says where it comes from. The card is as high in every state: nothing under it
//  ever moves. With "Reduce motion" what slides and grows is there at once.
//

import Cocoa

/// Tells the rest of a double-click from a click. AppKit hands it to the view that got the
/// first click, wherever that has moved. (A first click that only brought the window to the
/// front was not the view's: then the second one counts.)
struct RingClicks {
    private var last: TimeInterval?

    /// Whether `event`, a mouse-down, only goes on with the click before.
    mutating func goesOn(_ event: NSEvent) -> Bool {
        defer { last = event.timestamp }
        guard event.clickCount > 1, let last else { return false }
        return event.timestamp - last < NSEvent.doubleClickInterval + 0.2
    }
}

/// One place of the ring, drawn and to be pressed. The view is larger than its drop: room
/// for it to grow and for its shadow. Clicks are the ring's (`RingEditorStageView`).
final class RingDropView: NSView {

    let place: Int
    var content = ShortcutRingFace.Place.empty {
        didSet { needsDisplay = true }
    }
    var isEditable = true {
        didSet {
            guard isEditable != oldValue else { return }
            setAccessibilityEnabled(isEditable)
            needsDisplay = true
        }
    }
    /// How far the drop is grown and moved outwards.
    @objc dynamic var lit: CGFloat = 0 {
        didSet { needsDisplay = true }
    }
    /// Another drop is held over it.
    var isDropTarget = false {
        didSet { needsDisplay = true }
    }
    var onPress: (() -> Void)?
    var onMenu: (() -> NSMenu?)?
    /// An arrow: to the next place clockwise (1) or to the one before (-1).
    var onStep: ((Int) -> Void)?
    /// It took the keyboard, or lost it.
    var onFocus: ((Bool) -> Void)?
    /// The keyboard's outline shows once a key was used, not after a click.
    var showsFocus = false {
        didSet { focusRingType = showsFocus ? .default : .none }
    }
    /// The one drop Tab stops at.
    var isTabStop = false

    static let scale = RingEditorStageView.ringScale
    /// A lit drop is this much larger: less than on the screen, where no names stand beside it.
    static let growth: CGFloat = 1.2
    static let side = ceil(
        (ShortcutRingGeometry.placeDiameter * growth + 2 * ShortcutRingDrops.litPush) * scale
    ) + 24

    init(place: Int) {
        self.place = place
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        focusRingType = .none
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(ShortcutRingPlaceName.localized(place))
    }

    required init?(coder: NSCoder) {
        fatalError("RingDropView is built in code")
    }

    override class func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? {
        return key == "lit" ? CABasicAnimation() : super.defaultAnimation(forKey: key)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { return nil }

    /// The drop as it is drawn now, in this view.
    var circle: NSRect {
        let ray = ShortcutRingGeometry.offset(ofPlace: place, radius: ShortcutRingDrops.litPush * lit * Self.scale)
        let side = ShortcutRingGeometry.placeDiameter * Self.scale * (1 + (Self.growth - 1) * lit)
        return NSRect(x: bounds.midX + ray.x - side / 2, y: bounds.midY - ray.y - side / 2, width: side, height: side)
    }

    override func draw(_ dirtyRect: NSRect) {
        let circle = self.circle
        if content.isEmpty, isEditable {
            let dashed = NSBezierPath(ovalIn: circle.insetBy(dx: 1, dy: 1))
            dashed.lineWidth = 1.5
            dashed.setLineDash([4, 3], count: 2, phase: 0)
            (lit > 0.5 ? NSColor.secondaryLabelColor : NSColor.tertiaryLabelColor).setStroke()
            dashed.stroke()
            if let plus = ShortcutRingArtwork.symbolImage(named: "plus", pointSize: 13 * Self.scale, colour: .secondaryLabelColor) {
                plus.draw(in: NSRect(
                    x: circle.midX - plus.size.width / 2, y: circle.midY - plus.size.height / 2,
                    width: plus.size.width, height: plus.size.height
                ))
            }
        } else {
            var style = ShortcutRingArtwork.Style()
            style.backdrop = .drawn
            style.scale = Self.scale
            style.increasesContrast = PreferencesGroupedForm.isHighContrast(effectiveAppearance)
            ShortcutRingArtwork.drawPlace(
                content, lit: lit, growth: Self.growth, middle: CGPoint(x: circle.midX, y: circle.midY), style: style
            )
        }
        if isDropTarget {
            let around = NSBezierPath(ovalIn: circle.insetBy(dx: -3.5, dy: -3.5))
            around.lineWidth = 2
            around.setLineDash([5, 3], count: 2, phase: 0)
            NSColor.controlAccentColor.setStroke()
            around.stroke()
        }
    }

    // MARK: The keyboard

    override var acceptsFirstResponder: Bool { return isEditable }

    override var canBecomeKeyView: Bool {
        return isEditable && isTabStop && NSApp.isFullKeyboardAccessEnabled && !isHiddenOrHasHiddenAncestor
    }

    override func becomeFirstResponder() -> Bool {
        onFocus?(true)
        // Tab brought it here (a click sets this off again).
        if let event = NSApp.currentEvent, event.type == .keyDown { showsFocus = true }
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        showsFocus = false
        onFocus?(false)
        return super.resignFirstResponder()
    }

    override func drawFocusRingMask() {
        NSBezierPath(ovalIn: circle).fill()
    }

    override var focusRingMaskBounds: NSRect { return circle }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 49, 36, 76: // Space, Return, Enter
            onPress?()
        case 124, 125: // right, down
            onStep?(1)
        case 123, 126: // left, up
            onStep?(-1)
        default:
            super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        return onMenu?()
    }

    /// The drop itself, not the room around it.
    override func accessibilityFrame() -> NSRect {
        guard let window else { return super.accessibilityFrame() }
        return window.convertToScreen(convert(circle, to: nil))
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEditable, let onPress else { return false }
        onPress()
        return true
    }

    override func accessibilityPerformShowMenu() -> Bool {
        guard isEditable, let menu = onMenu?() else { return false }
        menu.popUp(positioning: nil, at: NSPoint(x: circle.minX, y: circle.minY - 4), in: self)
        return true
    }
}

/// The ring's middle: at rest, with the app's icon in an app's own ring.
private final class RingHubView: NSView {

    var appIcon: NSImage? {
        didSet {
            guard appIcon !== oldValue else { return }
            needsDisplay = true
        }
    }
    var reducesTransparency: () -> Bool = { false }

    override func hitTest(_ point: NSPoint) -> NSView? { return nil }

    override func draw(_ dirtyRect: NSRect) {
        var style = ShortcutRingArtwork.Style()
        style.backdrop = .drawn
        style.scale = RingEditorStageView.ringScale
        style.increasesContrast = PreferencesGroupedForm.isHighContrast(effectiveAppearance)
        style.reducesTransparency = appIcon != nil && reducesTransparency()
        let hub = ShortcutRingDrops.settled(filled: []).hub
        ShortcutRingArtwork.draw(
            ShortcutRingFace(places: []), drops: ShortcutRingDrops.Frame(places: [], hub: hub), title: nil,
            centre: CGPoint(x: bounds.midX, y: bounds.midY), style: style, appIcon: appIcon
        )
    }
}

/// The ring of the card: the hub and the eight drops. It takes the clicks and the drags.
final class RingEditorStageView: NSView {

    /// The ring is drawn this much smaller than on screen.
    static let ringScale: CGFloat = 0.86
    /// Room for a drop that is lit, whichever.
    static let side: CGFloat = 216
    /// A press that moves this far is a drag.
    static let dragDistance: CGFloat = 5

    let drops = (0..<ShortcutRingSettings.placeCount).map { RingDropView(place: $0) }
    private let hub = RingHubView()

    var isEditable = true {
        didSet {
            drops.forEach { $0.isEditable = isEditable }
            if !isEditable { pointed = nil }
        }
    }
    /// The place that is open beside the ring: it stays lit, the others are faint.
    private(set) var selected: Int?
    /// The place under the pointer.
    private(set) var pointed: Int?
    /// The place that is dragged, and the one under it.
    private(set) var dragged: Int?
    private(set) var target: Int?

    var onPress: ((Int) -> Void)?
    var onSwap: ((Int, Int) -> Void)?
    var menuForPlace: ((Int) -> NSMenu?)?
    var prefersReducedMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Shows the menu of a Control-click that arrives as a click. The menu runs until it
    /// closes, so tests replace it.
    var presentContextMenu: (NSMenu, NSEvent, NSView) -> Void = { menu, event, view in
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    private var pressed: (place: Int, at: NSPoint)?
    private var clicks = RingClicks()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        hub.frame = bounds
        addSubview(hub)
        for drop in drops {
            // (The place, not the drop: a drop must not hold itself.)
            let place = drop.place
            drop.frame.origin = home(of: place)
            addSubview(drop)
            drop.onPress = { [weak self] in self?.onPress?(place) }
            drop.onMenu = { [weak self] in self?.menuForPlace?(place) }
            drop.onStep = { [weak self] in self?.step($0, from: place) }
            drop.onFocus = { [weak self] focused in
                if focused { self?.setTabStop(place) }
                self?.showLit()
            }
        }
        setTabStop(0)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self
        ))
    }

    required init?(coder: NSCoder) {
        fatalError("RingEditorStageView is built in code")
    }

    /// The app's icon in the middle of the app's own ring.
    var appIcon: NSImage? {
        get { return hub.appIcon }
        set { hub.appIcon = newValue }
    }
    /// "Reduce transparency", under which the app's icon is not faint. Tests replace it.
    var reducesTransparency: () -> Bool {
        get { return hub.reducesTransparency }
        set { hub.reducesTransparency = newValue }
    }

    /// Where the drop of `place` rests, its middle.
    static func middle(ofPlace place: Int) -> NSPoint {
        let offset = ShortcutRingGeometry.offset(ofPlace: place)
        return NSPoint(x: side / 2 + offset.x * ringScale, y: side / 2 - offset.y * ringScale)
    }

    private func home(of place: Int) -> NSPoint {
        let middle = Self.middle(ofPlace: place)
        return NSPoint(x: middle.x - RingDropView.side / 2, y: middle.y - RingDropView.side / 2)
    }

    /// The drop of `place` as it rests, in this view.
    func dropRect(ofPlace place: Int) -> NSRect {
        let middle = Self.middle(ofPlace: place), side = ShortcutRingGeometry.placeDiameter * Self.ringScale
        return NSRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side)
    }

    /// The place at `point`: its drop, or what of its eighth of the ring is nearest to it;
    /// nil in the middle and beside the ring.
    func place(at point: NSPoint) -> Int? {
        let offset = CGPoint(x: (point.x - bounds.midX) / Self.ringScale, y: -(point.y - bounds.midY) / Self.ringScale)
        guard case .place(let place) = ShortcutRingGeometry.target(at: offset, centre: .zero),
              hypot(offset.x, offset.y) <= ShortcutRingGeometry.outerRadius, drops.indices.contains(place) else { return nil }
        return place
    }

    // MARK: Lighting

    func select(_ place: Int?) {
        selected = place
        if let place { setTabStop(place) }
        for drop in drops {
            drop.setAccessibilitySelected(drop.place == place)
        }
        showLit()
    }

    private func setTabStop(_ place: Int) {
        drops.forEach { $0.isTabStop = $0.place == place }
    }

    private var focused: Int? {
        guard let drop = window?.firstResponder as? RingDropView, drop.showsFocus, drops.contains(drop) else { return nil }
        return drop.place
    }

    /// The places that are grown: the open one, and the one pointed at.
    var litPlaces: Set<Int> {
        guard isEditable, dragged == nil else { return Set([selected].compactMap { $0 }) }
        return Set([selected, pointed].compactMap { $0 })
    }

    /// VoiceOver goes through the places as they are named, Top, Top Right, Right and on
    /// around, whichever of them lies over its neighbours (`showLit` sorts the views).
    override func accessibilityChildren() -> [Any]? {
        return drops
    }

    override func accessibilityChildrenInNavigationOrder() -> [any NSAccessibilityElementProtocol]? {
        return drops
    }

    private func showLit() {
        let lit = litPlaces
        let animates = window != nil && !prefersReducedMotion()
        for drop in drops {
            let amount: CGFloat = lit.contains(drop.place) ? 1 : 0
            let alpha: CGFloat = drop.place == dragged ? 0.45
                : selected == nil || lit.contains(drop.place) || drop.place == target || drop.place == focused ? 1 : 0.5
            guard drop.lit != amount || drop.alphaValue != alpha else { continue }
            if animates {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.18
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    drop.animator().lit = amount
                    drop.animator().alphaValue = alpha
                }
            } else {
                drop.lit = amount
                drop.alphaValue = alpha
            }
        }
        // What is grown lies over its neighbours.
        if let top = pointed ?? selected, subviews.last !== drops[top] {
            sortSubviews({ a, b, context in
                let top = Unmanaged<RingDropView>.fromOpaque(context!).takeUnretainedValue()
                return a === top ? .orderedDescending : b === top ? .orderedAscending : .orderedSame
            }, context: Unmanaged.passUnretained(drops[top]).toOpaque())
        }
    }

    // MARK: The pointer

    func point(at place: Int?) {
        guard isEditable, place != pointed else { return }
        pointed = place
        showLit()
    }

    override func mouseMoved(with event: NSEvent) {
        point(at: place(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        point(at: nil)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return false }

    override func mouseDown(with event: NSEvent) {
        // (The ring moved with the first click: another drop may lie under the pointer now.)
        guard !clicks.goesOn(event) else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard isEditable, let place = place(at: point) else { return super.mouseDown(with: event) }
        // A Control-click that arrives as a click is the secondary click all the same.
        if event.modifierFlags.contains(.control) {
            if let menu = menuForPlace?(place) { presentContextMenu(menu, event, self) }
            return
        }
        pressed = (place, point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pressed else { return super.mouseDragged(with: event) }
        let point = convert(event.locationInWindow, from: nil)
        if dragged == nil {
            guard hypot(point.x - pressed.at.x, point.y - pressed.at.y) >= Self.dragDistance,
                  !drops[pressed.place].content.isEmpty else { return }
            dragged = pressed.place
        }
        drag(to: point, from: pressed.at)
    }

    private func drag(to point: NSPoint, from start: NSPoint) {
        guard let dragged else { return }
        let home = home(of: dragged)
        drops[dragged].setFrameOrigin(NSPoint(x: home.x + point.x - start.x, y: home.y + point.y - start.y))
        let under = place(at: point).flatMap { $0 == dragged ? nil : $0 }
        guard under != target else { return showLit() }
        target = under
        drops.forEach { $0.isDropTarget = $0.place == under }
        showLit()
    }

    override func mouseUp(with event: NSEvent) {
        guard let pressed else { return super.mouseUp(with: event) }
        self.pressed = nil
        guard let from = dragged else {
            if place(at: convert(event.locationInWindow, from: nil)) == pressed.place {
                window?.makeFirstResponder(drops[pressed.place])
                drops[pressed.place].showsFocus = false
                onPress?(pressed.place)
            }
            return
        }
        let to = target
        endDrag()
        // (No pointer event tells where it is now: a drag sends its own.)
        point(at: place(at: convert(event.locationInWindow, from: nil)))
        if let to { onSwap?(from, to) }
    }

    /// The dragged drop is back in its place, whatever comes of it.
    private func endDrag() {
        guard let from = dragged else { return }
        dragged = nil
        target = nil
        drops.forEach { $0.isDropTarget = false }
        drops[from].setFrameOrigin(home(of: from))
        showLit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window == nil else { return }
        pressed = nil
        endDrag()
        pointed = nil
        showLit()
    }

    /// The secondary click: the menu of the place under it.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard isEditable, let place = place(at: convert(event.locationInWindow, from: nil)) else { return nil }
        return menuForPlace?(place)
    }

    // MARK: The arrows

    /// What an arrow does while a place is open: the next one opens (the pane's).
    var onStep: ((Int) -> Void)?

    private func step(_ by: Int, from place: Int) {
        let next = (place + by + drops.count) % drops.count
        focus(next)
        if selected != nil { onStep?(next) }
    }

    /// The drop of `place` has the keyboard, with the outline that says so.
    func focus(_ place: Int, showsFocus: Bool = true) {
        guard drops.indices.contains(place) else { return }
        window?.makeFirstResponder(drops[place])
        drops[place].showsFocus = showsFocus
        showLit()
    }
}

/// The name beside a drop; a click on it is one on the drop.
final class RingDropLabel: NSTextField {
    var onPress: (() -> Void)?
    /// Off while a place is open: the name fades, and the ring lies under it then.
    var takesClicks = true
    private var clicks = RingClicks()
    /// The whole name; what is shown of it is cut to its room (`fit`).
    var text = ""

    /// Shows as much of the name as `room` holds, and all of what stands behind it when the
    /// app or file is gone ("Quarterly Report 20… (unavailable)"); the room it takes.
    func fit(_ room: NSSize) -> NSSize {
        // (The cell counts no more lines than it shows: the text is measured by itself, in the
        // room the cell leaves it.)
        let inset: CGFloat = 8
        let attributes: [NSAttributedString.Key: Any] = [.font: font ?? NSFont.systemFont(ofSize: 12)]
        stringValue = OpenTargetMark.cut(text) { shown in
            NSAttributedString(string: shown, attributes: attributes).boundingRect(
                with: NSSize(width: room.width - inset, height: 10_000), options: .usesLineFragmentOrigin
            ).height <= room.height
        }
        let shown = cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: room.width, height: 1000)) ?? .zero
        return NSSize(width: min(ceil(shown.width), room.width), height: min(ceil(shown.height), room.height))
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return takesClicks ? super.hitTest(point) : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let onPress else { return super.mouseDown(with: event) }
        // (The rest of a double-click would close the place again.)
        if !clicks.goesOn(event) { onPress() }
    }
}

/// What stands under the ring's hairline. It takes no click while it fades and once it is
/// gone: the fields of the open place lie over it.
private final class RingFooterView: NSView {
    var takesClicks = true

    override func hitTest(_ point: NSPoint) -> NSView? {
        return takesClicks ? super.hitTest(point) : nil
    }
}

/// A hairline of the card.
private final class RingHairlineView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        PreferencesGroupedForm.hairlineColor.setFill()
        bounds.fill()
    }
}

final class ShortcutRingCardView: NSView {

    static let height: CGFloat = 334
    static let cornerRadius: CGFloat = 10
    static let footerHeight: CGFloat = 43
    /// Where the ring's fields begin while a place is open.
    static let editorLeft: CGFloat = 214
    static let slideDuration: TimeInterval = 0.3

    /// What the card shows of the ring.
    struct Content {
        var face = ShortcutRingFace(places: [])
        /// The names beside the drops; nil for a place that holds nothing.
        var names: [String?] = []
        /// What all places agree on.
        var paint = ShortcutRingPaint.none
        /// False: an app that uses the general ring.
        var isEditable = true
        /// A line under the ring in place of what can be done; nil: that.
        var note: String?
    }

    let stage = RingEditorStageView()
    let labels: [RingDropLabel]
    let tipLabel = NSTextField(wrappingLabelWithString: "")
    let colorLabel: NSTextField
    let colorRow: ShortcutRingColorRow
    /// "Shortcuts and colors come from Shortcut Ring." and "Show in Shortcut Ring".
    let sharedLabel: NSTextField
    let sharedButton: NSButton
    let editor: RingPlaceEditorView
    /// The hairline and what stands under it.
    private let footer = RingFooterView()
    private let editorHolder = NSView()

    private(set) var content = Content()
    private(set) var editedPlace: Int?
    var onShowSharedRing: (() -> Void)?
    /// Esc while a place is open, wherever in the card the keyboard is.
    var onCancel: (() -> Void)?
    /// The event being handled. Tests give theirs.
    var currentEvent: () -> NSEvent? = { NSApp.currentEvent }
    /// A place opened, closed or changed, and since then no click began: the rest of a
    /// double-click goes nowhere. The ring moves, and another drop, a name or a field would
    /// lie under the pointer by then. (Mostly AppKit gives it to the view of the first click,
    /// which leaves it alone; it asks anew when that view is hidden or gone.)
    private var holdsBackContinuedClicks = false
    /// Reduce Motion in System Settings › Accessibility. Tests replace it.
    var prefersReducedMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion } {
        didSet { stage.prefersReducedMotion = prefersReducedMotion }
    }

    private let width: CGFloat

    init(width: CGFloat) {
        self.width = width
        let text = { (key: String) in NSLocalizedString(key, comment: "") }
        labels = (0..<ShortcutRingSettings.placeCount).map { _ in RingDropLabel(labelWithString: "") }
        colorLabel = NSTextField(labelWithString: text("ring-color"))
        colorRow = ShortcutRingColorRow(offersEach: true, side: 20, gap: 7)
        sharedLabel = NSTextField(wrappingLabelWithString: text("ring-card-shared"))
        sharedButton = PreferencesGroupedForm.makePushButton(title: text("buttons-show-ring-settings"), target: nil, action: nil)
        editor = RingPlaceEditorView(width: width - Self.editorLeft)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        build()
        show(content)
        layOut()
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutRingCardView is built in code")
    }

    override var isFlipped: Bool { return true }

    override var intrinsicContentSize: NSSize {
        return NSSize(width: width, height: Self.height)
    }

    // MARK: Clicks and Esc

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        guard holdsBackContinuedClicks, hit != nil, let event = currentEvent(), event.type == .leftMouseDown else { return hit }
        guard event.clickCount > 1 else {
            holdsBackContinuedClicks = false
            return hit
        }
        return self
    }

    /// A continued click that was held back (`hitTest`) ends here.
    override func mouseDown(with event: NSEvent) {
        guard event.clickCount <= 1 else { return }
        super.mouseDown(with: event)
    }

    /// Esc from a drop, a button or any other control of the card that does not use it closes
    /// the open place. (Passed on it would leave an app's page, which waits for the key
    /// itself: `ApplicationDetailView.keyDown`.)
    override func keyDown(with event: NSEvent) {
        guard ApplicationDetailView.isEscape(event), editedPlace != nil, let onCancel else { return super.keyDown(with: event) }
        onCancel()
    }

    // MARK: Showing

    func show(_ content: Content) {
        self.content = content
        stage.isEditable = content.isEditable
        for (place, drop) in stage.drops.enumerated() {
            let name = content.names.indices.contains(place) ? content.names[place] : nil
            drop.content = content.face.places[place]
            // (The keys of a shortcut with a name of its own: the ring shows them in its middle.)
            let keys = drop.content.keys
            let whole = name.map { keys.isEmpty ? $0 : $0 + " " + keys }
            drop.setAccessibilityValue(whole ?? NSLocalizedString("unbound", comment: ""))
            drop.setAccessibilityHelp(content.isEditable ? NSLocalizedString("ring-card-tip", comment: "") : nil)
            let label = labels[place]
            label.text = name ?? (content.isEditable ? NSLocalizedString("ring-place-add", comment: "") : "")
            label.textColor = name == nil ? .secondaryLabelColor : .labelColor
            label.toolTip = whole
            label.onPress = content.isEditable ? { [weak self] in self?.stage.onPress?(place) } : nil
        }
        tipLabel.stringValue = content.note ?? (content.isEditable ? NSLocalizedString("ring-card-tip", comment: "") : "")
        colorRow.paint = content.paint
        colorLabel.isHidden = !content.isEditable
        colorRow.isHidden = !content.isEditable
        sharedLabel.isHidden = content.isEditable
        sharedButton.isHidden = content.isEditable
        placeLabels()
    }

    /// Opens `place` beside the ring, or closes what is open (nil). The editor is filled by
    /// the pane before.
    func edit(_ place: Int?, animated: Bool = true) {
        let wasOpen = editedPlace != nil
        if place != editedPlace { holdsBackContinuedClicks = true }
        editedPlace = place
        stage.select(place)
        // (From the first moment, not once they are gone.)
        footer.takesClicks = place == nil
        labels.forEach { $0.takesClicks = place == nil }
        guard wasOpen != (place != nil) else { return }
        let animates = animated && window != nil && !prefersReducedMotion()
        let opens = place != nil
        editorHolder.isHidden = false
        guard animates else {
            layOut()
            return
        }
        // The fields come from a little to the right, over the names as they go.
        let end = Self.frames(isEditing: opens, width: bounds.width)
        for view in namesAndFooter where view.isHidden {
            view.alphaValue = 0
            view.isHidden = false
        }
        if opens {
            editorHolder.alphaValue = 0
            editorHolder.setFrameOrigin(NSPoint(x: end.editor.minX + 18, y: 0))
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.slideDuration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.7, 0.2, 1)
            stage.animator().setFrameOrigin(end.stage.origin)
            editorHolder.animator().setFrameOrigin(NSPoint(x: end.editor.minX + (opens ? 0 : 18), y: 0))
            editorHolder.animator().alphaValue = opens ? 1 : 0
        }, completionHandler: { [weak self] in
            // (Where it is by now: it may have been opened or closed again.)
            guard let self, (self.editedPlace != nil) == opens else { return }
            self.layOut()
        })
        NSAnimationContext.runAnimationGroup { context in
            context.duration = opens ? 0.1 : Self.slideDuration
            for view in namesAndFooter { view.animator().alphaValue = opens ? 0 : 1 }
        }
    }

    private var namesAndFooter: [NSView] {
        return labels + [tipLabel, footer]
    }

    /// Where the ring and the fields are in the two states, the card's coordinates.
    static func frames(isEditing: Bool, width: CGFloat) -> (stage: NSRect, editor: NSRect) {
        let side = RingEditorStageView.side
        // The ring in the middle over the line and the colors; or left of the fields.
        let middle = isEditing ? NSPoint(x: editorLeft / 2, y: height / 2) : NSPoint(x: width / 2, y: 131)
        return (
            NSRect(x: (middle.x - side / 2).rounded(), y: (middle.y - side / 2).rounded(), width: side, height: side),
            NSRect(x: editorLeft, y: 0, width: width - editorLeft, height: height)
        )
    }

    /// Everything where it belongs, at once.
    private func layOut() {
        let isEditing = editedPlace != nil
        let frames = Self.frames(isEditing: isEditing, width: bounds.width)
        stage.frame = frames.stage
        editorHolder.frame = frames.editor
        editorHolder.isHidden = !isEditing
        editorHolder.alphaValue = 1
        namesAndFooter.forEach {
            $0.alphaValue = 1
            $0.isHidden = isEditing
        }
        footer.frame = NSRect(x: 0, y: Self.height - Self.footerHeight, width: bounds.width, height: Self.footerHeight)
        placeLabels()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layOut()
    }

    /// The line under the ring, and the names beside the drops of the ring in the middle: above the top one, under the
    /// bottom one, right and left of the others, up to the card's edge.
    private func placeLabels() {
        let stage = Self.frames(isEditing: false, width: bounds.width).stage
        let radius = ShortcutRingGeometry.placeDiameter * RingEditorStageView.ringScale / 2
        let edge: CGFloat = 12, gap: CGFloat = 11
        // How far from its middle at rest a lit drop reaches outwards.
        let lit = radius * RingDropView.growth + ShortcutRingDrops.litPush * RingEditorStageView.ringScale
        for (place, label) in labels.enumerated() {
            let inStage = RingEditorStageView.middle(ofPlace: place)
            let middle = NSPoint(x: stage.minX + inStage.x, y: stage.minY + RingEditorStageView.side - inStage.y)
            // (What says that something is gone stays in sight: the name gives way.)
            func size(within room: CGFloat, lines: Int = 2) -> NSSize {
                return label.fit(NSSize(width: max(room, 20), height: lines == 1 ? 17 : 32))
            }
            switch place {
            case 0, ShortcutRingSettings.placeCount / 2:
                // (Above and below it there is room for one line, a long one, beside the drop
                // as large as it gets when it is lit.)
                let size = size(within: 300, lines: 1)
                let y = place == 0 ? max(4, middle.y - lit - 3 - size.height) : middle.y + lit + 3
                label.alignment = .center
                label.frame = NSRect(x: middle.x - size.width / 2, y: y, width: size.width, height: size.height)
            case 1..<(ShortcutRingSettings.placeCount / 2):
                let x = middle.x + radius + gap
                let size = size(within: bounds.width - edge - x)
                label.alignment = .left
                label.frame = NSRect(x: x, y: middle.y - size.height / 2, width: size.width, height: size.height)
            default:
                let right = middle.x - radius - gap
                let size = size(within: right - edge)
                label.alignment = .right
                label.frame = NSRect(x: right - size.width, y: middle.y - size.height / 2, width: size.width, height: size.height)
            }
        }
        // The line stands on the hairline of the colors, one line of it or two.
        let room = bounds.width - 32
        tipLabel.preferredMaxLayoutWidth = room
        let tip = min(ceil(tipLabel.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: room, height: 100)).height ?? 14), 30)
        tipLabel.frame = NSRect(x: 16, y: Self.height - Self.footerHeight - 10 - tip, width: room, height: tip)
    }

    // MARK: Building

    private func build() {
        // (The stage lies under the names: a click on one of them is its own.)
        addSubview(stage)
        for label in labels {
            label.font = PreferencesGroupedForm.explanationFont.withSize(12)
            // One line, or two where the card's edge is near; what is longer still is cut.
            label.cell?.usesSingleLineMode = false
            label.cell?.wraps = true
            label.lineBreakMode = .byWordWrapping
            label.maximumNumberOfLines = 2
            label.cell?.truncatesLastVisibleLine = true
            // (The drop itself says its place and what it holds.)
            label.setAccessibilityElement(false)
            label.cell?.setAccessibilityElement(false)
            addSubview(label)
        }
        tipLabel.font = PreferencesGroupedForm.explanationFont
        tipLabel.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        tipLabel.alignment = .center
        tipLabel.isSelectable = false
        tipLabel.maximumNumberOfLines = 2
        tipLabel.cell?.truncatesLastVisibleLine = true
        addSubview(tipLabel)

        colorLabel.font = PreferencesGroupedForm.titleFont
        sharedLabel.font = PreferencesGroupedForm.explanationFont
        sharedLabel.textColor = PreferencesGroupedForm.explanationColor(enabled: true)
        sharedLabel.isSelectable = false
        sharedLabel.maximumNumberOfLines = 2
        sharedLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        sharedButton.target = self
        sharedButton.action = #selector(sharedPressed(_:))
        for view in [colorLabel, colorRow, sharedLabel, sharedButton] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            footer.addSubview(view)
        }
        let inset: CGFloat = 12
        let footerLine = RingHairlineView(), editorLine = RingHairlineView()
        footerLine.translatesAutoresizingMaskIntoConstraints = false
        editorLine.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(footerLine)
        NSLayoutConstraint.activate([
            footerLine.topAnchor.constraint(equalTo: footer.topAnchor),
            footerLine.heightAnchor.constraint(equalToConstant: 1),
            footerLine.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 1),
            footerLine.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -1),
            colorLabel.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: inset),
            colorLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            colorRow.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: 4 - inset),
            colorRow.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            sharedLabel.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: inset),
            sharedLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            sharedLabel.trailingAnchor.constraint(lessThanOrEqualTo: sharedButton.leadingAnchor, constant: -10),
            sharedButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -inset),
            sharedButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
        ])
        addSubview(footer)

        editor.translatesAutoresizingMaskIntoConstraints = false
        editorHolder.addSubview(editor)
        editorHolder.addSubview(editorLine)
        NSLayoutConstraint.activate([
            editorLine.leadingAnchor.constraint(equalTo: editorHolder.leadingAnchor),
            editorLine.widthAnchor.constraint(equalToConstant: 1),
            editorLine.topAnchor.constraint(equalTo: editorHolder.topAnchor, constant: 1),
            editorLine.bottomAnchor.constraint(equalTo: editorHolder.bottomAnchor, constant: -1),
            editor.topAnchor.constraint(equalTo: editorHolder.topAnchor),
            editor.leadingAnchor.constraint(equalTo: editorHolder.leadingAnchor),
            editor.trailingAnchor.constraint(equalTo: editorHolder.trailingAnchor),
            editor.bottomAnchor.constraint(equalTo: editorHolder.bottomAnchor),
        ])
        addSubview(editorHolder)

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(NSLocalizedString("ring-preview-description", comment: ""))
    }

    @objc private func sharedPressed(_ sender: Any?) {
        onShowSharedRing?()
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let card = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.cornerRadius, yRadius: Self.cornerRadius
        )
        ScrollPreviewPalette.cardFill.setFill()
        card.fill()
        ScrollPreviewPalette.cardEdge.setStroke()
        card.lineWidth = 1
        card.stroke()
    }
}
