//
//  WelcomeGuideFlow.swift
//  Mos
//  What the Welcome Guide shows and when, without views: its steps, which of them a run
//  shows, the state of the Accessibility step, whether the try area of the feel step is
//  smoothed, and the one stored value that says whether the guide was finished.
//
//  Who sees what:
//  - A new user (no `optionsExist` before the settings were first read) gets the whole
//    guide at launch, until it is finished: Done, Open Settings, or the window closed once
//    the access is allowed. Quitting half-way shows it again at the next launch.
//  - Everyone else (an update: the settings were there before the guide) counts as
//    finished, silently.
//    Without the access the app opens the Accessibility step alone.
//  - General › Welcome Guide and Help › Welcome Guide run the whole guide, the feel the
//    user has chosen selected.
//  - Someone with settings of Logi Options+ on the Mac gets one more step in the whole guide,
//    where they can be brought over (WelcomeGuideOptionsPlusStep). Nobody else sees it.
//

import Foundation

/// One step of the guide, in the order they come.
enum WelcomeGuideStep: Int, CaseIterable {
    case welcome
    case access
    case optionsPlus
    case feel
    case finish
}

/// Which steps a run of the guide shows.
enum WelcomeGuideFlow: Equatable {
    /// Welcome, Accessibility (unless Scrollio already runs with it), Logi Options+ (only with
    /// settings of that app), feel, finish.
    case full
    /// The Accessibility step alone: someone who finished the guide lost the access.
    case accessOnly

    /// - Parameters:
    ///   - accessReady: the access is allowed and Scrollio runs (or the user paused it): the
    ///     Accessibility step has nothing to ask.
    ///   - hasOptionsPlus: Logi Options+ keeps settings on this Mac.
    func steps(accessReady: Bool, hasOptionsPlus: Bool) -> [WelcomeGuideStep] {
        switch self {
        case .full:
            return [.welcome] + (accessReady ? [] : [.access]) + (hasOptionsPlus ? [.optionsPlus] : []) + [.feel, .finish]
        case .accessOnly:
            return [.access]
        }
    }

    /// The run the app opens by itself (at launch, on resume, for "Allow Accessibility
    /// Access…" and when the app is reopened without the access): the whole guide until it
    /// was finished, then only the Accessibility step.
    static func automatic(guideFinished: Bool) -> WelcomeGuideFlow {
        return guideFinished ? .accessOnly : .full
    }
}

/// Whether Scrollio's event handling runs (AppRunController), as the guide sees it.
enum WelcomeGuideRunState: Equatable {
    /// The event taps run.
    case running
    /// "Pause Scrollio" is on.
    case paused
    /// The access is there but an event tap could not be created; a timer tries again.
    case retrying
    /// The event taps run, but macOS does not let Scrollio post events
    /// (`ScrollPoster.canPostEvents`): nothing is smoothed.
    case cannotPostEvents
    /// The event taps run, but the display links send no frames
    /// (`ScrollPoster.displaySendsFrames`): nothing is smoothed.
    case noDisplayFrames
    /// The event taps run and scrolling is smoothed, but macOS has Scrollio switched off in
    /// Input Monitoring (`InputMonitoringAccess`): no keys, no Logitech mouse.
    case cannotListen
    /// Not started (yet): the access is missing, or the start has not happened.
    case stopped
}

/// What the Accessibility step shows.
enum WelcomeGuideAccessState: Equatable {
    /// Not allowed: the step asks for it.
    case missing
    /// Allowed; Scrollio is starting its event handling.
    case starting
    /// Allowed and Scrollio runs.
    case running
    /// Allowed and paused by the user: nothing to wait for.
    case paused
    /// Allowed, but Scrollio couldn't start and is trying again.
    case couldNotStart
    /// Allowed and Scrollio runs, but macOS does not let it post events: not "all is well".
    case cannotPostEvents
    /// Allowed and Scrollio runs, but its display links send no frames: not "all is well".
    case noDisplayFrames
    /// Allowed and Scrollio runs, but it is switched off in Input Monitoring: the step asks
    /// for that one too. Most people never see this; macOS covers it with the first.
    case cannotListen

