import Foundation
import CoreGraphics

/// 成片质检（专家报告 P1-7）：客观指标集 → 合格/提示判定。
/// 指标：halo 过冲比、高光裁剪率、暗部裁剪率。
enum OutputQC {
    struct Metrics: Equatable {
        var haloOvershoot: CGFloat
        var highlightClipping: CGFloat
        var shadowClipping: CGFloat
    }

    enum Verdict: Equatable {
        case pass
        case warn(String)
    }

    static func assess(_ metrics: Metrics) -> Verdict {
        if metrics.haloOvershoot > 0.35 { return .warn("锐化过冲") }
        if metrics.highlightClipping > 0.15 { return .warn("高光过曝") }
        if metrics.shadowClipping > 0.30 { return .warn("暗部过暗") }
        return .pass
    }
}
