import XCTest
import CoreImage
import UIKit
@testable import ShotKit

/// 锐化过冲检测 + 边缘感知锐化验证（v58，专家报告 P0-2）。
final class HaloDetectorTests: XCTestCase {

    func testOvershootRatioBasic() {
        XCTAssertEqual(HaloDetector.overshootRatio(peak: 140, background: 100),
                       0.4, accuracy: 0.001)
        XCTAssertEqual(HaloDetector.overshootRatio(peak: 100, background: 100),
                       0, accuracy: 0.001)
    }

    func testDarkBackgroundGuardsDivision() {
        XCTAssertEqual(HaloDetector.overshootRatio(peak: 1, background: 0), 0)
    }

    func testHaloThresholdJudgement() {
        XCTAssertTrue(HaloDetector.isHalo(peak: 150, background: 100))    // 0.5 > 0.35
        XCTAssertFalse(HaloDetector.isHalo(peak: 120, background: 100))   // 0.2 < 0.35
        XCTAssertFalse(HaloDetector.isHalo(peak: 135, background: 100))   // 0.35 边界不含
    }

    func testEdgeAwareSharpeningProducesImage() {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64),
                                               format: format)
        let image = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            UIColor.white.setFill()
            context.fill(CGRect(x: 24, y: 0, width: 16, height: 64))  // 强垂直边缘
        }
        guard let ciImage = CIImage(image: image) else {
            return XCTFail("无法构造 CIImage")
        }
        let sharpened = ciImage.applyingFilter("CIUnsharpMask", parameters: [
            kCIInputRadiusKey: 1.2,
            kCIInputIntensityKey: 0.52
        ])
        let output = EdgeAwareSharpening.apply(unsharpened: ciImage, sharpened: sharpened)
        XCTAssertNotNil(output)
        XCTAssertEqual(output?.extent.width, 64)
        XCTAssertEqual(output?.extent.height, 64)
    }

    func testEdgeAwareOutputDiffersFromPlainSharpening() {
        // 弱验证：边缘感知输出与直接锐化不同（边缘区被抑制修改）。
        // 单列像素精确断言对 CI 滤镜数值过于脆弱（CIEdges/Blur 细节难预判）。
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64),
                                               format: format)
        let image = renderer.image { context in
            UIColor(white: 0.3, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            UIColor(white: 0.9, alpha: 1).setFill()
            context.fill(CGRect(x: 30, y: 0, width: 4, height: 64))  // 亮条强边缘
        }
        guard let ciImage = CIImage(image: image) else {
            return XCTFail("无法构造测试图")
        }
        let sharpened = ciImage.applyingFilter("CIUnsharpMask", parameters: [
            kCIInputRadiusKey: 1.2,
            kCIInputIntensityKey: 0.52
        ])
        guard let edgeAware = EdgeAwareSharpening.apply(unsharpened: ciImage, sharpened: sharpened) else {
            return XCTFail("边缘感知锐化失败")
        }
        guard let cgSharpened = CIContext().createCGImage(sharpened, from: sharpened.extent),
              let cgEdgeAware = CIContext().createCGImage(edgeAware, from: edgeAware.extent) else {
            return XCTFail("渲染失败")
        }
        let dataSharpened = cgSharpened.dataProvider?.data as Data?
        let dataEdgeAware = cgEdgeAware.dataProvider?.data as Data?
        XCTAssertNotEqual(dataSharpened, dataEdgeAware, "边缘感知锐化应修改边缘区域")
    }
}
