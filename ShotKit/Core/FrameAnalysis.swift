import CoreGraphics
import Foundation

/// 一帧画面的「导演情报」。所有矩形都已转成左上角原点、按画面宽高归一化。
struct FrameAnalysis {
    /// 竖屏方向下的画面尺寸（像素）。
    var imageSize: CGSize = CGSize(width: 1080, height: 1920)
    var face: CGRect?
    var person: CGRect?
    var salient: CGRect?
    /// 双眼连线中点，归一化坐标。
    var eyeCenter: CGPoint?
    /// 地平线倾角，单位为度。正值代表画面向左倾。
    var horizonAngle: CGFloat?
    /// 平均亮度 0...1。
    var brightness: CGFloat = 0.5
    /// 亮度标准差，用来判断画面是否「发灰」。
    var contrast: CGFloat = 0.2
    var processingTime: TimeInterval = 0

    var primarySubject: CGRect? {
        face ?? person ?? salient
    }

    var imageAspect: CGFloat {
        guard imageSize.height > 0 else { return 9.0 / 16.0 }
        return imageSize.width / imageSize.height
    }
}
