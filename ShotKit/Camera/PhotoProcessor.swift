import CoreImage
import ImageIO
import UIKit

/// 三种成片「味道」。不依赖 LUT 图片，纯 Core Image 链路，首包体最小。
enum LookPreset: String, CaseIterable, Identifiable, Codable {
    case natural
    case cinematic
    case film
    case mono
    case noir

    var id: String { rawValue }

    var title: String {
        switch self {
        case .natural: "自然"
        case .cinematic: "电影"
        case .film: "胶片"
        case .mono: "黑白"
        case .noir: "硬调"
        }
    }

    var subtitle: String {
        switch self {
        case .natural: "肤色讨喜，高光柔"
        case .cinematic: "冷暖分离，暗角压边"
        case .film: "暖调褪色，怀旧颗粒"
        case .mono: "硬朗层次，纪实感"
        case .noir: "高反差，戏剧性"
        }
    }
}

enum PhotoProcessor {
    private static let context = CIContext(options: [
        .cacheIntermediates: false,
        // v70：16bit 半精度工作格式——十几道滤镜链的 8bit 量化累积损耗细节/层次。
        .workingFormat: CIFormat.RGBAh,
        // P1-6：统一色彩空间声明（专家建议——统一输入/输出色彩空间与 ICC）。
        .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
        .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any
    ])

    /// 三连拍融合输入：mid 就是 render 的入参 image。
    struct FusionInputs {
        var dark: UIImage
        var bright: UIImage
    }

    static func render(image: UIImage,
                       crop: CGRect?,
                       analysisAspect: CGFloat,
                       aspect: AspectRatio,
                       look: LookPreset,
                       fusion: FusionInputs? = nil,
                       mirrored: Bool = false,
                       mode: SceneMode = .auto,
                       analysis: FrameAnalysis? = nil,
                       masterLUT: MasterLUT? = nil) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let extent = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        var ciImage = CIImage(cgImage: cgImage)

