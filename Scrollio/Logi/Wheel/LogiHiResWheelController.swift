//
//  LogiHiResWheelController.swift
//  Scrollio
//
//  Per-device (per receiver slot) state machine for the high-resolution mode of the wheel
//  (0x2121). It owns no transport: the session injects a `send` closure and forwards
//  answers, as for LogiWheelController, so the logic is testable with fake bytes.
//
//  Rules:
//  - Reading needs no switch. The mode is switched on only when the mouse is managed ("Let
//    Scrollio manage this mouse"), the user switched "High-resolution wheel" on, a mode read
//    since then says it is off, and the event taps can read such a wheel (`mayUse`). Only
//    its one bit changes; the others are written as read. A wheel that reports to HID++ is
//    another program's: nothing is written.
//  - The event taps have to know at once: macOS takes every count for a whole click, so a
//    wheel in the mode that nobody reads scrolls many times too far. `route` tells them the
//    counts in one click before the mode is switched on, and that it is over (nil) only once
//    the mouse says so: a wrong guess is slow for a moment, never fast.
//  - What Scrollio used it gives back, whoever switched it on: once the taps read the mode,
//    giving back means the ordinary mode, which is how a mouse comes (`giveBack`, at a
//    pause, at quit, when the mouse is left to macOS and before Easy-Switch; and a write
//    with a read-back when the switch or "Let Scrollio manage this mouse" goes off). `owesIt`
//    remembers that, in memory, also for a mouse that is away meanwhile, with the mode it was
//    last seen in: a mouse that is let go right after it came back, before anything was read
//    from it, gets the ordinary mode too. After a crash
//    nothing is remembered: the next start finds the mode on, uses it, and gives it back.
//  - A mode the user never set is left as it is, unless Scrollio used it.
//  - One read is on its way at a time, each with a timeout. A write is followed by a
//    read-back, and the read-back writes nothing again.
//  - Every decision is one `log` line.
//  - Main thread only (HID++ callbacks run on the main run loop).
//

import Foundation

/// A wheel whose high-resolution mode Scrollio used, as it was last seen. In memory only, by
/// `LogiDeviceSession.deviceId` (`LogiSessionManager.usedHighResolution`).
struct LogiUsedHiResWheel: Equatable {
    /// The index of 0x2121 on that mouse, as the mouse itself said it.
    let featureIndex: UInt8
    /// The mode byte.
    let mode: UInt8
}

final class LogiHiResWheelController {

    typealias Send = LogiWheelController.Send
    typealias Schedule = LogiWheelController.Schedule

    /// How long the mouse has to answer a read, and how often it is asked.
    static let replyTimeout: TimeInterval = LogiWheelController.replyTimeout
    static let maxAttempts = 3

    let featureIndex: UInt8

    private let send: Send
    private let schedule: Schedule
    /// Whether the event taps can read this wheel in the mode, and tell its events from every
    /// other mouse's.
    private let mayUse: () -> Bool
    /// The counts in one click for the event taps; nil: an ordinary wheel.
    private let route: (Int?) -> Void
    /// Scrollio used the mode on this mouse and has not seen it switched off since: the mode
    /// byte it was last seen with (for the other two bits); nil: nothing is owed. Kept
    /// outside: the mouse may be away, and this object with it.
    private let owesIt: (get: () -> UInt8?, set: (UInt8?) -> Void)
    private let onChange: () -> Void
    private let log: (String) -> Void

    /// The counts in one click; nil until read.
    private(set) var multiplier: Int?
    /// The mode byte as last read; nil until read.
    private(set) var mode: UInt8?
    private(set) var desired = LogiWheelSettings.default

    /// The mouse said that it has no such capability.
    private var hasNoCapability = false
    /// The user's value waits for its decision: since the connect, or since it changed.
    private var isUndecided = false
    /// The event taps read this wheel's counts now.
    private(set) var isRouted = false
    /// The mode was given back: nothing is decided until the next start.
    private var gaveBack = false

    private enum Request: Equatable {
        case capability
        case mode
        /// Reads what became of a write.
        case readBack(on: Bool)
    }
    /// The read on its way, and which try it is.
    private var outstanding: (request: Request, attempt: Int)?
    /// A mode read asked for while one was on its way.
    private var readsAgain = false
    /// Identifies the read a timeout belongs to, and the wait for `mayUse`.
    private var readToken = 0
    private var waitToken = 0