    init(granted: Bool, run: WelcomeGuideRunState) {
        guard granted else {
            self = .missing
            return
        }
        switch run {
        case .running: self = .running
        case .paused: self = .paused
        case .retrying: self = .couldNotStart
        case .cannotPostEvents: self = .cannotPostEvents
        case .noDisplayFrames: self = .noDisplayFrames
        case .cannotListen: self = .cannotListen
        case .stopped: self = .starting
        }
    }

    var isGranted: Bool {
        return self != .missing
    }

    /// The guide may go on: the access is there and Scrollio runs (or was paused on purpose).
    /// Also without the right to post events or without display frames: Scrollio runs, and
    /// the way out (System Settings; quitting and reopening) is not in waiting here.
    var isReady: Bool {
        return self == .running || self == .paused || self == .cannotPostEvents || self == .noDisplayFrames || self == .cannotListen
    }
}

/// Whether the engine smooths the feel step's try area (Scrollio's own window), and why not.
enum WelcomeGuideTryArea: Equatable {
    case smoothed
    /// The event taps do not run (no access yet, paused, could not start).
    case notRunning
    /// They run, but macOS does not let Scrollio post events (`ScrollPoster.canPostEvents`).
    case cannotPostEvents
    /// They run, but the display links send no frames (`ScrollPoster.displaySendsFrames`).
    case noDisplayFrames
    /// "Limit scrolling to these apps" is on and Scrollio is not on the list.
    case notInAppList
    /// "Smooth scrolling" is off for Scrollio's window (globally, or in its own rule).
    case smoothingOff

    /// - Parameters:
    ///   - running: the event taps run.
    ///   - canPostEvents: macOS lets Scrollio post events (`ScrollPoster.canPostEvents`).
    ///   - displaySendsFrames: the display links send frames (`ScrollPoster.displaySendsFrames`).
    ///   - rule: what the per-app list holds for Scrollio.
    /// The reasons in the order of the menu's start problems.
    static func state(
        running: Bool, canPostEvents: Bool, displaySendsFrames: Bool, rule: AppSmoothing.Rule, scrollingSmooth: Bool,
        limitedToListedApps: Bool
    ) -> WelcomeGuideTryArea {
        guard running else { return .notRunning }
        guard canPostEvents else { return .cannotPostEvents }
        guard displaySendsFrames else { return .noDisplayFrames }
        let decision = AppSmoothing.decide(rule: rule, scrollingSmooth: scrollingSmooth, limitedToListedApps: limitedToListedApps)
        if decision.isSmoothed { return .smoothed }
        return rule == .notListed && limitedToListedApps ? .notInAppList : .smoothingOff
    }
}

/// The one stored value of the guide (`welcomeGuideCompletedVersion`, an Int):
/// - missing: settings from before the guide existed (settled at launch);
/// - 0: a new user who has not finished the guide;
/// - 1 or more: the version of the guide that was finished.
struct WelcomeGuideProgress {

    static let key = OptionItem.General.WelcomeGuideCompletedVersion
    /// The version of this guide. A later guide that existing users should see once more
    /// raises it.
    static let currentVersion = 1
    static let notFinished = 0

    /// Where the value lives; nil keeps nothing (the tests, unless they give a store).
    let defaults: UserDefaults?

    /// Under XCTest nothing is read or written: the real settings stay untouched.
    static var live: WelcomeGuideProgress {
        return WelcomeGuideProgress(defaults: AppRuntime.isRunningXCTest ? nil : .standard)
    }

    private var stored: Int? {
        return defaults?.object(forKey: Self.key) as? Int
    }

    /// A new user who has not finished the guide yet: the app opens it at launch.
    var isPending: Bool {
        guard let stored else { return false }
        return stored < Self.currentVersion
    }

    var isFinished: Bool {
        return !isPending
    }

    /// At launch, before the settings are read for the first time. A new installation (no
    /// `optionsExist` yet) waits for the guide; settings that existed before the guide
    /// (an update) count as finished. A value already stored stays.
    func settleAtLaunch(isNewInstallation: Bool) {
        guard let defaults, defaults.object(forKey: Self.key) == nil else { return }
        defaults.set(isNewInstallation ? Self.notFinished : Self.currentVersion, forKey: Self.key)
    }

    /// Done, Open Settings, or the window closed with the access allowed.
    func markFinished() {
        guard let defaults else { return }
        if (stored ?? Self.notFinished) < Self.currentVersion {
            defaults.set(Self.currentVersion, forKey: Self.key)
        }
    }
}