        // 前置自拍镜像：水平翻转，与预览/分析坐标系一致。
        if mirrored {
            ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: -1, y: 1)
                .translatedBy(x: extent.width, y: 0))
        }

        // 1. 多帧曝光融合（全分辨率，再裁切）。
        if let fusion,
           let darkImage = CIImage(image: fusion.dark),
           let brightImage = CIImage(image: fusion.bright),
           let fused = ExposureFusion.fuse(dark: darkImage, mid: ciImage, bright: brightImage) {
            // P0-1：融合质量门控——亮度突变判定异常回退原图。
            let verdict = FusionQuality.assess(fusedMean: averageLuma(of: fused),
                                               originalMean: averageLuma(of: ciImage))
            if verdict.acceptable {
                ciImage = fused
            }
        }

        if let crop, crop.width > 0.02, crop.height > 0.02 {
            let photoRect = CropMapper.photoRect(for: crop,
                                                 analysisAspect: analysisAspect,
                                                 photoAspect: extent.width / extent.height)
            let pixels = CropMapper.pixels(for: photoRect, in: extent).integral
            let bounded = pixels.intersection(extent)
            if bounded.width > 16, bounded.height > 16 {
                ciImage = ciImage.cropped(to: bounded)
            }
        }

        // 2. 裁切后 Lanczos 上采样（v48 算法修复）：自动构图裁切损失像素，
        // 成片最短边低于 2800px 时用高质量插值放大（最多 2 倍），配合 USM 补偿细节——
        // 对标数码裁切放大管线，改善「成片清晰度低于原相机」的主要来源。
        let currentMin = min(ciImage.extent.width, ciImage.extent.height)
        if currentMin > 0 {
            let upscale = min(2800.0 / currentMin, 2.0)
            if upscale > 1.01 {
                let lanczos = CIFilter(name: "CILanczosScaleTransform")!
                lanczos.setValue(ciImage, forKey: kCIInputImageKey)
                lanczos.setValue(upscale, forKey: kCIInputScaleKey)
                lanczos.setValue(1.0, forKey: "inputAspectRatio")
                ciImage = lanczos.outputImage ?? ciImage
            }
        }

        ciImage = applyLook(ciImage, look: look, mode: mode, analysis: analysis)

        // B3：大师 LUT（专业色彩风格）——基础调色之后应用。
        if let masterLUT {
            ciImage = MasterLUT.apply(masterLUT.cube, to: ciImage) ?? ciImage
        }

        // P2-9：受控反射柔化（反射嫌疑时柔和压高光，不硬修——偏振模拟保守版）。
        if let analysis,
           ReflectionHeuristic.shouldWarn(highlightClipping: analysis.highlightClipping,
                                          brightness: analysis.brightness) {
            ciImage = ReflectionSuppressor.apply(image: ciImage) ?? ciImage
        }

        guard let output = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return UIImage(cgImage: output, scale: 1, orientation: .up)
    }

    /// EXIF 保留（专家报告 P1-7）：成片 JPEG 写回原图 metadata。
    static func jpegDataWithOriginalMetadata(_ image: UIImage, originalData: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(originalData as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil),
              let cgImage = image.cgImage else { return nil }
        let mutable = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(mutable,
                                                                  "public.jpeg" as CFString,
                                                                  1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return mutable as Data
    }

    /// v67：成片 halo 过冲实测（专家指标：边缘邻域亮度剖面峰值/背景比）。
    /// 64×64 降采样行扫描；背景取两侧较亮平台（max）——自然阶梯边缘不误判，
    /// 只有亮线高于两侧平台（真过冲）才计分。无峰值返回 0。
    static func measureHalo(of image: UIImage) -> CGFloat {
        guard let cgImage = image.cgImage else { return 0 }
        let side = 64
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let bitmap = CGContext(data: &pixels, width: side, height: side,
                                     bitsPerComponent: 8, bytesPerRow: side * 4,
                                     space: colorSpace,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        bitmap.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
        func luma(_ x: Int, _ y: Int) -> CGFloat {
            let o = (y * side + x) * 4
            return (0.299 * CGFloat(pixels[o]) + 0.587 * CGFloat(pixels[o + 1]) + 0.114 * CGFloat(pixels[o + 2])) / 255
        }
        var maxOvershoot: CGFloat = 0
        for y in 0..<side {
            for x in 5..<(side - 5) {
                let peak = luma(x, y)
                guard peak > 0.15, peak > luma(x - 1, y), peak >= luma(x + 1, y) else { continue }
                let leftBg = (luma(x - 5, y) + luma(x - 4, y) + luma(x - 3, y)) / 3
                let rightBg = (luma(x + 3, y) + luma(x + 4, y) + luma(x + 5, y)) / 3
                let background = max(leftBg, rightBg)
                let ratio = HaloDetector.overshootRatio(peak: peak, background: background)
                maxOvershoot = max(maxOvershoot, ratio)
            }
        }
        return maxOvershoot
    }

    static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up, image.cgImage != nil else { return image }
        // 画布用显示尺寸（UIKit 已按 orientation 转正），不依赖 cgImage 物理像素方向。
        // v44：v43 的「cgImage 尺寸 + 交换」启发式在真机 HEIC 解码路径（cgImage 已是
        // 转正竖像素但 EXIF 仍标 .right）会双重旋转拉伸——只有 image.size 可靠。
        let pixelSize = CGSize(width: image.size.width * image.scale,
                               height: image.size.height * image.scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: pixelSize))
        }
    }

    private static func applyLook(_ image: CIImage, look: LookPreset,
                                  mode: SceneMode, analysis: FrameAnalysis?) -> CIImage {
        // B1/B2/A2：场景白平衡、直方图驱动影调、自适应锐化（v50 专业化升级）。
        let tone = ToneMapping.decide(.init(shadowFraction: analysis?.shadowClipping ?? 0.2,
                                            highlightFraction: analysis?.highlightClipping ?? 0.02))
        let wb = mode.whiteBalance
        let luma = averageLuma(of: image)
        let sharpen = AdaptiveSharpness.intensity(forLuma: luma)
        // v63：低对比增强（专家二轮 P0-3）——雾灰场景提升通透度。
        // v72：亮场景（luma≥0.6）不 boost 对比度——避免把已亮画面推爆（真机图2）。
        let lowContrast = (analysis?.contrast ?? 0.2) < 0.15 && luma < 0.6

        // v73：阴影感知降噪（提暗前压制）——亮墙+暗钢琴场景平均亮度不低但暗部噪点重，
        // 旧逻辑只看平均亮度漏掉这类（真机图3 暗部颗粒）。
        var output = image
        if let noiseLevel = NoiseReductionPlan.noiseLevel(luma: luma,
                                                          shadowFraction: analysis?.shadowClipping ?? 0.2) {
            output = output.applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": noiseLevel,
                kCIInputSharpnessKey: 0.4
            ])
        }
        switch look {
        case .natural:
            output = output.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputRadius": 2.0,
                "inputShadowAmount": tone.shadowAmount,
                "inputHighlightAmount": tone.highlightAmount
            ])
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 1.05,
                kCIInputContrastKey: lowContrast ? 1.10 : 1.03,
                kCIInputBrightnessKey: 0.004
            ])
            output = output.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: wb.temperature, y: wb.tint)
            ])

        case .cinematic:
            output = output.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0.0, y: 0.02),
                "inputPoint1": CIVector(x: 0.25, y: 0.20),
                "inputPoint2": CIVector(x: 0.5, y: 0.51),
                "inputPoint3": CIVector(x: 0.75, y: 0.82),
                "inputPoint4": CIVector(x: 1.0, y: 0.98)
            ])
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 1.08,
                kCIInputContrastKey: 1.05,
                kCIInputBrightnessKey: -0.005
            ])
            output = output.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: 6350, y: 4)
            ])
            output = output.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: 0.45,
                kCIInputRadiusKey: 1.6
            ])

        case .mono:
            output = output.applyingFilter("CIPhotoEffectMono")
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: 1.1,
                kCIInputBrightnessKey: 0.01
            ])
            output = output.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: 0.3,
                kCIInputRadiusKey: 1.7
            ])

        case .film:
            // 胶片：褪色暖调 + 降饱和 + 轻微颗粒感（用色差模拟）
            output = output.applyingFilter("CIPhotoEffectTransfer")
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.88,
                kCIInputContrastKey: 1.03,
                kCIInputBrightnessKey: 0.01
            ])
            output = output.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: 6100, y: -4)
            ])
            output = output.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: 0.35,
                kCIInputRadiusKey: 1.5
            ])

        case .noir:
            // 硬调：高反差黑白 + 强暗角
            output = output.applyingFilter("CIPhotoEffectNoir")
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: 1.18,
                kCIInputBrightnessKey: -0.01
            ])
            output = output.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: 0.55,
                kCIInputRadiusKey: 1.4
            ])
        }

        // v62 P1-6：低亮度噪声感知降噪（与锐化联合调参——先降噪后锐化）。
        // v58：统一锐化 + 边缘感知抑制（专家报告 P0-2：强边缘防 halo 白边）。
        if sharpen > 0.01 {
            // v70：USM 半径随分辨率缩放（固定 1.2px 在大图上几乎不可见）。
            let usmRadius = AdaptiveSharpness.radius(forShortEdge: min(image.extent.width, image.extent.height))
            let sharpened = output.applyingFilter("CIUnsharpMask", parameters: [
                kCIInputRadiusKey: usmRadius,
                kCIInputIntensityKey: sharpen
            ])
            output = EdgeAwareSharpening.apply(unsharpened: output,
                                               sharpened: sharpened) ?? sharpened
        }
        return output
    }

    /// 平均亮度（CIAreaAverage 1×1 像素，R 通道近似）。
    private static func averageLuma(of image: CIImage) -> CGFloat {
        guard let filter = CIFilter(name: "CIAreaAverage") else { return 0.5 }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: image.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return 0.5 }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &pixel, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        return CGFloat(pixel[0]) / 255.0
    }
}