    private enum Outcome {
        case taken, refused, unanswered, notKept
    }
    /// What became of the user's value (shown only).
    private var outcome: Outcome?
    private var writeWasRefused = false

    init(
        featureIndex: UInt8,
        send: @escaping Send,
        schedule: @escaping Schedule,
        mayUse: @escaping () -> Bool,
        route: @escaping (Int?) -> Void,
        owesIt: (get: () -> UInt8?, set: (UInt8?) -> Void),
        onChange: @escaping () -> Void,
        log: @escaping (String) -> Void = { _ in }
    ) {
        self.featureIndex = featureIndex
        self.send = send
        self.schedule = schedule
        self.mayUse = mayUse
        self.route = route
        self.owesIt = owesIt
        self.onChange = onChange
        self.log = log
    }

    // MARK: - Derived state

    /// The wheel has the mode (a multiplier of 1 would be the ordinary wheel).
    var isSupported: Bool { return (multiplier ?? 0) >= 2 }

    private var isOn: Bool? { return mode.map(LogiHiResWheelProtocol.isHighResolution) }

    /// The user wants the mode on a mouse Scrollio manages.
    private var isWanted: Bool { return desired.managedByScrollio && desired.highResolution == true }

    // MARK: - Commands

    /// First contact after discovery, and "Send Again": reads, then decides.
    func start(desired: LogiWheelSettings) {
        self.desired = desired
        gaveBack = false
        hasNoCapability = false
        isUndecided = true
        outcome = nil
        log("Connected: 0x2121 at index \(String(format: "0x%02X", featureIndex)); \(describeWish())")
        refresh()
    }

    /// New settings, or a new state of "Let Scrollio manage this mouse".
    func apply(_ settings: LogiWheelSettings) {
        let old = desired
        desired = settings
        guard !gaveBack,
              settings.highResolution != old.highResolution || settings.managedByScrollio != old.managedByScrollio else { return }
        isUndecided = true
        outcome = nil
        onChange()
        guard isSupported else { return }
        log(describeWish())
        requestMode()
    }

    /// Reads the mode again (the capability, until it is known). Decides only what waits for
    /// a decision, or what the mode itself makes necessary.
    func refresh() {
        guard !gaveBack else { return }
        if isSupported {
            requestMode()
        } else if multiplier == nil, !hasNoCapability, outstanding == nil {
            request(.capability, attempt: 1)
        }
    }

    /// `mayUse` may answer otherwise than before: the mice were read again, or another mouse
    /// connected to the receiver.
    func reconsider() {
        guard !gaveBack, isSupported, isWanted, mode != nil else { return }
        let may = mayUse()
        if may ? isUndecided && !isRouted : isRouted { requestMode() }
    }

    /// Gives the mode back without waiting for an answer, because the mouse is let go: one
    /// write when Scrollio used it (also when the write that switches it on is still on its
    /// way), and the event taps read an ordinary wheel again.
    func giveBack() {
        gaveBack = true
        readToken += 1
        waitToken += 1
        outstanding = nil
        readsAgain = false
        if let lastSeen = owesIt.get() {
            log("Given back: writing the ordinary mode\(mode == nil ? " (the mouse just came back)" : "")")
            write(LogiHiResWheelProtocol.mode(mode ?? lastSeen, highResolution: false))
        }
        setRoute(nil)
    }

    // MARK: - Answers

    /// Feeds an answer to this app (software id already matched) for this feature index.
    func handleResponse(functionId: UInt8, report: [UInt8]) {
        switch functionId {
        case LogiHiResWheelProtocol.capabilityFunction:
            guard !gaveBack else { return }
            if outstanding?.request == .capability { settle() }
            guard let counts = LogiHiResWheelProtocol.parseMultiplier(report) else {
                hasNoCapability = true
                log("Capability: unreadable answer")
                return
            }
            let isNew = multiplier != counts
            multiplier = counts
            if isNew { log("Capability: multiplier \(counts)\(isSupported ? " (counts to a click)" : ", no high-resolution mode")") }
            onChange()
            if isSupported { requestMode() }
        case LogiHiResWheelProtocol.readModeFunction:
            guard let read = LogiHiResWheelProtocol.parseMode(report) else { return }
            modeArrived(read)
        default:
            break  // The answer to a write: the read-back that follows says what became of it.
        }
    }

