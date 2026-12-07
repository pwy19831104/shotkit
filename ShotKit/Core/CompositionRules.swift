import CoreGraphics
import Foundation

enum CompositionRules {
    struct Result {
        var score: Int
        var hints: [String]
    }

    static func evaluate(analysis: FrameAnalysis,
                         plan: CropPlan,
                         mode: SceneMode,
                         visible: CGRect) -> Result {
        let crop = plan.rect
        guard crop.width > 0.01, crop.height > 0.01 else {
            return Result(score: 0, hints: ["正在识别画面…"])
        }

        var weighted: CGFloat = 0
        var total: CGFloat = 0
        var issues: [(severity: CGFloat, text: String)] = []

        let subject: CGRect?
        if plan.subjectIsFace {
            subject = analysis.face ?? analysis.person
        } else {
            subject = analysis.person ?? analysis.salient ?? analysis.face
        }

        if let subject {
            let relative = CGRect(
                x: (subject.minX - crop.minX) / crop.width,
                y: (subject.minY - crop.minY) / crop.height,
                width: subject.width / crop.width,
                height: subject.height / crop.height
            )
            let fill = relative.height
            let target = plan.subjectIsFace ? mode.targetFaceFill : mode.targetBodyFill

            let fillScore = clamp01(1 - abs(fill - target) / max(target * 1.25, 0.08))
            weighted += fillScore * 0.32
            total += 0.32

            let headroom = relative.minY
            let headScore = clamp01(1 - abs(headroom - 0.10) / 0.22)
            weighted += headScore * 0.18
            total += 0.18

            let eyeY = analysis.eyeCenter.map { ($0.y - crop.minY) / crop.height }
                ?? relative.minY + relative.height * 0.30
            let eyeX = analysis.eyeCenter.map { ($0.x - crop.minX) / crop.width }
                ?? relative.midX
            let placement = placementDistance(x: eyeX, y: eyeY)
            weighted += clamp01(1 - placement / 0.30) * 0.16
            total += 0.16

            if fill > target * 1.45 { issues.append((3, "后退半步，主体太满了")) }
            if fill < target * 0.62 { issues.append((2, "靠近一点，主体会更突出")) }
            if headroom < 0.02 { issues.append((3, "头顶快出画了，抬高手机")) }
            if headroom > 0.30 { issues.append((1, "上方留白偏多，往下压一点")) }
        } else {
            issues.append((1, "没识别到主体，试试人像或风景模式"))
        }

        if let angle = analysis.horizonAngle {
            weighted += clamp01(1 - abs(angle) / 6) * 0.12
            total += 0.12
            if abs(angle) > 2.5 {
                issues.append((2, "手机端平，地平线歪了 \(Int(abs(angle).rounded()))°"))
            }
        }

        weighted += clamp01(1 - abs(analysis.brightness - 0.48) / 0.32) * 0.14
        total += 0.14
        if analysis.brightness < 0.25 { issues.append((2, "画面偏暗，点一下屏幕提亮")) }
        if analysis.brightness > 0.82 { issues.append((2, "高光过曝，避开强光源")) }

        // 裁得越狠，画质越差。这一分逼用户「用脚变焦」。
        let visibleArea = max(visible.width * visible.height, 0.001)
        let areaRatio = (crop.width * crop.height) / visibleArea
        weighted += clamp01((areaRatio - 0.15) / 0.55) * 0.10
        total += 0.10
        if areaRatio < 0.35 {
            issues.append((2, "裁切偏多，靠近一点画质更好"))
        }

        let score = total > 0 ? Int((weighted / total * 100).rounded()).clamped(to: 0...100) : 0
        let hints = issues.sorted { $0.severity > $1.severity }.prefix(2).map(\.text)

        if hints.isEmpty {
            return Result(score: score, hints: score > 82 ? ["构图到位，可以按快门"] : [])
        }
        return Result(score: score, hints: Array(hints))
    }

    /// 人像构图：水平允许「居中」或「三分」，垂直希望眼睛落在上方 1/5 附近。
    private static func placementDistance(x: CGFloat, y: CGFloat) -> CGFloat {
        let horizontal = min(abs(x - 0.5), abs(x - 1.0 / 3.0), abs(x - 2.0 / 3.0))
        let vertical = abs(y - 0.22)
        return hypot(horizontal, vertical * 0.8)
    }
}
