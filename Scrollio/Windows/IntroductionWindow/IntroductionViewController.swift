//
//  IntroductionViewController.swift
//  Mos
//  The Welcome Guide, built in code (the storyboard scene is only a shell): one window of
//  600 × 680 pt (620 on a short screen) that never changes its size, with up to five steps (Welcome, Allow
//  Accessibility, Coming from Logi Options+? on a Mac with settings of that app, Choose how
//  scrolling feels, Scrollio is ready). This controller owns the steps of a run
//  (WelcomeGuideFlow), the bar under them (Back, the dots, the main button), the change from
//  one step to the next, and everything about the permission:
//
//  - the main button of the Accessibility step asks macOS (which adds Scrollio to the
//    Accessibility list, switched off, and may show its own alert) and opens the
//    Accessibility pane of System Settings;
//  - the permission is checked every second while the window shows, and when the app
//    becomes active; when it arrives the app's recovery starts the event taps at once
//    (`accessWasGranted`), VoiceOver is told and Scrollio comes back to the front;
//  - the step may go on once the access is allowed and the event taps run; when they
//    cannot start it says so, and AppRunController keeps trying;
//  - "Having trouble?" shows the help for a stale entry; it opens by itself once when the
//    user comes back from System Settings without the access.
//
//  "Import…" of the Logi Options+ step goes General's way (SettingsImportFlow), with its sheet
//  on this window. Going on, starting the guide again and closing it give an import up that
//  is not confirmed yet.
//
//  Done (or a row of the last step's "where next" box, which opens Settings on its pane)
//  marks the guide finished, and so does closing the window once the access is allowed
//  (WelcomeGuideProgress). Leaving the last step (Done, a row, or closing the window there)
//  also applies its "Open at login" switch as it shows, through General's code (LoginItem);
//  nothing is registered before. Return presses the main button,
//  ⌘[ goes back, Esc does nothing (it does not close the guide either); with Reduce Motion
//  the steps change by a short crossfade. The bar takes one press per click: the second
//  click of a double-click, a held key and a press while the steps change do nothing, so
//  no step is skipped unseen.
//
//  Created by Caldis on 15/11/2019.
//  Copyright © 2019 Caldis. All rights reserved.
//

import Cocoa

/// One step as the container shows it: a picture for the top card and the text area.
protocol WelcomeGuideStepView: AnyObject {
    var step: WelcomeGuideStep { get }
    var picture: NSView { get }
    var content: NSView { get }
    /// The step came on screen (its loops and timers may run) or went away.
    func setShown(_ shown: Bool)
}

final class IntroductionViewController: NSViewController, NSPopoverDelegate {

    // MARK: - Seams (tests replace them: no prompt, no other app, no window on screen)

