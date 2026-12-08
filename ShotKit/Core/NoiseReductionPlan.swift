import Foundation
import CoreGraphics

/// 阴影感知降噪决策（v73）：整图偏暗 OR 暗部占比高 → 提暗前降噪。
/// 修复「亮墙+暗钢琴」场景：平均亮度不低但暗部噪点重，旧逻辑只看平均亮度漏掉（真机图3）。
/// 降噪放在提暗（CIHighlightShadowAdjust）之前，避免提暗放大噪声。
enum NoiseReductionPlan {
    /// 返回降噪强度（nil = 不降噪）。暗部越多强度越高，封顶 0.08。
    static func noiseLevel(luma: CGFloat, shadowFraction: CGFloat) -> CGFloat? {
        guard luma < 0.25 || shadowFraction > 0.15 else { return nil }
        return min(0.02 + shadowFraction * 0.12, 0.08)
    }
}
