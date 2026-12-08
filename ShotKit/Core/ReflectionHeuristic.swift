import Foundation
import CoreGraphics

/// 反射启发式（专家二轮 P0-1）：玻璃反射（顶灯/球灯/出口牌）检测。
/// 特征：中等亮度场景 + 局部高光块（1%-8% 裁剪率）——反射灯叠加在窗外景物上。
/// 单图去反光无模型不可靠——只做检测警告 + 反射区高光豁免（不硬修）。
enum ReflectionHeuristic {
    /// 反射嫌疑 0...1。
    static func suspicion(highlightClipping: CGFloat, brightness: CGFloat) -> CGFloat {
        // 中等亮度带（0.35...0.75）——过曝天空/过暗夜景都不是「中等场景+反射灯」特征
        let midScene: CGFloat = (brightness >= 0.35 && brightness <= 0.75) ? 1 : 0
        let spot = min(max((highlightClipping - 0.005) / 0.05, 0), 1)
        return midScene * spot
    }

    /// 是否需要反射警告（拍摄端引导）。
    static func shouldWarn(highlightClipping: CGFloat, brightness: CGFloat,
                           threshold: CGFloat = 0.5) -> Bool {
        suspicion(highlightClipping: highlightClipping, brightness: brightness) > threshold
    }
}
