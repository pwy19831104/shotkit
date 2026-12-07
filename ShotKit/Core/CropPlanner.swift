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

    var areaFraction: CGFloat {
        rect.width * rect.height
    }
}

enum CropPlanner {
    static func plan(analysis: FrameAnalysis,
                     mode: SceneMode,
                     aspect: AspectRatio,
                     visible: CGRect,
                     analysisAspect: CGFloat) -> CropPlan {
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

        if let group {
            subject = group.rect
            isFace = false
            isGroup = true
            targetFill = group.targetFill
        } else if fullBodyPortrait, let poseExtent {
            subject = poseExtent
            isFace = false
            isGroup = false
            targetFill = 0.80
        } else if mode.prefersFace, let face {
            subject = face
            isFace = true
            isGroup = false
            targetFill = mode.targetFaceFill
        } else if let body {
            subject = body
            isFace = false
            isGroup = false
            targetFill = mode.targetBodyFill
        } else if let face {
            subject = face
            isFace = true
            isGroup = false
            targetFill = mode.targetFaceFill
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
        cropHeight = cropHeight.clamped(to: (visible.height * 0.30)...visible.height)

        let normalizedRatio = aspect.value / analysisAspect
        var cropWidth = cropHeight * normalizedRatio
        if cropWidth > visible.width {
            cropWidth = visible.width
            cropHeight = (cropWidth / normalizedRatio).clamped(to: 0...visible.height)
        }

        // 水平：合影与单人居中；环境类给主体留出「看向空间」；人像按视线留白。
        var anchor: CGFloat = 0.5
        if !isGroup {
            if isFace, let yaw = analysis.faceYaw, abs(yaw) > 0.22 {
                anchor = yaw > 0 ? 0.42 : 0.58
            } else if !isFace && mode != .portrait && mode != .auto {
                anchor = 0.42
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

        let fill = subject.height / max(rect.height, 0.01)
        var shot = ShotSize.from(fill: fill, isFace: isFace)
        if let pose = analysis.bodyPose,
           let poseShot = PoseFraming.shotSize(pose: pose, crop: rect, face: face) {
            shot = poseShot
        }

        let marginX = rect.width * 0.012
        let marginY = rect.height * 0.012
        let edgeClipped = subject.minX < rect.minX + marginX
            || subject.maxX > rect.maxX - marginX
            || subject.maxY > rect.maxY - marginY

        let confidence = clamp01(subject.height / max(visible.height * 0.45, 0.01))
        return CropPlan(rect: rect,
                        shotSize: shot,
                        confidence: max(0.2, confidence),
                        subjectIsFace: isFace,
                        isGroup: isGroup,
                        edgeClipped: edgeClipped)
    }

    /// 没有主体时，按画幅居中裁切；有地平线时放到上/下三分线。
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