    /// Whether macOS lets Scrollio use the Accessibility API right now, for all apps.
    var isAccessGranted: () -> Bool = { Utils.isHadAccessibilityPermissions() }
    /// macOS 27.3 and later: Scrollio is allowed for some apps only ("Choose Apps"), which
    /// counts as not allowed; the status line says what to change.
    var isAccessForSomeAppsOnly: () -> Bool = { Utils.accessibilityAccess() == .someApps }
    /// Asks macOS for the permission. It adds Scrollio to the Accessibility list and,
    /// when macOS decides to, shows the system prompt. Inert under XCTest.
    var requestAccess: () -> Void = {
        guard !AppRuntime.isRunningXCTest else { return }
        Utils.requireAccessibilityPermissions()
    }
    /// Opens System Settings › Privacy & Security › Accessibility. Inert under XCTest.
    var openAccessibilitySettings: () -> Void = IntroductionViewController.openAccessibilityPane
    /// System Settings › Privacy & Security › Input Monitoring, while Scrollio is switched
    /// off there.
    var openInputMonitoringSettings: () -> Void = IntroductionViewController.openInputMonitoringPane
    /// Reads that list again; the answer arrives as `InputMonitoringAccess.didChangeNotification`.
    var lookAtInputMonitoring: () -> Void = { InputMonitoringAccess.shared.refresh() }
    /// Selects the app in Finder, so it can be dragged into the Accessibility list. Inert
    /// under XCTest.
    var revealApplication: () -> Void = {
        guard !AppRuntime.isRunningXCTest else { return }
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
    /// The permission arrived while the window was open: the app starts its event taps now.
    var accessWasGranted: () -> Void = {
        (NSApp.delegate as? AppDelegate)?.accessibilityPermissionWasGranted()
    }
    /// Whether Scrollio's event taps run (AppRunController).
    var runState: () -> WelcomeGuideRunState = IntroductionViewController.liveRunState
    /// Whether the menu bar icon is hidden (General › Show in menu bar is off).
    var isMenuBarIconHidden: () -> Bool = { Options.shared.general.hideStatusItem }
    /// Opens the Preferences window on a pane (a row of the last step: Buttons, Gestures,
    /// Shortcut Ring), as the menu's Settings… does; nothing in the pane is started.
    var openAppSettings: (_ paneIdentifier: String) -> Void = { pane in
        MainMenuManager.showPreferencesWindow(paneIdentifier: pane)
    }
    /// Accessibility › Display › Reduce motion: steps change by a crossfade, pictures stand still.
    var prefersReducedMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Whether the guide was finished, and where that is stored.
    var progress = WelcomeGuideProgress.live
    /// The drawing for the connected mouse.
    var mouseSource: () -> MouseArtworkModel = {
        MouseArtworkModel.model(forDeviceName: MousePaneModel.shownMouse()?.deviceName)
    }
    /// The scroll options the feel step picks for (the Scrolling pane's).
    var scrollOptions: () -> OPTIONS_SCROLL_DEFAULT = { Options.shared.scroll }
    /// Whether the scroll engine smooths the feel step's page (Scrollio's own window).
    var tryAreaState: () -> WelcomeGuideTryArea = IntroductionViewController.liveTryAreaState
    /// Logi Options+ keeps settings on this Mac: the guide has a step for them. General's test
    /// for its row: one look at one file, nothing of it is read.
    var hasOptionsPlusSettings: () -> Bool = { LogiCenter.hasOptionsPlusSettings }
    /// What General imports with, and how it reads and shows them (`SettingsImportOwner`).
    var settingsFiles: SettingsFileCenter = .live
    var readOptionsPlus = SettingsImportFlow.readOptionsPlus
    /// The rings for the picture of that step, read while the steps before it are shown.
    var readOptionsPlusRings = SettingsImportFlow.readRings
    var presentSettingsSheet = SettingsImportFlow.present
    var dismissSettingsSheet = SettingsImportFlow.dismiss
    /// An import here replaced settings that an open Settings window shows.
    var refreshSettingsWindow: () -> Void = {
        let window = WindowManager.shared.refs[WINDOW_IDENTIFIER.preferencesWindowController]
        (window?.contentViewController as? PreferencesSplitViewController)?.settingsWereReplaced()
    }
    /// Brings the guide back to the front (the access arrived while System Settings was).
    var bringToFront: (NSWindow?) -> Void = { window in
        guard let window, window.isVisible else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    /// Tells VoiceOver something that changed out of sight.
    var announce: (String) -> Void = { message in
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }
    /// Shows the help of "Having trouble?" under its link.
    var presentHelp: (NSPopover, NSView) -> Void = { popover, link in
        popover.show(relativeTo: link.bounds, of: link, preferredEdge: .maxY)
    }
    /// The event a button of the bar is pressed with (a held key).
    var currentEvent: () -> NSEvent? = { NSApp.currentEvent }
    /// The clock the bar measures the time since the last step change with.
    var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    /// How long after a step change the bar takes no press: the second click of a
    /// double-click lands on the button that now means the next step.
    static let pressSettleTime: TimeInterval = 0.4
    /// Runs one animation of a step change: `changes` inside an animation group, then
    /// `completion` when the group has finished. AppKit calls the completion from its
    /// display link, so with no display awake (a night run, a headless Mac) it does not
    /// come in time; tests replace this with one that is driven by a timer.
    var runAnimation: (_ changes: @escaping (NSAnimationContext) -> Void, _ completion: @escaping () -> Void) -> Void = { changes, completion in
        NSAnimationContext.runAnimationGroup(changes, completionHandler: completion)
    }
    /// How long after the animations of a step change should have ended the step counts as
    /// arrived anyway (see `show(stepAt:direction:animated:)`).
    var stepArrivalGrace: TimeInterval = 0.5

    // MARK: - State

    /// The run on screen; set by `begin`, or at loading the one the app opens by itself.
    private(set) var flow: WelcomeGuideFlow?
    /// Its steps, and the one shown.
    private(set) var steps: [WelcomeGuideStep] = []
    private(set) var index = 0
    private(set) var accessState: WelcomeGuideAccessState = .missing
    /// The access is there for some apps only (macOS 27.3): what the status line last said.
    private(set) var accessIsForSomeAppsOnly = false
    private(set) var isHelpShown = false
    /// "Open Accessibility Settings" was used; the help opens by itself once when the user
    /// comes back and the access is still missing.
    private(set) var didOpenSettings = false
    private var didOfferHelp = false
    private var helpPopover: NSPopover?
    private var transitionGeneration = 0
    /// Ends a step change whose animations never reported their end.
    private(set) var stepArrivalTimer: Timer?
    /// The grant was reported to the app in this run (`accessWasGranted`).
    private var didReportGrant = false
    /// `refreshAccessState` is running: reporting the grant comes back into it.
    private var isRefreshingAccess = false
    /// When Continue or Back last changed the step, on `uptime`'s clock.
    private var stepChangedAt = -TimeInterval.infinity
    /// Steps are changing: until the incoming text is in, presses do nothing.
    private(set) var isChangingStep = false {
        didSet {
            pictureHost?.takesClicks = !isChangingStep
            contentHost?.takesClicks = !isChangingStep
        }
    }
    /// "Open at login" of the last step: what the user leaves with, and what the system
    /// said when the run began (an untouched switch changes nothing in the system).
    private(set) var openAtLoginChoice = false
    private(set) var openAtLoginAtStart = false

    /// Polls the permission while the window is open.
    private(set) var accessibilityPermissionsCheckerTimer: Timer?

    var currentStep: WelcomeGuideStep? {
        return steps.indices.contains(index) ? steps[index] : nil
    }

    // MARK: - Views (read access for tests)

    private(set) var pictureHost: WelcomeGuideStepHost!
    private(set) var contentHost: WelcomeGuideStepHost!
    private(set) var backButton: NSButton!
    private(set) var primaryButton: NSButton!
    private(set) var dots: WelcomeGuideStepDots!

    private(set) lazy var welcomeStep: WelcomeGuideWelcomeStep = {
        let step = WelcomeGuideWelcomeStep(mouseSource: { [weak self] in self?.mouseSource() ?? .generic })
        step.artwork.prefersReducedMotion = reducedMotion
        return step
    }()

    private(set) lazy var accessStep: WelcomeGuideAccessStep = {
        let step = WelcomeGuideAccessStep(target: self, helpAction: #selector(helpButtonClicked(_:)),
        inputMonitoringAction: #selector(inputMonitoringButtonClicked(_:)))
        step.artwork.prefersReducedMotion = reducedMotion
        step.statusBox.prefersReducedMotion = reducedMotion
        step.show(accessState, context: accessContext)
        return step
    }()

    /// What the Accessibility step's status line depends on besides the state.
    private var accessContext: WelcomeGuideAccessStep.Context {
        let index = steps.firstIndex(of: .access)
        return WelcomeGuideAccessStep.Context(
            menuBarIconHidden: isMenuBarIconHidden(),
            stepFollows: index.map { $0 < steps.count - 1 } ?? false,
            settingsOpened: didOpenSettings,
            someAppsOnly: accessIsForSomeAppsOnly
        )
    }

    private func showAccessState() {
        accessStep.show(accessState, context: accessContext)
    }

    private(set) lazy var optionsPlusStep: WelcomeGuideOptionsPlusStep = {
        let step = WelcomeGuideOptionsPlusStep(
            mouseSource: { [weak self] in self?.mouseSource() ?? .generic },
            target: self, importAction: #selector(importOptionsPlusClicked(_:))
        )
        step.artwork.prefersReducedMotion = reducedMotion
        return step
    }()
    /// "Import…" had the keyboard when the reading began.
    private var importButtonHadKeyboard = false
    /// From "Import…" to imported settings, as in General.
    private(set) lazy var importFlow = SettingsImportFlow(owner: self)

    private(set) lazy var feelStep: WelcomeGuideFeelStep = {
        let step = WelcomeGuideFeelStep(
            scrollOptions: { [weak self] in self?.scrollOptions() ?? Options.shared.scroll },
            tryAreaState: { [weak self] in self?.tryAreaState() ?? .notRunning },
            mouseSource: { [weak self] in self?.mouseSource() ?? .generic }
        )
        step.artwork.prefersReducedMotion = reducedMotion
        return step
    }()

    private(set) lazy var finishStep: WelcomeGuideFinishStep = {
        let step = WelcomeGuideFinishStep(
            isMenuBarIconHidden: { [weak self] in self?.isMenuBarIconHidden() ?? false },
            isPaused: { [weak self] in self?.runState() == .paused },
            opensAtLogin: { [weak self] in self?.openAtLoginChoice ?? false },
            loginItemWaitsForApproval: { LoginItem.service.status == .requiresApproval },
            target: self, loginAction: #selector(openAtLoginClicked(_:)),
            nextAction: #selector(nextPlaceClicked(_:))
        )
        step.artwork.prefersReducedMotion = reducedMotion
        return step
    }()

    /// The seam, for the pictures: they may outlive the controller by a moment (a window
    /// that is torn down after it).
    private var reducedMotion: () -> Bool {
        return { [weak self] in
            self?.prefersReducedMotion() ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    }

    /// "Having trouble?" of the Accessibility step.
    var helpButton: NSButton {
        return accessStep.helpButton
    }

    func stepView(for step: WelcomeGuideStep) -> WelcomeGuideStepView {
        switch step {
        case .welcome: return welcomeStep
        case .access: return accessStep
        case .optionsPlus: return optionsPlusStep
        case .feel: return feelStep
        case .finish: return finishStep
        }
    }

    private var shownStepView: WelcomeGuideStepView?

    // MARK: - Lifecycle

    override func loadView() {
        let size = WelcomeGuideLayout.windowSize
        let root = PreferencesForm.makeBackground()
        root.frame = NSRect(origin: .zero, size: size)
        let canvas = WelcomeGuideFlippedView(frame: root.bounds)
        canvas.autoresizingMask = [.width, .height]
        canvas.wantsLayer = true
        root.addSubview(canvas)

        let pictures = WelcomeGuideStepHost(frame: WelcomeGuideLayout.pictureFrame)
        let contents = WelcomeGuideStepHost(frame: WelcomeGuideLayout.contentFrame)
        contents.clipsToBounds = false
        pictures.clipsToBounds = false
        // The Welcome step's icon lies on the picture's edge: the text area on top.
        canvas.addSubview(pictures)
        canvas.addSubview(contents)
        pictureHost = pictures
        contentHost = contents

        let back = NSButton(title: WelcomeGuideText.localized("intro-back-button"), target: self, action: #selector(backButtonClicked(_:)))
        back.bezelStyle = .push
        back.controlSize = .large
        // ⌘[ as Back in Finder, Safari and System Settings; Esc means cancel on the Mac.
        back.keyEquivalent = "["
        back.keyEquivalentModifierMask = .command
        let primary = NSButton(title: WelcomeGuideText.localized("intro-continue-button"), target: self, action: #selector(primaryButtonClicked(_:)))
        primary.bezelStyle = .push
        primary.controlSize = .large
        primary.keyEquivalent = "\r"
        let dots = WelcomeGuideStepDots(frame: .zero)
        for view in [back, primary, dots] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            canvas.addSubview(view)
        }
        let bar = WelcomeGuideLayout.barFrame
        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: canvas.leadingAnchor, constant: bar.minX),
            back.centerYAnchor.constraint(equalTo: canvas.topAnchor, constant: bar.midY),
            back.widthAnchor.constraint(greaterThanOrEqualToConstant: 96),
            primary.trailingAnchor.constraint(equalTo: canvas.leadingAnchor, constant: bar.maxX),
            primary.centerYAnchor.constraint(equalTo: back.centerYAnchor),
            primary.widthAnchor.constraint(greaterThanOrEqualToConstant: 96),
            dots.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            dots.centerYAnchor.constraint(equalTo: back.centerYAnchor),
            dots.heightAnchor.constraint(equalToConstant: 12),
        ])
        backButton = back
        primaryButton = primary
        self.dots = dots

        view = root
        accessState = WelcomeGuideAccessState(granted: isAccessGranted(), run: runState())
        if flow == nil {
            flow = WelcomeGuideFlow.automatic(guideFinished: progress.isFinished)
            steps = flow!.steps(accessReady: accessState.isReady, hasOptionsPlus: hasOptionsPlusSettings())
            index = 0
            showOptionsPlusRings()
            prepareOpenAtLogin()
        }
        show(stepAt: index, direction: 1, animated: false)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        refreshAccessState()
        startPolling()
        NotificationCenter.default.addObserver(
            self, selector: #selector(applicationDidBecomeActive(_:)),
            name: NSApplication.didBecomeActiveNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(runStateDidChange(_:)),
            name: AppRunController.didChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(runStateDidChange(_:)),
            name: InputMonitoringAccess.didChangeNotification, object: nil
        )
        shownStepView?.setShown(true)
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        stopPolling()
        NotificationCenter.default.removeObserver(self, name: NSApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: AppRunController.didChangeNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: InputMonitoringAccess.didChangeNotification, object: nil)
        shownStepView?.setShown(false)
    }

    // MARK: - The run

    /// Starts a run at its first step. The whole guide skips the Accessibility step when
    /// Scrollio already runs with the access.
    func begin(_ flow: WelcomeGuideFlow) {
        importFlow.giveUp()
        self.flow = flow
        accessState = WelcomeGuideAccessState(granted: isAccessGranted(), run: runState())
        steps = flow.steps(accessReady: accessState.isReady, hasOptionsPlus: hasOptionsPlusSettings())
        index = 0
        if steps.contains(.optionsPlus) {
            optionsPlusStep.imported = nil
            optionsPlusStep.importedRings = []
        }
        showOptionsPlusRings()
        prepareOpenAtLogin()
        didOpenSettings = false
        didOfferHelp = false
        didReportGrant = false
        setHelpShown(false)
        if isViewLoaded {
            show(stepAt: 0, direction: -1, animated: true)
        }
    }

    /// The next step (Continue) or the one before (Back).
    func go(by offset: Int) {
        let target = index + offset
        guard steps.indices.contains(target) else { return }
        setHelpShown(false)
        importFlow.giveUp()
        stepChangedAt = uptime()
        show(stepAt: target, direction: offset > 0 ? 1 : -1, animated: true)
    }

    private var isLastStep: Bool {
        return index == steps.count - 1
    }

    private func show(stepAt newIndex: Int, direction: CGFloat, animated: Bool) {
        guard steps.indices.contains(newIndex) else { return }
        let previous = shownStepView
        let next = stepView(for: steps[newIndex])
        index = newIndex
        shownStepView = next
        transitionGeneration += 1
        let generation = transitionGeneration
        isChangingStep = false
        stepArrivalTimer?.invalidate()
        stepArrivalTimer = nil

        // What an unfinished change left behind goes now.
        for host in [pictureHost!, contentHost!] {
            for subview in host.subviews where subview !== previous?.picture && subview !== previous?.content
                && subview !== next.picture && subview !== next.content {
                subview.removeFromSuperview()
            }
        }
        if previous !== next {
            previous?.setShown(false)
        }
        next.picture.frame = pictureHost.bounds
        next.picture.alphaValue = 1
        next.content.frame = contentHost.bounds
        next.content.alphaValue = 1
        if next.picture.superview !== pictureHost { pictureHost.addSubview(next.picture) }
        if next.content.superview !== contentHost { contentHost.addSubview(next.content) }
        if next === accessStep {
            showAccessState()
        }
        // Loops start only in a window that shows; the step's content is brought up to date.
        next.setShown(true)
        updateBar()
        view.window?.recalculateKeyViewLoop()

        guard let previous, previous !== next else { return }
        // Each part of the step that goes leaves when its own animation ends (unless another
        // change began meanwhile, which clears what is left).
        let removePicture = { [weak self] in
            guard let self, generation == self.transitionGeneration else { return }
            previous.picture.removeFromSuperview()
            previous.picture.alphaValue = 1
        }
        let removeContent = { [weak self] in
            guard let self, generation == self.transitionGeneration else { return }
            previous.content.removeFromSuperview()
            previous.content.alphaValue = 1
            previous.content.setFrameOrigin(.zero)
        }
        guard animated, view.window?.isVisible == true else {
            removePicture()
            removeContent()
            return
        }
        // Until the incoming text is in, a press goes nowhere: a second click on the button
        // that now means something else, or a control that cannot be seen yet.
        isChangingStep = true
        let arrived = { [weak self] in
            guard let self, generation == self.transitionGeneration else { return }
            self.isChangingStep = false
            self.stepArrivalTimer?.invalidate()
            self.stepArrivalTimer = nil
        }
        // The safety net: `arrived` comes from the last animation's completion handler,
        // which AppKit calls from its display link. If that call never comes, Continue and
        // Back would stay dead until the window is reopened. So a timer puts the step in
        // its final state a little after the animations should have ended. In ordinary use
        // the completion comes first and cancels it.
        let arriveAnyway = { [weak self] (length: TimeInterval) in
            guard let self else { return }
            self.stepArrivalTimer = CommonModesTimer.scheduled(
                withTimeInterval: length + self.stepArrivalGrace, repeats: false
            ) { [weak self] _ in
                guard let self, generation == self.transitionGeneration, self.isChangingStep else { return }
                removePicture()
                removeContent()
                next.picture.alphaValue = 1
                next.content.alphaValue = 1
                next.content.setFrameOrigin(.zero)
                arrived()
            }
        }
        if prefersReducedMotion() {
            next.picture.alphaValue = 0
            next.content.alphaValue = 0
            arriveAnyway(Self.crossfadeDuration)
            runAnimation({ context in
                context.duration = Self.crossfadeDuration
                next.picture.animator().alphaValue = 1
                next.content.animator().alphaValue = 1
                previous.picture.animator().alphaValue = 0
                previous.content.animator().alphaValue = 0
            }, {
                removePicture()
                removeContent()
                arrived()
            })
            return
        }
        // The picture crossfades in place; the text leaves to one side and the next comes
        // in from the other (mirrored for Back).
        next.picture.alphaValue = 0
        next.content.alphaValue = 0
        next.content.setFrameOrigin(NSPoint(x: 24 * direction, y: 0))
        arriveAnyway(Self.textOutDuration + Self.textInDuration)
        runAnimation({ context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            next.picture.animator().alphaValue = 1
            previous.picture.animator().alphaValue = 0
        }, removePicture)
        runAnimation({ context in
            context.duration = Self.textOutDuration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)
            previous.content.animator().alphaValue = 0
            previous.content.animator().setFrameOrigin(NSPoint(x: -24 * direction, y: 0))
        }, { [weak self] in
            guard let self, generation == self.transitionGeneration else { return }
            removeContent()
            self.runAnimation({ context in
                context.duration = Self.textInDuration
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                next.content.animator().alphaValue = 1
                next.content.animator().setFrameOrigin(.zero)
            }, arrived)
        })
    }

    /// The lengths of a step change: the crossfade with Reduce Motion; without it the old
    /// text leaves, then the new one comes in.
    static let crossfadeDuration: TimeInterval = 0.2
    static let textOutDuration: TimeInterval = 0.18
    static let textInDuration: TimeInterval = 0.3

    /// Back, the dots and the buttons for the step on screen.
    private func updateBar() {
        guard isViewLoaded, let step = currentStep else { return }
        backButton.isHidden = index == 0
        dots.isHidden = steps.count < 2
        dots.set(current: index, of: steps.count)
        switch step {
        case .welcome, .optionsPlus, .feel:
            primaryButton.title = WelcomeGuideText.localized("intro-continue-button")
            primaryButton.isEnabled = true
        case .access:
            if accessState == .missing {
                primaryButton.title = WelcomeGuideText.localized("intro-open-settings-button")
                primaryButton.isEnabled = true
            } else {
                primaryButton.title = WelcomeGuideText.localized(isLastStep ? "intro-done-button" : "intro-continue-button")
                primaryButton.isEnabled = accessState.isReady
            }
        case .finish:
            primaryButton.title = WelcomeGuideText.localized("intro-done-button")
            primaryButton.isEnabled = true
        }
    }

    // MARK: - The permission

    /// Reads the permission and the event taps and shows them. Returns the state it found.
    @discardableResult
    func refreshAccessState() -> WelcomeGuideAccessState {
        // Reporting the grant starts the event taps, and AppRunController posts its change
        // synchronously: that post comes back here before `accessState` is updated. Answered
        // with the state as it stands, it cannot report the grant again (a start that keeps
        // failing would otherwise recurse until the stack runs out).
        guard !isRefreshingAccess else { return accessState }
        isRefreshingAccess = true
        defer { isRefreshingAccess = false }
        let granted = isAccessGranted()
        if granted { lookAtInputMonitoring() }
        let arrived = granted && !accessState.isGranted
        // The recovery timer's next look, now: the event taps start before the state is read.
        // Also once per run when the access was there before the guide but the taps have not
        // started yet (allowed while the guide was closed): no waiting for the timer.
        if arrived || (granted && !didReportGrant && runState() == .stopped) {
            didReportGrant = true
            accessWasGranted()
        }
        let found = WelcomeGuideAccessState(granted: granted, run: runState())
        // Allowed for some apps only, or no longer: the state stays "missing", the line changes.
        let someAppsOnly = !granted && isAccessForSomeAppsOnly()
        let someAppsChanged = someAppsOnly != accessIsForSomeAppsOnly
        accessIsForSomeAppsOnly = someAppsOnly
        guard found != accessState || someAppsChanged else { return found }
        accessState = found
        if found.isGranted {
            setHelpShown(false)
        }
        if isViewLoaded {
            showAccessState()
            if steps.contains(.feel) {
                feelStep.refreshTryArea()
            }
            updateBar()
        }
        if arrived {
            announce(WelcomeGuideText.localized("intro-status-granted"))
            bringToFront(view.window)
        }
        return found
    }

    private func startPolling() {
        stopPolling()
        accessibilityPermissionsCheckerTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            self?.accessibilityPermissionsChecker(timer)
        }
    }

