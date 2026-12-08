import XCTest
import CoreGraphics
@testable import ShotKit

/// 评分制构图（v53）验证：能量函数各因素 + 端到端候选选择。
final class CompositionScorerTests: XCTestCase {

    private let visible = CGRect(x: 0, y: 0, width: 1, height: 1)

    private func makeAnalysis(face: CGRect?, yaw: CGFloat? = nil,
                              symmetry: CGFloat? = nil,
                              leadingLine: LeadingLine? = nil) -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.face = face
        analysis.faceYaw = yaw
        analysis.symmetry = symmetry
        analysis.leadingLine = leadingLine
        return analysis
    }

    func testGazeLeadRoomPrefersRoomierSide() {
        // 看右（yaw > 0）→ 右侧空间大的候选分更高
        let face = CGRect(x: 0.2, y: 0.2, width: 0.3, height: 0.4)
        let roomyRight = CompositionScorer.evaluate(rect: CGRect(x: 0.05, y: 0.1, width: 0.7, height: 0.8),
                                                    subject: face, face: face, yaw: 0.5,
                                                    symmetry: nil, leadingLine: nil, visible: visible)
        let tightRight = CompositionScorer.evaluate(rect: CGRect(x: 0.25, y: 0.1, width: 0.7, height: 0.8),
                                                    subject: face, face: face, yaw: 0.5,
                                                    symmetry: nil, leadingLine: nil, visible: visible)
        XCTAssertGreaterThan(roomyRight.score, tightRight.score)
        XCTAssertTrue(roomyRight.reasons.contains { $0.contains("视线") })
    }

    func testSymmetryPrefersCentered() {
        let face = CGRect(x: 0.4, y: 0.2, width: 0.2, height: 0.3)
        let centered = CompositionScorer.evaluate(rect: CGRect(x: 0.2, y: 0.1, width: 0.6, height: 0.8),
                                                  subject: face, face: face, yaw: nil,
                                                  symmetry: 0.85, leadingLine: nil, visible: visible)
        let offCenter = CompositionScorer.evaluate(rect: CGRect(x: 0.0, y: 0.1, width: 0.6, height: 0.8),
                                                   subject: face, face: face, yaw: nil,
                                                   symmetry: 0.85, leadingLine: nil, visible: visible)
        XCTAssertGreaterThan(centered.score, offCenter.score)
        XCTAssertTrue(centered.reasons.contains { $0.contains("锁中线") })
    }

    func testRuleOfThirdsPeak() {
        // 主体正对三分线的候选分 > 正中的候选
        let face = CGRect(x: 0.45, y: 0.3, width: 0.2, height: 0.3)  // 中心 0.55
        let onThird = CompositionScorer.evaluate(rect: CGRect(x: 0.15, y: 0.1, width: 0.6, height: 0.8),
                                                 subject: face, face: face, yaw: nil,
                                                 symmetry: nil, leadingLine: nil, visible: visible)
        let deadCenter = CompositionScorer.evaluate(rect: CGRect(x: 0.25, y: 0.1, width: 0.6, height: 0.8),
                                                    subject: face, face: face, yaw: nil,
                                                    symmetry: nil, leadingLine: nil, visible: visible)
        XCTAssertGreaterThan(onThird.score, deadCenter.score)
    }

    func testHeadroomIdealNearElevenPercent() {
        let face = CGRect(x: 0.35, y: 0.20, width: 0.3, height: 0.4)
        let ideal = CompositionScorer.evaluate(rect: CGRect(x: 0.2, y: 0.11, width: 0.6, height: 0.8),
                                               subject: face, face: face, yaw: nil,
                                               symmetry: nil, leadingLine: nil, visible: visible)
        let tooTight = CompositionScorer.evaluate(rect: CGRect(x: 0.2, y: 0.30, width: 0.6, height: 0.8),
                                                  subject: face, face: face, yaw: nil,
                                                  symmetry: nil, leadingLine: nil, visible: visible)
        XCTAssertGreaterThan(ideal.score, tooTight.score)
        XCTAssertTrue(ideal.reasons.contains { $0.contains("头部留白") })
    }

    func testLeadingLineAnchorSide() {
        let face = CGRect(x: 0.15, y: 0.3, width: 0.2, height: 0.3)
        let line = LeadingLine(slope: 0.8, strength: 0.6)
        let onAnchor = CompositionScorer.evaluate(rect: CGRect(x: 0.0, y: 0.1, width: 0.6, height: 0.8),
                                                  subject: face, face: face, yaw: nil,
                                                  symmetry: nil, leadingLine: line, visible: visible)
        let offAnchor = CompositionScorer.evaluate(rect: CGRect(x: 0.4, y: 0.1, width: 0.6, height: 0.8),
                                                   subject: face, face: face, yaw: nil,
                                                   symmetry: nil, leadingLine: line, visible: visible)
        XCTAssertGreaterThan(onAnchor.score, offAnchor.score)
        XCTAssertTrue(onAnchor.reasons.contains { $0.contains("引导线") })
    }

    func testCropLossPrefersLargerRect() {
        let face = CGRect(x: 0.4, y: 0.3, width: 0.2, height: 0.3)
        let large = CompositionScorer.evaluate(rect: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8),
                                               subject: face, face: face, yaw: nil,
                                               symmetry: nil, leadingLine: nil, visible: visible)
        let small = CompositionScorer.evaluate(rect: CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4),
                                               subject: face, face: face, yaw: nil,
                                               symmetry: nil, leadingLine: nil, visible: visible)
        XCTAssertGreaterThan(large.score, small.score)
    }

    func testScoredPlanEndToEndPortraitGaze() {
        // 人像 + 看右：scoredPlan 主体应偏左（右侧留白），且给出理由
        let analysis = makeAnalysis(face: CGRect(x: 0.45, y: 0.3, width: 0.2, height: 0.35),
                                    yaw: 0.6)
        let scored = CropPlanner.scoredPlan(analysis: analysis,
                                            mode: .portrait,
                                            aspect: .fourFive,
                                            visible: visible,
                                            analysisAspect: 9.0 / 16.0)
        XCTAssertFalse(scored.reasons.isEmpty, "评分制构图应给出获胜理由")
        let base = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: visible,
                                    analysisAspect: 9.0 / 16.0)
        XCTAssertNotEqual(scored.plan.rect, base.rect, "评分制应选出与规则链不同的构图")
        // 看右 → 主体在成片左侧（右侧留白）
        XCTAssertLessThan(scored.plan.rect.midX, 0.5 + 0.0001)
    }

    func testScoredPlanFallbackWithoutSubject() {
        var analysis = FrameAnalysis()
        analysis.face = nil
        analysis.person = nil
        analysis.salient = nil
        let scored = CropPlanner.scoredPlan(analysis: analysis,
                                            mode: .auto,
                                            aspect: .fourFive,
                                            visible: visible,
                                            analysisAspect: 9.0 / 16.0)
        XCTAssertEqual(scored.score, 1)
        XCTAssertTrue(scored.reasons.isEmpty)
    }

    func testHorizonPrefersThirdPosition() {
        // v54：地平线在裁切框内落 0.36 位置的候选分 > 居中候选
        var analysis = FrameAnalysis()
        analysis.salient = CGRect(x: 0.4, y: 0.2, width: 0.2, height: 0.25)
        analysis.horizonRow = 0.36
        let onThird = CompositionScorer.evaluate(rect: CGRect(x: 0.2, y: 0.0, width: 0.6, height: 1.0),
                                                 subject: analysis.salient!, face: nil, yaw: nil,
                                                 symmetry: nil, leadingLine: nil,
                                                 horizonRow: 0.36, visible: visible)
        let centered = CompositionScorer.evaluate(rect: CGRect(x: 0.2, y: -0.14, width: 0.6, height: 1.0),
                                                  subject: analysis.salient!, face: nil, yaw: nil,
                                                  symmetry: nil, leadingLine: nil,
                                                  horizonRow: 0.36, visible: visible)
        XCTAssertGreaterThan(onThird.score, centered.score)
        XCTAssertTrue(onThird.reasons.contains { $0.contains("地平线") })
    }

    func testMomentStabilitySuppressesShakyFrames() {
        // v54：手抖（stability 0）时瞬间质量打 6 折，抑制误触发
        var detector = MomentDetector()
        detector.threshold = 0.9
        let steady = detector.update(faceQuality: 0.9, sharpness: 1.0,
                                     stability: 1.0, now: 10)
        detector.reset()
        let shaky = detector.update(faceQuality: 0.9, sharpness: 1.0,
                                    stability: 0.0, now: 10)
        XCTAssertEqual(shaky.quality, 0.564, accuracy: 0.01)  // (0.9×0.6+1.0×0.4)×0.6
        XCTAssertGreaterThan(steady.quality, shaky.quality)
        XCTAssertFalse(shaky.isPeak, "手抖时不触发决定性瞬间")
    }
}
