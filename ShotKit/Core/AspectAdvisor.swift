import Foundation
import CoreGraphics

/// 画幅决策（专家报告 P1-5）：场景特征驱动，在现有竖幅体系内自适应。
/// 引导线强（street）→ 9:16 极致竖幅（引导线纵向延伸）；
/// 对称风景 → 3:4 偏宽（建筑/地平线构图）；默认按场景表。
enum AspectAdvisor {
    static func advise(mode: SceneMode,
                       leadingLineStrength: CGFloat?,
                       symmetry: CGFloat?,
                       subjectAspectRatio: CGFloat? = nil) -> AspectRatio {
        // 高瘦主体（宽高比 < 0.6，如高楼）→ 极致竖幅（专家二轮 P1-5）。
        if let subjectAspect = subjectAspectRatio, subjectAspect > 0, subjectAspect < 0.6 {
            return .nineSixteen
        }
        if let strength = leadingLineStrength, strength > 0.35, mode == .street {
            return .nineSixteen
        }
        if let symmetry, symmetry > 0.7, mode == .landscape {
            return .threeFour
        }
        return mode.aspect
    }
}
