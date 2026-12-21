//
//  UpdateCenter.swift
//  Scrollio
//  New versions of Scrollio. The work is Sparkle's (https://sparkle-project.org): it asks
//  the feed for the newest version, downloads the disk image, checks it and puts the new
//  app in the place of the old one. This file is the only one that imports Sparkle; the
//  rest of the app sees `UpdateStatus` and four calls.
//
//  Which copies update themselves: only a released one. scripts/release.sh writes the
//  feed's address into the Info.plist (SUFeedURL); every other build (scripts/install.sh,
//  Xcode, a copy built by someone else) has none, so it starts no updater and makes no
//  network request. That matters for more than tidiness: the released app is signed with
//  the Developer ID, a development build is not, and macOS ties the Accessibility
//  permission to the signature. An update of a development build to the released app
//  would lose the permission.
//
//  What is trusted: the feed only says which version is the newest and where its disk
//  image is. The image must carry an EdDSA signature made with the key whose public half
//  is in the Info.plist (SUPublicEDKey), and that is checked before the image is opened
//  (SUVerifyUpdateBeforeExtraction). So whoever controls the feed or the download can
//  keep an update away, but cannot make Scrollio install something else. The feed's
//  address is always the one of the Info.plist: a value planted in the preferences file
//  is not used (`feedURLString(for:)`). Nothing about the Mac is sent with a check: the
//  system profile is off in the Info.plist, and should the preferences file say
//  otherwise, the profile is empty (`allowedSystemProfileKeys(for:)`).
//
//  What the user meets:
//  - on the second launch Sparkle asks once whether to check automatically (its own
//    window); General has the two switches and "Check Now" afterwards;
//  - "Check for Updates…" in the menu bar menu and in the Scrollio menu; "nothing newer"
//    and "the check failed" come as the alert every Mac app with Sparkle shows ("You're
//    up to date!", "Update Error!"), opened so that nothing in Scrollio waits for it
//    (`UpdateWindows` says how);
//  - when a check the user asked for finds a version, Sparkle's window opens where the
//    user is, over a full-screen app too: Scrollio is a menu bar app at that moment, not
//    yet in the Dock. The download and "Ready to Install" follow in the same place. The
//    Dock icon comes when that update starts to wait: Scrollio left the front with it
//    unanswered;
//  - when a scheduled check finds a version, no window opens and nothing comes to the
//    front: Scrollio goes into the Dock with a badge, the menu bar menu starts with
//    "Update to Scrollio 1.1.0…" and General says so (`UpdateReminder`). The window
//    opens when the user comes to Scrollio (the Dock icon, ⌘Tab, its settings) or asks
//    for it in the menu;
//  - with "Install updates automatically" on, a scheduled check downloads the version and
//    Sparkle's installer puts it in place when Scrollio quits. A menu bar app may not quit
//    for weeks, so the menu bar menu says "Restart to Update to Scrollio 1.1.0…" and
//    General "Scrollio 1.1.0 is ready to install" (`readyVersion`). Both open Sparkle's
//    window ("Install and Relaunch", "Install on Quit"); nothing restarts by itself. No
//    window opens for it and the Dock is left alone; after a week Sparkle offers it again,
//    which is a scheduled find as above.
//

import Cocoa
import Sparkle

/// Whether this copy of Scrollio updates itself.
enum UpdateAvailability: Equatable {
    /// A released build, in a place where it can be replaced.
    case available
    /// No feed in the Info.plist: built from source (scripts/install.sh, Xcode).
    case builtFromSource
    /// Runs from a disk image or from a translocated copy: there is nothing to replace.
    case wrongPlace
    /// The feed or the key of this build is not usable, or Sparkle did not start. The
    /// `app` log says which.
    case failed
}

/// The updater as the settings pane and the menus show it.
struct UpdateStatus: Equatable {
    var availability: UpdateAvailability = .builtFromSource
    /// A check can be started now (false while one runs in the background).
    var canCheck = false
    var checksAutomatically = false
    var installsAutomatically = false
    /// "Install updates automatically" can be chosen (it needs the automatic checks).
    var canInstallAutomatically = false
    var lastCheck: Date? = nil
    /// The version that waits for the user's answer ("1.1.0"); nil: none.
    var waitingVersion: String? = nil
    /// The version that is downloaded and installed when Scrollio quits; nil: none.
    var readyVersion: String? = nil