    /// HID++ 2.0 error for a request of this app on this feature index.
    func handleError(functionId: UInt8, errorCode: UInt8) {
        guard !gaveBack else { return }
        log(String(format: "Error 0x%02X on fn%d", errorCode, functionId))
        switch functionId {
        case LogiHiResWheelProtocol.capabilityFunction:
            if outstanding?.request == .capability { settle() }
            hasNoCapability = multiplier == nil
        case LogiHiResWheelProtocol.readModeFunction:
            guard let read = outstanding, read.request != .capability else { return }
            readFailed(read.request, attempt: read.attempt)
        case LogiHiResWheelProtocol.writeModeFunction:
            writeWasRefused = true
        default:
            break
        }
    }

    /// Another program read or wrote the mode, and its answer came by. When it says another
    /// mode than the one last read, it is read again. (An answer that is no news asks for
    /// nothing: such a program may look every second.)
    func handleAnswerToAnotherProgram(functionId: UInt8, report: [UInt8]) {
        guard functionId == LogiHiResWheelProtocol.readModeFunction || functionId == LogiHiResWheelProtocol.writeModeFunction,
              !gaveBack, let known = mode, let read = LogiHiResWheelProtocol.parseMode(report), read != known else { return }
        log("Another program's answer says \(Self.describe(read)): reading again")
        requestMode()
    }

    // MARK: - Reading

    private func requestMode() {
        // An answer on its way may be older than what asks here.
        guard outstanding == nil else {
            if outstanding?.request != .capability { readsAgain = true }
            return
        }
        request(.mode, attempt: 1)
    }

    private func request(_ request: Request, attempt: Int) {
        outstanding = (request, attempt)
        readToken += 1
        let token = readToken
        send(request == .capability ? LogiHiResWheelProtocol.capabilityFunction : LogiHiResWheelProtocol.readModeFunction, [])
        schedule(Self.replyTimeout) { [weak self] in
            guard let self, self.readToken == token, let read = self.outstanding else { return }
            self.readFailed(read.request, attempt: read.attempt)
        }
    }

    /// The read on its way was answered.
    private func settle() {
        outstanding = nil
        readToken += 1
    }

    /// No answer, or an error to a mode read.
    private func readFailed(_ failed: Request, attempt: Int) {
        guard attempt >= Self.maxAttempts else {
            request(failed, attempt: attempt + 1)
            return
        }
        settle()
        readsAgain = false
        // Nothing is known, so nothing is written or routed anew; the next refresh asks again.
        log("No answer after \(Self.maxAttempts) reads: nothing is changed until the next look")
        if desired.highResolution != nil { outcome = .unanswered }
        if failed == .readBack(on: true), writeWasRefused {
            // (The mouse said no to the write, so the wheel is an ordinary one still.)
            owesIt.set(nil)
            setRoute(nil)
        }
        onChange()
    }

    private func modeArrived(_ read: UInt8) {
        let answered = outstanding?.request
        if answered != .capability { settle() }
        if read != mode { log("Mouse: \(Self.describe(read))") }
        mode = read
        defer { onChange() }
        guard !gaveBack, isSupported else { return }
        var written: Bool?
        if case .readBack(let on)? = answered {
            written = on
            let took = LogiHiResWheelProtocol.isHighResolution(read) == on
            if !took { log("The mouse did not take it") }
            // (The ordinary mode is also written where the user wants the other: no reason then.)
            outcome = took ? (on == desired.highResolution ? .taken : nil) : (writeWasRefused ? .refused : .notKept)
            writeWasRefused = false
        }
        guard !readsAgain else {
            // Something changed since this read was sent: the next one decides.
            readsAgain = false
            request(.mode, attempt: 1)
            return
        }
        decide(read, afterAWrite: written)
    }

    // MARK: - Deciding

