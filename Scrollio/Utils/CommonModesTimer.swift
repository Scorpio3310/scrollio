//
//  CommonModesTimer.swift
//  Mos
//
//  Safety timers that must also fire while a menu is open: the keepers and restarts of the
//  event taps, the recovery of AppRunController and the end of a pause that ends by itself,
//  the keeper and rate checks of the display
//  link. `Timer.scheduledTimer` adds a timer in the default run-loop mode only; while the
//  status-bar menu is open, a pull-down tracks or a modal panel runs, the main run loop runs
//  in another mode and such a timer waits until they close. An event tap that macOS turned
//  off meanwhile stayed off for that long. The common modes include those modes.
//

import Foundation

enum CommonModesTimer {

    /// The run-loop mode every timer made here is added in.
    static let mode: RunLoop.Mode = .common

    /// The part of its interval by which a repeating safety timer may come late, so macOS
    /// can wake the Mac once for several timers: a tenth, as Apple advises. Only for a timer
    /// whose late look harms nothing.
    static let safetyTolerance = 0.1

    /// A timer on the main run loop in the common modes. Call it on the main thread, as
    /// `Timer.scheduledTimer` was called for the timers it replaces.
    ///
    /// `tolerance`: how much later than due it may fire (seconds); 0, on time.
    static func scheduled(
        withTimeInterval interval: TimeInterval,
        repeats: Bool,
        tolerance: TimeInterval = 0,
        block: @escaping (Timer) -> Void
    ) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats, block: block)
        timer.tolerance = tolerance
        RunLoop.main.add(timer, forMode: mode)
        return timer
    }
}
