import XCTest
import CoreGraphics
@testable import ShotKit

/// CropMapper 纵横比补偿数学验证：预览（分析画面）归一化框 → 照片归一化框。
/// 核心判据：映射前后框的「像素宽高比」不变（不变形）。
final class CropMapperAspectTests: XCTestCase {

    // 竖拍场景：分析画面 9:16（1080×1920），照片 3:4（3024×4032）
    private let analysisAspectPortrait: CGFloat = 9.0 / 16.0
    private let photoAspectPortrait: CGFloat = 3.0 / 4.0

    // 横拍场景：分析画面 16:9（1920×1080），照片 4:3（4032×3024）
    private let analysisAspectLandscape: CGFloat = 16.0 / 9.0
    private let photoAspectLandscape: CGFloat = 4.0 / 3.0

    func testPortraitFullFrameMapsToCenterCrop() {
        // 9:16 预览（0.5625）显示 3:4 照片（0.75）：预览更窄 → 照片左右被裁。
        // 可见宽度 = analysisAspect/photoAspect = 0.75，左右各 12.5% 在画面外
        let rect = CropMapper.photoRect(for: CGRect(x: 0, y: 0, width: 1, height: 1),
                                        analysisAspect: analysisAspectPortrait,
                                        photoAspect: photoAspectPortrait)
        XCTAssertEqual(rect.minX, 0.125, accuracy: 0.0001)   // 左右各裁 12.5%
        XCTAssertEqual(rect.minY, 0, accuracy: 0.0001)
        XCTAssertEqual(rect.width, 0.75, accuracy: 0.0001)
        XCTAssertEqual(rect.height, 1, accuracy: 0.0001)
    }

    func testLandscapeFullFrameMapsToCenterCrop() {
        // 16:9 预览显示 4:3 照片：预览更宽 → 左右被裁。
        // sub.width = analysisAspect/photoAspect = 1.778/1.333 = 1.333？超过 1！
        // 实际上 16:9 比 4:3 宽 → 预览更宽 → 照片上下被裁（height 分支）
        let rect = CropMapper.photoRect(for: CGRect(x: 0, y: 0, width: 1, height: 1),
                                        analysisAspect: analysisAspectLandscape,
                                        photoAspect: photoAspectLandscape)
        // 16:9 > 4:3 → 预览更宽 → 照片上下各裁 (1-0.75)/2
        XCTAssertEqual(rect.minY, 0.125, accuracy: 0.0001)
        XCTAssertEqual(rect.height, 0.75, accuracy: 0.0001)
        XCTAssertEqual(rect.width, 1, accuracy: 0.0001)
    }

    func testEqualAspectsPassThrough() {
        let input = CGRect(x: 0.2, y: 0.3, width: 0.5, height: 0.4)
        let rect = CropMapper.photoRect(for: input,
                                        analysisAspect: 1.5,
                                        photoAspect: 1.5)
        XCTAssertEqual(rect, input)
    }

    func testPortraitSubRectKeepsPixelAspectRatio() {
        // 不变形判据：分析画面里框的像素宽高比 == 照片里框的像素宽高比。
        // 分析 1080×1920 中 rect (0.1, 0.1, 0.3, 0.3) → 像素 324×576 → 0.5625
        let analysisRect = CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.3)
        let photoRect = CropMapper.photoRect(for: analysisRect,
                                             analysisAspect: analysisAspectPortrait,
                                             photoAspect: photoAspectPortrait)
        // 映射到照片（3024×4032）的像素宽高比
        let photoPixelAspect = (photoRect.width * 3024) / (photoRect.height * 4032)
        XCTAssertEqual(photoPixelAspect, analysisAspectPortrait, accuracy: 0.0001)
    }

    func testLandscapeSubRectKeepsPixelAspectRatio() {
        // 不变形判据：预览里框的像素宽高比 == 照片里框的像素宽高比。
        let analysisRect = CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.25)
        let photoRect = CropMapper.photoRect(for: analysisRect,
                                             analysisAspect: analysisAspectLandscape,
                                             photoAspect: photoAspectLandscape)
        let analysisPixelAspect = (analysisRect.width * 1920) / (analysisRect.height * 1080)
        let photoPixelAspect = (photoRect.width * 4032) / (photoRect.height * 3024)
        XCTAssertEqual(photoPixelAspect, analysisPixelAspect, accuracy: 0.0001)
    }

    func testSubRectStaysInsidePhoto() {
        // 任意局部框映射后必须落在照片范围内
        let rect = CropMapper.photoRect(for: CGRect(x: 0.8, y: 0.8, width: 0.2, height: 0.2),
                                        analysisAspect: analysisAspectPortrait,
                                        photoAspect: photoAspectPortrait)
        XCTAssertGreaterThanOrEqual(rect.minX, 0)
        XCTAssertGreaterThanOrEqual(rect.minY, 0)
        XCTAssertLessThanOrEqual(rect.maxX, 1)
        XCTAssertLessThanOrEqual(rect.maxY, 1)
    }

    func testGuardZeroAspectsReturnsInput() {
        let input = CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.5)
        XCTAssertEqual(CropMapper.photoRect(for: input, analysisAspect: 0, photoAspect: 1),
                       input)
        XCTAssertEqual(CropMapper.photoRect(for: input, analysisAspect: 1, photoAspect: 0),
                       input)
    }

    func testPixelsYFlip() {
        // pixels(for:in:)：归一化（左上原点）→ 像素（y 向下，顶部为 0）。
        // 归一化 maxY=1（画面底部）→ 像素 y=0（extent 顶部）
        let full = CropMapper.pixels(for: CGRect(x: 0, y: 0, width: 1, height: 1),
                                     in: CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(full, CGRect(x: 0, y: 0, width: 100, height: 100))

        // 下半屏 (y 0.5-1.0) → 像素顶部 0-50
        let bottomHalf = CropMapper.pixels(for: CGRect(x: 0, y: 0.5, width: 1, height: 0.5),
                                           in: CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(bottomHalf, CGRect(x: 0, y: 0, width: 100, height: 50))
    }

    func testPortraitCenterFaceRegionRoundTrip() {
        // 竖拍人脸在画面中心偏上：分析 rect (0.3, 0.2, 0.4, 0.4)
        // 竖拍映射：sub = (0.125, 0, 0.75, 1)
        let analysisRect = CGRect(x: 0.3, y: 0.2, width: 0.4, height: 0.4)
        let photoRect = CropMapper.photoRect(for: analysisRect,
                                             analysisAspect: analysisAspectPortrait,
                                             photoAspect: photoAspectPortrait)
        XCTAssertEqual(photoRect.minX, 0.35, accuracy: 0.0001)   // 0.125 + 0.3×0.75
        XCTAssertEqual(photoRect.minY, 0.2, accuracy: 0.0001)    // 0 + 0.2×1
        XCTAssertEqual(photoRect.width, 0.3, accuracy: 0.0001)   // 0.4×0.75
        XCTAssertEqual(photoRect.height, 0.4, accuracy: 0.0001)  // 0.4×1
    }
}
