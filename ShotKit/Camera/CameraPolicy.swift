import AVFoundation
import UIKit

/// 相机策略纯函数：镜头方向、镜像、闪光灯循环。
/// 抽出来是为了单测——这些映射关系错一个，真机预览就会左右反。
enum CameraPolicy {
    /// 分析帧的 Vision 方向。前置画面预览镜像，分析坐标系必须跟着镜像。
    /// rotationAngle 来自 AVCaptureConnection.videoRotationAngle（设备方向补偿角，iOS 17+）：
    /// 90° = 竖持（home 下），0° = 横持（home 右），180° = 横持（home 左），270° = 倒竖。
    static func orientation(for position: AVCaptureDevice.Position,
                            rotationAngle: CGFloat = 90) -> CGImagePropertyOrientation {
        let mirrored = position == .front
        switch Int(rotationAngle.rounded()) % 360 {
        case 0: return mirrored ? .upMirrored : .up
        case 180, -180: return mirrored ? .downMirrored : .down
        case 270, -90: return mirrored ? .leftMirrored : .left
        default: return mirrored ? .rightMirrored : .right  // 90（竖持）
        }
    }

    /// 缓冲（sensor 方向）→ 显示方向的正立尺寸。
    /// ±90° 旋转（竖持）交换宽高；0/180°（横持）不交换。
    /// 错一个方向，analysisAspect 就会错 → 成片裁切拉伸（v42 修复的根因）。
    static func uprightSize(bufferWidth: Int, bufferHeight: Int,
                            orientation: CGImagePropertyOrientation) -> CGSize {
        let rotates90: Bool
        switch orientation {
        case .right, .left, .rightMirrored, .leftMirrored: rotates90 = true
        default: rotates90 = false
        }
        return rotates90
            ? CGSize(width: bufferHeight, height: bufferWidth)
            : CGSize(width: bufferWidth, height: bufferHeight)
    }

    /// 预览与成片是否水平镜像（前置自拍习惯）。
    static func isMirrored(for position: AVCaptureDevice.Position) -> Bool {
        position == .front
    }

    /// v76：界面方向 → 视频旋转角（videoRotationAngle，顺时针补偿角）。
    /// 横屏支持：预览/视频分析/拍照连接都跟随界面方向。
    static func videoRotationAngle(for orientation: UIInterfaceOrientation) -> CGFloat {
        switch orientation {
        case .portrait: return 90
        case .portraitUpsideDown: return 270
        case .landscapeLeft: return 0
        case .landscapeRight: return 180
        default: return 90
        }
    }

    /// 闪光灯三态循环：auto → on → off。设备不支持时恒 off。
    static func flashNext(_ current: AVCaptureDevice.FlashMode,
                          hasFlash: Bool,
                          hasTorch: Bool) -> AVCaptureDevice.FlashMode {
        guard hasFlash || hasTorch else { return .off }
        switch current {
        case .auto: return .on
        case .on: return .off
        case .off: return .auto
        @unknown default: return .auto
        }
    }
}
