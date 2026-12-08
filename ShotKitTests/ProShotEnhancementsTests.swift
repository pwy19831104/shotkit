import XCTest
@testable import ShotKit

final class AdaptiveSharpnessTests: XCTestCase {

    func testLowLightWeakSharpening() {
        XCTAssertEqual(AdaptiveSharpness.intensity(forLuma: 0.1), 0.35, accuracy: 0.001)
        XCTAssertEqual(AdaptiveSharpness.intensity(forLuma: 0.25), 0.35, accuracy: 0.001)
    }

    func testBrightFullSharpening() {
        XCTAssertEqual(AdaptiveSharpness.intensity(forLuma: 0.5), 0.52, accuracy: 0.001)
        XCTAssertEqual(AdaptiveSharpness.intensity(forLuma: 0.9), 0.52, accuracy: 0.001)
    }

    func testMidLinearRamp() {
        // 0.375 → 中点 (0.35+0.52)/2 = 0.435
        XCTAssertEqual(AdaptiveSharpness.intensity(forLuma: 0.375), 0.435, accuracy: 0.001)
    }
}

final class ToneMappingTests: XCTestCase {

    func testNormalExposureLightTouch() {
        let decision = ToneMapping.decide(.init(shadowFraction: 0.05, highlightFraction: 0.01))
        XCTAssertEqual(decision.shadowAmount, 0.20, accuracy: 0.001)
        XCTAssertEqual(decision.highlightAmount, 0.85, accuracy: 0.001)
    }

    func testDarkSceneStrongLift() {
        let decision = ToneMapping.decide(.init(shadowFraction: 0.5, highlightFraction: 0.01))
        XCTAssertEqual(decision.shadowAmount, 0.55, accuracy: 0.001)
    }

    func testBlownHighlightsFullRecovery() {
        let decision = ToneMapping.decide(.init(shadowFraction: 0.2, highlightFraction: 0.10))
        XCTAssertEqual(decision.highlightAmount, 1.0, accuracy: 0.001)
    }

    func testMidRanges() {
        let decision = ToneMapping.decide(.init(shadowFraction: 0.25, highlightFraction: 0.05))
        XCTAssertEqual(decision.shadowAmount, 0.35, accuracy: 0.001)
        XCTAssertEqual(decision.highlightAmount, 0.95, accuracy: 0.001)
    }
}

final class AngleAdvisorTests: XCTestCase {

    func testTargetPitches() {
        XCTAssertEqual(AngleAdvisor.targetPitch(for: .food), 45)
        XCTAssertEqual(AngleAdvisor.targetPitch(for: .landscape), -10)
        XCTAssertEqual(AngleAdvisor.targetPitch(for: .portrait), 0)
        XCTAssertEqual(AngleAdvisor.targetPitch(for: .street), 0)
    }

    func testOnTargetAdvice() {
        XCTAssertEqual(AngleAdvisor.advice(for: .food, currentPitch: 45), "俯拍 45° 到位，保持机位")
        XCTAssertEqual(AngleAdvisor.advice(for: .portrait, currentPitch: 3), "机位水平，构图稳定")
    }

    func testNeedsMoreTopDown() {
        let advice = AngleAdvisor.advice(for: .food, currentPitch: 20)
        XCTAssertTrue(advice.contains("俯低"))
        XCTAssertTrue(advice.contains("25"))
    }

    func testNeedsMoreElevation() {
        // landscape 目标 -10°（微仰），当前俯拍 10° → 需抬高 20°
        let advice = AngleAdvisor.advice(for: .landscape, currentPitch: 10)
        XCTAssertTrue(advice.contains("抬高"))
        XCTAssertTrue(advice.contains("20"))
    }

    func testLandscapeTooMuchTiltDownHint() {
        // 仰过头（-30°）→ 提示俯低 20° 到目标 -10°
        let advice = AngleAdvisor.advice(for: .landscape, currentPitch: -30)
        XCTAssertTrue(advice.contains("俯低"))
        XCTAssertTrue(advice.contains("20"))
    }

    func testPortraitLevelHint() {
        // 俯拍 20° 过头 → 提示抬高回平视
        let advice = AngleAdvisor.advice(for: .portrait, currentPitch: 20)
        XCTAssertTrue(advice.contains("抬高"))
        XCTAssertTrue(advice.contains("20"))
    }
}
