//
//  PrecisePointerSettingsSection.swift
//  Scrollio
//
//  Mouse › Precise Pointer: one slider, "Speed while held", for every mouse. It says how
//  fast the pointer moves while a button or key with the action Precise Pointer (Buttons)
//  is held (`PrecisePointer`), 10 to 80 % of its speed in steps of 5.
//

import Cocoa

/// The box and its slider. The Mouse pane holds one and puts it last; the box is the
/// slider's target.
final class PrecisePointerSettingsSection: NSObject {

    static let speedIdentifier = NSUserInterfaceItemIdentifier("mouse-precise-pointer-speed")
    static let scale = PreferencesSliderScale.ticks(PrecisePointerSpeed.tickCount, step: PrecisePointerSpeed.percentStep)

    private(set) var section: PreferencesGroupSection!
    private(set) var speedRow: PreferencesSliderRow!
    var speedSlider: NSSlider { speedRow.slider }

    /// The store the slider reads and writes; tests and renders pass their own.
    private let options: () -> Options

    init(width: CGFloat, valueWidth: CGFloat, options: @escaping () -> Options = { Options.shared }) {
        self.options = options
        super.init()
        let row = PreferencesSliderRow(
            title: MouseText.text("mouse-precise-pointer-speed"),
            explanation: MouseText.text("mouse-precise-pointer-speed-hint"),
            range: PrecisePointerSpeed.percentRange,
            scale: Self.scale,
            ends: (low: MouseText.text("mouse-precise-pointer-slow"), high: MouseText.text("mouse-precise-pointer-fast")),
            valueWidth: valueWidth,
            target: self,
            action: #selector(speedChanged(_:))
        )
        row.slider.identifier = Self.speedIdentifier
        // A press let go without a move sends nothing: the knob goes back to the stored value.
        row.slider.onPressEndedWithoutAction = { [weak self] in self?.sync() }
        speedRow = row
        section = PreferencesGroupSection(
            title: MouseText.text("mouse-precise-pointer-header"), width: width, rows: [row]
        )
        sync()
    }

    /// The stored speed into the slider; a knob the user is dragging stays where it is.
    func sync() {
        let percent = PrecisePointerSpeed.percent(of: options().precisePointerSpeed)
        if !speedRow.isTracking {
            speedRow.showValue(Double(percent))
        }
        speedRow.valueText = MouseText.percent(percent)
    }

    @objc private func speedChanged(_ sender: NSSlider) {
        let fraction = PrecisePointerSpeed.fraction(ofPercent: sender.doubleValue)
        let store = options()
        if store.precisePointerSpeed != fraction {
            store.precisePointerSpeed = fraction
        }
        speedRow.valueText = MouseText.percent(PrecisePointerSpeed.percent(of: fraction))
    }
}
