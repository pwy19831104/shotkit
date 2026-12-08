import XCTest
import UIKit
@testable import ShotKit

/// v67 缺口修复验证：手抖抑制接线（稳定度映射）+ halo 实测。
final class MotionStabilityTests: XCTestCase {

    func testSteadyHandFullStability() {
        XCTAssertEqual(MotionTiltProvider.stability(fromRollVelocity: 0), 1, accuracy: 0.001)
        XCTAssertEqual(MotionTiltProvider.stability(fromRollVelocity: 2), 0.9, accuracy: 0.001)
    }

    func testModerateShakeHalfStability() {
        XCTAssertEqual(MotionTiltProvider.stability(fromRollVelocity: 10), 0.5, accuracy: 0.001)
        XCTAssertEqual(MotionTiltProvider.stability(fromRollVelocity: -10), 0.5, accuracy: 0.001)
    }

    func testViolentShakeZeroStability() {
        XCTAssertEqual(MotionTiltProvider.stability(fromRollVelocity: 20), 0, accuracy: 0.001)
        XCTAssertEqual(MotionTiltProvider.stability(fromRollVelocity: -35), 0, accuracy: 0.001)
    }
}

final class HaloMeasureTests: XCTestCase {

    private func makeImage(_ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format)
        return renderer.image { context in draw(context.cgContext) }
    }

    func testFlatImageNoHalo() {
        let image = makeImage { ctx in
            UIColor(white: 0.5, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        XCTAssertEqual(PhotoProcessor.measureHalo(of: image), 0, accuracy: 0.001)
    }

    func testOvershootBrightLineDetected() {
        // 灰底 0.5 + 白亮线 1.0（两侧都暗）→ 过冲比 (1-0.5)/0.5 = 1.0
        let image = makeImage { ctx in
            UIColor(white: 0.5, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            UIColor(white: 1.0, alpha: 1).setFill()
            ctx.fill(CGRect(x: 30, y: 0, width: 2, height: 64))
        }
        let halo = PhotoProcessor.measureHalo(of: image)
        XCTAssertGreaterThan(halo, 0.35, "亮线过冲应被检出")
    }

    func testNaturalStepEdgeNotFlagged() {
        // 自然阶梯边缘（左暗右亮平台）→ 峰值≈亮侧平台 → 过冲≈0
        let image = makeImage { ctx in
            UIColor(white: 0.3, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 64))
            UIColor(white: 0.7, alpha: 1).setFill()
            ctx.fill(CGRect(x: 32, y: 0, width: 32, height: 64))
        }
        let halo = PhotoProcessor.measureHalo(of: image)
        XCTAssertLessThan(halo, 0.1, "自然边缘不应误判为 halo")
    }
}
