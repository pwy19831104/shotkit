import CoreGraphics

/// 把「预览里的裁切框」换算到「照片像素坐标」。
/// 预览画面是照片中心区域裁出来的（16:9 对 4:3），必须补回这层偏移。
enum CropMapper {
    static func photoRect(for analysisRect: CGRect,
                          analysisAspect: CGFloat,
                          photoAspect: CGFloat) -> CGRect {
        guard analysisAspect > 0, photoAspect > 0 else { return analysisRect }

        let sub: CGRect
        if analysisAspect >= photoAspect {
            // 预览更宽 → 照片上下各被裁掉一些
            let height = photoAspect / analysisAspect
            sub = CGRect(x: 0, y: (1 - height) / 2, width: 1, height: height)
        } else {
            // 预览更窄 → 照片左右各被裁掉一些
            let width = analysisAspect / photoAspect
            sub = CGRect(x: (1 - width) / 2, y: 0, width: width, height: 1)
        }

        return CGRect(x: sub.minX + analysisRect.minX * sub.width,
                      y: sub.minY + analysisRect.minY * sub.height,
                      width: analysisRect.width * sub.width,
                      height: analysisRect.height * sub.height)
    }

    static func pixels(for normalized: CGRect, in extent: CGRect) -> CGRect {
        CGRect(x: extent.minX + normalized.minX * extent.width,
               y: extent.minY + (1 - normalized.maxY) * extent.height,
               width: normalized.width * extent.width,
               height: normalized.height * extent.height)
    }
}
