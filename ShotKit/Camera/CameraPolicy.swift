import AVFoundation

/// 相机策略纯函数：镜头方向、镜像、闪光灯循环。
/// 抽出来是为了单测——这些映射关系错一个，真机预览就会左右反。
enum CameraPolicy {
    /// 分析帧的 Vision 方向。前置画面预览镜像，分析坐标系必须跟着镜像。
    static func orientation(for position: AVCaptureDevice.Position) -> CGImagePropertyOrientation {
        position == .front ? .rightMirrored : .right
    }

    /// 预览与成片是否水平镜像（前置自拍习惯）。
    static func isMirrored(for position: AVCaptureDevice.Position) -> Bool {
        position == .front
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
