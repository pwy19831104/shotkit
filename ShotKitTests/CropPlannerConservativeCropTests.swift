import XCTest
import CoreGraphics
@testable import ShotKit

/// 静物/宠物场景裁切保守化验证（v41）：
/// food/pet 最小裁切高度 50%（最大放大 2 倍），其他场景保持 30%（最大 3.3 倍）。
final class CropPlannerConservativeCropTests: XCTestCase {

    private func makeAnalysis(subject: CGRect) -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.salient = subject
        return analysis
    }

    private func plan(mode: SceneMode, subject: CGRect) -> CropPlan {
        let analysis = makeAnalysis(subject: subject)
        return CropPlanner.plan(analysis: analysis,
                                mode: mode,
                                aspect: mode.aspect,
                                visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                analysisAspect: 9.0 / 16.0)
    }

    func testFoodSmallSubjectCropsConservatively() {
        // 小主体（占画面 10%）：food 模式裁切高度 ≥ 50% 画面（最大放大 2 倍）
        let plan = self.plan(mode: .food, subject: CGRect(x: 0.45, y: 0.45, width: 0.1, height: 0.1))
        XCTAssertGreaterThanOrEqual(plan.rect.height, 0.5 - 0.0001)
        XCTAssertGreaterThanOrEqual(plan.rect.width, 0.5 - 0.0001)
    }

    func testPetSmallSubjectCropsConservatively() {
        let plan = self.plan(mode: .pet, subject: CGRect(x: 0.4, y: 0.4, width: 0.12, height: 0.15))
        XCTAssertGreaterThanOrEqual(plan.rect.height, 0.5 - 0.0001)
    }

    func testPortraitSmallFaceStillAllowsTightCrop() {
        // 人像场景保持原行为：小脸可裁到 30% 高度（紧特写）
        var analysis = makeAnalysis(subject: CGRect(x: 0, y: 0, width: 0, height: 0))
        analysis.face = CGRect(x: 0.4, y: 0.4, width: 0.08, height: 0.1)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: 9.0 / 16.0)
        XCTAssertLessThan(plan.rect.height, 0.5)
    }

    func testAutoModeUnchanged() {
        // auto 模式（默认场景）保持 30% 下限：主体很小 → 裁到 0.30
        let plan = self.plan(mode: .auto, subject: CGRect(x: 0.45, y: 0.45, width: 0.05, height: 0.05))
        XCTAssertEqual(plan.rect.height, 0.30, accuracy: 0.0001)
    }

    func testFoodLargeSubjectNotOverConstrained() {
        // 大主体（占画面 80%）：保守下限不应放大画面（cropHeight 上限是 visible.height）
        let plan = self.plan(mode: .food, subject: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8))
        XCTAssertLessThanOrEqual(plan.rect.height, 1.0)
    }
}
