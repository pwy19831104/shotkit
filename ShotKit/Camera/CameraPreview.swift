import AVFoundation
import SwiftUI

/// 相机实时预览。旋转角度在 layout 阶段设置，避免会话未就绪时拿不到 connection。
struct CameraPreview: UIViewRepresentable {
    let camera: CameraSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.camera = camera
        view.previewLayer.session = camera.session
        view.previewLayer.videoGravity = .resizeAspectFill
        camera.attach(previewLayer: view.previewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        if uiView.previewLayer.session !== camera.session {
            uiView.previewLayer.session = camera.session
        }
        uiView.mirrorFront = camera.position == .front
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    /// v76：方向变化时同步视频/拍照连接。
    weak var camera: CameraSession?

    /// 前置镜头预览镜像（与自拍习惯一致）。
    var mirrorFront = false {
        didSet {
            guard mirrorFront != oldValue else { return }
            setNeedsLayout()
        }
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let connection = previewLayer.connection else { return }
        // v76：预览跟随界面方向（横屏支持），不再固定 90°。
        let interfaceOrientation = window?.windowScene?.interfaceOrientation ?? .portrait
        let angle = CameraPolicy.videoRotationAngle(for: interfaceOrientation)
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        camera?.updateConnectionOrientation(angle)
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrorFront
        }
    }
}
