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
        XCTAssertEqual(decision.highlightAmount, 1.0, accuracy: 0.001)
    }

    func testDarkSceneStrongLift() {
        let decision = ToneMapping.decide(.init(shadowFraction: 0.5, highlightFraction: 0.01))
        XCTAssertEqual(decision.shadowAmount, 0.55, accuracy: 0.001)
    }

    func testBlownHighlightsFullRecovery() {
        // 仅高光爆（暗部少）→ 强恢复（highlightAmount 小）；v72 修正语义反转
        let decision = ToneMapping.decide(.init(shadowFraction: 0.05, highlightFraction: 0.10))
        XCTAssertEqual(decision.highlightAmount, 0.5, accuracy: 0.001)
    }

    func testMidRanges() {
        let decision = ToneMapping.decide(.init(shadowFraction: 0.25, highlightFraction: 0.02))
        XCTAssertEqual(decision.shadowAmount, 0.35, accuracy: 0.001)
        XCTAssertEqual(decision.highlightAmount, 1.0, accuracy: 0.001)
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

final class FusionQualityTests: XCTestCase {

    func testAcceptableFusionPasses() {
        let verdict = FusionQuality.assess(fusedMean: 0.52, originalMean: 0.5)
        XCTAssertTrue(verdict.acceptable)
        XCTAssertNil(verdict.reason)
    }

    func testBrightnessJumpRejected() {
        let verdict = FusionQuality.assess(fusedMean: 0.8, originalMean: 0.5)
        XCTAssertFalse(verdict.acceptable)
        XCTAssertNotNil(verdict.reason)
    }

    func testBoundaryAtThreshold() {
        let verdict = FusionQuality.assess(fusedMean: 0.75, originalMean: 0.5)  // Δ=0.25 边界
        XCTAssertTrue(verdict.acceptable)
        let rejected = FusionQuality.assess(fusedMean: 0.76, originalMean: 0.5)
        XCTAssertFalse(rejected.acceptable)
    }
}

final class ZonalExposureTests: XCTestCase {

    func testHighDynamicRangeExemptsHighlights() {
        // P0-3：隔窗大光比（shadow>15% 且 highlight>3%）→ 高光豁免
        let decision = ToneMapping.decide(.init(shadowFraction: 0.2, highlightFraction: 0.05))
        XCTAssertEqual(decision.highlightAmount, 0.7, accuracy: 0.001)
    }

    func testNormalSceneKeepsHighlightRecovery() {
        // 普通场景（仅高光爆）→ 强恢复高光；v72 修正语义反转
        let decision = ToneMapping.decide(.init(shadowFraction: 0.05, highlightFraction: 0.10))
        XCTAssertEqual(decision.highlightAmount, 0.5, accuracy: 0.001)
    }
}

final class OcclusionEstimatorTests: XCTestCase {

    func testEdgeOcclusionEstimated() {
        // 中等亮度 + 高暗部占比 → 遮挡嫌疑（窗框/木梁）
        let estimate = OcclusionEstimator.estimate(shadowClipping: 0.35, brightness: 0.45)
        XCTAssertGreaterThan(estimate, 0.35)
        XCTAssertTrue(OcclusionEstimator.shouldAvoid(shadowClipping: 0.35, brightness: 0.45))
    }

    func testDarkSceneNotConfusedAsOcclusion() {
        // 整体很暗（夜景）→ 不是遮挡（亮度低 → midScene 低 → 估计低）
        let estimate = OcclusionEstimator.estimate(shadowClipping: 0.5, brightness: 0.1)
        XCTAssertLessThan(estimate, 0.2)
        XCTAssertFalse(OcclusionEstimator.shouldAvoid(shadowClipping: 0.5, brightness: 0.1))
    }

    func testBrightSceneNoOcclusion() {
        let estimate = OcclusionEstimator.estimate(shadowClipping: 0.05, brightness: 0.7)
        XCTAssertLessThan(estimate, 0.1)
        XCTAssertFalse(OcclusionEstimator.shouldAvoid(shadowClipping: 0.05, brightness: 0.7))
    }
}

final class OutputQCTests: XCTestCase {

    func testPassOnGoodMetrics() {
        let verdict = OutputQC.assess(.init(haloOvershoot: 0.2,
                                            highlightClipping: 0.02,
                                            shadowClipping: 0.1))
        XCTAssertEqual(verdict, .pass)
    }

    func testWarnOnHalo() {
        let verdict = OutputQC.assess(.init(haloOvershoot: 0.5,
                                            highlightClipping: 0.02,
                                            shadowClipping: 0.1))
        XCTAssertEqual(verdict, .warn("锐化过冲"))
    }

    func testWarnOnBlownHighlights() {
        let verdict = OutputQC.assess(.init(haloOvershoot: 0.1,
                                            highlightClipping: 0.2,
                                            shadowClipping: 0.1))
        XCTAssertEqual(verdict, .warn("高光过曝"))
    }

    func testWarnOnDarkShadows() {
        let verdict = OutputQC.assess(.init(haloOvershoot: 0.1,
                                            highlightClipping: 0.02,
                                            shadowClipping: 0.4))
        XCTAssertEqual(verdict, .warn("暗部过暗"))
    }
}

final class AspectAdvisorTests: XCTestCase {

    func testLeadingLineStreetPrefersNineSixteen() {
        let advised = AspectAdvisor.advise(mode: .street,
                                           leadingLineStrength: 0.5,
                                           symmetry: nil)
        XCTAssertEqual(advised, .nineSixteen)
    }

    func testSymmetryLandscapeKeepsThreeFour() {
        let advised = AspectAdvisor.advise(mode: .landscape,
                                           leadingLineStrength: nil,
                                           symmetry: 0.8)
        XCTAssertEqual(advised, .threeFour)
    }

    func testWeakFeaturesFallBackToModeAspect() {
        XCTAssertEqual(AspectAdvisor.advise(mode: .street,
                                            leadingLineStrength: 0.2,
                                            symmetry: 0.5), .fourFive)
        XCTAssertEqual(AspectAdvisor.advise(mode: .portrait,
                                            leadingLineStrength: nil,
                                            symmetry: nil), .fourFive)
    }
}

final class ReflectionHeuristicTests: XCTestCase {

    func testMidSceneWithSpotsSuspected() {
        // 中等亮度 + 高光块 → 反射嫌疑（顶灯/球灯）
        XCTAssertTrue(ReflectionHeuristic.shouldWarn(highlightClipping: 0.05, brightness: 0.6))
    }

    func testBrightSkyNoReflection() {
        // 高光裁剪高但亮度也高（整体过曝）→ 非反射
        XCTAssertFalse(ReflectionHeuristic.shouldWarn(highlightClipping: 0.1, brightness: 0.9))
    }

    func testNormalSceneNoWarn() {
        XCTAssertFalse(ReflectionHeuristic.shouldWarn(highlightClipping: 0.01, brightness: 0.5))
    }
}

final class WhiteBalanceClampTests: XCTestCase {

    func testFoodTemperatureClamped() {
        // food 7200K → clamp 6700K（防全局暖黄罩）
        XCTAssertEqual(SceneMode.food.whiteBalance.temperature, 6700, accuracy: 0.001)
    }

    func testFoodTintClamped() {
        // food tint 6 → clamp 4
        XCTAssertEqual(SceneMode.food.whiteBalance.tint, 4, accuracy: 0.001)
    }

    func testStreetUnchanged() {
        XCTAssertEqual(SceneMode.street.whiteBalance.temperature, 6650, accuracy: 0.001)
        XCTAssertEqual(SceneMode.street.whiteBalance.tint, 0, accuracy: 0.001)
    }
}

final class EdgeMarginPenaltyTests: XCTestCase {

    func testSubjectTouchingEdgePenalized() {
        // 主体贴边（margin≈0）→ 候选分被压低；有呼吸空间的候选更高
        let face = CGRect(x: 0.0, y: 0.2, width: 0.3, height: 0.4)  // 贴左缘
        let touching = CompositionScorer.evaluate(rect: CGRect(x: 0.0, y: 0.1, width: 0.6, height: 0.8),
                                                  subject: face, face: face, yaw: nil,
                                                  symmetry: nil, leadingLine: nil,
                                                  horizonRow: nil, visible: CGRect(x: 0, y: 0, width: 1, height: 1))
        let roomy = CompositionScorer.evaluate(rect: CGRect(x: -0.1, y: 0.1, width: 0.6, height: 0.8),
                                               subject: face, face: face, yaw: nil,
                                               symmetry: nil, leadingLine: nil,
                                               horizonRow: nil, visible: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertGreaterThan(roomy.score, touching.score, "有呼吸空间的构图应得分更高")
    }
}

final class AspectSubjectShapeTests: XCTestCase {

    func testTallSubjectPrefersNineSixteen() {
        // 高瘦主体（高楼，宽高比 0.4）→ 极致竖幅
        let advised = AspectAdvisor.advise(mode: .street,
                                           leadingLineStrength: nil,
                                           symmetry: nil,
                                           subjectAspectRatio: 0.4)
        XCTAssertEqual(advised, .nineSixteen)
    }

    func testWideSubjectFallsBack() {
        let advised = AspectAdvisor.advise(mode: .street,
                                           leadingLineStrength: nil,
                                           symmetry: nil,
                                           subjectAspectRatio: 1.2)
        XCTAssertEqual(advised, .fourFive)
    }
}

final class ReflectionSuppressorTests: XCTestCase {

    func testApplyProducesImage() {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64),
                                               format: format)
        let image = renderer.image { context in
            UIColor(white: 0.5, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            UIColor(white: 0.95, alpha: 1).setFill()
            context.fill(CGRect(x: 20, y: 20, width: 10, height: 10))  // 反射灯斑
        }
        guard let ciImage = CIImage(image: image) else {
            return XCTFail("无法构造 CIImage")
        }
        let output = ReflectionSuppressor.apply(image: ciImage)
        XCTAssertNotNil(output)
        XCTAssertEqual(output?.extent.width, 64)
        XCTAssertEqual(output?.extent.height, 64)
    }

    func testStrengthBlendsTowardOriginal() {
        // strength 0 → 原图；strength 1 → 压高光版（两者输出应不同）
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32),
                                               format: format)
        let image = renderer.image { context in
            UIColor(white: 0.6, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }
        guard let ciImage = CIImage(image: image) else {
            return XCTFail("无法构造 CIImage")
        }
        let zero = ReflectionSuppressor.apply(image: ciImage, strength: 0)
        let full = ReflectionSuppressor.apply(image: ciImage, strength: 1)
        XCTAssertNotNil(zero)
        XCTAssertNotNil(full)
        XCTAssertNotEqual(zero, full, "不同强度的柔化输出应不同")
    }
}

