import XCTest
@testable import Scrollio_Debug

/// Tier 2 scaffolding for LogiExternalBridge dispatch routing.
/// Comprehensive end-to-end coverage lives in Tier 3a (Task 4.4) where a real
/// LogiDeviceSession can drive the bridge; here we only verify the test
/// double's recording semantics.
final class LogiBridgeDispatchTests: XCTestCase {

    func testButtonStateTrackerPreservesPressUntilMatchingReleaseReport() {
        var tracker = LogiButtonStateTracker()

        let down = tracker.update(activeCIDs: [0x0052])
        let duplicateDown = tracker.update(activeCIDs: [0x0052])
        let up = tracker.update(activeCIDs: [])

        XCTAssertEqual(down.pressed, [0x0052])
        XCTAssertTrue(down.released.isEmpty)
        XCTAssertTrue(duplicateDown.pressed.isEmpty)
        XCTAssertTrue(duplicateDown.released.isEmpty)
        XCTAssertTrue(up.pressed.isEmpty)
        XCTAssertEqual(up.released, [0x0052])
    }

    func testButtonStateTrackerSyntheticReleaseClearsOnlyRequestedActiveCIDs() {
        var tracker = LogiButtonStateTracker()
        _ = tracker.update(activeCIDs: [0x0052, 0x0056])

        let released = tracker.releaseActiveCIDs(in: [0x0052, 0x00C4])
        let remainingRelease = tracker.update(activeCIDs: [])

        XCTAssertEqual(released, [0x0052])
        XCTAssertEqual(remainingRelease.released, [0x0056])
    }

    // MARK: - Which mouse a Logitech action runs on

    private let firstMouse = NSObject()
    private let secondMouse = NSObject()

    private func candidate(
        _ mouse: NSObject, order: String, isReady: Bool = true, isBluetooth: Bool = true, slots: Set<UInt8>? = nil
    ) -> LogiSessionManager.ActionCandidate {
        return LogiSessionManager.ActionCandidate(
            session: ObjectIdentifier(mouse), isReady: isReady, isBluetooth: isBluetooth, order: order,
            hasMouse: { slots?.contains($0) ?? true }
        )
    }

    /// The press of a Logitech button: that mouse and that slot, whatever else is connected
    /// or was pressed since; nothing when it is gone, not another mouse.
    func testAnActionOfAPressRunsOnThatMouseOrNowhere() throws {
        let one = InputEventOrigin(session: ObjectIdentifier(firstMouse), slot: 0xFF)
        let onReceiver = InputEventOrigin(session: ObjectIdentifier(secondMouse), slot: 2)
        let candidates = [candidate(firstMouse, order: "A"), candidate(secondMouse, order: "B", isBluetooth: false, slots: [1, 2])]
        let target = try XCTUnwrap(LogiSessionManager.actionTarget(pressed: onReceiver, last: one, candidates: candidates))
        XCTAssertEqual(target.session, ObjectIdentifier(secondMouse))
        XCTAssertEqual(target.slot, 2)
        XCTAssertNil(LogiSessionManager.actionTarget(pressed: onReceiver, last: one, candidates: [candidates[0]]))
        XCTAssertNil(LogiSessionManager.actionTarget(
            pressed: onReceiver, last: one, candidates: [candidates[0], candidate(secondMouse, order: "B", slots: [1])]
        ), "its slot is empty")
    }

    /// An action from a key, a gesture or the Shortcut Ring took the first session of a
    /// dictionary: with two mice either of them, another one at every start.
    func testAnActionFromElsewhereRunsOnTheMousePressedLastElseAlwaysOnTheSameOne() {
        let one = candidate(firstMouse, order: "MX Anywhere 1"), two = candidate(secondMouse, order: "MX Master 2")
        func target(last: InputEventOrigin?, _ candidates: [LogiSessionManager.ActionCandidate]) -> ObjectIdentifier? {
            return LogiSessionManager.actionTarget(pressed: nil, last: last, candidates: candidates)?.session
        }
        let last = InputEventOrigin(session: ObjectIdentifier(secondMouse), slot: 0xFF)
        XCTAssertEqual(target(last: last, [one, two]), ObjectIdentifier(secondMouse))
        XCTAssertEqual(target(last: last, [one]), ObjectIdentifier(firstMouse), "that mouse is gone")
        XCTAssertEqual(target(last: nil, [one, two]), ObjectIdentifier(firstMouse))
        XCTAssertEqual(target(last: nil, [two, one]), ObjectIdentifier(firstMouse), "whatever the dictionary's order")
        let unready = candidate(firstMouse, order: "MX Anywhere 1", isReady: false)
        XCTAssertEqual(target(last: nil, [unready, two]), ObjectIdentifier(secondMouse), "one that is ready first")
        XCTAssertNil(target(last: nil, []))
    }

    func testFakeBridgeRecordsCalls() {
        let fake = FakeLogiExternalBridge()
        let event = InputEvent(
            type: .mouse,
            code: 1006,
            modifiers: [],
            phase: .down,
            source: .hidPP,
            device: nil
        )
        fake.dispatchReturn = .logiAction(name: "logiSmartShiftToggle")
        let result = fake.dispatchLogiButtonEvent(event)
        XCTAssertEqual(result, .logiAction(name: "logiSmartShiftToggle"))
        XCTAssertEqual(fake.calls.count, 1)
        if case .dispatch(let recorded) = fake.calls[0] {
            XCTAssertEqual(recorded.code, 1006)
            XCTAssertEqual(recorded.phase, .down)
        } else {
            XCTFail("Expected .dispatch call, got \(fake.calls[0])")
        }
    }

    func testFakeBridgeScrollHotkey_recordsCallWithPhase() {
        let fake = FakeLogiExternalBridge()
        fake.handleLogiScrollHotkey(code: 1006, phase: .down)
        fake.handleLogiScrollHotkey(code: 1006, phase: .up)
        XCTAssertEqual(fake.calls.count, 2)
        if case .scrollHotkey(_, let phase0) = fake.calls[0] {
            XCTAssertEqual(phase0, .down)
        } else {
            XCTFail("Expected .scrollHotkey call at index 0")
        }
        if case .scrollHotkey(_, let phase1) = fake.calls[1] {
            XCTAssertEqual(phase1, .up)
        } else {
            XCTFail("Expected .scrollHotkey call at index 1")
        }
    }

    func testFakeBridgeToast_recordsSeverityAndMessage() {
        let fake = FakeLogiExternalBridge()
        fake.showLogiToast("hi", severity: .warning)
        XCTAssertEqual(fake.calls.count, 1)
        if case .toast(let message, let severity) = fake.calls[0] {
            XCTAssertEqual(message, "hi")
            if case .warning = severity {
                // ok
            } else {
                XCTFail("Expected .warning severity")
            }
        } else {
            XCTFail("Expected .toast call")
        }
    }
}
