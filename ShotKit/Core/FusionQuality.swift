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
}
