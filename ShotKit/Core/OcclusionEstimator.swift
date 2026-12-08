import Foundation
import CoreGraphics

/// 遮挡启发式（专家报告 P0-4）：窗框/木梁/桌面杂物等遮挡物估计。
/// 无窗框检测 API，用「边缘暗区占比」近似——整体亮度中等但暗部占比高时，
/// 暗部大概率是边缘遮挡物（窗框/木梁）而非全场景暗（夜景）。
enum OcclusionEstimator {
    /// 遮挡占比估计 0...1。
    /// 遮挡特征：整体亮度中等（0.25-0.5 之间）且暗部占比高。
    static func estimate(shadowClipping: CGFloat, brightness: CGFloat) -> CGFloat {
        let midScene = min(max((brightness - 0.25) / 0.25, 0), 1)
        return min(shadowClipping * midScene * 1.4, 1)
    }

    /// 是否需要构图避让/机位提示（遮挡占比超阈值）。
    static func shouldAvoid(shadowClipping: CGFloat, brightness: CGFloat,
                            threshold: CGFloat = 0.35) -> Bool {
        estimate(shadowClipping: shadowClipping, brightness: brightness) > threshold
    }
}
