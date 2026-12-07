import CoreImage
import CoreVideo
import UIKit

/// 静态照片分析：竖图转成与相机视频帧同构的横 buffer（内容顶部朝右）；
/// 横图直接缩放不旋转。两种形态都复用 CompositionAnalyzer 的全部管线。
enum StaticPhotoAnalyzer {
    static let maxBufferWidth = 1920
    static let maxBufferHeight = 1080

    /// 分析输入形态：buffer + 方向元数据，CompositionAnalyzer 按 upright 决定尺寸语义。
    struct StaticBuffer {
        let pixelBuffer: CVPixelBuffer
        let orientation: CGImagePropertyOrientation
        let upright: Bool
    }

    /// 归一化照片 → 渲染成 420f buffer。
    /// 竖图：缩放 → 绕中心顺时针 90°（顶部朝右，与相机帧一致）→ 原点归零。
    /// 横图：直接缩放到 1920×1080 内，不旋转。
    static func makeBuffer(from image: UIImage) -> StaticBuffer? {
        let normalized = PhotoProcessor.normalized(image)
        guard let cgImage = normalized.cgImage else { return nil }
        var ci = CIImage(cgImage: cgImage)

        let width = ci.extent.width
        let height = ci.extent.height
        guard width > 1, height > 1 else { return nil }

        if width >= height {
            // 横图：直接缩放，不旋转。
            let scale = min(CGFloat(maxBufferWidth) / width, CGFloat(maxBufferHeight) / height, 1)
            if scale < 1 {
                ci = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            }
            let buffer = render(ci)
            return buffer.map { StaticBuffer(pixelBuffer: $0, orientation: .up, upright: false) }
        }

        // 竖图：旋转成横 buffer（与相机帧同构）。
        let scale = min(CGFloat(maxBufferWidth) / height, CGFloat(maxBufferHeight) / width, 1)
        if scale < 1 {
            ci = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        let centerX = ci.extent.midX
        let centerY = ci.extent.midY
        ci = ci.transformed(by: CGAffineTransform(translationX: -centerX, y: -centerY)
            .rotated(by: -.pi / 2)
            .translatedBy(x: centerX, y: centerY))
        let shifted = ci.extent.origin
        if shifted != .zero {
            ci = ci.transformed(by: CGAffineTransform(translationX: -shifted.x, y: -shifted.y))
        }

        let buffer = render(ci)
        return buffer.map { StaticBuffer(pixelBuffer: $0, orientation: .right, upright: true) }
    }

    /// 分析静态照片。Analyzer 用完后随回调释放。
    static func analyze(_ image: UIImage, completion: @escaping (FrameAnalysis) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let staticBuffer = makeBuffer(from: image) else { return }
            let analyzer = CompositionAnalyzer()
            // 完成回调强引用 analyzer，保证异步分析期间不被释放。
            analyzer.submit(staticBuffer.pixelBuffer,
                            orientation: staticBuffer.orientation,
                            upright: staticBuffer.upright) { analysis in
                completion(analysis)
                _ = analyzer
            }
        }
    }

    // MARK: - Render

    private static func render(_ image: CIImage) -> CVPixelBuffer? {
        let bufferWidth = even(Int(image.extent.width.rounded(.up)))
        let bufferHeight = even(Int(image.extent.height.rounded(.up)))
        guard bufferWidth >= 2, bufferHeight >= 2 else { return nil }

        var pool: CVPixelBufferPool?
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferWidthKey as String: bufferWidth,
            kCVPixelBufferHeightKey as String: bufferHeight,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        guard let pool else { return nil }

        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else { return nil }

        let context = CIContext(options: [.cacheIntermediates: false])
        context.render(image,
                       to: buffer,
                       bounds: CGRect(x: 0, y: 0, width: bufferWidth, height: bufferHeight),
                       colorSpace: CGColorSpaceCreateDeviceRGB())
        return buffer
    }

    private static func even(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value - 1
    }
}
