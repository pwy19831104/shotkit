import XCTest
import CoreGraphics
@testable import ShotKit

/// v73 阴影感知降噪决策验证。
final class NoiseReductionPlanTests: XCTestCase {

    func testBrightCleanSceneNoNR() {
        XCTAssertNil(NoiseReductionPlan.noiseLevel(luma: 0.6, shadowFraction: 0.05))
    }

    func testDarkSceneGetsNR() {
        let level = NoiseReductionPlan.noiseLevel(luma: 0.2, shadowFraction: 0.3)
        XCTAssertEqual(level ?? 0, 0.056, accuracy: 0.001)
    }

    func testBrightWallDarkPianoGetsNR() {
        // 真机图3：平均亮度不低（亮墙）但暗部占比高（钢琴/电视）→ 必须降噪
        let level = NoiseReductionPlan.noiseLevel(luma: 0.5, shadowFraction: 0.3)
        XCTAssertNotNil(level)
        XCTAssertEqual(level ?? 0, 0.056, accuracy: 0.001)
    }

    func testModerateSceneNoNR() {
        XCTAssertNil(NoiseReductionPlan.noiseLevel(luma: 0.4, shadowFraction: 0.1))
    }

    func testStrengthScalesWithShadowAndCaps() {
        let low = NoiseReductionPlan.noiseLevel(luma: 0.5, shadowFraction: 0.2) ?? 0
        let high = NoiseReductionPlan.noiseLevel(luma: 0.5, shadowFraction: 0.5) ?? 0
        XCTAssertGreaterThan(high, low)
        XCTAssertEqual(NoiseReductionPlan.noiseLevel(luma: 0.1, shadowFraction: 0.9) ?? 0,
                       0.08, accuracy: 0.001)  // 封顶
    }
}