final class CaptureMetricsTests: XCTestCase {

    func testCodableRoundTrip() {
        let metrics = CaptureMetrics(version: "v66",
                                     reflectionSuspicion: 0.3,
                                     whiteBalanceTarget: 6650,
                                     highlightClipping: 0.02,
                                     shadowClipping: 0.1,
                                     subjectFillRatio: 0.45,
                                     occlusionRatio: 0.2,
                                     rollDegrees: 1.5,
                                     haloOvershoot: 0.1,
                                     capturedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let data = try! JSONEncoder().encode(metrics)
        let decoded = try! JSONDecoder().decode(CaptureMetrics.self, from: data)
        XCTAssertEqual(decoded, metrics)
    }

    func testSummaryContainsKeyMetrics() {
        let metrics = CaptureMetrics(version: "v66",
                                     reflectionSuspicion: 0.3,
                                     whiteBalanceTarget: 6650,
                                     highlightClipping: 0.02,
                                     shadowClipping: 0.1,
                                     subjectFillRatio: 0.45,
                                     occlusionRatio: 0.2,
                                     rollDegrees: 1.5,
                                     haloOvershoot: 0.1,
                                     capturedAt: Date())
        let summary = metrics.summary
        XCTAssertTrue(summary.contains("版本 v66"))
        XCTAssertTrue(summary.contains("反射"))
        XCTAssertTrue(summary.contains("色温"))
        XCTAssertTrue(summary.contains("主体占比"))
        XCTAssertTrue(summary.contains("遮挡"))
        XCTAssertTrue(summary.contains("水平"))
    }
}
