import CoreGraphics

/// 预览层是 aspectFill，所以「相机画面」和「屏幕上看到的区域」不是同一个矩形。
/// 构图、裁切、手指点击都必须在这两者之间换算。
struct PreviewGeometry {
    var viewSize: CGSize
    var analysisSize: CGSize

    static let fallbackVisible = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func visibleRect(videoAspect: CGFloat, viewAspect: CGFloat) -> CGRect {
        guard videoAspect > 0, viewAspect > 0 else { return fallbackVisible }
        if videoAspect > viewAspect {
            // 画面更宽：左右被裁掉
            let width = viewAspect / videoAspect
            return CGRect(x: (1 - width) / 2, y: 0, width: width, height: 1)
        } else {
            // 画面更高：上下被裁掉
            let height = videoAspect / viewAspect
            return CGRect(x: 0, y: (1 - height) / 2, width: 1, height: height)
        }
    }

    var visible: CGRect {
        guard viewSize.width > 0, viewSize.height > 0 else { return Self.fallbackVisible }
        return Self.visibleRect(videoAspect: analysisSize.width / max(analysisSize.height, 1),
                                viewAspect: viewSize.width / max(viewSize.height, 1))
    }

    func viewRect(_ rect: CGRect) -> CGRect {
        let visible = visible
        guard visible.width > 0, visible.height > 0 else { return .zero }
        return CGRect(
            x: (rect.minX - visible.minX) / visible.width * viewSize.width,
            y: (rect.minY - visible.minY) / visible.height * viewSize.height,
            width: rect.width / visible.width * viewSize.width,
            height: rect.height / visible.height * viewSize.height
        )
    }

    func viewPoint(_ point: CGPoint) -> CGPoint {
        let visible = visible
        guard visible.width > 0, visible.height > 0 else { return .zero }
        return CGPoint(
            x: (point.x - visible.minX) / visible.width * viewSize.width,
            y: (point.y - visible.minY) / visible.height * viewSize.height
        )
    }

    func analysisPoint(fromView point: CGPoint) -> CGPoint {
        let visible = visible
        guard viewSize.width > 0, viewSize.height > 0 else { return .zero }
        return CGPoint(
            x: visible.minX + point.x / viewSize.width * visible.width,
            y: visible.minY + point.y / viewSize.height * visible.height
        )
    }
}