    private func stopPolling() {
        accessibilityPermissionsCheckerTimer?.invalidate()
        accessibilityPermissionsCheckerTimer = nil
    }

    /// One tick of the poll: the status follows the permission and the event taps, both
    /// ways, and the feel step's page whether it is smoothed.
    func accessibilityPermissionsChecker(_ timer: Timer?) {
        refreshAccessState()
        if currentStep == .feel {
            feelStep.refreshTryArea()
        }
    }

    @objc func runStateDidChange(_ notification: Notification?) {
        refreshAccessState()
    }

    /// Back in Scrollio. If the user went to System Settings from here and the access is
    /// still missing, the help opens by itself, once.
    @objc func applicationDidBecomeActive(_ notification: Notification?) {
        guard refreshAccessState() == .missing, didOpenSettings, !didOfferHelp, currentStep == .access else { return }
        didOfferHelp = true
        setHelpShown(true)
    }

    // MARK: - Help

    /// Shows or hides the help under "Having trouble?".
    func setHelpShown(_ shown: Bool) {
        guard shown != isHelpShown else { return }
        isHelpShown = shown
        guard isViewLoaded else { return }
        accessStep.helpButton.setAccessibilityExpanded(shown)
        if shown {
            let popover = NSPopover()
            popover.behavior = .transient
            popover.animates = !prefersReducedMotion()
            popover.delegate = self
            popover.contentViewController = WelcomeGuideHelpViewController(showInFinder: { [weak self] in
                self?.revealApplication()
            })
            helpPopover = popover
            presentHelp(popover, accessStep.helpButton)
        } else {
            let popover = helpPopover
            helpPopover = nil
            popover?.close()
        }
    }

