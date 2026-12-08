import XCTest
import AVFoundation
@testable import ShotKit

/// 设备旋转方向映射验证（v42）：分析坐标系必须跟随真实持机方向，
/// 否则横拍裁切映射拉伸（用户反馈的扭曲根因）。
final class CameraPolicyRotationTests: XCTestCase {

    func testPortraitUprightMapsToRight() {
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: 90), .right)
        XCTAssertEqual(CameraPolicy.orientation(for: .front, rotationAngle: 90), .rightMirrored)
    }

    func testLandscapeHomeRightMapsToUp() {
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: 0), .up)
        XCTAssertEqual(CameraPolicy.orientation(for: .front, rotationAngle: 0), .upMirrored)
    }

    func testLandscapeHomeLeftMapsToDown() {
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: 180), .down)
        XCTAssertEqual(CameraPolicy.orientation(for: .front, rotationAngle: 180), .downMirrored)
    }

    func testUpsideDownMapsToLeft() {
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: 270), .left)
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: -90), .left)
        XCTAssertEqual(CameraPolicy.orientation(for: .front, rotationAngle: 270), .leftMirrored)
    }

    func testUprightSizeSwapsForRotatedOrientations() {
        // 竖持（.right/.rightMirrored/.left/.leftMirrored）→ 交换宽高
        XCTAssertEqual(CameraPolicy.uprightSize(bufferWidth: 1920, bufferHeight: 1080,
                                                orientation: .right),
                       CGSize(width: 1080, height: 1920))
        XCTAssertEqual(CameraPolicy.uprightSize(bufferWidth: 1920, bufferHeight: 1080,
                                                orientation: .rightMirrored),
                       CGSize(width: 1080, height: 1920))
        XCTAssertEqual(CameraPolicy.uprightSize(bufferWidth: 1920, bufferHeight: 1080,
                                                orientation: .left),
                       CGSize(width: 1080, height: 1920))
    }

    func testUprightSizeKeepsForUnrotatedOrientations() {
        // 横持（.up/.down/.upMirrored/.downMirrored）→ 不交换
        XCTAssertEqual(CameraPolicy.uprightSize(bufferWidth: 1920, bufferHeight: 1080,
                                                orientation: .up),
                       CGSize(width: 1920, height: 1080))
        XCTAssertEqual(CameraPolicy.uprightSize(bufferWidth: 1920, bufferHeight: 1080,
                                                orientation: .down),
                       CGSize(width: 1920, height: 1080))
        XCTAssertEqual(CameraPolicy.uprightSize(bufferWidth: 1920, bufferHeight: 1080,
                                                orientation: .upMirrored),
                       CGSize(width: 1920, height: 1080))
    }

    func testLandscapeAnalysisAspectIsCorrect() {
        // 横拍端到端：upright 横 16:9 → analysisAspect = 1.778（修复前错为 0.5625）
        let upright = CameraPolicy.uprightSize(bufferWidth: 1920, bufferHeight: 1080,
                                               orientation: .up)
        let aspect = upright.width / upright.height
        XCTAssertEqual(aspect, 16.0 / 9.0, accuracy: 0.001)
    }
}

/// 48MP 输出筛选验证（v56）：从支持尺寸选最大高分辨率档。
final class HighResSelectionTests: XCTestCase {

    func testPicksLargestAboveThreshold() {
        let dims = [CMVideoDimensions(width: 4032, height: 3024),
                    CMVideoDimensions(width: 8064, height: 6048),
                    CMVideoDimensions(width: 5712, height: 4284)]
        let picked = CameraSession.highestResolution(among: dims)
        XCTAssertEqual(picked?.width, 8064)
        XCTAssertEqual(picked?.height, 6048)
    }

    func testNoHighResReturnsNil() {
        let dims = [CMVideoDimensions(width: 4032, height: 3024),
                    CMVideoDimensions(width: 3840, height: 2160)]
        XCTAssertNil(CameraSession.highestResolution(among: dims))
    }

    func testEmptyReturnsNil() {
        XCTAssertNil(CameraSession.highestResolution(among: []))
    }
}

/// v76：界面方向 → 视频旋转角映射（横屏支持）。
final class InterfaceOrientationMappingTests: XCTestCase {

    func testOrientationToVideoAngle() {
        XCTAssertEqual(CameraPolicy.videoRotationAngle(for: .portrait), 90)
        XCTAssertEqual(CameraPolicy.videoRotationAngle(for: .portraitUpsideDown), 270)
        XCTAssertEqual(CameraPolicy.videoRotationAngle(for: .landscapeLeft), 0)
        XCTAssertEqual(CameraPolicy.videoRotationAngle(for: .landscapeRight), 180)
    }

    func testLandscapeAnalysisOrientation() {
        // 横屏（0°）→ .up（不交换宽高）；竖屏（90°）→ .right（交换）
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: 0), .up)
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: 180), .down)
        XCTAssertEqual(CameraPolicy.orientation(for: .back, rotationAngle: 90), .right)
    }
}
