import XCTest
import CoreGraphics
@testable import ShotKit

final class VideoDirectorTests: XCTestCase {

    // MARK: - ExposureRampPlanner

    func testRampDurationTiers() {
        XCTAssertEqual(ExposureRampPlanner.rampDuration(deltaEV: 0.1), 0.3)
        XCTAssertEqual(ExposureRampPlanner.rampDuration(deltaEV: 0.5), 0.6)
        XCTAssertEqual(ExposureRampPlanner.rampDuration(deltaEV: 1.5), 1.0)
        XCTAssertEqual(ExposureRampPlanner.rampDuration(deltaEV: -0.2), 0.3)  // 符号无关
    }

    func testRampDurationCapsAtTwoSeconds() {
        let duration = ExposureRampPlanner.rampDuration(deltaEV: 10)
        XCTAssertLessThanOrEqual(duration, 2.0)
        XCTAssertEqual(duration, 2.0, accuracy: 0.001)
    }

    func testRampInterpolatesWithSmoothstep() {
        let ramp = ExposureRampPlanner.plan(from: 0, to: 2, now: 10)
        XCTAssertEqual(ramp.ev(at: 10), 0, accuracy: 0.001)          // 起点
        let mid = ramp.ev(at: 10 + ramp.duration / 2)
        XCTAssertEqual(mid, 1, accuracy: 0.001)                       // smoothstep(0.5)=0.5
        XCTAssertEqual(ramp.ev(at: 10 + ramp.duration), 2, accuracy: 0.001)  // 终点
        XCTAssertEqual(ramp.ev(at: 999), 2, accuracy: 0.001)          // 完成后恒定
        XCTAssertFalse(ramp.isActive(at: 10 + ramp.duration))
    }

    func testEaseEndpoints() {
        XCTAssertEqual(ExposureRamp.ease(0), 0, accuracy: 0.0001)
        XCTAssertEqual(ExposureRamp.ease(1), 1, accuracy: 0.0001)
        XCTAssertEqual(ExposureRamp.ease(0.5), 0.5, accuracy: 0.0001)
        XCTAssertEqual(ExposureRamp.ease(-0.5), 0, accuracy: 0.0001)  // clamp
        XCTAssertEqual(ExposureRamp.ease(1.5), 1, accuracy: 0.0001)   // clamp
    }

    func testRetargetContinuesFromInterpolatedValue() {
        let ramp = ExposureRampPlanner.plan(from: 0, to: 2, now: 0)
        // 过渡中途改目标到 0：从当前插值继续，不跳变
        let retargeted = ExposureRampPlanner.retarget(ramp: ramp, to: 0, now: 0.3)
        XCTAssertEqual(retargeted.startEV, ramp.ev(at: 0.3), accuracy: 0.01)
        XCTAssertEqual(retargeted.targetEV, 0, accuracy: 0.001)
    }

    // MARK: - ShotDurationAdvisor

    func testStillnessLeadsToReadyToCut() {
        var advisor = ShotDurationAdvisor(stillnessThreshold: 0.02, stillnessDuration: 2.0)
        var t = advisor.update(change: 0.01, now: 0)
        XCTAssertEqual(t.advice, .hold)
        t = advisor.update(change: 0.01, now: 1.0)
        XCTAssertEqual(t.advice, .hold)
        t = advisor.update(change: 0.01, now: 2.0)
        XCTAssertEqual(t.advice, .readyToCut)
        XCTAssertEqual(t.stability, 0.99, accuracy: 0.001)
    }

    func testMotionKeepsRollingAndResetsStillness() {
        var advisor = ShotDurationAdvisor(stillnessThreshold: 0.02, stillnessDuration: 2.0)
        _ = advisor.update(change: 0.01, now: 0)
        _ = advisor.update(change: 0.01, now: 1)   // 静止 1s < 2s
        var t = advisor.update(change: 0.2, now: 2)  // 动起来 → 重置
        XCTAssertEqual(t.advice, .keepRolling)
        // 重新静止需重新累计 2 秒（整数时间点避免浮点误差）
        _ = advisor.update(change: 0.01, now: 3)
        t = advisor.update(change: 0.01, now: 4)
        XCTAssertEqual(t.advice, .hold)
        t = advisor.update(change: 0.01, now: 5)
        XCTAssertEqual(t.advice, .readyToCut)
    }

    func testStabilityIsInverseOfChange() {
        var advisor = ShotDurationAdvisor()
        let t = advisor.update(change: 0.4, now: 0)
        XCTAssertEqual(t.stability, 0.6, accuracy: 0.001)
    }

    // MARK: - VideoDirector

    func testZoomAdviceThresholds() {
        var director = VideoDirector(zoomRateLimit: 0.5)
        let fast = director.direct(exposure: 0, compositionChange: 0.1,
                                   zoomRate: 0.8, motionIntensity: 0.1, now: 0)
        XCTAssertEqual(fast.zoomAdvice, .tooFast)
        let push = director.direct(exposure: 0, compositionChange: 0.1,
                                   zoomRate: 0.2, motionIntensity: 0.1, now: 1)
        XCTAssertEqual(push.zoomAdvice, .slowPush)
        let pull = director.direct(exposure: 0, compositionChange: 0.1,
                                   zoomRate: -0.2, motionIntensity: 0.1, now: 2)
        XCTAssertEqual(pull.zoomAdvice, .slowPull)
        let hold = director.direct(exposure: 0, compositionChange: 0.1,
                                   zoomRate: 0.0, motionIntensity: 0.1, now: 3)
        XCTAssertEqual(hold.zoomAdvice, .holdZoom)
    }

    func testStabilityAdvice() {
        var director = VideoDirector(motionSupportThreshold: 0.7)
        let shaky = director.direct(exposure: 0, compositionChange: 0.1,
                                    zoomRate: 0, motionIntensity: 0.9, now: 0)
        XCTAssertEqual(shaky.stabilityAdvice, .useSupport)
        let steady = director.direct(exposure: 0, compositionChange: 0.1,
                                     zoomRate: 0, motionIntensity: 0.4, now: 1)
        XCTAssertEqual(steady.stabilityAdvice, .steady)
    }

    func testDirectivePropagatesTimingAndRamp() {
        var director = VideoDirector()
        let directive = director.direct(exposure: 0.5, compositionChange: 0.01,
                                        zoomRate: 0, motionIntensity: 0.1, now: 0)
        XCTAssertNotNil(directive.ramp)
        XCTAssertEqual(Double(directive.ramp?.targetEV ?? 0), 0.5, accuracy: 0.001)
        XCTAssertEqual(directive.timing.advice, .hold)
    }

    func testRampRetargetsWhenExposureChanges() {
        var director = VideoDirector()
        let first = director.direct(exposure: 1.0, compositionChange: 0.1,
                                    zoomRate: 0, motionIntensity: 0.1, now: 0)
        let second = director.direct(exposure: 1.5, compositionChange: 0.1,
                                     zoomRate: 0, motionIntensity: 0.1,
                                     now: 0.2, currentRamp: first.ramp)
        XCTAssertEqual(Double(second.ramp?.targetEV ?? 0), 1.5, accuracy: 0.001)
        // 从插值继续：起点 = first 在 0.2s 的值（恒 1.0），无跳变
        XCTAssertEqual(Double(second.ramp?.startEV ?? -1), 1.0, accuracy: 0.001)
    }
}