    /// The help shown, or nil.
    var helpContent: WelcomeGuideHelpViewController? {
        return helpPopover?.contentViewController as? WelcomeGuideHelpViewController
    }

    func popoverDidClose(_ notification: Notification) {
        guard (notification.object as? NSPopover) === helpPopover else { return }
        helpPopover = nil
        isHelpShown = false
        accessStep.helpButton.setAccessibilityExpanded(false)
    }

    // MARK: - Actions

    /// A key held down repeats: not a press of its own.
    ///
    /// A click is never judged by its click count: macOS counts clicks by the user's
    /// double-click speed, and with a slow one every deliberate click on Continue, step after
    /// step in the same place, arrives as a second, third, fourth click.
    static func isRepeatedPress(_ event: NSEvent?) -> Bool {
        guard let event, event.type == .keyDown else { return false }
        return event.isARepeat
    }

    /// Whether a press of the bar counts: not while the steps change or right after (the
    /// second click of a double-click), not a held key.
    private var takesPress: Bool {
        return !isChangingStep
            && uptime() - stepChangedAt >= Self.pressSettleTime
            && !Self.isRepeatedPress(currentEvent())
    }

    @objc func primaryButtonClicked(_ sender: Any?) {
        guard takesPress, let step = currentStep else { return }
        switch step {
        case .access where accessState == .missing:
            didOpenSettings = true
            showAccessState()
            // The request puts Scrollio into the Accessibility list; the pane shows the list.
            requestAccess()
            openAccessibilitySettings()
        case .access:
            guard accessState.isReady else { return }
            if isLastStep {
                finish()
            } else {
                go(by: 1)
            }
        case .finish:
            finish()
        case .welcome, .optionsPlus, .feel:
            go(by: 1)
        }
    }

