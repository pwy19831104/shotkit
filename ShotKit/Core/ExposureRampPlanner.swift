import Foundation
import CoreGraphics

/// 视频曝光缓动规划（P2-视频大师）：照片曝光可瞬时调整，
/// 视频必须平滑过渡避免可见跳变/闪烁。纯数学可单测。
struct ExposureRamp: Equatable {
    let startEV: Float
    let targetEV: Float
    let duration: TimeInterval

    /// 过渡开始时刻（绝对时间）。
    let startedAt: TimeInterval

    /// 缓动曲线 smoothstep：3t² - 2t³（起点终点速度为零，中间平滑）。
    static func ease(_ t: CGFloat) -> CGFloat {
        let clamped = min(max(t, 0), 1)
        return clamped * clamped * (3 - 2 * clamped)
    }

    /// 时刻 now 的目标 EV（过渡完成后恒等于 targetEV）。
    func ev(at now: TimeInterval) -> Float {
        guard duration > 0 else { return targetEV }
        let t = (now - startedAt) / duration
        let k = Float(ExposureRamp.ease(CGFloat(t)))
        return startEV + (targetEV - startEV) * k
    }

    /// 时刻 now 是否仍在过渡中。
    func isActive(at now: TimeInterval) -> Bool {
        now - startedAt < duration
    }
}

enum ExposureRampPlanner {
    /// 过渡时长分档：|ΔEV| 越大越久，上限 2 秒（ISO 变化过快会闪烁）。
    static func rampDuration(deltaEV: Float) -> TimeInterval {
        switch abs(deltaEV) {
        case ...0.3: return 0.3
        case ...1.0: return 0.6
        case ...2.0: return 1.0
        default: return min(1.5 + Double(abs(deltaEV) - 2) * 0.25, 2.0)
        }
    }

    /// 规划过渡：从当前 EV 到目标 EV，now 时刻起算。
    static func plan(from current: Float, to target: Float,
                     now: TimeInterval) -> ExposureRamp {
        ExposureRamp(startEV: current,
                     targetEV: target,
                     duration: rampDuration(deltaEV: target - current),
                     startedAt: now)
    }

    /// 连续曝光目标流（如场景切换）——已有过渡未完成时从当前插值继续，
    /// 避免跳变。
    static func retarget(ramp: ExposureRamp?, to target: Float,
                         now: TimeInterval) -> ExposureRamp {
        let current = ramp?.ev(at: now) ?? target
        return plan(from: current, to: target, now: now)
    }
}
