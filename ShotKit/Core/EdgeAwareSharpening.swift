import CoreImage

/// 边缘感知锐化（专家报告 P0-2）：强边缘（屏幕边框/金属/文字）抑制锐化过冲。
/// CIBlendWithMask 语义：result = fg×maskα + bg×(1-maskα)。
/// 令 fg=未锐化图、bg=锐化图、mask=边缘掩码 → 强边缘区用未锐化图（抑制 halo），
/// 纹理区用锐化图（增强细节）——治 007 的「白边描边 + 涂抹感」。
enum EdgeAwareSharpening {
    static func apply(unsharpened: CIImage, sharpened: CIImage,
                      edgeIntensity: CGFloat = 2.0,
                      maskBlurRadius: CGFloat = 3.0) -> CIImage? {
        guard let edgeFilter = CIFilter(name: "CIEdges") else { return sharpened }
        edgeFilter.setValue(unsharpened, forKey: kCIInputImageKey)
        edgeFilter.setValue(edgeIntensity, forKey: kCIInputIntensityKey)
        guard let edgeMap = edgeFilter.outputImage else { return sharpened }

        guard let blur = CIFilter(name: "CIGaussianBlur") else { return sharpened }
        blur.setValue(edgeMap, forKey: kCIInputImageKey)
        blur.setValue(maskBlurRadius, forKey: kCIInputRadiusKey)
        guard let softMask = blur.outputImage else { return sharpened }

        guard let blend = CIFilter(name: "CIBlendWithMask") else { return sharpened }
        blend.setValue(unsharpened, forKey: kCIInputImageKey)
        blend.setValue(sharpened, forKey: kCIInputBackgroundImageKey)
        blend.setValue(softMask, forKey: kCIInputMaskImageKey)
        return blend.outputImage
    }
}