    /// "Import…" of the Logi Options+ step: reads its settings and shows the sheet about them.
    @objc func importOptionsPlusClicked(_ sender: Any?) {
        guard takesPress, currentStep == .optionsPlus, !optionsPlusStep.isImported else { return }
        importFlow.offerOptionsPlus()
    }

    /// A row of the last step (Buttons, Gestures, Shortcut Ring): the Preferences on its
    /// pane, then the guide closes as Done closes it (the app keeps its Dock icon). The
    /// Preferences come first: "Open at login" may open Login Items for an approval, which
    /// must stay in front.
    @objc func nextPlaceClicked(_ sender: Any?) {
        guard takesPress, currentStep == .finish, let row = sender as? WelcomeGuideNextRow else { return }
        markGuideFinished()
        openAppSettings(row.place.paneIdentifier)
        applyOpenAtLogin()
        view.window?.close()
    }

    @objc func openAtLoginClicked(_ sender: NSSwitch) {
        openAtLoginChoice = sender.state == .on
    }

    /// A new user's switch starts on; run by hand it shows what the system says.
    private func prepareOpenAtLogin() {
        openAtLoginAtStart = LoginItem.isEnabled
        openAtLoginChoice = progress.isPending ? true : openAtLoginAtStart
        if isViewLoaded && steps.contains(.finish) {
            finishStep.refresh()
        }
    }

