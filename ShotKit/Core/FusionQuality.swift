import Foundation
import CoreGraphics

/// 融合质量门控（专家报告 P0-1）：融合结果与原始中间帧的亮度差异检测。
/// 差异过大判定融合异常 → 回退原图，禁止输出异常合成（治 005 类事故）。
enum FusionQuality {
    struct Verdict: Equatable {
        var acceptable: Bool
        var reason: String?
    }

    /// 均值亮度差异门控（融合的核心风险是亮度突变）。
    static func assess(fusedMean: CGFloat, originalMean: CGFloat,
                       maxDelta: CGFloat = 0.25) -> Verdict {
        let delta = abs(fusedMean - originalMean)
        if delta > maxDelta {
            return Verdict(acceptable: false, reason: "融合亮度突变")
        }
        return Verdict(acceptable: true, reason: nil)
    }

    /// v70：对齐结构残差——亮度归一化（消除 ±1EV 曝光差）后的平均绝对差。
    /// 错位融合 = 低通软化（均值门控查不出）；残差超阈判定对齐失败回退单帧。
    static func alignmentResidual(a: [CGFloat], b: [CGFloat]) -> CGFloat? {
        guard a.count == b.count, !a.isEmpty else { return nil }
        let meanA = a.reduce(0, +) / CGFloat(a.count)
        let meanB = b.reduce(0, +) / CGFloat(b.count)
        guard meanA > 0.01, meanB > 0.01 else { return nil }
        var sum: CGFloat = 0
        for i in a.indices {
            sum += abs(a[i] / meanA - b[i] / meanB)
        }
        return sum / CGFloat(a.count)
    }
}
