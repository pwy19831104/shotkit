import CoreGraphics

/// 构图点评：把算法决策翻译成小白能懂的一句话解释。
/// 「大师为什么这样裁」——教学是产品差异化的核心。
enum CompositionCoach {
    static func explain(analysis: FrameAnalysis, plan: CropPlan, mode: SceneMode) -> [String] {
        var points: [String] = []

        // 景别：主体占成片高度的比例
        let subject = plan.subjectIsFace ? analysis.face
            : (plan.isGroup ? GroupFraming.subject(faces: analysis.faces)?.rect : nil)
                ?? analysis.bodyPose?.extent ?? analysis.person ?? analysis.salient
        if let subject, plan.rect.height > 0.01 {
            let fill = Int((subject.height / plan.rect.height * 100).rounded())
            points.append("\(plan.shotSize.title)景别 · 主体占画面 \(fill)%")
        } else {
            points.append("\(plan.shotSize.title)景别")
        }

        // 构图逻辑
        if plan.isGroup {
            points.append("合影构图：每位成员完整保留")
        } else if plan.subjectIsFace, let yaw = analysis.faceYaw, abs(yaw) > 0.22 {
            // yaw > 0：看向右方 → 主体偏左（锚点 0.382）→ 右侧留白
            points.append(yaw > 0 ? "视线向右 · 右侧留白呼吸感" : "视线向左 · 左侧留白呼吸感")
        } else if mode != .portrait, let symmetry = analysis.symmetry, symmetry > 0.72 {
            points.append("对称场景 · 锁定画面中线")
        } else if mode == .landscape || mode == .street,
                  let line = analysis.leadingLine, line.strength > 0.35 {
            points.append(line.slope > 0 ? "引导线向右下 · 主体落左三分" : "引导线向右上 · 主体落右三分")
        }

        // 头部空间
        if plan.subjectIsFace, let face = analysis.face, plan.rect.height > 0.01 {
            let headroom = Int(((face.minY - plan.rect.minY) / plan.rect.height * 100).rounded())
            if (0...20).contains(headroom) {
                points.append("头部留白 \(headroom)% · 人像标准")
            }
        }

        // 文字保护
        if !analysis.textRegions.isEmpty, plan.clippedTextCount == 0 {
            points.append("文字区域完整保留")
        }

        // 画质保留
        let kept = Int((plan.areaFraction * 100).rounded())
        points.append("成片用原画面 \(kept)%")
        return points
    }
}
