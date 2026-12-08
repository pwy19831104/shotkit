import Foundation
import CoreGraphics

/// 直方图驱动影调映射（B2）：暗/亮分布 → CIHighlightShadowAdjust 参数。
/// 暗部占比高 → 强提暗部；高光裁剪多 → 强压高光。对标专业修图的第一步。
enum ToneMapping {
    struct Input: Equatable {
        /// 暗部占比 0...1（分析帧 shadowClipping）。
        var shadowFraction: CGFloat
        /// 高光裁剪占比 0...1（分析帧 highlightClipping）。
        var highlightFraction: CGFloat
    }

    struct Decision: Equatable {
        /// CIHighlightShadowAdjust inputShadowAmount。
        var shadowAmount: CGFloat
        /// CIHighlightShadowAdjust inputHighlightAmount。
        var highlightAmount: CGFloat
    }

    static func decide(_ input: Input) -> Decision {
        // P0-3：大光比场景（隔窗：shadow>15% 且 highlight>3%）高光豁免——
        // 天空/发光屏超亮区不压暗（避免死灰），只提阴影保窗外/室内两端。
        let isHighDynamicRange = input.shadowFraction > 0.15 && input.highlightFraction > 0.03

        let shadowAmount: CGFloat
        switch input.shadowFraction {
        case ...0.15: shadowAmount = 0.20     // 暗部少：轻微提
        case 0.15...0.40: shadowAmount = 0.35 // 常规
        default: shadowAmount = 0.55          // 暗部多：强提（夜景/逆光）
        }

        let highlightAmount: CGFloat
        if isHighDynamicRange {
            highlightAmount = 0.5             // 大光比高光豁免
        } else {
            switch input.highlightFraction {
            case ...0.02: highlightAmount = 0.85  // 高光正常：轻微压
            case 0.02...0.08: highlightAmount = 0.95
            default: highlightAmount = 1.0        // 高光爆：全压
            }
        }

        return Decision(shadowAmount: shadowAmount, highlightAmount: highlightAmount)
    }
}
