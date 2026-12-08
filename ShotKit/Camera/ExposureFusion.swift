import CoreImage
import Vision

/// 多帧曝光融合。
/// -1EV（保高光）、0EV（基准）、+1EV（保阴影）三张连拍，
/// 先做平移配准，再按基准帧亮度生成两条蒙版做混合。
/// 全部使用系统滤镜（CIColorMatrix 斜坡 + CIBlendWithMask），
/// 不依赖自定义 CIKernel——自定义 kernel 在模拟器上有 CoreImage 内部崩溃风险。
enum ExposureFusion {
    // CIColorMatrix 在线性光工作空间运算，以下阈值已从 sRGB 换算为线性值。
    // 高光：sRGB 0.72 → 线性 0.477；sRGB 0.92 → 线性 0.827。w = (luma-0.477)/0.35
    static let highlightScale: CGFloat = 2.857
    static let highlightBias: CGFloat = -1.363

    // 阴影：sRGB 0.06 → 线性 0.0046；sRGB 0.25 → 线性 0.0509。w = (0.0509-luma)/0.0462
    static let shadowScale: CGFloat = -21.645
    static let shadowBias: CGFloat = 1.101

    /// 蒙版羽化半径（像素）。高斯羽化把线性斜坡的两个拐点抹圆。
    static let maskFeatherRadius: CGFloat = 2.0

    /// 是否需要三连拍：夜景暗部重或高光有裁切；普通模式要大光比（高光+阴影都超阈值）。
    static func shouldBracket(_ analysis: FrameAnalysis?, mode: SceneMode) -> Bool {
        guard let analysis else { return false }
        switch mode {
        case .night:
            return analysis.shadowClipping > 0.25 || analysis.highlightClipping > 0.03
        default:
            // v47 放宽：室内大光比也走三连拍融合（多帧降噪，对标原相机 SmartHDR 的清晰度）。
            return analysis.highlightClipping > 0.02 && analysis.shadowClipping > 0.15
        }
    }

    /// 全流程：配准 + 融合。
    static func fuse(dark: CIImage, mid: CIImage, bright: CIImage) -> CIImage? {
        let alignedDark = align(dark, to: mid)
        let alignedBright = align(bright, to: mid)
        return blendExposures(alignedDark: alignedDark,
                              mid: mid,
                              alignedBright: alignedBright,
                              extent: mid.extent)
    }

    /// 纯融合（两张交替帧已完成配准）。抽出这一层是为了可单测。
    static func blendExposures(alignedDark: CIImage,
                               mid: CIImage,
                               alignedBright: CIImage,
                               extent: CGRect) -> CIImage? {
        // 1. 基准帧亮度 → 灰度图（R=G=B=luma，alpha=1）
        guard let luma = lumaMask(mid) else { return nil }

        // 2. 两条蒙版：高光区权重（亮处换暗帧）、阴影区权重（暗处换亮帧）
        guard let highlightMask = rampMask(fromRedChannelOf: luma,
                                           scale: highlightScale,
                                           bias: highlightBias),
              let shadowMask = rampMask(fromRedChannelOf: luma,
                                        scale: shadowScale,
                                        bias: shadowBias) else { return nil }

        // 3. 羽化拐点
        guard let highlightFeathered = feather(highlightMask),
              let shadowFeathered = feather(shadowMask) else { return nil }

        // 4. 两遍混合：先高光换暗帧，再阴影换亮帧
        guard let pass1 = blend(mid, with: alignedDark, mask: highlightFeathered),
              let pass2 = blend(pass1, with: alignedBright, mask: shadowFeathered) else { return nil }

        return pass2.cropped(to: extent)
    }

    /// Vision 平移配准。CI 坐标原点在左下、Vision 在左上，y 平移取反。
    static func align(_ image: CIImage, to reference: CIImage) -> CIImage {
        let request = VNTranslationalImageRegistrationRequest(targetedCIImage: reference, options: [:])
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        do {
            try handler.perform([request])
            if let transform = request.results?.first?.alignmentTransform {
                let flipped = CGAffineTransform(translationX: transform.tx, y: -transform.ty)
                return image.transformed(by: flipped)
            }
        } catch {
            // 配准失败就原图硬混，连拍间隔极短，误差通常可接受。
        }
        return image
    }

    // MARK: - Filters

    /// 亮度灰度图：R=G=B = 0.299R+0.587G+0.114B。
    private static func lumaMask(_ image: CIImage) -> CIImage? {
        applyColorMatrix(image,
                         r: CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
                         g: CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
                         b: CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
                         a: CIVector(x: 0, y: 0, z: 0, w: 1),
                         bias: CIVector(x: 0, y: 0, z: 0, w: 0))
    }

    /// 斜坡蒙版：把灰度图 R 通道映射成蒙版权重，四通道同源（R=G=B=A=w），
    /// 并用 CIColorClamp 截到 [0,1]。CIColorMatrix 不做 clamp，超范围值会产出
    /// 非法预乘像素（负 RGB 或 alpha>1），下游 CIBlendWithMask 直接崩坏。
    private static func rampMask(fromRedChannelOf image: CIImage,
                                 scale: CGFloat,
                                 bias: CGFloat) -> CIImage? {
        let vector = CIVector(x: scale, y: 0, z: 0, w: 0)
        guard let ramp = applyColorMatrix(image,
                                          r: vector,
                                          g: vector,
                                          b: vector,
                                          a: vector,
                                          bias: CIVector(x: bias, y: bias, z: bias, w: bias)) else {
            return nil
        }
        guard let clamp = CIFilter(name: "CIColorClamp") else { return nil }
        clamp.setValue(ramp, forKey: kCIInputImageKey)
        clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
        clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
        return clamp.outputImage
    }

    private static func applyColorMatrix(_ image: CIImage,
                                         r: CIVector,
                                         g: CIVector,
                                         b: CIVector,
                                         a: CIVector,
                                         bias: CIVector) -> CIImage? {
        guard let filter = CIFilter(name: "CIColorMatrix") else { return nil }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(r, forKey: "inputRVector")
        filter.setValue(g, forKey: "inputGVector")
        filter.setValue(b, forKey: "inputBVector")
        filter.setValue(a, forKey: "inputAVector")
        filter.setValue(bias, forKey: "inputBiasVector")
        return filter.outputImage
    }

    /// 高斯羽化。clamp 边缘防止羽化把四周拉暗。
    private static func feather(_ mask: CIImage) -> CIImage? {
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(mask.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(maskFeatherRadius, forKey: kCIInputRadiusKey)
        return filter.outputImage?.cropped(to: mask.extent)
    }

    /// CIBlendWithMask：result = background*(1-maskα) + foreground*maskα。
    private static func blend(_ background: CIImage,
                              with foreground: CIImage,
                              mask: CIImage) -> CIImage? {
        guard let filter = CIFilter(name: "CIBlendWithMask") else { return nil }
        filter.setValue(background, forKey: kCIInputBackgroundImageKey)
        filter.setValue(foreground, forKey: kCIInputImageKey)
        filter.setValue(mask, forKey: kCIInputMaskImageKey)
        return filter.outputImage
    }
}
