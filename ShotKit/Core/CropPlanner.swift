import CoreGraphics

/// 「大师裁切」方案：在相机画面里框出最终成片，并告诉你这是什么景别。
struct CropPlan: Equatable {
    /// 归一化坐标（左上原点），基于完整相机画面。
    var rect: CGRect
    var shotSize: ShotSize
    var confidence: CGFloat
    var subjectIsFace: Bool
    /// 多人合影。
    var isGroup: Bool = false
    /// 主体贴住裁切框边缘（再退一点会更好）。
    var edgeClipped: Bool = false
    /// 裁切框切断的文字区域数量。0 = 零失误。
    var clippedTextCount: Int = 0

    var areaFraction: CGFloat {
        rect.width * rect.height
    }
}

enum CropPlanner {
    static func plan(analysis: FrameAnalysis,
                     mode: SceneMode,
                     aspect: AspectRatio,
                     visible: CGRect,
                     analysisAspect: CGFloat,
                     fillMultiplier: CGFloat = 1.0) -> CropPlan {
        guard analysisAspect > 0,
              visible.width > 0.05,
              visible.height > 0.05 else {
            return CropPlan(rect: visible, shotSize: .mediumShot, confidence: 0, subjectIsFace: false)
        }

        let face = analysis.face
        let poseExtent = analysis.bodyPose?.extent
        let body = analysis.person ?? poseExtent ?? analysis.salient
        let group = GroupFraming.subject(faces: analysis.faces)

        // 整身都在画面里、且 4:5 装得下时，不硬切半身。
        let fullBodyPortrait: Bool = {
            guard mode.prefersFace,
                  let pose = analysis.bodyPose,
                  pose.isFullBody,
                  let extent = poseExtent else { return false }
            return extent.height > 0.32 && extent.height < 0.72
        }()

        let subject: CGRect?
        let isFace: Bool
        let isGroup: Bool
        let targetFill: CGFloat

        let multiplier = fillMultiplier.clamped(to: 0.6...1.6)

        if let group {
            subject = group.rect
            isFace = false
            isGroup = true
            targetFill = group.targetFill * multiplier
        } else if fullBodyPortrait, let poseExtent {
            subject = poseExtent
            isFace = false
            isGroup = false
            targetFill = 0.80 * multiplier
        } else if mode.prefersFace, let face {
            subject = face
            isFace = true
            isGroup = false
            targetFill = mode.targetFaceFill * multiplier
        } else if let body {
            subject = body
            isFace = false
            isGroup = false
            targetFill = mode.targetBodyFill * multiplier
        } else if let face {
            subject = face
            isFace = true
            isGroup = false
            targetFill = mode.targetFaceFill * multiplier
        } else {
            subject = nil
            isFace = false
            isGroup = false
            targetFill = 0
        }

        guard let subject, subject.width > 0.01, subject.height > 0.01 else {
            let preferSky = analysis.salient.map { $0.midY < (analysis.horizonRow ?? 0.5) } ?? false
            let rect = centerCrop(aspect: aspect.value,
                                  visible: visible,
                                  analysisAspect: analysisAspect,
                                  horizonRow: analysis.horizonRow,
                                  preferSky: preferSky)
            return CropPlan(rect: rect, shotSize: .wideShot, confidence: 0.15, subjectIsFace: false)
        }

        var cropHeight = subject.height / max(targetFill, 0.05)
        // 静物/宠物场景保守裁切：最小裁切高度 50%（最大放大 2 倍，而非默认 3.3 倍），
        // 保留原分辨率细节——用户反馈食物/静物特写放大后清晰度下降。
        let minCropRatio: CGFloat = (mode == .food || mode == .pet) ? 0.50 : 0.30
        cropHeight = cropHeight.clamped(to: (visible.height * minCropRatio)...visible.height)

        let normalizedRatio = aspect.value / analysisAspect
        var cropWidth = cropHeight * normalizedRatio
        if cropWidth > visible.width {
            cropWidth = visible.width
            cropHeight = (cropWidth / normalizedRatio).clamped(to: 0...visible.height)
        }

        // 水平：合影与单人居中；黄金分割/引导线/对称场景各有其锚点；人像按视线留白。
        var anchor: CGFloat = 0.5
        if !isGroup {
            if isFace, let yaw = analysis.faceYaw, abs(yaw) > 0.22 {
                anchor = yaw > 0 ? 0.382 : 0.618 // 视线留白用黄金分割锚点
            } else if let line = analysis.leadingLine,
                      line.strength > 0.35,
                      mode == .landscape || mode == .street {
                // 引导线向右上（主体应在右上）→ 锚点 0.618；向右下 → 0.382
                if line.slope > 0.25 {
                    anchor = 0.382
                } else if line.slope < -0.25 {
                    anchor = 0.618
                } else {
                    anchor = 0.5
                }
            } else if !isFace && mode != .portrait && mode != .auto {
                anchor = 0.382 // 环境类默认黄金分割，替代旧的 0.42
            }

            // 对称场景锁中线，覆盖其他锚点。
            if mode != .portrait,
               let symmetry = analysis.symmetry, symmetry > 0.72 {
                anchor = 0.5
            }
        }
        var originX = subject.midX - cropWidth * anchor

        // 垂直：头顶留白。合影 7%，全身人像 8%，人像 10%，环境 12%。
        let headroom: CGFloat = isGroup ? 0.07 : (fullBodyPortrait ? 0.08 : (isFace ? 0.10 : 0.12))
        var originY = subject.minY - cropHeight * headroom

        originX = originX.clamped(to: visible.minX...max(visible.minX, visible.maxX - cropWidth))
        originY = originY.clamped(to: visible.minY...max(visible.minY, visible.maxY - cropHeight))

        let rect = CGRect(x: originX, y: originY, width: cropWidth, height: cropHeight)
            .intersection(visible)

        // 文字保护：优先平移避开切字。
        let adjusted = avoidTextClipping(rect, visible: visible, textRegions: analysis.textRegions)
        let clippedText = clippedTextCount(adjusted, textRegions: analysis.textRegions)

        let fill = subject.height / max(adjusted.height, 0.01)
        var shot = ShotSize.from(fill: fill, isFace: isFace)
        if let pose = analysis.bodyPose,
           let poseShot = PoseFraming.shotSize(pose: pose, crop: adjusted, face: face) {
            shot = poseShot
        }

        let marginX = adjusted.width * 0.012
        let marginY = adjusted.height * 0.012
        let edgeClipped = subject.minX < adjusted.minX + marginX
            || subject.maxX > adjusted.maxX - marginX
            || subject.maxY > adjusted.maxY - marginY

        let confidence = clamp01(subject.height / max(visible.height * 0.45, 0.01))
        return CropPlan(rect: adjusted,
                        shotSize: shot,
                        confidence: max(0.2, confidence),
                        subjectIsFace: isFace,
                        isGroup: isGroup,
                        edgeClipped: edgeClipped,
                        clippedTextCount: clippedText)
    }

