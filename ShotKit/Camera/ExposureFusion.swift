import CoreGraphics
import CoreImage
import Vision
import simd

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
        // v49：始终多帧合成（对标原相机 SmartHDR 恒开多帧降噪）。
        // 热状态降级门控在 MasterDirector.shouldUseBracket（serious/critical 关闭保快门）。
        analysis != nil
    }

    /// 全流程：配准 + 对齐残差门控 + 融合。
    static func fuse(dark: CIImage, mid: CIImage, bright: CIImage) -> CIImage? {
        let alignedDark = align(dark, to: mid)
        let alignedBright = align(bright, to: mid)
        // v70：对齐残差门控——错位融合 = 低通软化（均值门控查不出），回退基准单帧。
        // 同一窗口（mid.extent）采样，避免各自 extent 归一化抹掉错位。
        if let midLuma = downsampleLuma(mid, in: mid.extent) {
            if let darkLuma = downsampleLuma(alignedDark, in: mid.extent),
               let r = FusionQuality.alignmentResidual(a: darkLuma, b: midLuma), r > 0.30 {
                return nil
            }
            if let brightLuma = downsampleLuma(alignedBright, in: mid.extent),
               let r = FusionQuality.alignmentResidual(a: brightLuma, b: midLuma), r > 0.30 {
                return nil
            }
        }
        return blendExposures(alignedDark: alignedDark,
                              mid: mid,
                              alignedBright: alignedBright,
                              extent: mid.extent)
    }

    private static let samplingContext = CIContext(options: [.cacheIntermediates: false])

    /// 固定窗口 32×32 降采样亮度序列（对齐残差用）。
    private static func downsampleLuma(_ image: CIImage, in extent: CGRect) -> [CGFloat]? {
        let side = 32
        let scale = CGFloat(side) / max(extent.width, extent.height)
        guard scale > 0, extent.width > 1, extent.height > 1 else { return nil }
        let cropped = image.cropped(to: extent)
        let small = cropped.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let smallExtent = CGRect(x: extent.minX * scale, y: extent.minY * scale,
                                 width: extent.width * scale, height: extent.height * scale)
        guard let cg = samplingContext.createCGImage(small, from: smallExtent) else { return nil }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &pixels, width: side, height: side,
                                  bitsPerComponent: 8, bytesPerRow: side * 4,
                                  space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        var out: [CGFloat] = []
        out.reserveCapacity(side * side)
        for i in 0..<(side * side) {
            let o = i * 4
            out.append((0.299 * CGFloat(pixels[o]) + 0.587 * CGFloat(pixels[o + 1]) + 0.114 * CGFloat(pixels[o + 2])) / 255)
        }
        return out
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

    /// Vision 配准（v69 升级）：单应估计 → 刚度门控 → 相似变换（平移+旋转）。
    /// 手持连拍带小旋转，纯平移配准会留旋转鬼影；门控不过回退平移配准。
    static func align(_ image: CIImage, to reference: CIImage) -> CIImage {
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let homoRequest = VNHomographicImageRegistrationRequest(targetedCIImage: reference, options: [:])
        if (try? handler.perform([homoRequest])) != nil,
           let warp = homoRequest.results?.first?.warpTransform,
           let rigid = rigidTransform(fromHomography: warp,
                                      imageHeight: image.extent.height,
                                      maxTranslation: 0.02 * max(image.extent.width, 1)) {
            return image.transformed(by: rigid)
        }
        return translate(image, to: reference)
    }

    /// 平移配准回退。CI 坐标原点在左下、Vision 在左上，y 平移取反。
    private static func translate(_ image: CIImage, to reference: CIImage) -> CIImage {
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

    /// v69：单应矩阵 → 刚体相似变换（平移+旋转），带合理性门控。
    /// 拒绝透视分量/尺度漂移/剪切/大角度/大平移——宁可回退平移也不输出扭曲融合。
    /// 坐标系：Vision 左上原点 → CI 左下原点，用 F∘T∘F 共轭（旋转轴心正确）。
    static func rigidTransform(fromHomography m: matrix_float3x3,
                               imageHeight: CGFloat,
                               maxAngleDegrees: CGFloat = 5,
                               maxTranslation: CGFloat) -> CGAffineTransform? {
        let a = CGFloat(m.columns.0.x), b = CGFloat(m.columns.0.y)
        let c = CGFloat(m.columns.1.x), d = CGFloat(m.columns.1.y)
        let tx = CGFloat(m.columns.2.x), ty = CGFloat(m.columns.2.y)
        let p = CGFloat(m.columns.0.z), q = CGFloat(m.columns.1.z)

        // 透视分量必须≈ 0（手持连拍无透视变化）
        guard abs(p) < 0.0005, abs(q) < 0.0005 else { return nil }
        // 尺度≈ 1
        let scaleX = hypot(a, b), scaleY = hypot(c, d)
        guard (0.95...1.05).contains(scaleX), (0.95...1.05).contains(scaleY) else { return nil }
        // 列近似正交（无剪切）
        guard abs(a * c + b * d) < 0.05 else { return nil }
        // 旋转角上限
        let angle = atan2(b, a)
        guard abs(angle) <= maxAngleDegrees * .pi / 180 else { return nil }
        // 平移上限（像素）
        guard hypot(tx, ty) <= maxTranslation else { return nil }

        let vision = CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty)
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: imageHeight)
        return flip.concatenating(vision).concatenating(flip)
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
