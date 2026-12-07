import CoreGraphics

/// 「大师裁切」方案：在相机画面里框出最终成片，并告诉你这是什么景别。
struct CropPlan: Equatable {
    /// 归一化坐标（左上原点），基于完整相机画面。
    var rect: CGRect
    var shotSize: ShotSize
    var confidence: CGFloat
    var subjectIsFace: Bool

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
        let body = analysis.person ?? analysis.salient
        let useFace = mode.prefersFace && face != nil
        let subject: CGRect?
        if useFace {
            subject = face
        } else if let body {
            subject = body
        } else {
            subject = face
        }

        guard let subject, subject.width > 0.01, subject.height > 0.01 else {
            let rect = centerCrop(aspect: aspect.value, visible: visible, analysisAspect: analysisAspect)
            return CropPlan(rect: rect, shotSize: .wideShot, confidence: 0.15, subjectIsFace: false)
        }

        let isFace = subject == face
        let targetFill = isFace ? mode.targetFaceFill : mode.targetBodyFill

        var cropHeight = subject.height / max(targetFill, 0.05)
        cropHeight = cropHeight.clamped(to: (visible.height * 0.30)...visible.height)

        let normalizedRatio = aspect.value / analysisAspect
        var cropWidth = cropHeight * normalizedRatio
        if cropWidth > visible.width {
            cropWidth = visible.width
            cropHeight = (cropWidth / normalizedRatio).clamped(to: 0...visible.height)
        }

        // 水平：人像居中；环境类给主体留出「看向空间」。
        var originX: CGFloat
        if isFace || mode == .portrait || mode == .auto {
            originX = subject.midX - cropWidth / 2
        } else {
            originX = subject.midX - cropWidth * 0.40
        }

        // 垂直：头顶留白。人像 10%，环境类 12%。
        let headroom: CGFloat = isFace ? 0.10 : 0.12
        var originY: CGFloat = subject.minY - cropHeight * headroom

        originX = originX.clamped(to: visible.minX...max(visible.minX, visible.maxX - cropWidth))
        originY = originY.clamped(to: visible.minY...max(visible.minY, visible.maxY - cropHeight))

        let rect = CGRect(x: originX, y: originY, width: cropWidth, height: cropHeight)
            .intersection(visible)

        let fill = subject.height / max(rect.height, 0.01)
        let shot = ShotSize.from(fill: fill, isFace: isFace)
        let confidence = clamp01(subject.height / max(visible.height * 0.45, 0.01))

        return CropPlan(rect: rect, shotSize: shot, confidence: max(0.2, confidence), subjectIsFace: isFace)
    }

    /// 没有主体时，按画幅居中裁切。
    static func centerCrop(aspect: CGFloat, visible: CGRect, analysisAspect: CGFloat) -> CGRect {
        guard aspect > 0, analysisAspect > 0 else { return visible }
        let ratio = aspect / analysisAspect
        var width = visible.width
        var height = width / ratio
        if height > visible.height {
            height = visible.height
            width = height * ratio
        }
        return CGRect(x: visible.midX - width / 2,
                      y: visible.midY - height / 2,
                      width: width,
                      height: height)
    }
}