    /// Leaving the last step (Done, a row, or the window closed there): the switch
    /// is applied as it shows, as General applies its own (`chooseOpenAtLogin`: on registers,
    /// and opens Login Items when macOS wants an approval; off removes the registration).
    /// Only a choice that differs from what the system said at the start, and only once;
    /// when registering fails the guide still finishes, and General shows what the system says.
    private func applyOpenAtLogin() {
        guard currentStep == .finish, openAtLoginChoice != openAtLoginAtStart else { return }
        PreferencesGeneralViewController.chooseOpenAtLogin(openAtLoginChoice)
        openAtLoginAtStart = openAtLoginChoice
    }

    @objc func backButtonClicked(_ sender: Any?) {
        guard takesPress else { return }
        go(by: -1)
    }

    /// Esc: the guide has nothing to cancel, and it is not closed by a key.
    override func cancelOperation(_ sender: Any?) {}

    @objc func helpButtonClicked(_ sender: Any?) {
        didOfferHelp = true
        setHelpShown(!isHelpShown)
    }

    @objc func inputMonitoringButtonClicked(_ sender: Any?) {
        openInputMonitoringSettings()
    }

    /// The guide is finished.
    private func markGuideFinished() {
        progress.markFinished()
    }

    private func finish() {
        markGuideFinished()
        applyOpenAtLogin()
        view.window?.close()
    }

