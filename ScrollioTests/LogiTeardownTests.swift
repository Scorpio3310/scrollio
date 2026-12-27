import XCTest
@testable import Scrollio_Debug

/// Which Logitech interfaces get a session (`LogiSessionManager.shouldAttachSession`).
/// These three tests were the whole of "LogiTeardownTests" and test nothing of teardown.
final class LogiSessionAttachTests: XCTestCase {

    // MARK: - Keyboard interface skip (issue #948)

    /// A Logitech keyboard interface must NOT get a session attached. Attaching
    /// one registers an input-report callback that keeps the keyboard's HID
    /// endpoint active, so it never sleeps and its backlight stays on (#948).
    /// `shouldAttachSession` gates session creation in `deviceConnected`.
    func test_shouldAttachSession_skipsKeyboardInterface() {
        // Generic Desktop (0x0001) Keyboard (0x0006) — e.g. MX Mechanical.
        XCTAssertFalse(
            attaches(usagePage: 0x0001, usage: 0x0006),
            "Keyboard interfaces must be skipped so the device can sleep / dim its backlight"
        )
    }

    private func attaches(usagePage: Int, usage: Int, bluetooth pid: UInt16? = nil) -> Bool {
        return LogiSessionManager.shouldAttachSession(usagePage: usagePage, usage: usage, isBluetooth: pid != nil, productId: pid ?? 0xC52B)
    }

    /// Over Bluetooth the first usage does not tell: an MX Master 3 declares a keyboard first
    /// (it types ⌘Tab with its thumb button). It was skipped as one, so Scrollio showed a
    /// plain mouse and none of its settings (issue 14). A keyboard stays untouched, also one
    /// that says it is a mouse.
    func testOverBluetoothTheProductIdTellsAMouseFromAKeyboard() {
        // MX Master 2S, MX Vertical, MX Master 3, MX Anywhere 3, M720, MX Ergo.
        for pid: UInt16 in [0xB019, 0xB020, 0xB023, 0xB025, 0xB015, 0xB01D] {
            for usage in [0x0002, 0x0006] {
                XCTAssertTrue(attaches(usagePage: 0x0001, usage: usage, bluetooth: pid), String(format: "%04X", pid))
                XCTAssertTrue(LogiDeviceSession.isHIDPPCandidate(isBLE: true, usagePage: 0x0001, usage: usage, productId: pid), String(format: "%04X", pid))
            }
        }
        // MX Keys, K380, MX Keys Mini, MX Keys S.
        for pid: UInt16 in [0xB35B, 0xB342, 0xB369, 0xB378] {
            for usage in [0x0002, 0x0006] {
                XCTAssertFalse(attaches(usagePage: 0x0001, usage: usage, bluetooth: pid), String(format: "%04X", pid))
                XCTAssertFalse(LogiDeviceSession.isHIDPPCandidate(isBLE: true, usagePage: 0x0001, usage: usage, productId: pid), String(format: "%04X", pid))
            }
        }
        // An id of neither kind: the first usage tells, as before.
        XCTAssertFalse(attaches(usagePage: 0x0001, usage: 0x0006, bluetooth: 0xB500))
        XCTAssertTrue(attaches(usagePage: 0x0001, usage: 0x0002, bluetooth: 0xB500))
        XCTAssertFalse(LogiDeviceSession.isHIDPPCandidate(isBLE: true, usagePage: 0x0001, usage: 0x0006, productId: 0xB500))
        // The ids say so over Bluetooth only: a receiver's keyboard interface stays skipped.
        XCTAssertFalse(LogiSessionManager.shouldAttachSession(usagePage: 0x0001, usage: 0x0006, isBluetooth: false, productId: 0xB023))
    }

