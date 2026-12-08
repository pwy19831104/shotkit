import XCTest
import UIKit
@testable import ShotKit

/// normalized 转正宽高验证（v43）：
/// 竖拍照片（横 CGImage + .right orientation）转正后必须是竖尺寸（w<h），
/// 修复前画布不交换宽高 → 成片横向拉伸。
final class PhotoProcessorNormalizedTests: XCTestCase {

    /// 生成纯色横 CGImage（400×300），模拟竖拍照片的 sensor 方向像素。
    private func makeCGImage(width: Int, height: Int) -> CGImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height),
                                               format: format)
        let image = renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return image.cgImage!
    }

    func testPortraitRightOrientationSwapsToUpright() {
        // 竖拍：横 CGImage 400×300 + .right → normalized 300×400（竖）
        let cgImage = makeCGImage(width: 400, height: 300)
        let portrait = UIImage(cgImage: cgImage, scale: 1, orientation: .right)
        let normalized = PhotoProcessor.normalized(portrait)
        XCTAssertEqual(normalized.imageOrientation, .up)
        XCTAssertEqual(normalized.size.width, 300)
        XCTAssertEqual(normalized.size.height, 400)
    }

    func testPortraitLeftOrientationSwapsToUpright() {
        let cgImage = makeCGImage(width: 400, height: 300)
        let portrait = UIImage(cgImage: cgImage, scale: 1, orientation: .left)
        let normalized = PhotoProcessor.normalized(portrait)
        XCTAssertEqual(normalized.imageOrientation, .up)
        XCTAssertEqual(normalized.size.width, 300)
        XCTAssertEqual(normalized.size.height, 400)
    }

    func testLandscapeDownOrientationKeepsSize() {
        // 横拍倒置：.down 只旋转 180°，宽高不变
        let cgImage = makeCGImage(width: 400, height: 300)
        let landscape = UIImage(cgImage: cgImage, scale: 1, orientation: .down)
        let normalized = PhotoProcessor.normalized(landscape)
        XCTAssertEqual(normalized.imageOrientation, .up)
        XCTAssertEqual(normalized.size.width, 400)
        XCTAssertEqual(normalized.size.height, 300)
    }

    func testUpOrientationReturnsAsIs() {
        let cgImage = makeCGImage(width: 400, height: 300)
        let upright = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        let normalized = PhotoProcessor.normalized(upright)
        XCTAssertEqual(normalized.size.width, 400)
        XCTAssertEqual(normalized.size.height, 300)
    }

    func testNormalizedOutputMatchesUIKitDisplaySize() {
        // v44 核心：输出尺寸 = UIKit 转正显示尺寸（image.size），
        // 不依赖 cgImage 物理像素方向——真机 HEIC 解码可能给已转正竖像素。
        let cgImage = makeCGImage(width: 400, height: 300)
        let portrait = UIImage(cgImage: cgImage, scale: 1, orientation: .right)
        XCTAssertEqual(portrait.size.width, 300, "UIImage.size 已按 EXIF 转正")
        XCTAssertEqual(portrait.size.height, 400)
        let normalized = PhotoProcessor.normalized(portrait)
        XCTAssertEqual(normalized.size.width, 300)
        XCTAssertEqual(normalized.size.height, 400)
        XCTAssertEqual(normalized.imageOrientation, .up)
    }

    func testCropUpsamplingBoostsShortEdge() {
        // v48：裁切后成片最短边低于 2800 → Lanczos 上采样（最多 2 倍）
        let cgImage = makeCGImage(width: 400, height: 300)
        let upright = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        let rendered = PhotoProcessor.render(image: upright,
                                             crop: CGRect(x: 0.2, y: 0.1, width: 0.4, height: 0.5),
                                             analysisAspect: 4.0 / 3.0,
                                             aspect: .fourFive,
                                             look: .natural)
        XCTAssertNotNil(rendered)
        // 裁切后约 160×150 → 最短边 150 → 放大 2 倍 → 300
        let shortEdge = min(rendered!.size.width, rendered!.size.height)
        XCTAssertGreaterThan(shortEdge, 150, "裁切后应被 Lanczos 上采样")
        XCTAssertLessThanOrEqual(shortEdge, 300 + 1, "放大不超过 2 倍上限")
    }

    func testSmallImageUpsamplingCappedAt2x() {
        // 测试图（400×300）短边 300 < 2800 → Lanczos 上采样 2 倍封顶 → 800×600
        let cgImage = makeCGImage(width: 400, height: 300)
        let upright = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        let rendered = PhotoProcessor.render(image: upright,
                                             crop: nil,
                                             analysisAspect: 4.0 / 3.0,
                                             aspect: .fourFive,
                                             look: .natural)
        XCTAssertNotNil(rendered)
        XCTAssertEqual(rendered!.size.width, 800)
        XCTAssertEqual(rendered!.size.height, 600)
    }

    func testRenderPortraitImageIsNotStretched() {
        // 端到端：竖拍照片（横 CGImage + .right）render 后成片宽高比 < 1（竖）
        // 修复前：normalized 画布 400×300 横向拉伸 → 成片接近横图
        let cgImage = makeCGImage(width: 400, height: 300)
        let portrait = UIImage(cgImage: cgImage, scale: 1, orientation: .right)
        let rendered = PhotoProcessor.render(image: PhotoProcessor.normalized(portrait),
                                             crop: CGRect(x: 0.2, y: 0.1, width: 0.6, height: 0.7),
                                             analysisAspect: 9.0 / 16.0,
                                             aspect: .fourFive,
                                             look: .natural)
        XCTAssertNotNil(rendered)
        let aspectRatio = rendered!.size.width / rendered!.size.height
        XCTAssertLessThan(aspectRatio, 1.0, "成片必须是竖图（宽<高），修复前被横向拉伸成横图")
        // 不变形判据：成片宽高比 = crop rect 像素宽高比（0.6×1080 / 0.7×1920 ≈ 0.482），
        // 而非 aspect 值 0.8——修复前横向拉伸时该值会接近 1.0+。
        XCTAssertEqual(aspectRatio, 0.482, accuracy: 0.02)
    }
}

extension PhotoProcessorNormalizedTests {
    func testRenderDeterministic() {
        // 回归稳定性（专家报告五-13）：同图两次渲染结果一致
        let cgImage = makeCGImage(width: 400, height: 300)
        let upright = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        let first = PhotoProcessor.render(image: upright, crop: nil,
                                          analysisAspect: 4.0 / 3.0,
                                          aspect: .fourFive, look: .natural)
        let second = PhotoProcessor.render(image: upright, crop: nil,
                                           analysisAspect: 4.0 / 3.0,
                                           aspect: .fourFive, look: .natural)
        XCTAssertEqual(first?.pngData(), second?.pngData(), "同图多次渲染必须确定一致")
    }
}
