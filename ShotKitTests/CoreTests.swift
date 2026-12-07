import XCTest
@testable import ShotKit

final class ShotSizeTests: XCTestCase {
    func testFaceFillClassification() {
        XCTAssertEqual(ShotSize.from(fill: 0.80, isFace: true), .extremeCloseUp)
        XCTAssertEqual(ShotSize.from(fill: 0.50, isFace: true), .closeUp)
        XCTAssertEqual(ShotSize.from(fill: 0.34, isFace: true), .mediumCloseUp)
        XCTAssertEqual(ShotSize.from(fill: 0.18, isFace: true), .mediumShot)
        XCTAssertEqual(ShotSize.from(fill: 0.10, isFace: true), .fullShot)
        XCTAssertEqual(ShotSize.from(fill: 0.04, isFace: true), .wideShot)
    }

    func testBodyFillClassification() {
        XCTAssertEqual(ShotSize.from(fill: 0.80, isFace: false), .fullShot)
        XCTAssertEqual(ShotSize.from(fill: 0.55, isFace: false), .mediumShot)
        XCTAssertEqual(ShotSize.from(fill: 0.20, isFace: false), .wideShot)
    }
}

final class CropPlannerTests: XCTestCase {
    private let portraitAspect: CGFloat = 1080.0 / 1920.0

    private func portraitAnalysis() -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.50, y: 0.34)
        analysis.brightness = 0.5
        return analysis
    }

    func testPlanMatchesAspectAndKeepsFaceInside() {
        let analysis = portraitAnalysis()
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: visible,
                                    analysisAspect: portraitAspect)

        XCTAssertTrue(plan.rect.insetBy(dx: -0.001, dy: -0.001).contains(analysis.face!))
        XCTAssertEqual(plan.rect.width / plan.rect.height,
                       AspectRatio.fourFive.value / portraitAspect,
                       accuracy: 0.02)
        XCTAssertEqual(plan.shotSize, .mediumCloseUp)
    }

    func testPortraitLeavesTenPercentHeadroom() {
        let analysis = portraitAnalysis()
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: portraitAspect)
        let headroom = (analysis.face!.minY - plan.rect.minY) / plan.rect.height
        XCTAssertEqual(headroom, 0.10, accuracy: 0.02)
    }

    func testPlanNeverEscapesVisibleArea() {
        var analysis = portraitAnalysis()
        analysis.face = CGRect(x: -0.04, y: 0.30, width: 0.18, height: 0.20)
        analysis.eyeCenter = nil
        let visible = CGRect(x: 0.1, y: 0.05, width: 0.8, height: 0.9)

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: visible,
                                    analysisAspect: portraitAspect)

        XCTAssertGreaterThanOrEqual(plan.rect.minX, visible.minX - 0.001)
        XCTAssertLessThanOrEqual(plan.rect.maxX, visible.maxX + 0.001)
        XCTAssertGreaterThanOrEqual(plan.rect.minY, visible.minY - 0.001)
        XCTAssertLessThanOrEqual(plan.rect.maxY, visible.maxY + 0.001)
    }

    func testNoSubjectFallsBackToCenteredAspectCrop() {
        var analysis = FrameAnalysis()
        analysis.brightness = 0.4
        let visible = CGRect(x: 0.1, y: 0, width: 0.8, height: 1)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .landscape,
                                    aspect: .threeFour,
                                    visible: visible,
                                    analysisAspect: portraitAspect)

        XCTAssertEqual(plan.rect.midX, visible.midX, accuracy: 0.01)
        XCTAssertEqual(plan.rect.midY, visible.midY, accuracy: 0.01)
        XCTAssertEqual(plan.rect.width / plan.rect.height,
                       AspectRatio.threeFour.value / portraitAspect,
                       accuracy: 0.02)
    }
}

final class CropMapperTests: XCTestCase {
    func testAnalysisRectMapsIntoPhotoSpace() {
        let rect = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let mapped = CropMapper.photoRect(for: rect, analysisAspect: 9.0 / 16.0, photoAspect: 3.0 / 4.0)

        // 预览更窄 → 照片左右各被裁掉 12.5%
        XCTAssertEqual(mapped.minX, 0.125 + 0.25 * 0.75, accuracy: 0.001)
        XCTAssertEqual(mapped.width, 0.375, accuracy: 0.001)
        XCTAssertEqual(mapped.minY, 0.25, accuracy: 0.001)
        XCTAssertEqual(mapped.height, 0.5, accuracy: 0.001)
    }

    func testPixelConversionFlipsYAxis() {
        let extent = CGRect(x: 0, y: 0, width: 4000, height: 3000)
        let pixels = CropMapper.pixels(for: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5), in: extent)
        XCTAssertEqual(pixels.minX, 1000, accuracy: 0.5)
        XCTAssertEqual(pixels.minY, 750, accuracy: 0.5)
        XCTAssertEqual(pixels.width, 2000, accuracy: 0.5)
        XCTAssertEqual(pixels.height, 1500, accuracy: 0.5)
    }
}

final class PreviewGeometryTests: XCTestCase {
    func testVisibleRectCropsSidesOnTallScreens() {
        let rect = PreviewGeometry.visibleRect(videoAspect: 9.0 / 16.0, viewAspect: 9.0 / 19.5)
        XCTAssertEqual(rect.height, 1, accuracy: 0.001)
        XCTAssertLessThan(rect.width, 1)
        XCTAssertEqual(rect.midX, 0.5, accuracy: 0.001)
    }

    func testViewRectRoundTrip() {
        let geometry = PreviewGeometry(viewSize: CGSize(width: 390, height: 844),
                                       analysisSize: CGSize(width: 1080, height: 1920))
        let normalized = CGRect(x: 0.3, y: 0.2, width: 0.4, height: 0.5)
        let view = geometry.viewRect(normalized)
        let back = geometry.analysisPoint(fromView: view.origin)
        XCTAssertEqual(back.x, normalized.minX, accuracy: 0.001)
        XCTAssertEqual(back.y, normalized.minY, accuracy: 0.001)
    }

    func testViewPointMapsEyeLine() {
        let geometry = PreviewGeometry(viewSize: CGSize(width: 390, height: 844),
                                       analysisSize: CGSize(width: 1080, height: 1920))
        let point = geometry.viewPoint(CGPoint(x: 0.5, y: 0.25))
        let back = geometry.analysisPoint(fromView: point)
        XCTAssertEqual(back.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(back.y, 0.25, accuracy: 0.001)
        XCTAssertGreaterThan(point.y, 0)
    }
}

final class CompositionRulesTests: XCTestCase {
    func testWellComposedPlanScoresHigh() {
        var analysis = FrameAnalysis()
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.5, y: 0.34)
        analysis.brightness = 0.5
        analysis.contrast = 0.25

        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: visible,
                                    analysisAspect: 1080.0 / 1920.0)
        let result = CompositionRules.evaluate(analysis: analysis, plan: plan, mode: .portrait, visible: visible)
        XCTAssertGreaterThanOrEqual(result.score, 80)
    }

    func testBadExposureAndTiltLowerTheScore() {
        var analysis = FrameAnalysis()
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.5, y: 0.34)
        analysis.brightness = 0.08
        analysis.horizonAngle = 9

        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: visible,
                                    analysisAspect: 1080.0 / 1920.0)
        let result = CompositionRules.evaluate(analysis: analysis, plan: plan, mode: .portrait, visible: visible)
        XCTAssertLessThan(result.score, 80)
        XCTAssertFalse(result.hints.isEmpty)
    }
}
