import Foundation
import CoreGraphics

/// 视频大师模式决策聚合器（P2）：复用照片分析输出视频语义——
/// 曝光缓动、切镜时机、变焦节奏、稳定度建议。
/// 纯逻辑可单测；录制本身真机验证。
struct VideoDirective: Equatable {
    /// 当前应采用的曝光缓动（nil = 无过渡需求）。
    var ramp: ExposureRamp?
    var timing: ShotTiming
    /// 变焦建议。
    var zoomAdvice: ZoomAdvice
    /// 稳定度建议。
    var stabilityAdvice: StabilityAdvice

    enum ZoomAdvice: Equatable {
        case holdZoom       // 保持当前焦距
        case slowPush       // 可缓慢推近
        case slowPull       // 可缓慢拉远
        case tooFast        // 变焦过快，放慢节奏
    }

    enum StabilityAdvice: Equatable {
        case steady         // 手持稳定
        case useSupport     // 建议上稳定器/三脚架
    }
}

struct VideoDirector {
    var timingAdvisor = ShotDurationAdvisor()
    /// 变焦速率阈值（焦距倍数变化/秒）：超过视为过快。
    var zoomRateLimit: CGFloat = 0.5
    /// 运动强度阈值：超过建议上稳定器。
    var motionSupportThreshold: CGFloat = 0.7

    mutating func direct(exposure: Float,
                         compositionChange: CGFloat,
                         zoomRate: CGFloat,
                         motionIntensity: CGFloat,
                         now: TimeInterval,
                         currentRamp: ExposureRamp? = nil) -> VideoDirective {
        let timing = timingAdvisor.update(change: compositionChange, now: now)

        // 变焦建议
        let zoomAdvice: VideoDirective.ZoomAdvice
        if abs(zoomRate) > zoomRateLimit {
            zoomAdvice = .tooFast
        } else if zoomRate > 0.05 {
            zoomAdvice = .slowPush
        } else if zoomRate < -0.05 {
            zoomAdvice = .slowPull
        } else {
            zoomAdvice = .holdZoom
        }

        // 稳定度建议
        let stabilityAdvice: VideoDirective.StabilityAdvice =
            motionIntensity > motionSupportThreshold ? .useSupport : .steady

        // 曝光缓动：与当前目标不同则规划（已有过渡未完成时从插值继续）
        let ramp: ExposureRamp?
        if let current = currentRamp {
            ramp = abs(current.ev(at: now) - exposure) > 0.05
                ? ExposureRampPlanner.retarget(ramp: current, to: exposure, now: now)
                : current
        } else {
            ramp = ExposureRampPlanner.plan(from: exposure, to: exposure, now: now)
        }

        return VideoDirective(ramp: ramp, timing: timing,
                              zoomAdvice: zoomAdvice,
                              stabilityAdvice: stabilityAdvice)
    }
}
