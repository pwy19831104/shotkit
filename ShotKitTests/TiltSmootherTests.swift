import XCTest
@testable import ShotKit

/// 水平仪平滑验证（v45）：EMA 低通 + 死区——静止稳、转动灵。
final class TiltSmootherTests: XCTestCase {

    func testFirstValuePassesThrough() {
        var smoother = TiltSmoother()
        XCTAssertEqual(smoother.update(2.0), 2.0)
        XCTAssertEqual(smoother.smoothed, 2.0)
    }

    func testEMADampensNoise() {
        // 输入 ±0.5° 高频噪声：输出波动必须小于输入波动
        var smoother = TiltSmoother(emaAlpha: 0.35, deadbandDegrees: 0)
        _ = smoother.update(0)
        let outputs = [0.5, -0.5, 0.5, -0.5, 0.5].compactMap { smoother.update($0) }
        let maxOutput = outputs.map(abs).max() ?? 0
        XCTAssertLessThan(maxOutput, 0.5, "EMA 应压制噪声幅度")
    }

    func testDeadbandSuppressesMicroJitter() {
        // 0.05° 微抖（小于死区 0.1°）→ 不更新 UI
        var smoother = TiltSmoother(emaAlpha: 1.0, deadbandDegrees: 0.1)
        _ = smoother.update(1.0)
        XCTAssertNil(smoother.update(1.03))
        XCTAssertNil(smoother.update(0.97))
        XCTAssertEqual(smoother.smoothed, 1.0)
    }

    func testLargeChangeFollowsImmediately() {
        // 大角度变化（如 30° 转动）→ 立即输出（灵敏），不受死区压制
        var smoother = TiltSmoother(emaAlpha: 0.35, deadbandDegrees: 0.1)
        _ = smoother.update(0)
        let output = smoother.update(30)
        XCTAssertNotNil(output)
        XCTAssertGreaterThan(output!, 5, "EMA 单步应吸收明显幅度（0.35×30=10.5）")
    }

    func testConvergesToConstant() {
        var smoother = TiltSmoother(emaAlpha: 0.35, deadbandDegrees: 0)
        _ = smoother.update(0)
        for _ in 0..<50 { _ = smoother.update(10) }
        XCTAssertEqual(smoother.smoothed ?? 0, 10, accuracy: 0.01)
    }

    func testResetClearsState() {
        var smoother = TiltSmoother()
        _ = smoother.update(5)
        smoother.reset()
        XCTAssertNil(smoother.smoothed)
        XCTAssertEqual(smoother.update(-2), -2)  // 重置后首值直通
    }
}
