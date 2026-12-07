import Foundation
import CoreGraphics

/// 镜头时长/切镜时机建议（P2-视频大师）：
/// 构图变化量滑动窗口 → 画面静止（信息饱和）提示收镜。
enum ShotAdvice: Equatable {
    case hold          // 构图稳定：继续拍
    case readyToCut    // 画面已静止一段时间：可收镜
    case keepRolling   // 场景在动：继续记录
}

struct ShotTiming: Equatable {
    var advice: ShotAdvice
    /// 稳定性 0...1（1 = 完全静止）。
    var stability: CGFloat
}

struct ShotDurationAdvisor {
    /// 判定「静止」的变化量阈值（归一化构图变化）。
    var stillnessThreshold: CGFloat
    /// 静止持续多久（秒）判定 readyToCut。
    var stillnessDuration: TimeInterval

    init(stillnessThreshold: CGFloat = 0.02,
         stillnessDuration: TimeInterval = 2.0) {
        self.stillnessThreshold = stillnessThreshold
        self.stillnessDuration = stillnessDuration
    }

    private var stillSince: TimeInterval?

    /// 每帧输入构图变化量 change（0...1，crop 中心/变焦/主体位移的加权）。
    mutating func update(change: CGFloat, now: TimeInterval) -> ShotTiming {
        let stability = 1 - min(max(change, 0), 1)
        let isStill = change < stillnessThreshold

        if isStill {
            if stillSince == nil { stillSince = now }
            if let since = stillSince, now - since >= stillnessDuration {
                return ShotTiming(advice: .readyToCut, stability: stability)
            }
            return ShotTiming(advice: .hold, stability: stability)
        } else {
            stillSince = nil
            return ShotTiming(advice: .keepRolling, stability: stability)
        }
    }

    mutating func reset() {
        stillSince = nil
    }
}
