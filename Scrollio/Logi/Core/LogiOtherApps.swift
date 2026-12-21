//
//  LogiOtherApps.swift
//  Scrollio
//
//  Logitech's own apps for its mice: Logi Options+, the Logitech Options before it, and
//  G HUB. Each diverts the mouse's buttons and writes its settings over HID++ as Scrollio
//  does, so while one of them runs the two take the same buttons and settings from each
//  other ("Logi Options+ keeps taking this button over" is one sign of it). Scrollio
//  cannot prevent that and does not try: it never quits, starts or changes such an app. It
//  says so: the Mouse and the Buttons pane show a line while one runs and a Logitech mouse
//  is connected (`LogiCenter.otherLogitechAppNames()`), and the `logi` log gets one line
//  when the watch starts and one per change of which of them run.
//
//  What counts as running: one of their processes, the app or its agent. The agent is the
//  part that drives the mouse; launchd starts it at login and keeps it running while the
//  app's window is closed, and an agent started so may be missing from NSWorkspace's
//  running applications. So two things are read, both on the main thread, which also
//  serves the event taps:
//  - the bundle identifiers of NSWorkspace's running applications, and
//  - the executable names of the user's own processes (`proc_pidinfo`, nothing but the
//    name and the owner), for the agents.
//  Together about 3 ms with 110 apps and a thousand processes on a busy Mac. Asking every
//  running application for its process identifier takes several times as long as the rest
//  together, so only Logitech's own are asked (`applications(among:identifier:process:)`).
//
//  When: while the Logitech part runs (LogiCenter.start until LogiCenter.stop, so not
//  while Scrollio is paused, asleep or in another user's session). Once at the start (one
//  line in the log either way) and once `recheckDelay` later (an agent that launchd starts
//  at login just after Scrollio), when NSWorkspace's list of running applications changes,
//  when a process found here ends (a dispatch source on its exit), when Scrollio becomes
//  the active app, when the Mouse or the Buttons pane appears
//  (`LogiCenter.lookForOtherLogitechApps()`), when a Logitech device comes or goes and when
//  a button is found taken over. No timer runs otherwise. Nothing of this is on a hot path.
//
//  The list, not NSWorkspace's launch and quit notifications: those are not posted for an
//  app without a Dock icon (`LSUIElement`, a menu bar app or an agent) or one that runs in
//  the background, which is what Logitech's apps are while their windows are closed. The
//  list (`runningApplications`, observed by key-value observing) has every app. Its changes
//  are taken together: one look per turn of the main run loop, however many apps came or
//  went in it.
//
//  Under XCTest nothing is read and nothing is listened to unless a test hands its own
//  seams (`init`).
//

import Cocoa
import Darwin

/// One of Logitech's own apps for its mice.
enum LogiOtherApp: CaseIterable, Equatable {
    case optionsPlus
    case options
    case gHub

    /// The product's name as Logitech writes it (a name: not translated).
    var name: String {
        switch self {
        case .optionsPlus: return "Logi Options+"
        case .options: return "Logitech Options"
        case .gHub: return "Logitech G HUB"
        }
    }

    // MARK: - The identifiers (the one place they are written)

    /// The bundle identifiers of the processes that drive the mice, app and agent.
    ///
    /// Where they come from: the `uninstall quit:` lists of Homebrew's casks `logi-options+`,
    /// `logitech-options` and `logitech-g-hub` (the identifiers Homebrew asks to quit before
    /// it removes the app; read from the installed bundles), checked against chainguard-dev's
    /// osquery-defense-kit, which lists the agents by process and signing identity:
    /// `logioptionsplus_agent` is `com.logi.cp-dev-mgr`, `lghub_agent` is
    /// `com.logi.ghub.agent`, both signed by Logitech Inc. (QED4VVPZWA). Logitech's own
    /// uninstall pages name no identifier. The updaters (`com.logi.optionsplus.updater`,
    /// `com.logi.ghub.updater`) are left out: they run as root and touch no mouse; so are
    /// Options+'s firmware tool and the rest of its helpers.
    static let bundleIdentifiers: [String: LogiOtherApp] = [
        // Logi Options+: the app (/Applications/logioptionsplus.app), its agent
        // (logioptionsplus_agent.app in /Library/Application Support/Logitech.localized/
        // LogiOptionsPlus, the launchd job `com.logi.cp-dev-mgr`) and its driver host.
        "com.logi.optionsplus": .optionsPlus,
        "com.logi.cp-dev-mgr": .optionsPlus,
        "com.logi.optionsplus.driverhost": .optionsPlus,
        // Logitech Options, before Options+: the app and its daemon (LogiMgrDaemon.app).
        "com.logitech.Logi-Options": .options,
        "com.logitech.manager.daemon": .options,
        // G HUB: the app (/Applications/lghub.app) and its agent.
        "com.logi.ghub": .gHub,
        "com.logi.ghub.agent": .gHub,
    ]