    var isAvailable: Bool { return availability == .available }
}

/// What Scrollio shows while a found update waits for the user's answer. Pure: the Dock
/// and the menus read it.
struct UpdateReminder: Equatable {
    /// The version of the found update ("1.1.0"); nil: no update waits.
    private(set) var waitingVersion: String?
    /// The Dock icon carries a badge: the update came from a scheduled check and the user
    /// has not looked at it yet.
    private(set) var showsBadge = false
    /// The update's window has been in front of the user: he asked for the check, or came
    /// to Scrollio after a scheduled one. False: a scheduled check found the update and
    /// its window has not opened yet.
    private(set) var windowWasShown = false

    /// A check found `version`. `userInitiated`: the user asked for the check, so the
    /// window opens in front of them and needs no badge; a scheduled check opens none.
    mutating func willShow(version: String, userInitiated: Bool) {
        waitingVersion = version
        showsBadge = !userInitiated
        windowWasShown = userInitiated
    }

    /// The user has the window in front or answered it.
    mutating func userLooked() {
        showsBadge = false
        windowWasShown = waitingVersion != nil
    }

    /// Installed, skipped, postponed or failed: Sparkle's window is gone.
    mutating func sessionEnded() {
        self = UpdateReminder()
    }
}

/// Sparkle's own windows (its question about automatic checks, "Checking for updates…",
/// the window of a found update, the progress of a download, its alerts), with the alerts
/// opened from the run loop.
///
/// Sparkle's standard windows say "You're up to date!", "Update Error!" and "Update
/// Installed" with an alert that is modal for the whole app (`NSAlert.runModal`). The
/// updater calls its windows from inside a block of the main dispatch queue, and an alert
/// opened there stops that queue: a run loop started inside a block of the main queue does
/// not serve the queue, so until the alert is closed macOS runs no other block of it.
/// Scrollio's event taps would still be served, but everything they hand to the main
/// queue would wait for a click on "OK": actions of buttons, follow-ups of gestures, the
/// timeout that frees a held pointer, the thumb wheel, the Logitech answers.
///
/// So these three calls return at once and reach Sparkle's windows a moment later from
/// the main run loop itself (`fromTheRunLoop`). The alert is the same one, with Sparkle's
/// icon, words and buttons; behind it the main queue, the timers and the event taps go
/// on, because an alert's run loop runs in the modal panel mode, one of the common modes,
/// and serves the queue when it was not started from it. Everything else goes to
/// Sparkle's windows unchanged.
///
/// Version 1.0.1 said the three as toasts, for the same reason. Never hand one of them to
/// `standard` directly, and never give the updater Sparkle's windows without this class.
final class UpdateWindows: NSObject, SPUUserDriver {

    private let standard: SPUStandardUserDriver

    init(standard: SPUStandardUserDriver) {
        self.standard = standard
    }

    /// Runs `work` on the main thread a moment later, called by the main run loop itself
    /// and not from a block of the main dispatch queue: a timer in the common modes (an
    /// open menu and a modal panel are among them, so neither holds an alert up). Call it
    /// on the main thread.
    ///
    /// Why a timer and not `CFRunLoopPerformBlock` or `RunLoop.perform(inModes:)`: the run
    /// loop takes all the blocks that wait and runs them one after the other, so a block
    /// that stays (an open alert) holds back the blocks queued in the same turn until it
    /// returns. A timer that stays holds back nothing: the alert's run loop serves the
    /// other timers, the sources, the blocks and the main queue. (Measured on macOS 27.2;
    /// `UpdateCenterTests` holds it.)
    static func fromTheRunLoop(_ work: @escaping () -> Void) {
        _ = CommonModesTimer.scheduled(withTimeInterval: 0, repeats: false) { _ in work() }
    }

    // MARK: Sparkle's alerts, opened from the run loop

