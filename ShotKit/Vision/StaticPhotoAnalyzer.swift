import CoreImage
import CoreVideo
import UIKit

/// 静态照片分析：把任意竖图转成与相机视频帧同构的横 buffer（内容顶部朝右），
/// 复用 CompositionAnalyzer 的全部管线（Vision 方向、亮度统计方向都不用改）。
enum StaticPhotoAnalyzer {
    /// 旋转后（横 buffer）的高/宽上限，保证分析分辨率与相机路径一致。
    static let maxBufferWidth = 1920
    static let maxBufferHeight = 1080

    /// 归一化竖图 → 渲染成 420f 横 buffer。
    /// 变换：缩放 → 绕中心顺时针 90°（顶部朝右）→ 原点归零。
    static func makeBuffer(from image: UIImage) -> CVPixelBuffer? {
        let normalized = PhotoProcessor.normalized(image)
        guard let cgImage = normalized.cgImage else { return nil }
        var ci = CIImage(cgImage: cgImage)

        let width = ci.extent.width
        let height = ci.extent.height
        guard width > 1, height > 1 else { return nil }

        // 缩放：旋转后宽 ≤1920 且高 ≤1080；图片小时不放大。
        let scale = min(CGFloat(maxBufferWidth) / height, CGFloat(maxBufferHeight) / width, 1)
        if scale < 1 {
            ci = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        // 绕中心顺时针旋转 90°（CI y 向上，顺时针 = -π/2），再归零原点。
        let centerX = ci.extent.midX
        let centerY = ci.extent.midY
        ci = ci.transformed(by: CGAffineTransform(translationX: -centerX, y: -centerY)
            .rotated(by: -.pi / 2)
            .translatedBy(x: centerX, y: centerY))
        let shifted = ci.extent.origin
        if shifted != .zero {
            ci = ci.transformed(by: CGAffineTransform(translationX: -shifted.x, y: -shifted.y))
        }

        let bufferWidth = even(Int(ci.extent.width.rounded(.up)))
        let bufferHeight = even(Int(ci.extent.height.rounded(.up)))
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
        context.render(ci,
                       to: buffer,
                       bounds: CGRect(x: 0, y: 0, width: bufferWidth, height: bufferHeight),
                       colorSpace: CGColorSpaceCreateDeviceRGB())
        return buffer
    }

    /// 分析静态照片。Analyzer 用完后随回调释放。
    static func analyze(_ image: UIImage, completion: @escaping (FrameAnalysis) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let buffer = makeBuffer(from: image) else { return }
            let analyzer = CompositionAnalyzer()
            // 完成回调强引用 analyzer，保证异步分析期间不被释放。
            analyzer.submit(buffer, orientation: .right) { analysis in
                completion(analysis)
                _ = analyzer
            }
        }
    }

    private static func even(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value - 1
    }
}
