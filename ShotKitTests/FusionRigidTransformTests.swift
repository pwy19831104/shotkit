import XCTest
import CoreGraphics
import simd
@testable import ShotKit

/// v69：单应 → 刚体相似变换门控验证（融合旋转配准升级）。
final class FusionRigidTransformTests: XCTestCase {

    private func homography(a: Float, b: Float, c: Float, d: Float,
                            tx: Float, ty: Float,
                            p: Float = 0, q: Float = 0) -> matrix_float3x3 {
        matrix_float3x3(columns: (SIMD3(a, b, p), SIMD3(c, d, q), SIMD3(tx, ty, 1)))
    }

    func testPureTranslationPasses() {
        let m = homography(a: 1, b: 0, c: 0, d: 1, tx: 10, ty: 20)
        let t = ExposureFusion.rigidTransform(fromHomography: m,
                                              imageHeight: 1000,
                                              maxTranslation: 80)
        XCTAssertNotNil(t)
        XCTAssertEqual(t!.tx, 10, accuracy: 0.001)
        XCTAssertEqual(t!.ty, -20, accuracy: 0.001)  // Vision y-down → CI y-up
        XCTAssertEqual(t!.a, 1, accuracy: 0.001)
        XCTAssertEqual(t!.b, 0, accuracy: 0.001)
    }

    func testSmallRotationPassesWithCorrectPivot() {
        let theta: Float = 2 * .pi / 180
        let m = homography(a: cos(theta), b: sin(theta),
                           c: -sin(theta), d: cos(theta), tx: 0, ty: 0)
        let height: CGFloat = 1000
        let t = ExposureFusion.rigidTransform(fromHomography: m,
                                              imageHeight: height,
                                              maxTranslation: 80)
        XCTAssertNotNil(t)
        // 线性部分：CI 旋转方向取反
        XCTAssertEqual(t!.a, CGFloat(cos(theta)), accuracy: 0.0001)
        XCTAssertEqual(t!.b, -CGFloat(sin(theta)), accuracy: 0.0001)
        // 轴心不变量：Vision 原点 (0,0) = CI (0, H)，零平移时应保持不动
        let fixed = CGPoint(x: 0, y: height).applying(t!)
        XCTAssertEqual(fixed.x, 0, accuracy: 0.01)
        XCTAssertEqual(fixed.y, height, accuracy: 0.01)
    }

    func testLargeRotationRejected() {
        let theta: Float = 10 * .pi / 180
        let m = homography(a: cos(theta), b: sin(theta),
                           c: -sin(theta), d: cos(theta), tx: 0, ty: 0)
        XCTAssertNil(ExposureFusion.rigidTransform(fromHomography: m,
                                                   imageHeight: 1000,
                                                   maxTranslation: 80))
    }

    func testPerspectiveRejected() {
        let m = homography(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0, p: 0.001)
        XCTAssertNil(ExposureFusion.rigidTransform(fromHomography: m,
                                                   imageHeight: 1000,
                                                   maxTranslation: 80))
    }

    func testScaleDriftRejected() {
        let m = homography(a: 1.2, b: 0, c: 0, d: 1.2, tx: 0, ty: 0)
        XCTAssertNil(ExposureFusion.rigidTransform(fromHomography: m,
                                                   imageHeight: 1000,
                                                   maxTranslation: 80))
    }

    func testShearRejected() {
        let m = homography(a: 1, b: 0, c: 0.3, d: 1, tx: 0, ty: 0)
        XCTAssertNil(ExposureFusion.rigidTransform(fromHomography: m,
                                                   imageHeight: 1000,
                                                   maxTranslation: 80))
    }

    func testLargeTranslationRejected() {
        let m = homography(a: 1, b: 0, c: 0, d: 1, tx: 60, ty: 60)  // hypot ≈ 84.9 > 80
        XCTAssertNil(ExposureFusion.rigidTransform(fromHomography: m,
                                                   imageHeight: 1000,
                                                   maxTranslation: 80))
    }
}
