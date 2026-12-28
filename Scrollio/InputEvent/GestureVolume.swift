//
//  GestureVolume.swift
//  Scrollio
//
//  A direction of Gesture Navigation that holds Volume Up or Volume Down goes on with the
//  hand while the button is held: moving on turns the volume further, moving back turns it
//  back, and letting go stops it. (Until 1.3.1 such a direction ran once per hold, one step
//  of a sixteenth, so a larger change took a hold for every step.)
//
//  The first step is the direction's action itself, run as every direction's is
//  (`InputProcessor.executeMouseGestureAction`), and for a moment nothing follows it, so a
//  flick is one step, as before, also when the hand comes back before it lets go. From
//  there the hand's travel along the direction's axis becomes quarters of a step, the
//  finest macOS has (⌥⇧ with a volume key), pressed at the thumb wheel's pace
//  (`ThumbWheelTuning.volumePacing`): macOS falls behind when volume keys come faster. A
//  hand that is quicker than quarters at that pace gets whole steps.
//
//  What a whole step is worth depends on where the volume stands: the key goes to the next
//  sixteenth up, or to the one below the sixteenth it last passed. From three quarters
//  past one that is one quarter up, but seven down (the system's record of the owner's
//  trial, 2026-12-28, macOS 27.3). Counted as four each, a hand that moved to and fro
//  turned the volume down. The first step is a whole one and ends on a sixteenth, so the
//  presses since then say where the volume stands (`quartersPast`).
//
//  Pure: the movement and the time are passed in. `InputProcessor` owns one per hold,
//  presses the keys (`ShortcutExecutor.press`) and schedules the looks.
//

import Foundation

/// The volume under the hand, from a direction's first step to the end of its hold.
struct GestureVolume: Equatable {

    /// The numbers. None of them is stored.
    enum Tuning {
        /// The hand's travel for a quarter of a step, in points: 96 for a whole step, about
        /// 1,500 from silent to full. (With 16 a calm move of 5 cm was nearly the whole range,
        /// more than half of it in whole steps.)
        static let pointsPerQuarter: CGFloat = 24
        /// Quarters in one press of the plain volume key, from a sixteenth.
        static let quartersPerStep = 4
        /// After the first step, movement counts for nothing for this long: a flick is over
        /// by then, and stays one step. (A flick of 600 points takes 0.2 to 0.35 s; with
        /// 0.15 the longer ones made two or three steps.)
        static let pauseAfterFirstStep: TimeInterval = 0.25
        /// At least this long between two presses.
        static let interval = ThumbWheelTuning.volumePacing.interval
        /// Quarters that may wait, either way; travel beyond them is dropped, so the volume
        /// stops soon after the hand does and turns back as soon as the hand does. (More than
        /// the seven a whole step down may be worth.)
        static let maxWaiting = 2 * quartersPerStep
        /// One event counts for this many points at most: it may carry any number.
        static let maxTravelPerEvent = CGFloat(2 * maxWaiting) * pointsPerQuarter
    }

    /// One press of a volume key.
    struct Press: Equatable {
        let key: SystemKey
        /// A quarter of a step (with ⌥⇧) instead of a whole one.
        let isQuarter: Bool
    }

    /// The direction that locked in: only movement along its axis counts.
    let direction: MouseGestureDirection
    /// What moving on in that direction presses: `volumeUp` or `volumeDown`.
    let key: SystemKey
    /// When the first step ran.
    let startedAt: TimeInterval

    /// Where the hand is along the direction, in points from the first step; negative: back.
    private var position: CGFloat = 0
    /// Where it was when the pause after the first step ended. Between the first step and
    /// here the volume stands still, whenever the hand crosses it: what a flick went out
    /// for nothing it comes back for nothing.
    private var pauseEndedAt: CGFloat = 0
    /// Travel that is no quarter yet, in points; negative: back.
    private(set) var travel: CGFloat = 0
    /// Quarters that wait to be pressed; negative: back.
    private(set) var waiting = 0
    /// How many quarters the volume stands past a sixteenth, 0 to 3. (At silent and at full
    /// a quarter changes nothing and is counted all the same; the next whole step puts it
    /// right.)
    private var quartersPast = 0
    /// When the last press ran (the first step at the beginning).
    private(set) var lastPressAt: TimeInterval
    /// The presses after the first step, for the log.
    private(set) var wholeSteps = 0
    private(set) var quarterSteps = 0