    static func clippedTextCount(_ rect: CGRect, textRegions: [CGRect]) -> Int {
        // 用「文字核心」（内缩 0.001）判定，避免浮点误差把贴边对齐误判为切字。
        textRegions.filter { text in
            let core = text.insetBy(dx: 0, dy: 0.001)
            return core.intersects(rect) && !rect.contains(core)
        }.count
    }

    /// 文字避让：若裁切框切到文字，尝试上下平移让它完整进入或完全离开。
    static func avoidTextClipping(_ rect: CGRect,
                                  visible: CGRect,
                                  textRegions: [CGRect]) -> CGRect {
        guard !textRegions.isEmpty else { return rect }

        var best = rect
        var bestClipped = Int.max

        // 候选平移：直接构造「对齐」后的框，避免浮点误差。
        // 按位移幅度从小到大试，第一个零切字的解即最优。
        var candidates: [CGFloat] = [0]
        for text in textRegions where text.intersects(rect) && !rect.contains(text) {
            candidates.append(text.minY - rect.minY) // 框顶=字顶（包含）
            candidates.append(text.maxY - rect.maxY) // 框底=字底（包含）
            candidates.append(text.maxY - rect.minY) // 框顶=字底（排除在上）
            candidates.append(text.minY - rect.maxY) // 框底=字顶（排除在下）
        }

        for dy in candidates.sorted(by: { abs($0) < abs($1) }) {
            var candidate = rect.offsetBy(dx: 0, dy: dy)
            candidate.origin.y = candidate.origin.y.clamped(
                to: visible.minY...max(visible.minY, visible.maxY - rect.height))
            let clipped = clippedTextCount(candidate, textRegions: textRegions)
            if clipped < bestClipped {
                bestClipped = clipped
                best = candidate
            }
            if clipped == 0 { break }
        }
        return best
    }

