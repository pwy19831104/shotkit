import XCTest
@testable import ShotKit

final class ExposureLockPolicyTests: XCTestCase {

    func testUnlockedAllowsAutoAdjustment() {
        let policy = ExposureLockPolicy()
        XCTAssertTrue(policy.autoAdjustmentAllowed)
    }

    func testLockBlocksAutoAdjustment() {
        var policy = ExposureLockPolicy()
        policy.lockExposure()
        XCTAssertEqual(policy.lock, .locked)
        XCTAssertFalse(policy.autoAdjustmentAllowed)
    }

    func testUnlockRestoresAdjustment() {
        var policy = ExposureLockPolicy()
        policy.lockExposure()
        policy.unlockExposure()
        XCTAssertTrue(policy.autoAdjustmentAllowed)
    }

    func testLockSurvivesDisablingAutoComposition() {
        // P0-④ 核心：关掉自动构图（手动模式）时保留手动曝光锁定
        var policy = ExposureLockPolicy()
        policy.lockExposure()
        policy.setAutoComposition(false)
        XCTAssertFalse(policy.autoCompositionEnabled)
        XCTAssertEqual(policy.lock, .locked)
        XCTAssertFalse(policy.autoAdjustmentAllowed)  // 锁仍在
    }

    func testLockSurvivesReEnablingAutoComposition() {
        // 手动模式锁定 → 切回自动：锁继续有效，自动构图不得覆盖
        var policy = ExposureLockPolicy(autoCompositionEnabled: false)
        policy.lockExposure()
        policy.setAutoComposition(true)
        XCTAssertTrue(policy.autoCompositionEnabled)
        XCTAssertEqual(policy.lock, .locked)
        XCTAssertFalse(policy.autoAdjustmentAllowed)
    }

    func testModeSwitchWithoutLockKeepsAdjustment() {
        var policy = ExposureLockPolicy()
        policy.setAutoComposition(false)
        XCTAssertTrue(policy.autoAdjustmentAllowed)  // 未锁：手动模式也可以自动调整
        policy.setAutoComposition(true)
        XCTAssertTrue(policy.autoAdjustmentAllowed)
    }

    func testEquatable() {
        var a = ExposureLockPolicy()
        a.lockExposure()
        var b = ExposureLockPolicy()
        b.lockExposure()
        XCTAssertEqual(a, b)
        b.setAutoComposition(false)
        XCTAssertNotEqual(a, b)
    }
}