    /// The executable names of the agents (the same sources; the osquery list gives the
    /// process names), for an agent that is not among NSWorkspace's running applications.
    static let executableNames: [String: LogiOtherApp] = [
        "logioptionsplus_agent": .optionsPlus,
        "LogiMgrDaemon": .options,
        "lghub_agent": .gHub,
    ]

    /// The kernel keeps a process's short name in this many characters; a longer name read
    /// that way is cut there.
    static let shortNameLength = Int(MAXCOMLEN)

    init?(bundleIdentifier: String) {
        guard let app = Self.bundleIdentifiers[bundleIdentifier] else { return nil }
        self = app
    }

    /// The app whose agent is called `executableName`: the name whole, or (read as the
    /// kernel's short name) its first `shortNameLength` characters.
    init?(executableName: String) {
        if let app = Self.executableNames[executableName] {
            self = app
            return
        }
        guard executableName.count == Self.shortNameLength,
              let match = Self.executableNames.first(where: { $0.key.hasPrefix(executableName) }) else { return nil }
        self = match.value
    }

    /// The apps that `programs` belong to, each once, in the order of `allCases`.
    static func apps(among programs: [LogiRunningProgram]) -> [LogiOtherApp] {
        let found = Set(programs.compactMap(\.app))
        return allCases.filter(found.contains)
    }
}

/// A running process as far as `LogiOtherApp` needs it: NSWorkspace knows its bundle
/// identifier, the process list its executable's name.
struct LogiRunningProgram: Equatable {
    let processIdentifier: pid_t
    let bundleIdentifier: String?
    let executableName: String?

    init(processIdentifier: pid_t, bundleIdentifier: String? = nil, executableName: String? = nil) {
        self.processIdentifier = processIdentifier
        self.bundleIdentifier = bundleIdentifier
        self.executableName = executableName
    }

    /// The Logitech app this process is part of, if any.
    var app: LogiOtherApp? {
        if let bundleIdentifier, let app = LogiOtherApp(bundleIdentifier: bundleIdentifier) {
            return app
        }
        return executableName.flatMap(LogiOtherApp.init(executableName:))
    }

    /// What the log names it by (identifiers and program names only, never a path).
    var logName: String {
        return bundleIdentifier ?? executableName ?? "pid \(processIdentifier)"
    }
}

/// Follows which of Logitech's own apps run. See the file's header. Main thread only.
final class LogiOtherAppWatch {

    static let shared = LogiOtherAppWatch()

    /// Posted on the main thread when `running` changed.
    static let changedNotification = Notification.Name("LogiOtherAppsChanged")

    /// A second look this long after the start.
    static let defaultRecheckDelay: TimeInterval = 10

    // MARK: - Seams

    /// What the watch reads, listens to and writes. `app` is what the app uses; under
    /// XCTest it reads nothing, listens to nothing, follows no process and takes no second
    /// look, so a test hands its own.
    struct Seams {
        /// The running processes of the apps in `LogiOtherApp`'s lists (more do no harm).
        var readPrograms: () -> [LogiRunningProgram]
        /// Calls the closure on the main thread whenever NSWorkspace's list of running
        /// applications changes (an app of any kind started or quit); returns what stops
        /// that. nil: the list is not followed.
        var followRunningApplications: (@escaping () -> Void) -> (() -> Void)?
        /// Where Scrollio's own notifications arrive, and where `changedNotification` goes.
        var appCenter: NotificationCenter = .default
        /// Calls the closure once the process ends; returns what stops that. nil: the
        /// process is not followed.
        var watchExit: (pid_t, @escaping () -> Void) -> (() -> Void)?
        /// The `logi` log.
        var note: (String) -> Void = LogiSystemLog.note
        /// nil: no second look.
        var recheckDelay: TimeInterval?

        static var app: Seams {
            guard !AppRuntime.isRunningXCTest else {
                return Seams(readPrograms: { [] }, followRunningApplications: { _ in nil },
                             watchExit: { _, _ in nil }, recheckDelay: nil)
            }
            return live
        }

