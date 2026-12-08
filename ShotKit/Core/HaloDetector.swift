import Foundation
import CoreGraphics

/// 锐化过冲检测（专家报告 P0-2）：边缘两侧亮度剖面的过冲比。
/// 过冲比 = (边缘邻域峰值亮度 - 背景亮度) / (背景亮度 + ε)，超阈值判定 halo。
/// 专家验收参考：接缝/过冲指标低于阈值才允许输出。
enum HaloDetector {
    /// 单边缘剖面的过冲比。peak：边缘邻域最大亮度；background：远离边缘的背景亮度。
    static func overshootRatio(peak: CGFloat, background: CGFloat) -> CGFloat {
        guard background > 0.01 else { return 0 }
        return (peak - background) / background
    }

    /// 是否 halo（专家验收参考：过冲比阈值 0.35）。
    static func isHalo(peak: CGFloat, background: CGFloat,
                       threshold: CGFloat = 0.35) -> Bool {
        overshootRatio(peak: peak, background: background) > threshold
    }
}
