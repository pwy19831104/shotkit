import CoreImage

/// 受控反射柔化（专家 P2-9「偏振模拟/受控去反光」的可落地版）：
/// 反射灯斑不消除、只柔化——全局温和压高光 + 按强度与原图溶解混合。
/// 保守强度（0.3），有门控可回退，不产生硬修伪影。
enum ReflectionSuppressor {
    /// 应用反射柔化。strength 0...1（0.3 保守默认）。
    static func apply(image: CIImage, strength: CGFloat = 0.3) -> CIImage? {
        guard let adjust = CIFilter(name: "CIHighlightShadowAdjust") else { return nil }
        adjust.setValue(image, forKey: kCIInputImageKey)
        adjust.setValue(0.75, forKey: "inputHighlightAmount")
        adjust.setValue(0.3, forKey: "inputShadowAmount")
        guard let adjusted = adjust.outputImage else { return nil }

        guard let blend = CIFilter(name: "CIDissolveTransition") else { return nil }
        blend.setValue(image, forKey: kCIInputImageKey)
        blend.setValue(adjusted, forKey: kCIInputTargetImageKey)
        blend.setValue(strength, forKey: kCIInputTimeKey)
        return blend.outputImage
    }
}
