import Foundation
import CoreGraphics

/// 评分制构图（v53）：候选构图 × 能量函数 → 综合最优。
/// 取代单一规则链——多因素加权权衡（视线留白/对称/三分/头部空间/引导线/裁切损失），
/// 不同场合各因素自然权衡出不同构图。
struct ScoredComposition: Equatable {
    var plan: CropPlan
    var score: CGFloat
    var reasons: [String]
}

enum CompositionScorer {
    struct Weights: Equatable {
        var gazeLeadRoom: CGFloat = 0.22
        var symmetry: CGFloat = 0.18
        var ruleOfThirds: CGFloat = 0.12
        var headroom: CGFloat = 0.13
        var leadingLine: CGFloat = 0.12
        var horizon: CGFloat = 0.13
        var cropLoss: CGFloat = 0.10
    }

    /// 候选 rect 的能量分（0...1）+ 加分理由（「为什么选这个构图」）。
    static func evaluate(rect: CGRect,
                         subject: CGRect,
                         face: CGRect?,
                         yaw: CGFloat?,
                         symmetry: CGFloat?,
                         leadingLine: LeadingLine?,
                         horizonRow: CGFloat? = nil,
                         visible: CGRect,
                         weights: Weights = Weights()) -> (score: CGFloat, reasons: [String]) {
        var total: CGFloat = 0
        var reasons: [String] = []

        // 1. 视线留白：|yaw| > 0.22 时视线侧空间越大越好
        if let face, let yaw, abs(yaw) > 0.22 {
            let sideRoom: CGFloat = yaw > 0
                ? (rect.maxX - face.maxX) / rect.width   // 看右 → 右侧空间
                : (face.minX - rect.minX) / rect.width   // 看左 → 左侧空间
            let gazeScore = min(max(sideRoom / 0.30, 0), 1)
            total += gazeScore * weights.gazeLeadRoom
            if gazeScore > 0.7 {
                reasons.append(yaw > 0 ? "视线向右 · 右侧留白" : "视线向左 · 左侧留白")
            }
        }

        // 2. 对称：对称度高时主体与画面中心对齐
        if let symmetry, symmetry > 0.6 {
            let centerOffset = rect.width > 0 ? abs(subject.midX - rect.midX) / rect.width : 1
            let symmetryScore = max(1 - centerOffset * 5, 0)
            total += symmetryScore * weights.symmetry
            if symmetryScore > 0.8 {
                reasons.append("对称场景 · 主体锁中线")
            }
        }

        // 3. 三分：主体中心落三分线附近
        let relativeX = rect.width > 0 ? (subject.midX - rect.minX) / rect.width : 0.5
        let thirdDistance = min(abs(relativeX - 1.0 / 3.0), abs(relativeX - 2.0 / 3.0))
        let thirdsScore = max(1 - thirdDistance / 0.12, 0)
        total += thirdsScore * weights.ruleOfThirds
        if thirdsScore > 0.8 {
            reasons.append(relativeX < 0.5 ? "主体落左三分线" : "主体落右三分线")
        }

        // 4. 头部空间：face 顶部到 rect 顶部 8%-14%，理想 11%
        if let face, rect.height > 0 {
            let headroom = (face.minY - rect.minY) / rect.height
            let headroomScore = max(1 - abs(headroom - 0.11) / 0.10, 0)
            total += headroomScore * weights.headroom
            if headroomScore > 0.8 {
                reasons.append("头部留白 11% 标准")
            }
        }

        // 5. 引导线：主体在锚点侧
        if let line = leadingLine, line.strength > 0.35 {
            let onAnchorSide: Bool = line.slope > 0
                ? subject.midX < rect.midX   // 斜率正 → 主体落左
                : subject.midX > rect.midX   // 斜率负 → 主体落右
            if onAnchorSide {
                total += weights.leadingLine
                reasons.append(line.slope > 0 ? "引导线锚点 · 主体落左" : "引导线锚点 · 主体落右")
            }
        }

        // 6. 地平线三分：地平线在裁切框内落 0.36/0.62（v54 补入评分制）
        if let horizonRow, rect.height > 0 {
            let relative = (horizonRow - rect.minY) / rect.height
            let ideal = min(abs(relative - 0.36), abs(relative - 0.62))
            let horizonScore = max(1 - ideal / 0.15, 0)
            total += horizonScore * weights.horizon
            if horizonScore > 0.8 {
                reasons.append(relative < 0.5 ? "地平线落上三分" : "地平线落下三分")
            }
        }

        // 7. 裁切损失：保留画面面积越大越好（放大越少）
        let areaRatio = visible.width * visible.height > 0
            ? (rect.width * rect.height) / (visible.width * visible.height) : 0
        total += min(areaRatio / 0.6, 1) * weights.cropLoss

        // 8. 主体贴边惩罚（专家二轮 P1-4）：主体贴近裁切边缘减分（留呼吸空间）。
        if rect.width > 0, rect.height > 0 {
            let edgeMarginX = min(subject.minX - rect.minX, rect.maxX - subject.maxX) / rect.width
            let edgeMarginY = min(subject.minY - rect.minY, rect.maxY - subject.maxY) / rect.height
            let margin = min(edgeMarginX, edgeMarginY)
            total -= max(0.08 - margin, 0) * 1.5
        }

        return (max(min(total, 1), 0), reasons)
    }
}