    /// The window closes (its close button, Done, a row of the last step): with the access allowed
    /// the guide counts as finished, so it does not come back by itself. Closed on the last
    /// step, its "Open at login" switch counts as the user left it.
    func windowWillClose() {
        applyOpenAtLogin()
        if isAccessGranted() {
            markGuideFinished()
        }
        setHelpShown(false)
        importFlow.giveUp()
        stopPolling()
        shownStepView?.setShown(false)
    }

    // MARK: - The live world

    static func liveRunState() -> WelcomeGuideRunState {
        let controller = AppRunController.shared
        if controller.coresActive {
            // Running, but not smoothing: the menu's start problems, in its order.
            if !ScrollPoster.shared.canPostEvents { return .cannotPostEvents }
            if !ScrollPoster.shared.displaySendsFrames { return .noDisplayFrames }
            // Not one of the menu's: scrolling is smoothed.
            if InputMonitoringAccess.shared.isOff { return .cannotListen }
            return .running
        }
        if controller.isPaused { return .paused }
        if controller.isRetryingStart { return .retrying }
        return .stopped
    }

    /// Scrollio's own window as the scroll engine sees it: looked up on the per-app list by
    /// the bundle's path, by the program's, else by its identifier.
    static func liveTryAreaState() -> WelcomeGuideTryArea {
        let scrollio = AppSmoothing.App(
            name: Bundle.main.bundleURL.deletingPathExtension().lastPathComponent,
            bundlePath: Bundle.main.bundlePath, executablePath: Bundle.main.executablePath,
            bundleID: Bundle.main.bundleIdentifier
        )
        let list = Options.shared.application
        return WelcomeGuideTryArea.state(
            running: AppRunController.shared.coresActive,
            canPostEvents: ScrollPoster.shared.canPostEvents,
            displaySendsFrames: ScrollPoster.shared.displaySendsFrames,
            rule: AppSmoothing.rule(of: AppSmoothing.entry(for: scrollio, in: list.applications)),
            scrollingSmooth: Options.shared.scroll.smooth,
            limitedToListedApps: list.allowlist
        )
    }