    /// "You're up to date!" Sparkle's windows close "Checking for updates…" first; the
    /// updater ends the session after the acknowledgement, which comes when the alert was
    /// closed.
    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        Self.fromTheRunLoop { [standard] in
            standard.showUpdateNotFoundWithError(error, acknowledgement: acknowledgement)
        }
    }

    /// "Update Error!"
    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        Self.fromTheRunLoop { [standard] in
            standard.showUpdaterError(error, acknowledgement: acknowledgement)
        }
    }

    /// "Update Installed": Sparkle shows the alert only when the app was not started
    /// again (Scrollio always is).
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        Self.fromTheRunLoop { [standard] in
            standard.showUpdateInstalledAndRelaunched(relaunched, acknowledgement: acknowledgement)
        }
    }

    // MARK: Sparkle's windows, unchanged

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        standard.show(request, reply: reply)
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        standard.showUserInitiatedUpdateCheck(cancellation: cancellation)
    }

    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        standard.showUpdateFound(with: appcastItem, state: state, reply: reply)
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {
        standard.showUpdateReleaseNotes(with: downloadData)
    }

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {
        standard.showUpdateReleaseNotesFailedToDownloadWithError(error)
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        standard.showDownloadInitiated(cancellation: cancellation)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        standard.showDownloadDidReceiveExpectedContentLength(expectedContentLength)
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        standard.showDownloadDidReceiveData(ofLength: length)
    }

    func showDownloadDidStartExtractingUpdate() {
        standard.showDownloadDidStartExtractingUpdate()
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        standard.showExtractionReceivedProgress(progress)
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        standard.showReady(toInstallAndRelaunch: reply)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        standard.showInstallingUpdate(withApplicationTerminated: applicationTerminated, retryTerminatingApplication: retryTerminatingApplication)
    }

    func dismissUpdateInstallation() {
        standard.dismissUpdateInstallation()
    }

    /// Brings the window of a waiting update (or of a running check) to the front.
    func showUpdateInFocus() {
        standard.showUpdateInFocus()
    }
}

final class UpdateCenter: NSObject {

    static let shared = UpdateCenter()

    /// Posted (main thread) when `status` changed.
    static let didChangeNotification = Notification.Name("ScrollioUpdateStatusDidChange")

    /// Where a released build asks for new versions, and the key their signature is
    /// checked with.
    struct Configuration: Equatable {
        let feedURL: URL
        /// The Ed25519 public key, base64, as Sparkle reads it from the Info.plist.
        let publicKey: String
    }

    static let feedKey = "SUFeedURL"
    static let publicKeyKey = "SUPublicEDKey"

