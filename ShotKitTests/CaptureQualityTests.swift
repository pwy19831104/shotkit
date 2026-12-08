import XCTest
import CoreGraphics
@testable import ShotKit

/// v70 清晰度结构性修复验证：质量策略 / 对齐残差 / 自适应半径。
final class CaptureQualityStrategyTests: XCTestCase {

    func testBrightCleanScenePrefersSingleShot() {
        XCTAssertTrue(CaptureQualityStrategy.preferHighResSingleShot(
            brightness: 0.6, shadowClipping: 0.05, highlightClipping: 0.02))
    }

    func testDarkScenePrefersBracket() {
        XCTAssertFalse(CaptureQualityStrategy.preferHighResSingleShot(
            brightness: 0.2, shadowClipping: 0.4, highlightClipping: 0.01))
    }

    func testHeavyShadowPrefersBracket() {
        // 亮度够但暗部重（隔窗大光比）→ 三连拍保两端
        XCTAssertFalse(CaptureQualityStrategy.preferHighResSingleShot(
            brightness: 0.5, shadowClipping: 0.2, highlightClipping: 0.02))
    }

    func testBlownHighlightsPrefersBracket() {
        XCTAssertFalse(CaptureQualityStrategy.preferHighResSingleShot(
            brightness: 0.6, shadowClipping: 0.05, highlightClipping: 0.1))
    }
}

final class AlignmentResidualTests: XCTestCase {

    func testIdenticalArraysZeroResidual() {
        let a: [CGFloat] = [0.2, 0.5, 0.8, 0.4, 0.6, 0.3]
        XCTAssertEqual(FusionQuality.alignmentResidual(a: a, b: a) ?? -1, 0, accuracy: 0.0001)
    }

    func testPureExposureGainNormalizesAway() {
        // ±1EV 曝光差 = 纯增益 → 归一化后残差 0（不误杀正常融合）
        let a: [CGFloat] = [0.2, 0.5, 0.8, 0.4]
        let b = a.map { $0 * 1.4 }
        XCTAssertEqual(FusionQuality.alignmentResidual(a: a, b: b) ?? -1, 0, accuracy: 0.0001)
    }

    func testShiftedPatternLargeResidual() {
        // 半周期错位条纹 → 归一化 MAD 1.2 ≫ 0.30（错位被检出）
        let a: [CGFloat] = (0..<64).map { $0 % 8 < 4 ? 0.2 : 0.8 }
        let b: [CGFloat] = (0..<64).map { ($0 + 4) % 8 < 4 ? 0.2 : 0.8 }
        let r = FusionQuality.alignmentResidual(a: a, b: b) ?? 0
        XCTAssertGreaterThan(r, 0.30)
    }

    func testInvalidInputsReturnNil() {
        XCTAssertNil(FusionQuality.alignmentResidual(a: [], b: []))
        XCTAssertNil(FusionQuality.alignmentResidual(a: [0.5], b: [0.5, 0.5]))
        XCTAssertNil(FusionQuality.alignmentResidual(a: [0.001, 0.002], b: [0.001, 0.002]))
    }
}

final class AdaptiveRadiusTests: XCTestCase {

    func testRadiusScalesWithResolution() {
        XCTAssertEqual(AdaptiveSharpness.radius(forShortEdge: 2400), 1.2, accuracy: 0.001)
        XCTAssertEqual(AdaptiveSharpness.radius(forShortEdge: 4800), 2.4, accuracy: 0.001)
    }

    func testRadiusClamped() {
        XCTAssertEqual(AdaptiveSharpness.radius(forShortEdge: 8064), 4.0, accuracy: 0.001)
        XCTAssertEqual(AdaptiveSharpness.radius(forShortEdge: 1000), 1.2, accuracy: 0.001)
    }
}

/// v74 候选滞回：轻微抖动保持上一帧构图，防框横跳。
final class CompositionHysteresisTests: XCTestCase {

    func testHysteresisKeepsPreviousOnJitter() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.4, y: 0.3, width: 0.2, height: 0.25)
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let aa: CGFloat = 1080.0 / 1920.0
        let first = CropPlanner.scoredPlan(analysis: analysis, mode: .portrait,
                                           aspect: .fourFive, visible: visible, analysisAspect: aa)
        // 轻微抖动（0.5% 位移）→ 应保持上一帧构图
        analysis.face = CGRect(x: 0.405, y: 0.302, width: 0.2, height: 0.25)
        let second = CropPlanner.scoredPlan(analysis: analysis, mode: .portrait,
                                            aspect: .fourFive, visible: visible, analysisAspect: aa,
                                            previous: first)
        XCTAssertEqual(second.plan.rect, first.plan.rect, "轻微抖动应滞回保持上一帧构图")
    }

    func testAngleAdviceSuppressedWhenExtreme() {
        // 风景模式（目标 -10°）但手机俯拍 -107° → delta 97° → 抑制荒谬建议
        XCTAssertEqual(AngleAdvisor.advice(for: .landscape, currentPitch: -107), "")
    }
}

/// v75：亮房间+暗家具 → 48MP 单拍（暗物是纯暗非噪点，阴影降噪处理）。
final class BrightRoomDarkFurnitureTests: XCTestCase {

    func testBrightRoomWithDarkPianoPrefersSingleShot() {
        // 真机：亮墙房间（brightness 0.6）+ 黑钢琴（shadow 0.3）→ 应 48MP 单拍保分辨率
        XCTAssertTrue(CaptureQualityStrategy.preferHighResSingleShot(
            brightness: 0.6, shadowClipping: 0.3, highlightClipping: 0.04))
    }

    func testBrightButSeverelyBlownStillBracket() {
        // 高光严重过曝（>10%）→ 仍三连拍恢复
        XCTAssertFalse(CaptureQualityStrategy.preferHighResSingleShot(
            brightness: 0.6, shadowClipping: 0.3, highlightClipping: 0.15))
    }
}

/// v77：距离提示只在裁切被钳制时触发（自动构图可补偿时不提示，防卡死）。
final class DistanceHintClampTests: XCTestCase {

    func testStepBackOnlyWhenCropClamped() {
        var analysis = FrameAnalysis()
        analysis.face = CGRect(x: 0.3, y: 0.2, width: 0.4, height: 0.6)
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        // 裁切到顶（height 1.0）+ 主体占 60% > target×1.45 → 提示后退
        var plan = CropPlan(rect: CGRect(x: 0, y: 0, width: 0.8, height: 1.0),
                            shotSize: .fullShot, confidence: 0.8, subjectIsFace: true)
        let clamped = CompositionRules.evaluate(analysis: analysis, plan: plan,
                                                mode: .portrait, visible: visible)
        XCTAssertTrue(clamped.hints.contains { $0.contains("后退") })
        // 裁切未到顶（height 0.6，自动构图可补偿）→ 不提示后退
        plan.rect = CGRect(x: 0, y: 0, width: 0.8, height: 0.6)
        let free = CompositionRules.evaluate(analysis: analysis, plan: plan,
                                             mode: .portrait, visible: visible)
        XCTAssertFalse(free.hints.contains { $0.contains("后退") })
    }
}