        /// The real readers, whatever the process (`app` in the app).
        static var live: Seams {
            return Seams(
                readPrograms: LogiOtherAppWatch.livePrograms,
                followRunningApplications: { onChange in
                    LogiOtherAppWatch.follow(NSWorkspace.shared, \.runningApplications, onChange: onChange)
                },
                watchExit: LogiOtherAppWatch.liveExitWatch,
                recheckDelay: LogiOtherAppWatch.defaultRecheckDelay
            )
        }
    }

    private let seams: Seams

    // MARK: - State

    /// The apps running now, in the order of `LogiOtherApp.allCases`; empty while not
    /// watching.
    private(set) var running: [LogiOtherApp] = []
    private(set) var isWatching = false

    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []
    /// Stops following NSWorkspace's list of running applications.
    private var stopFollowingApplications: (() -> Void)?
    /// A look is queued for the end of this turn of the main run loop (the list changed).
    private var isLookQueued = false
    /// The processes whose end is followed, with what stops following it.
    private var exitWatches: [pid_t: () -> Void] = [:]
    private var recheck: DispatchWorkItem?

    /// The processes whose end is being followed (tests).
    var followedProcesses: Set<pid_t> { Set(exitWatches.keys) }

    init(seams: Seams = .app) {
        self.seams = seams
    }

    deinit {
        for observer in observers {
            observer.center.removeObserver(observer.token)
        }
        stopFollowingApplications?()
        exitWatches.values.forEach { $0() }
        recheck?.cancel()
    }

    // MARK: - Lifecycle

    /// Reads which apps run and from now on follows them; the log says what it found, also
    /// that none runs. Main thread.
    func start() {
        guard !isWatching else { return }
        isWatching = true
        // Every app that starts or quits, one without a Dock icon too (see the header).
        stopFollowingApplications = seams.followRunningApplications { [weak self] in
            self?.lookAtTheEndOfThisTurn()
        }
        // Scrollio becomes active, a Logitech device comes or goes, a button is found
        // taken over: moments when an agent nobody announced may be there.
        for name in [NSApplication.didBecomeActiveNotification,
                     LogiSessionManager.sessionChangedNotification,
                     LogiSessionManager.conflictChangedNotification] {
            listen(on: seams.appCenter, to: name)
        }
        refresh()
        if running.isEmpty {
            seams.note(Self.noneAtTheStartLine)
        }
        if let recheckDelay = seams.recheckDelay {
            let work = DispatchWorkItem { [weak self] in
                self?.recheck = nil
                self?.refresh()
            }
            recheck = work
            DispatchQueue.main.asyncAfter(deadline: .now() + recheckDelay, execute: work)
        }
    }

    /// Stops following: nothing is read until the next `start`, and nothing counts as
    /// running meanwhile (posts `changedNotification` if something did). No log line: the
    /// other app did not change. Main thread.
    func stop() {
        guard isWatching else { return }
        isWatching = false
        for observer in observers {
            observer.center.removeObserver(observer.token)
        }
        observers.removeAll()
        stopFollowingApplications?()
        stopFollowingApplications = nil
        exitWatches.values.forEach { $0() }
        exitWatches.removeAll()
        recheck?.cancel()
        recheck = nil
        apply([], programs: [], logs: false)
    }

    /// Reads which apps run now; logs and posts when that changed. Does nothing while not
    /// watching. Main thread.
    func refresh() {
        refresh(leavingOut: nil)
    }

