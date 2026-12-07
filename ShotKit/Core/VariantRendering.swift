import CoreGraphics
import UIKit

/// 构图变体的共享渲染管线：拍后回看页与相册编辑页共用。
enum VariantRendering {
    struct Context {
        var analysis: FrameAnalysis
        var mode: SceneMode
        var aspect: AspectRatio
        var look: LookPreset
        var analysisAspect: CGFloat
        var visible: CGRect
    }

    static func plan(for context: Context, variant: CropVariant) -> CropPlan {
        CropPlanner.plan(analysis: context.analysis,
                         mode: context.mode,
                         aspect: context.aspect,
                         visible: context.visible,
                         analysisAspect: context.analysisAspect,
                         fillMultiplier: variant.fillMultiplier)
    }

    static func render(image: UIImage, context: Context, variant: CropVariant) -> UIImage? {
        let plan = plan(for: context, variant: variant)
        return PhotoProcessor.render(image: image,
                                     crop: plan.rect,
                                     analysisAspect: context.analysisAspect,
                                     aspect: context.aspect,
                                     look: context.look)
    }
}