    /// The Info.plist's value for `key`, trimmed; "" when it is missing.
    static func value(_ key: String, in info: [String: Any]) -> String {
        return (info[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The feed and the key of an Info.plist, when both are usable: an https address with
    /// a host, and 32 bytes of key. Pure.
    static func configuration(info: [String: Any]) -> Configuration? {
        let feed = value(feedKey, in: info)
        let key = value(publicKeyKey, in: info)
        guard let url = URL(string: feed), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else { return nil }
        guard let keyData = Data(base64Encoded: key), keyData.count == 32 else { return nil }
        return Configuration(feedURL: url, publicKey: key)
    }

    // MARK: - Seams (tests replace them; under XCTest the Dock and the front app are left alone)

    var showDockIcon: () -> Void = AppRuntime.isRunningXCTest ? {} : { Utils.showDockIcon() }
    var releaseDockIcon: () -> Void = AppRuntime.isRunningXCTest ? {} : { Utils.releaseDockIcon() }
    var setDockBadge: (String?) -> Void = AppRuntime.isRunningXCTest ? { _ in } : { NSApp.dockTile.badgeLabel = $0 }
    var activateApp: () -> Void = AppRuntime.isRunningXCTest ? {} : { NSApp.activate(ignoringOtherApps: true) }
    /// Whether Scrollio is the app in front.
    var appIsActive: () -> Bool = AppRuntime.isRunningXCTest ? { false } : { NSApp.isActive }
    /// Sparkle's updater as the center uses it (set by `start`; a test stands in for
    /// Sparkle): whether it takes a request now, and the request: a check, or, while a
    /// found update waits, its window in front of the user.
    var updaterIsReady: () -> Bool = { false }
    var askUpdater: () -> Void = {}
    /// Runs `work` a moment later: `leaveDelay` after Scrollio left the front.
    var afterAMoment: (@escaping () -> Void) -> Void = { work in
        DispatchQueue.main.asyncAfter(deadline: .now() + UpdateCenter.leaveDelay, execute: work)
    }
    var log: (String) -> Void = { AppSystemLog.note($0) }
    /// Whether an updater may start at all. Never under XCTest: a started updater asks
    /// the network, whatever feed a test hands in.
    var mayStart: () -> Bool = { !AppRuntime.isRunningXCTest }

    // MARK: - State

    private(set) var availability: UpdateAvailability = .builtFromSource
    private(set) var configuration: Configuration?
    private(set) var reminder = UpdateReminder()
    /// The version that is downloaded and that Sparkle's installer, a process of its own,
    /// puts in place when Scrollio quits ("1.1.0"); nil: none. Only in memory: a Scrollio
    /// that starts again is the new version.
    private(set) var readyVersion: String?

    private var updater: SPUUpdater?
    /// Sparkle's own windows, and what stands between them and the updater.
    private var standardWindows: SPUStandardUserDriver?
    private var windows: UpdateWindows?
    private var observations: [NSKeyValueObservation] = []
    private var activityObservers: [NSObjectProtocol] = []

    /// How long Scrollio must be behind another app before an update its user was shown
    /// counts as waiting. Closing the update's window also takes a menu bar app out of
    /// the front, a moment before Sparkle says that the session ended.
    static let leaveDelay: TimeInterval = 0.5

    /// The Dock icon stays while an update waits, also when the last settings window closes.
    var holdsDockIcon: Bool { return reminder.waitingVersion != nil }

    // MARK: - Start

    /// Starts the updater in a copy that updates itself; in every other copy only notes
    /// why not. Main thread, once, at launch.
    ///
    /// - Parameters:
    ///   - info: the app's Info.plist.
    ///   - runsFromWrongPlace: the app runs from a disk image or a translocated copy.
    func start(
        info: [String: Any] = Bundle.main.infoDictionary ?? [:],
        runsFromWrongPlace: Bool = AppLocation.runningCopyShouldBeMoved
    ) {
        guard updater == nil else { return }
        guard !Self.value(Self.feedKey, in: info).isEmpty else {
            availability = .builtFromSource
            log("Updates: off, this copy has no update feed (it was not built by scripts/release.sh)")
            return
        }
        guard let configuration = Self.configuration(info: info) else {
            availability = .failed
            log("Updates: off, the feed address or the public key in this build's Info.plist is not usable")
            return
        }
        guard !runsFromWrongPlace else {
            availability = .wrongPlace
            log("Updates: off while Scrollio runs from a disk image or a translocated copy")
            return
        }
        guard mayStart() else {
            availability = .failed
            log("Updates: off, no updater starts while the tests run")
            return
        }
        self.configuration = configuration
        let standard = SPUStandardUserDriver(hostBundle: .main, delegate: self)
        let windows = UpdateWindows(standard: standard)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: windows, delegate: self)
        do {
            try updater.start()
        } catch {
            self.configuration = nil
            availability = .failed
            log("Updates: off, Sparkle did not start: \(error.localizedDescription)")
            return
        }
        self.standardWindows = standard
        self.windows = windows
        self.updater = updater
        availability = .available
        updaterIsReady = { [weak updater] in updater?.canCheckForUpdates ?? false }
        askUpdater = { [weak updater] in updater?.checkForUpdates() }
        observe(updater)
        observeAppActivity()
        log("Updates: on, automatic checks \(updater.automaticallyChecksForUpdates ? "on" : "off"), "
            + "automatic install \(updater.automaticallyDownloadsUpdates ? "on" : "off"), feed at \(configuration.feedURL.host ?? "?")")
        statusDidChange()
    }

    /// What Sparkle changes by itself (a check started or ended, the user answered its
    /// question about automatic checks) reaches the pane and the menus.
    private func observe(_ updater: SPUUpdater) {
        let changed: () -> Void = { [weak self] in
            DispatchQueue.main.async { self?.statusDidChange() }
        }
        observations = [
            updater.observe(\.canCheckForUpdates) { _, _ in changed() },
            updater.observe(\.automaticallyChecksForUpdates) { _, _ in changed() },
            updater.observe(\.automaticallyDownloadsUpdates) { _, _ in changed() },
            updater.observe(\.allowsAutomaticUpdates) { _, _ in changed() },
        ]
    }

    /// Scrollio coming to the front and leaving it decide when a found update's window
    /// opens and when its Dock icon appears.
    private func observeAppActivity() {
        let notes = NotificationCenter.default
        activityObservers = [
            notes.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
                self?.appBecameActive()
            },
            notes.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: nil) { [weak self] _ in
                self?.appResignedActive()
            },
        ]
    }