    /// NSWorkspace's list changed: one look once this turn of the main run loop is over,
    /// for all the changes in it (at login dozens of apps start at once).
    private func lookAtTheEndOfThisTurn() {
        guard isWatching, !isLookQueued else { return }
        isLookQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isLookQueued = false
            self.refresh()
        }
    }

    // MARK: - Reading

    private func refresh(leavingOut ended: pid_t?) {
        guard isWatching else { return }
        let programs = seams.readPrograms().filter { $0.app != nil && $0.processIdentifier != ended }
        followExits(of: Set(programs.map(\.processIdentifier)))
        apply(LogiOtherApp.apps(among: programs), programs: programs, logs: true)
    }

    private func apply(_ apps: [LogiOtherApp], programs: [LogiRunningProgram], logs: Bool) {
        guard apps != running else { return }
        running = apps
        if logs {
            seams.note(Self.logLine(apps: apps, programs: programs))
        }
        seams.appCenter.post(name: Self.changedNotification, object: nil)
    }

    /// The start's line when none of the apps runs (one that runs gets `logLine`'s).
    static let noneAtTheStartLine = "Watching for other Logitech apps: none running"

    /// "Other Logitech app running: Logi Options+ (com.logi.cp-dev-mgr). It takes the same
    /// buttons and settings: …", or that none runs any more. Identifiers and program names
    /// only, never a path.
    static func logLine(apps: [LogiOtherApp], programs: [LogiRunningProgram]) -> String {
        guard !apps.isEmpty else { return "No other Logitech app runs any more" }
        let names = apps.map { app -> String in
            let seen = programs.filter { $0.app == app }.map(\.logName)
            let unique = seen.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            return unique.isEmpty ? app.name : "\(app.name) (\(unique.joined(separator: ", ")))"
        }
        return (apps.count == 1 ? "Other Logitech app running: " : "Other Logitech apps running: ")
            + names.joined(separator: "; ")
            + ". It takes the same buttons and settings: they may not work as set in Scrollio"
    }

    /// Follows the end of every process in `processes`, and no longer that of one that is
    /// gone.
    private func followExits(of processes: Set<pid_t>) {
        for (pid, cancel) in exitWatches where !processes.contains(pid) {
            cancel()
            exitWatches[pid] = nil
        }
        for pid in processes where exitWatches[pid] == nil {
            guard let cancel = seams.watchExit(pid, { [weak self] in self?.processEnded(pid) }) else { continue }
            exitWatches[pid] = cancel
        }
    }

    /// A followed process ended: it no longer counts, even while the kernel still lists it.
    private func processEnded(_ pid: pid_t) {
        if let cancel = exitWatches.removeValue(forKey: pid) {
            cancel()
        }
        refresh(leavingOut: pid)
    }

    private func listen(on center: NotificationCenter, to name: Notification.Name) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        observers.append((center, token))
    }

    // MARK: - The live readers

    /// The processes of the apps in the lists: NSWorkspace's running applications by bundle
    /// identifier, and the user's own processes by executable name. Never Scrollio itself.
    static func livePrograms() -> [LogiRunningProgram] {
        let own = getpid()
        let programs = applications(
            among: NSWorkspace.shared.runningApplications,
            identifier: { $0.bundleIdentifier }, process: { $0.processIdentifier }
        ) + userProcesses { LogiOtherApp(executableName: $0) != nil }
        return programs.filter { $0.processIdentifier != own }
    }

    /// The apps of the lists among `running`. The process identifier, the slow part of a
    /// running application, is asked of those only.
    static func applications<Application>(
        among running: [Application], identifier: (Application) -> String?, process: (Application) -> pid_t
    ) -> [LogiRunningProgram] {
        return running.compactMap { app in
            guard let identifier = identifier(app), LogiOtherApp(bundleIdentifier: identifier) != nil else { return nil }
            return LogiRunningProgram(processIdentifier: process(app), bundleIdentifier: identifier)
        }
    }

    /// The user's own processes whose executable's name (the kernel's name of the process,
    /// as `ps -c` shows it) passes `keep`. Reads the name and the owner of each, nothing else.
    static func userProcesses(keeping keep: (String) -> Bool) -> [LogiRunningProgram] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        // Room for processes started between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let filled = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard filled > 0 else { return [] }
        let uid = getuid()
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        var programs: [LogiRunningProgram] = []
        for pid in pids.prefix(Int(filled)) where pid > 0 {
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_uid == uid else { continue }
            var name = withUnsafeBytes(of: info.pbi_name) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
            if name.isEmpty {
                name = withUnsafeBytes(of: info.pbi_comm) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
            }
            guard !name.isEmpty, keep(name) else { continue }
            programs.append(LogiRunningProgram(processIdentifier: pid, executableName: name))
        }
        return programs
    }

    /// Calls `onChange` on the main thread whenever `keyPath` of `object` changes (by
    /// key-value observing); returns what stops that.
    static func follow<Object: NSObject, Value>(
        _ object: Object, _ keyPath: KeyPath<Object, Value>, onChange: @escaping () -> Void
    ) -> () -> Void {
        let observation = object.observe(keyPath, options: []) { _, _ in
            if Thread.isMainThread {
                onChange()
            } else {
                DispatchQueue.main.async(execute: onChange)
            }
        }
        return { observation.invalidate() }
    }

    /// A dispatch source on the end of `pid`, on the main queue.
    static func liveExitWatch(_ pid: pid_t, _ onExit: @escaping () -> Void) -> (() -> Void)? {
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler(handler: onExit)
        source.resume()
        return { source.cancel() }
    }
}