    /// Nil for every action but the two volume keys.
    init?(action: GestureAction, direction: MouseGestureDirection, at time: TimeInterval) {
        guard let key = SystemKey(shortcutIdentifier: action.action), key == .volumeUp || key == .volumeDown else {
            return nil
        }
        self.key = key
        self.direction = direction
        startedAt = time
        lastPressAt = time
    }

    /// The hand's movement (CGEvent deltas: +x right, +y down) at `time`.
    mutating func move(deltaX: CGFloat, deltaY: CGFloat, at time: TimeInterval) {
        let along: CGFloat
        switch direction {
        case .right: along = deltaX
        case .left: along = -deltaX
        case .down: along = deltaY
        case .up: along = -deltaY
        }
        let before = positionThatCounts
        position += min(max(along, -Tuning.maxTravelPerEvent), Tuning.maxTravelPerEvent)
        guard time - startedAt >= Tuning.pauseAfterFirstStep else {
            pauseEndedAt = position
            return
        }
        travel += positionThatCounts - before
        let quarters = (travel / Tuning.pointsPerQuarter).rounded(.towardZero)
        guard quarters != 0 else { return }
        travel -= quarters * Tuning.pointsPerQuarter
        waiting = min(max(waiting + Int(quarters), -Tuning.maxWaiting), Tuning.maxWaiting)
    }

    /// `position` without the stretch where the volume stands still.
    private var positionThatCounts: CGFloat {
        let still = min(pauseEndedAt, 0)...max(pauseEndedAt, 0)
        if position > still.upperBound { return position - still.upperBound }
        return min(position - still.lowerBound, 0)
    }

    /// The movement is another's now (`InputProcessor.turnsTheVolume`): what waits goes.
    mutating func dropWaiting() {
        waiting = 0
        travel = 0
    }

    /// When the next press may run; nil while none waits.
    var nextPressAt: TimeInterval? {
        return waiting == 0 ? nil : lastPressAt + Tuning.interval
    }

    /// The press to run at `time`; nil: none waits, or it is too early.
    mutating func next(at time: TimeInterval) -> Press? {
        guard let due = nextPressAt, time + ThumbWheelTuning.thresholdSlack >= due else { return nil }
        let pressed = waiting > 0 ? key : (key == .volumeUp ? .volumeDown : .volumeUp)
        let isUp = pressed == .volumeUp
        let wholeStep = Tuning.quartersPerStep + (isUp ? -quartersPast : quartersPast)
        let isQuarter = abs(waiting) < max(wholeStep, Tuning.quartersPerStep)
        waiting -= (waiting > 0 ? 1 : -1) * (isQuarter ? 1 : wholeStep)
        lastPressAt = time
        if isQuarter {
            quartersPast = (quartersPast + (isUp ? 1 : Tuning.quartersPerStep - 1)) % Tuning.quartersPerStep
            quarterSteps += 1
        } else {
            quartersPast = 0
            wholeSteps += 1
        }
        return Press(key: pressed, isQuarter: isQuarter)
    }

    /// The volume went on after the first step.
    var wentOn: Bool {
        return wholeSteps + quarterSteps > 0
    }

    /// The hold's line in the log, beside the one of the first step.
    func line(endedAt time: TimeInterval) -> String {
        return "Gestures: the volume went on with the hand for \(Int(((time - startedAt) * 1000).rounded())) ms, "
            + "whole steps \(wholeSteps), quarter steps \(quarterSteps)"
    }
}