    /// 没有主体时，按画幅居中裁切；有地平线时放到上/下三分线。
    /// v53：评分制构图——以确定性 plan 为基准，候选锚点×填充变体评分选最优。
    static func scoredPlan(analysis: FrameAnalysis,
                           mode: SceneMode,
                           aspect: AspectRatio,
                           visible: CGRect,
                           analysisAspect: CGFloat,
                           fillMultiplier: CGFloat = 1.0,
                           previous: ScoredComposition? = nil) -> ScoredComposition {
        let base = plan(analysis: analysis, mode: mode, aspect: aspect,
                        visible: visible, analysisAspect: analysisAspect,
                        fillMultiplier: fillMultiplier)

        let subject = analysis.face
            ?? analysis.person
            ?? analysis.bodyPose?.extent
            ?? analysis.salient
        guard let subject, subject.width > 0.01, subject.height > 0.01 else {
            return ScoredComposition(plan: base, score: 1, reasons: [])
        }

        var anchors: [CGFloat] = [0.382, 0.5, 0.618]
        if let yaw = analysis.faceYaw, abs(yaw) > 0.22 {
            anchors.insert(yaw > 0 ? 0.382 : 0.618, at: 0)
        }
        let fills: [CGFloat] = [0.9, 1.0, 1.1]

        var best: ScoredComposition?
        for fill in fills {
            let size = CGSize(width: base.rect.width * fill, height: base.rect.height * fill)
            guard size.width <= visible.width, size.height <= visible.height else { continue }
            // v54：垂直候选——默认位置 + 地平线三分锚点（0.36/0.62）
            var originYs: [CGFloat] = [base.rect.minY]
            if let horizonRow = analysis.horizonRow {
                originYs.append(horizonRow - 0.36 * size.height)
                originYs.append(horizonRow - 0.62 * size.height)
            }
            for anchor in anchors {
                var originX = subject.midX - anchor * size.width
                originX = min(max(originX, visible.minX), visible.maxX - size.width)
                for originYBase in originYs {
                    var originY = originYBase
                    originY = min(max(originY, visible.minY), visible.maxY - size.height)
                    let rect = CGRect(x: originX, y: originY, width: size.width, height: size.height)
                    guard visible.contains(rect) else { continue }

                    let evaluation = CompositionScorer.evaluate(rect: rect,
                                                                subject: subject,
                                                                face: analysis.face,
                                                                yaw: analysis.faceYaw,
                                                                symmetry: analysis.symmetry,
                                                                leadingLine: analysis.leadingLine,
                                                                horizonRow: analysis.horizonRow,
                                                                visible: visible)
                    if best == nil || evaluation.score > best!.score {
                        var candidate = base
                        candidate.rect = rect
                        best = ScoredComposition(plan: candidate,
                                                 score: evaluation.score,
                                                 reasons: evaluation.reasons)
                    }
                }
            }
        }
        // v74：候选滞回——新候选须明显优于上一帧（裕量 0.06）才切换，
        // 消除近似候选间逐帧横跳（真机反馈：框忽上忽下）。
        if let previous, let candidate = best,
           candidate.score < previous.score + 0.06,
           visible.contains(previous.plan.rect) {
            let keep = CompositionScorer.evaluate(rect: previous.plan.rect,
                                                  subject: subject,
                                                  face: analysis.face,
                                                  yaw: analysis.faceYaw,
                                                  symmetry: analysis.symmetry,
                                                  leadingLine: analysis.leadingLine,
                                                  horizonRow: analysis.horizonRow,
                                                  visible: visible)
            return ScoredComposition(plan: previous.plan, score: keep.score, reasons: keep.reasons)
        }
        return best ?? ScoredComposition(plan: base, score: 1, reasons: [])
    }

    static func centerCrop(aspect: CGFloat,
                           visible: CGRect,
                           analysisAspect: CGFloat,
                           horizonRow: CGFloat? = nil,
                           preferSky: Bool = false) -> CGRect {
        guard aspect > 0, analysisAspect > 0 else { return visible }
        let ratio = aspect / analysisAspect
        var width = visible.width
        var height = width / ratio
        if height > visible.height {
            height = visible.height
            width = height * ratio
        }

        var y = visible.midY - height / 2
        if let horizonRow {
            let target: CGFloat = preferSky ? 0.62 : 0.36
            y = horizonRow - height * target
        }
        y = y.clamped(to: visible.minY...max(visible.minY, visible.maxY - height))

        return CGRect(x: visible.midX - width / 2,
                      y: y,
                      width: width,
                      height: height)
    }
}