    /// System Settings › Privacy & Security › Accessibility.
    static let accessibilityPaneURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    /// Also the "Open Settings…" of General › Permissions. Inert under XCTest.
    static func openAccessibilityPane() {
        guard !AppRuntime.isRunningXCTest else { return }
        NSWorkspace.shared.open(accessibilityPaneURL)
    }

    /// System Settings › Privacy & Security › Input Monitoring.
    static let inputMonitoringPaneURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!

    /// "Open System Settings" of General › Input Monitoring. Inert under XCTest.
    static func openInputMonitoringPane() {
        guard !AppRuntime.isRunningXCTest else { return }
        NSWorkspace.shared.open(inputMonitoringPaneURL)
    }
}

// MARK: - Around an import from Logi Options+

extension IntroductionViewController: SettingsImportOwner {

    /// Reads which rings can come over and gives them to the step, when the guide has it.
    private func showOptionsPlusRings() {
        guard steps.contains(.optionsPlus) else { return }
        readOptionsPlusRings { [weak self] rings in
            // (Not once they came over: the step then shows what was imported.)
            guard let self, !self.optionsPlusStep.isImported else { return }
            self.optionsPlusStep.rings = rings.rings.isEmpty ? [] : self.settingsFiles.offeredRings(of: rings)
        }
    }

    /// "Import…" is off while the settings are read (a tenth of a second).
    func optionsPlusReadingDidChange() {
        let button = optionsPlusStep.importButton!
        // A button that is switched off gives the keyboard to the next one: "Back" had it when
        // the sheet closed.
        if importFlow.isReading {
            importButtonHadKeyboard = view.window?.firstResponder === button
        }
        button.isEnabled = !importFlow.isReading
        if !importFlow.isReading, importButtonHadKeyboard {
            importButtonHadKeyboard = false
            view.window?.makeFirstResponder(button)
        }
    }

    /// The sheet says why. The step stays, so that the dots do not change under the user;
    /// Continue goes on.
    func optionsPlusWasNotUsable() {}

    /// The step says it, and the next steps read the settings when they come. (Settings can be
    /// open beside the guide.)
    func settingsWereImported(_ contents: SettingsFile.Contents) {
        optionsPlusStep.importedRings = Set(optionsPlusStep.rings.filter { ring in
            guard let application = ring.application else { return contents.ring?.places == ring.places }
            return contents.application(path: application.path, bundleID: application.bundleID)?.ownRingPlaces == ring.places
        }.map(\.id))
        optionsPlusStep.ringNeedsATrigger = !settingsFiles.somethingOpensTheRing
        optionsPlusStep.imported = contents.groups
        refreshSettingsWindow()
        let step = optionsPlusStep
        announce(LocalizedText.joined([
            step.titleLabel.stringValue + LocalizedText.fullStop, step.textLabel.stringValue, step.doneBox.titleLabel.stringValue,
        ]))
    }
}