    /// The wait ends once macOS withholds the device no more, says so once, and opening anew
    /// is not made less by a later wish to read again.
    func testTheWaitForTheLockScreenEndsOnceAndKeepsTheLargerWish() {
        let access = LogiKeyboardAccess()
        XCTAssertFalse(access.isWithheld(), "nothing is asked of the Mac under tests")
        var withheld = true
        var told: [LogiKeyboardAccess.Wait] = []
        access.isWithheld = { withheld }
        access.isBack = { told.append($0) }
        access.look()
        access.wait(.readAgain)
        access.wait(.openAnew)
        access.wait(.readAgain)
        access.look()
        XCTAssertEqual(told, [])
        withheld = false
        access.look()
        access.look()
        XCTAssertEqual(told, [.openAnew])
        XCTAssertNil(access.waiting)
        access.wait(.readAgain)
        access.cancel()
        access.look()
        XCTAssertEqual(told, [.openAnew], "stopped: nothing waits")
        XCTAssertTrue(LogiKeyboardAccess.isNeeded(usagePage: 0x0001, usage: 0x0006))
        XCTAssertFalse(LogiKeyboardAccess.isNeeded(usagePage: 0x0001, usage: 0x0002))
    }

    func test_shouldAttachSession_attachesMouseAndHIDPPInterfaces() {
        // Generic Desktop Mouse (0x0002) — BLE HID++ candidate.
        XCTAssertTrue(attaches(usagePage: 0x0001, usage: 0x0002))
        // Vendor-specific HID++ interfaces (USB receiver / Bolt / Unifying).
        XCTAssertTrue(attaches(usagePage: 0xFF00, usage: 0x0000))
        XCTAssertTrue(attaches(usagePage: 0xFF43, usage: 0x0000))
        XCTAssertTrue(attaches(usagePage: 0xFFC0, usage: 0x0000))
        // Consumer Control interface some Logi devices also expose.
        XCTAssertTrue(attaches(usagePage: 0x000C, usage: 0x0001))
    }

    /// Regression guard: the skip must be keyboard-specific, not a blanket drop
    /// of the whole Generic Desktop usage page (which would also drop BLE mice).
    func test_shouldAttachSession_doesNotBlanketDropGenericDesktop() {
        // Generic Desktop Pointer (0x0001) must still attach.
        XCTAssertTrue(attaches(usagePage: 0x0001, usage: 0x0001),
                      "Pointer (Generic Desktop) must still attach")
    }
}

/// What ends the Logitech sessions when the process is ended from outside. (The give-back
/// itself, the synthetic `.up` that teardown, setTargetSlot, rediscoverFeatures and
/// LogiCenter.stop send before clearing per-session state, needs a LogiDeviceSession,
/// which needs a real IOHIDDevice: the rules of what is given back are
/// LogiDivertReconciliationTests', the rest is the real-device test LogiBridgeDeviceTests'.)
final class LogiTeardownTests: XCTestCase {

    // MARK: - Ending Scrollio with a signal

    /// `kill` and `killall Scrollio` end a process without applicationWillTerminate, so the
    /// mice kept their buttons diverted. A watched signal asks for the ordinary quit on the
    /// main thread; when the process is still there after the grace time, the last resort
    /// runs (in the app: the signal's default action). Tried with SIGUSR2, not SIGTERM.
    func testAWatchedSignalAsksForTheOrdinaryQuitAndThenTheLastResort() {
        let watcher = LogiTerminationSignal()
        let quit = expectation(description: "the ordinary quit is asked for")
        let lastResort = expectation(description: "the last resort after the grace time")
        var lastResortSignal: Int32?
        watcher.install(
            signal: SIGUSR2,
            grace: 0.2,
            graceful: {
                XCTAssertTrue(Thread.isMainThread)
                quit.fulfill()
            },
            lastResort: { number in
                lastResortSignal = number
                lastResort.fulfill()
            }
        )
        addTeardownBlock { watcher.uninstall() }
        XCTAssertTrue(watcher.isInstalled)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            kill(getpid(), SIGUSR2)
        }
        wait(for: [quit, lastResort], timeout: 10, enforceOrder: true)
        XCTAssertEqual(lastResortSignal, SIGUSR2)
    }

    func testTheTestHostDoesNotWatchSIGTERM() {
        XCTAssertFalse(LogiTerminationSignal.shared.isInstalled, "under XCTest LogiCenter.start() installs nothing")
        XCTAssertEqual(LogiTerminationSignal.defaultGrace, 4, "longer than the 2 s the give-back waits for a mouse")
    }
}
