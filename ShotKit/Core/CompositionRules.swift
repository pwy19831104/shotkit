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
        if plan.isGroup, let group = GroupFraming.subject(faces: analysis.faces) {
            subject = group.rect
        } else if plan.subjectIsFace {
            subject = analysis.face ?? analysis.person
        } else {
            subject = analysis.bodyPose?.extent ?? analysis.person ?? analysis.salient ?? analysis.face
        }

        if let subject {
            let relative = CGRect(
                x: (subject.minX - crop.minX) / crop.width,
                y: (subject.minY - crop.minY) / crop.height,
                width: subject.width / crop.width,
                height: subject.height / crop.height
            )
            let fill = relative.height
            let target = plan.isGroup ? GroupFraming.groupTargetFill
                : (plan.subjectIsFace ? mode.targetFaceFill : mode.targetBodyFill)

            weighted += clamp01(1 - abs(fill - target) / max(target * 1.25, 0.08)) * 0.26
            total += 0.26

            let headroom = relative.minY
            weighted += clamp01(1 - abs(headroom - 0.10) / 0.22) * 0.16
            total += 0.16

            let eyeY = analysis.eyeCenter.map { ($0.y - crop.minY) / crop.height }
                ?? relative.minY + relative.height * 0.30
            let eyeX = analysis.eyeCenter.map { ($0.x - crop.minX) / crop.width }
                ?? relative.midX
            weighted += clamp01(1 - placementDistance(x: eyeX, y: eyeY) / 0.30) * 0.12
            total += 0.12

            // 引导线：主体落在引导线延伸的对侧才有「顺着看出去」的流动感。
            if let line = analysis.leadingLine, line.strength > 0.35,
               mode == .landscape || mode == .street {
                let aligned: Bool
                if line.slope > 0.25 {
                    aligned = relative.midX < 0.5
                } else if line.slope < -0.25 {
                    aligned = relative.midX > 0.5
                } else {
                    aligned = true
                }
                weighted += (aligned ? 1 : 0.4) * 0.04
                total += 0.04
            }

            // 对称场景：主体偏离中线就扣分，提示往中间站。
            if mode != .portrait,
               let symmetry = analysis.symmetry, symmetry > 0.72 {
                let offset = abs(relative.midX - 0.5)
                weighted += clamp01(1 - offset / 0.30) * 0.05
                total += 0.05
                if offset > 0.12 { issues.append((1, "对称场景，往中间站一点")) }
            }

            // v77：距离提示只在裁切被钳制（自动构图无法补偿）时触发——
            // 否则自动裁切/变焦会把 fill 归一到 target，用户后退/前进被补偿→提示卡死（真机反馈）。
            let cropAtMax = crop.height >= visible.height * 0.97
            let cropAtMin = crop.height <= visible.height * 0.55
            if fill > target * 1.45 && cropAtMax { issues.append((3, "后退半步，主体太满了")) }
            if fill < target * 0.62 && cropAtMin { issues.append((2, "靠近一点，主体会更突出")) }
            if headroom < 0.02 { issues.append((3, "头顶快出画了，抬高手机")) }

            // 合影铁律：不能切掉任何一位成员。
            if plan.isGroup {
                let clipped = GroupFraming.clippedMembers(faces: analysis.faces, crop: crop)
                weighted += (clipped == 0 ? 1 : 0.3) * 0.08
                total += 0.08
                if clipped > 0 { issues.append((3, "边缘的人快被切掉了，后退一点")) }
            }
        } else {
            issues.append((1, "没识别到主体，试试人像或风景模式"))
        }

        // 裁切线不要压在关节上：这是「专业感」最容易被忽略的一条。
        if let pose = analysis.bodyPose,
           let cut = PoseFraming.jointCutDistance(pose: pose, crop: crop) {
            weighted += clamp01(cut / 0.05) * 0.08
            total += 0.08
            if cut < 0.012 { issues.append((2, "裁切点压在关节上，微调一下")) }
        }

        if let angle = analysis.horizonAngle {
            weighted += clamp01(1 - abs(angle) / 6) * 0.10
            total += 0.10
            if abs(angle) > 2.5 {
                issues.append((2, "手机端平，地平线歪了 \(Int(abs(angle).rounded()))°"))
            }
        }

        // 曝光：优先看脸，其次看整体；高光/暗部裁切直接扣分。
        let luma = analysis.faceLuma ?? analysis.brightness
        let targetLuma = ExposureMeter.targetLuma(for: mode)
        var exposure = clamp01(1 - abs(luma - targetLuma) / 0.26)
        exposure = clamp01(exposure
            - min(0.45, analysis.highlightClipping * 2.2)
            - min(0.25, analysis.shadowClipping * 0.6))
        weighted += exposure * 0.18
        total += 0.18

        if analysis.highlightClipping > 0.06 { issues.append((2, "高光有点爆，避开强光")) }
        if analysis.shadowClipping > 0.45 { issues.append((2, "暗部死黑，点一下亮处测光")) }
        if analysis.sharpness > 0 {
            weighted += clamp01(analysis.sharpness) * 0.04
            total += 0.04
            if analysis.sharpness < 0.12 { issues.append((2, "画面偏软，拿稳手机")) }
        }

        // 呼吸空间：主体贴边 = 业余。
        weighted += (plan.edgeClipped ? 0 : 1) * 0.04
        total += 0.04
        if plan.edgeClipped { issues.append((2, "主体贴边，退半步或换个角度")) }

        // 文字保护：切字是低级错误，零容忍。
        weighted += (plan.clippedTextCount == 0 ? 1 : 0.1) * 0.06
        total += 0.06
        if plan.clippedTextCount > 0 {
            issues.append((3, "裁切会切断文字，换个角度"))
        }

        // 裁得越狠，画质越差。这一分逼用户「用脚变焦」。
        let visibleArea = max(visible.width * visible.height, 0.001)
        let areaRatio = (crop.width * crop.height) / visibleArea
        weighted += clamp01((areaRatio - 0.15) / 0.55) * 0.04
        total += 0.04
        if areaRatio < 0.30 { issues.append((1, "裁切偏多，靠近一点画质更好")) }

        let score = total > 0 ? Int((weighted / total * 100).rounded()).clamped(to: 0...100) : 0
        let hints = issues.sorted { $0.severity > $1.severity }.prefix(2).map(\.text)

        if hints.isEmpty {
            return Result(score: score, hints: score > 82 ? ["构图到位，可以按快门"] : [])
        }
        return Result(score: score, hints: Array(hints))
    }

    /// 人像构图：水平允许「居中」「三分」「黄金分割（0.382/0.618）」，垂直希望眼睛落在上方 1/5 附近。
    private static func placementDistance(x: CGFloat, y: CGFloat) -> CGFloat {
        let horizontal = min(abs(x - 0.5),
                             abs(x - 1.0 / 3.0),
                             abs(x - 2.0 / 3.0),
                             abs(x - 0.382),
                             abs(x - 0.618))
        let vertical = abs(y - 0.22)
        return hypot(horizontal, vertical * 0.8)
    }
}
