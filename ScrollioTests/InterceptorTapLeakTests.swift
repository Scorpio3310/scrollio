import XCTest
@testable import Scrollio_Debug

/// Interceptor 销毁后 WindowServer 侧 event tap 注册的回归测试.
/// 场景背景: CGEventTapCreate 返回的 CFMachPort 被 CoreGraphics 内部持有引用, 仅释放
/// 引用不会销毁它; deinit 若不调用 CFMachPortInvalidate, WindowServer 会保留 (已禁用的)
/// tap 注册直到进程退出。ScrollCore/ButtonCore 每次休眠唤醒都会重建 Interceptor, 泄漏
/// 会累积成上千僵尸注册, 拖慢全系统输入 (#970)。
final class InterceptorTapLeakTests: XCTestCase {

    /// 当前进程在 WindowServer tap 表中持有的注册数; CGGetEventTapList 调用失败时返回 nil
    /// (由调用方决定跳过或失败), 避免把查询失败误读成 0 个注册。
    private func ownTapCount() -> Int? {
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success else { return nil }
        var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count) + 16)
        var actual: UInt32 = 0
        guard CGGetEventTapList(UInt32(taps.count), &taps, &actual) == .success else { return nil }
        let pid = getpid()
        return taps.prefix(Int(actual)).filter { $0.tappingProcess == pid }.count
    }

    func testDeinitReleasesWindowServerRegistration() throws {
        // 查询本身失败 (受限环境) 时无法验证, 跳过; 之后的查询失败则按断言失败处理
        guard let baseline = ownTapCount() else {
            throw XCTSkip("CGGetEventTapList 调用失败")
        }

        // Without the Accessibility access no tap is made (`Interceptor.init`), and none may be
        // made here either: this is the only test with a real tap, and a run of it without the
        // access is most likely what left Scrollio Debug switched off in Input Monitoring on
        // two Macs with macOS 27.3 (`InputMonitoringAccess`).
        try XCTSkipUnless(Utils.isHadAccessibilityPermissions(), "no Accessibility access: no real tap")
        let callback: CGEventTapCallBack = { _, _, event, _ in Unmanaged.passUnretained(event) }
        var interceptor: Interceptor?
        do {
            interceptor = try Interceptor(
                event: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
                handleBy: callback,
                listenOn: .cgAnnotatedSessionEventTap,
                placeAt: .tailAppendEventTap,
                for: .listenOnly
            )
        } catch Interceptor.InterceptorError.eventTapCreationFailed {
            // 连 tap 都创建不了 (受限沙箱等), 无法验证泄漏, 跳过而非误报
            throw XCTSkip("无法创建 event tap")
        } catch {
            // The access went in between: nothing may be left registered.
            XCTAssertEqual(baseline, ownTapCount())
            return
        }

        XCTAssertNotNil(interceptor)
        XCTAssertEqual(baseline + 1, ownTapCount())

        interceptor = nil
        XCTAssertEqual(baseline, ownTapCount())
    }
}