    private func statusDidChange() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    // MARK: - What the app asks

    var status: UpdateStatus {
        guard let updater else {
            return UpdateStatus(availability: availability)
        }
        return UpdateStatus(
            availability: .available,
            canCheck: updater.canCheckForUpdates,
            checksAutomatically: updater.automaticallyChecksForUpdates,
            installsAutomatically: updater.automaticallyDownloadsUpdates,
            canInstallAutomatically: updater.allowsAutomaticUpdates,
            lastCheck: updater.lastUpdateCheckDate,
            waitingVersion: reminder.waitingVersion,
            readyVersion: readyVersion
        )
    }

    /// "Check for Updates…": asks now and says what it found, in Sparkle's windows. While
    /// an update already waits ("Update to Scrollio 1.1.0…", "Update…" in General), this
    /// puts its window in front of the user. While one is downloaded and waits for the
    /// quit ("Restart to Update to Scrollio 1.1.0…", "Restart…" in General), Sparkle asks
    /// no feed and opens that version's window, with "Install and Relaunch".
    func checkForUpdates() {
        guard updaterIsReady() else { return }
        if reminder.waitingVersion != nil {
            // The window of a scheduled find opens now for the first time, and it must
            // open where the user is. Asked for from the menu bar with Scrollio behind
            // another app, that takes a menu bar app: the Dock icon the update waited
            // with is let go before the window opens (`updateWillBeShown` says why; a
            // window opened right after it also lands on the Space in use, measured). It
            // comes back when the update waits again (`appResignedActive`). A window that
            // was open before is brought forward as it is: it has its place.
            if !reminder.windowWasShown && !appIsActive() {
                releaseDockIcon()
            }
            updateGotAttention()
        }
        // A menu bar app is not in front when its menu was used.
        activateApp()
        askUpdater()
    }

    /// The window of a waiting update, in front. False: no update waits (or this copy has
    /// no updater). For the Dock icon: clicked while an update waits, it leads to the
    /// update and not to the settings.
    func showWaitingUpdate() -> Bool {
        guard reminder.waitingVersion != nil, updaterIsReady() else { return false }
        updateGotAttention()
        askUpdater()
        return true
    }

    /// The switch in General. Sparkle stores it (in the app's preferences) and plans the
    /// next check; a choice made here also answers Sparkle's own question at launch.
    func setChecksAutomatically(_ on: Bool) {
        updater?.automaticallyChecksForUpdates = on
        statusDidChange()
    }

    /// The second switch: download a new version in the background and install it when
    /// Scrollio quits.
    func setInstallsAutomatically(_ on: Bool) {
        updater?.automaticallyDownloadsUpdates = on
        statusDidChange()
    }

    // MARK: - The reminder

    /// A check found an update.
    ///
    /// The user asked for the check: Sparkle opens its window right after this call, and
    /// the Dock icon must not be switched on before that. A menu bar app that becomes a
    /// Dock app right before it opens a window gets that window on the desktop Space of
    /// the display: asked for from a full-screen app, the window was not on screen at all
    /// (measured on macOS 27.2; this was 1.0.1). As a menu bar app Scrollio opens it on
    /// the Space in use, over the full-screen app, and the download and "Ready to
    /// Install" follow there. The Dock icon comes when the update starts to wait
    /// (`appResignedActive`).
    ///
    /// A scheduled check found it: the update waits from the start. Scrollio goes into
    /// the Dock with a badge, where ⌘Tab and a click find it, and Sparkle opens no window
    /// (`standardUserDriverShouldHandleShowingScheduledUpdate`): nothing lands on what the
    /// user is doing. The window opens when he comes to Scrollio (`appBecameActive`) or
    /// asks for it (`checkForUpdates`).
    ///
    /// `isReady`: this version is downloaded and waits for the quit already. One that is
    /// not says that nothing does: while Sparkle's installer waits, every check leads to
    /// the version it holds.
    func updateWillBeShown(version: String, userInitiated: Bool, isReady: Bool = false) {
        readyVersion = isReady ? version : nil
        reminder.willShow(version: version, userInitiated: userInitiated)
        if !userInitiated {
            showDockIcon()
        }
        setDockBadge(reminder.showsBadge ? "1" : nil)
        statusDidChange()
    }

