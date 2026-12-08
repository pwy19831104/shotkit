import XCTest
import CoreGraphics
@testable import ShotKit

final class ExpressionSignalTests: XCTestCase {

    func testSmileLiftsUpperLip() {
        // 嘴角在 y=100，上唇在 y=90（高于嘴角连线中点）→ 微笑
        let score = ExpressionSignal.smileScore(
            leftCorner: CGPoint(x: 100, y: 100),
            rightCorner: CGPoint(x: 200, y: 100),
            upperLip: CGPoint(x: 150, y: 90))
        XCTAssertEqual(score, 0.4, accuracy: 0.001)  // lift=10, width=100 → 10/100*4
    }

    func testNeutralMouthScoresLow() {
        let score = ExpressionSignal.smileScore(
            leftCorner: CGPoint(x: 100, y: 100),
            rightCorner: CGPoint(x: 200, y: 100),
            upperLip: CGPoint(x: 150, y: 102))
        XCTAssertEqual(score, 0, accuracy: 0.001)  // 下垂 → 0
    }

    func testStrongSmileClampsToOne() {
        let score = ExpressionSignal.smileScore(
            leftCorner: CGPoint(x: 100, y: 100),
            rightCorner: CGPoint(x: 200, y: 100),
            upperLip: CGPoint(x: 150, y: 60))
        XCTAssertEqual(score, 1, accuracy: 0.001)
    }

    func testEyeOpenness() {
        // 全睁：开度 30，眼宽 100 → 30/100/0.35 ≈ 0.857
        let open = ExpressionSignal.eyeOpenScore(
            top: CGPoint(x: 50, y: 100),
            bottom: CGPoint(x: 50, y: 130),
            left: CGPoint(x: 0, y: 115),
            right: CGPoint(x: 100, y: 115))
        XCTAssertEqual(open, 0.857, accuracy: 0.01)

        // 闭眼：开度 0 → 0
        let closed = ExpressionSignal.eyeOpenScore(
            top: CGPoint(x: 50, y: 115),
            bottom: CGPoint(x: 50, y: 115),
            left: CGPoint(x: 0, y: 115),
            right: CGPoint(x: 100, y: 115))
        XCTAssertEqual(closed, 0, accuracy: 0.001)
    }

    func testBlendedNeutralSignalsKeepBase() {
        // 中性 0.5 → 系数 1.0
        let score = ExpressionSignal.blended(base: 0.8, smile: 0.5, eyeOpen: 0.5)
        XCTAssertEqual(score, 0.8, accuracy: 0.001)
    }

    func testBlendedNilEqualsNeutral() {
        let withNil = ExpressionSignal.blended(base: 0.8, smile: nil, eyeOpen: nil)
        let neutral = ExpressionSignal.blended(base: 0.8, smile: 0.5, eyeOpen: 0.5)
        XCTAssertEqual(withNil, neutral, accuracy: 0.001)
    }

    func testBlendedSmileBoostsQuality() {
        let boost = ExpressionSignal.blended(base: 0.8, smile: 1, eyeOpen: 1)
        XCTAssertEqual(boost, 1.0, accuracy: 0.001)  // 系数 1.3 → 1.04 clamp 1.0
        let low = ExpressionSignal.blended(base: 0.8, smile: 0, eyeOpen: 0)
        XCTAssertEqual(low, 0.8, accuracy: 0.001)    // 表情差不扣分：系数 1.0
    }

    func testMomentDetectorWithExpression() {
        var detector = MomentDetector()
        detector.threshold = 0.9
        // 基础质量 0.8：无表情 → 0.8 < 阈值不触发
        let plain = detector.update(faceQuality: 0.8, sharpness: 1.0, now: 10)
        XCTAssertFalse(plain.isPeak)
        // 反向验证：基础质量 + 强表情提升到 1.0（clamp）
        detector.reset()
        let boosted = detector.update(faceQuality: 0.9, sharpness: 1.0,
                                      smile: 1, eyeOpen: 1, now: 20)
        XCTAssertEqual(boosted.quality, 1.0, accuracy: 0.001)  // min(0.9×1.3, 1.0)
        XCTAssertTrue(boosted.quality >= detector.threshold)
        XCTAssertTrue(boosted.isPeak)
    }

    func testMomentDetectorBackwardCompatible() {
        // 不传表情参数 → 行为与 v34 一致
        var detector = MomentDetector()
        let quality = detector.update(faceQuality: 0.8, sharpness: 0.7, now: 5).quality
        XCTAssertEqual(quality, 0.76, accuracy: 0.001)  // 0.8×0.6+0.7×0.4，无表情融合
    }
}
