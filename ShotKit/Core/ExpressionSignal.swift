import CoreGraphics
import Foundation

/// 微笑/睁眼信号（P1-③）：从 Vision 面部地标估计表情（探测层真机验证），
/// 评分融合进 MomentDetector 的瞬间质量——微笑/睁眼提升决定性瞬间权重。
/// 纯逻辑可单测。
enum ExpressionSignal {
    /// 微笑评分 0...1：上唇相对两嘴角连线的高度比。
    /// - Parameters:
    ///   - leftCorner / rightCorner: 左右嘴角地标。
    ///   - upperLip: 上唇中点地标。
    static func smileScore(leftCorner: CGPoint, rightCorner: CGPoint,
                           upperLip: CGPoint) -> CGFloat {
        let width = max(distance(leftCorner, rightCorner), 0.001)
        let mid = CGPoint(x: (leftCorner.x + rightCorner.x) / 2,
                          y: (leftCorner.y + rightCorner.y) / 2)
        let lift = mid.y - upperLip.y  // 上唇高于嘴角连线中点 → 正 = 微笑
        return clamp((lift / width) * 4, 0, 1)  // 典型微笑 lift ≈ 0.15·width → ~0.6
    }

    /// 睁眼评分 0...1：眼睑开度 / 眼宽（全睁 ≈ 0.3–0.4 宽高比）。
    static func eyeOpenScore(top: CGPoint, bottom: CGPoint,
                             left: CGPoint, right: CGPoint) -> CGFloat {
        let open = distance(top, bottom)
        let wide = max(distance(left, right), 0.001)
        return clamp(open / wide / 0.35, 0, 1)
    }

    /// 表情融合：基础质量 × (1.0 + 0.3·max(0,微笑-0.5) + 0.3·max(0,睁眼-0.5))，上限 1.0。
    /// 表情只加分不扣分：中性（0.5）保持原质量，微笑/睁眼提升峰值触发，
    /// 愁眉/闭眼不惩罚（瞬间检测不应因表情差而漏拍）。
    /// 无表情信号时传 nil，等价于中性 0.5——行为与未扩展时完全一致。
    static func blended(base: CGFloat, smile: CGFloat?, eyeOpen: CGFloat?) -> CGFloat {
        let s = clamp(smile ?? 0.5, 0, 1)
        let e = clamp(eyeOpen ?? 0.5, 0, 1)
        let factor = 1.0 + 0.3 * max(0, s - 0.5) + 0.3 * max(0, e - 0.5)
        return min(base * factor, 1.0)
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private static func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        min(max(v, lo), hi)
    }
}