    /// The user has the update's window in front.
    func updateGotAttention() {
        reminder.userLooked()
        setDockBadge(nil)
    }

    /// Scrollio came to the front: the Dock icon, ⌘Tab, its settings. The window of an
    /// update that a scheduled check found opens now, in front. (The user left what he
    /// was doing to come here; a full-screen Space is left by coming to a Dock app.)
    func appBecameActive() {
        guard reminder.waitingVersion != nil, !reminder.windowWasShown, updaterIsReady() else { return }
        updateGotAttention()
        askUpdater()
    }

    /// The user chose "Install Update". The window of the download opens next, and like
    /// the first one it must open where he is: had the update waited in between (he left
    /// it and came back), Scrollio is in the Dock for it, and is a menu bar app again
    /// before that window opens. The icon comes back when the update waits again.
    func updateWillBeInstalled() {
        guard reminder.waitingVersion != nil else { return }
        releaseDockIcon()
    }

    /// Scrollio left the front. An update whose window the user has seen and not answered
    /// waits from now on, and an update that waits is in the Dock: there ⌘Tab and a click
    /// on the icon find its window again. Decided a moment later (`leaveDelay`), and only
    /// if Scrollio is still behind: a window that closes takes a menu bar app out of the
    /// front too.
    func appResignedActive() {
        guard reminder.waitingVersion != nil, reminder.windowWasShown else { return }
        afterAMoment { [weak self] in
            guard let self, self.reminder.waitingVersion != nil, self.reminder.windowWasShown, !self.appIsActive() else { return }
            self.showDockIcon()
        }
    }

    /// Sparkle's window is gone.
    func updateSessionEnded() {
        let waited = reminder.waitingVersion != nil
        reminder.sessionEnded()
        setDockBadge(nil)
        if waited {
            releaseDockIcon()
        }
        statusDidChange()
    }

    // MARK: - An update that waits for the quit

    /// "Install updates automatically" downloaded `version`: it is installed when Scrollio
    /// quits. The menu bar menu and General say so and offer the restart; no window opens,
    /// and the Dock is left alone.
    func updateIsReady(version: String) {
        readyVersion = version
        statusDidChange()
    }

    /// "Skip This Version": Sparkle's installer lets go of what it held. (The end of the
    /// session tells the menus.)
    func updateWasSkipped() {
        readyVersion = nil
    }

    /// A check ended.
    func checkEnded(kind: CheckKind, error: NSError?) {
        log(Self.cycleLogLine(kind: kind, error: error))
        if let error, error.domain == Self.sparkleErrorDomain, error.code == Self.noUpdateErrorCode {
            // The feed was asked, so no installer waits any more (it was quit from outside).
            readyVersion = nil
        }
        // The time of the last check changed.
        statusDidChange()
    }

    // MARK: - An alert

    /// One of Sparkle's alerts is about to open ("You're up to date!", "Update Error!").
    /// The check took a moment and Scrollio may be behind another app by now: it comes to
    /// the front, and the alert with it (above Scrollio's own windows it is by its level).
    ///
    /// The Dock icon is not shown for an alert. A menu bar app that becomes a Dock app at
    /// that moment gets the alert on the desktop Space of the display: someone who works
    /// in a full-screen app would not see it, and it would have the keyboard all the
    /// same. As a menu bar app Scrollio opens the alert on the Space in use, over a
    /// full-screen app too. (Measured on macOS 27.2.) For the same reason a Dock icon
    /// that is there for a waiting update is let go first when Scrollio is behind another
    /// app (a download failed while the user was elsewhere).
    func alertWillOpen() {
        if reminder.waitingVersion != nil && !appIsActive() {
            releaseDockIcon()
        }
        activateApp()
    }
}

// MARK: - Sparkle: the updater

extension UpdateCenter: SPUUpdaterDelegate {

    /// Always the address of the Info.plist. Sparkle would otherwise prefer a "SUFeedURL"
    /// found in the app's preferences file, which any program running as the user can write.
    func feedURLString(for updater: SPUUpdater) -> String? {
        return configuration?.feedURL.absoluteString
    }

    /// No part of Sparkle's system profile (the Mac's model, its macOS, its language…)
    /// may be sent. The profile is off in the Info.plist, but Sparkle reads that switch
    /// from the preferences file first; an empty list holds whatever is written there.
    func allowedSystemProfileKeys(for updater: SPUUpdater) -> [String]? {
        return []
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        log("Updates: found \(item.displayVersionString) (\(item.versionString))")
    }