    /// Decides on a mode just read. `afterAWrite`: it is the read-back of a write of this
    /// value, and nothing is written again.
    private func decide(_ read: UInt8, afterAWrite: Bool?) {
        if LogiHiResWheelProtocol.reportsToHIDPP(read) {
            if isUndecided || isRouted { log("The wheel reports to another program: left alone") }
            isUndecided = false
            outcome = nil
            owesIt.set(nil)
            setRoute(nil)
            return
        }
        switch (isWanted, LogiHiResWheelProtocol.isHighResolution(read)) {
        case (true, true):
            if mayUse() {
                if !isRouted || isUndecided { log("High-resolution mode: on, wanted on; in use") }
                isUndecided = false
                outcome = .taken
                use()
            } else if afterAWrite == false {
                // The mouse did not take the ordinary mode. The taps go on as they were.
                return
            } else if isRouted {
                log("High-resolution mode: the wheel's events can no longer be told apart; writing the ordinary mode")
                isUndecided = true
                write(on: false, from: read)
            } else {
                waitToUse()
            }
        case (true, false):
            owesIt.set(nil)
            setRoute(nil)
            // Not when the mouse refused it or did not keep it, nor when another program
            // switched it off: "Send Again" and the next connect write it.
            guard isUndecided else { return }
            guard mayUse() else {
                log("High-resolution mode: off, wanted on; waiting until the wheel's events can be told apart")
                return
            }
            log("High-resolution mode: off, wanted on; writing on")
            isUndecided = false
            use()
            write(on: true, from: read)
        case (false, true):
            let isSetOff = desired.managedByScrollio && desired.highResolution == false
            guard afterAWrite == nil, owesIt.get() != nil || (isUndecided && isSetOff) else {
                if isUndecided { log("High-resolution mode: on, not Scrollio's to change; left alone") }
                isUndecided = false
                // (After a write the mouse did not take, the taps go on reading its counts.)
                if owesIt.get() == nil { setRoute(nil) }
                return
            }
            log("High-resolution mode: on, wanted off; writing off")
            isUndecided = false
            write(on: false, from: read)
        case (false, false):
            if isUndecided { log("High-resolution mode: off; no write") }
            isUndecided = false
            if desired.highResolution == false { outcome = .taken }
            owesIt.set(nil)
            setRoute(nil)
        }
    }

    /// The mode is on already, and whether the taps can read this wheel is not known yet: at a
    /// start the mice are read a moment later. `reconsider` comes then; when they still cannot,
    /// the ordinary mode is written, or the wheel would race.
    private func waitToUse() {
        log("High-resolution mode: on, wanted on; waiting until the wheel's events can be told apart")
        waitToken += 1
        let token = waitToken
        schedule(Self.replyTimeout) { [weak self] in
            guard let self, self.waitToken == token, !self.gaveBack, self.isWanted, !self.isRouted,
                  self.outstanding == nil, let mode = self.mode, LogiHiResWheelProtocol.isHighResolution(mode) else { return }
            guard !self.mayUse() else { return self.requestMode() }
            self.log("High-resolution mode: the wheel's events cannot be told apart; writing the ordinary mode")
            self.write(on: false, from: mode)
        }
    }

    private func use() {
        owesIt.set(mode)
        setRoute(multiplier)
    }

    private func setRoute(_ counts: Int?) {
        isRouted = counts != nil
        route(counts)
    }

    private func write(on: Bool, from mode: UInt8) {
        writeWasRefused = false
        write(LogiHiResWheelProtocol.mode(mode, highResolution: on))
        request(.readBack(on: on), attempt: 1)
    }

    private func write(_ mode: UInt8) {
        send(LogiHiResWheelProtocol.writeModeFunction, [mode])
    }

    // MARK: - Snapshot

    /// What the Mouse pane shows: what the mouse reports and what the user set.
    var value: LogiMouseDeviceState.Value<Bool> {
        let differs = desired.highResolution != nil && desired.highResolution != isOn
        return LogiMouseDeviceState.Value(onMouse: isOn, setByYou: desired.highResolution, mismatch: differs ? mismatch : nil)
    }

    private var mismatch: LogiMouseDeviceState.Mismatch? {
        guard desired.managedByScrollio else { return nil }
        if let request = outstanding?.request, isUndecided || request != .mode { return .sending }
        switch outcome {
        case .taken?: return .changedElsewhere
        case .refused?: return .refused
        case .unanswered?: return .noAnswer
        case .notKept?: return .notKept
        case nil: return nil
        }
    }

    // MARK: - Log text

    private func describeWish() -> String {
        guard desired.managedByScrollio else { return owesIt.get() != nil ? "not managed, but Scrollio used the mode" : "not managed, reading only" }
        return "managed, high-resolution mode \(desired.highResolution.map { $0 ? "wanted on" : "wanted off" } ?? "not set by the user")"
    }

    static func describe(_ mode: UInt8) -> String {
        return "\(LogiHiResWheelProtocol.isHighResolution(mode) ? "high-resolution" : "ordinary") mode"
            + (LogiHiResWheelProtocol.reportsToHIDPP(mode) ? ", reports to HID++" : "")
            + String(format: " (0x%02X)", mode)
    }
}
