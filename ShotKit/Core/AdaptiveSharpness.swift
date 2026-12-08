import Foundation
import CoreGraphics

/// 自适应锐化（A2）：USM 强度按画面亮度调节。
/// 低光高 ISO 场景噪点多，强锐化会放大噪点；明亮场景满锐化。
enum AdaptiveSharpness {
    /// v52：满锐化回落 0.60 → 0.52，减轻高锐化 halo「渲染痕迹」（真机反馈）。
    static let fullIntensity: CGFloat = 0.52
    static let lowLightIntensity: CGFloat = 0.35

    /// v70：USM 半径随分辨率缩放——固定 1.2px 在 4000px+ 图上几乎不可见。
    /// 基准 1.2px @ 短边 2400，线性缩放，clamp 1.2...4.0。
    static func radius(forShortEdge edge: CGFloat) -> CGFloat {
        min(max(edge / 2400 * 1.2, 1.2), 4.0)
    }

    /// 亮度 luma (0...1) → USM 强度。0.25 以下弱锐化，0.5 以上满锐化，中间线性。
    static func intensity(forLuma luma: CGFloat) -> CGFloat {
        switch luma {
        case ...0.25: return lowLightIntensity
        case 0.25...0.5:
            let t = (luma - 0.25) / 0.25
            return lowLightIntensity + (fullIntensity - lowLightIntensity) * t
        default: return fullIntensity
        }
    }
}