    /// "Install updates automatically": the new version is downloaded and checked, and
    /// Sparkle's installer waits for Scrollio to quit.
    ///
    /// False: Sparkle goes on as it does without this method. The installer installs at the
    /// quit, "Check for Updates…" opens this version's window, the next scheduled check is a
    /// week away and offers this version (a critical one is offered at once). True would
    /// also install at the quit, but it holds the check open until then: no other check
    /// could run, "Check for Updates…" would do nothing, and the restart would come from
    /// `immediateInstallHandler`, without a window that says what is new.
    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        log("Updates: \(item.displayVersionString) (\(item.versionString)) is downloaded and installed when Scrollio quits")
        updateIsReady(version: item.displayVersionString)
        return false
    }

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        log("Updates: installing \(item.displayVersionString) (\(item.versionString))")
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        log("Updates: quitting to start the new version")
    }

    /// The user answered the window of a found update; Sparkle acts on the answer after
    /// this call.
    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate updateItem: SUAppcastItem, state: SPUUserUpdateState) {
        switch choice {
        case .install: updateWillBeInstalled()
        case .skip: updateWasSkipped()
        case .dismiss: break
        @unknown default: break
        }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        let kind: CheckKind
        switch updateCheck {
        case .updates: kind = .askedFor
        case .updatesInBackground: kind = .scheduled
        case .updateInformation: kind = .feedOnly
        @unknown default: kind = .scheduled
        }
        checkEnded(kind: kind, error: error as NSError?)
    }

    /// Who started a check.
    enum CheckKind {
        /// "Check for Updates…", "Check Now".
        case askedFor
        /// Sparkle's own, once a day.
        case scheduled
        /// The feed was read without offering anything.
        case feedOnly
    }

    /// Sparkle's error domain and the two outcomes that are not failures.
    static let sparkleErrorDomain = SUSparkleErrorDomain
    static let noUpdateErrorCode = Int(SUError.noUpdateError.rawValue)
    static let installationCanceledErrorCode = Int(SUError.installationCanceledError.rawValue)

    /// One line of the `app` log per check. "No newer version" and an installation the
    /// user cancelled are not failures. Pure.
    static func cycleLogLine(kind: CheckKind, error: NSError?) -> String {
        let name: String
        switch kind {
        case .askedFor: name = "the check the user asked for"
        case .scheduled: name = "a scheduled check"
        case .feedOnly: name = "a look at the feed"
        }
        guard let error else {
            return "Updates: \(name) ended"
        }
        if error.domain == sparkleErrorDomain {
            if error.code == noUpdateErrorCode {
                return "Updates: \(name) found no newer version"
            }
            if error.code == installationCanceledErrorCode {
                return "Updates: \(name) ended, the installation was cancelled"
            }
        }
        return "Updates: \(name) failed: \(error.localizedDescription) (\(error.domain) \(error.code))"
    }
}

// MARK: - Sparkle: its windows

extension UpdateCenter: SPUStandardUserDriverDelegate {

    /// Scrollio reminds of a scheduled find itself: the Dock, the menus, General.
    var supportsGentleScheduledUpdateReminders: Bool {
        return true
    }

    /// Sparkle does not open the window of an update that a scheduled check found.
    /// Left to itself it would: for an app without a Dock icon at once, behind the front
    /// app's window, and in the first seconds after the updater started (or its settings
    /// changed) in front, with the keyboard. Neither belongs on someone's work. Scrollio
    /// shows the Dock icon and the badge and opens the window when the user comes
    /// (`updateWillBeShown`); Sparkle keeps the window ready and shows it when asked.
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        return false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        updateWillBeShown(
            version: update.displayVersionString,
            userInitiated: state.userInitiated,
            isReady: state.stage == .installing
        )
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        updateGotAttention()
    }

    func standardUserDriverWillFinishUpdateSession() {
        updateSessionEnded()
    }

    func standardUserDriverWillShowModalAlert() {
        alertWillOpen()
    }

    /// "You're up to date!" has one button, "OK". Sparkle would add "Version History"
    /// beside it, because the feed names the releases page; General links to GitHub.
    func standardUserDriverShouldShowVersionHistory(for item: SUAppcastItem) -> Bool {
        return false
    }
}
