import SwiftUI

@main
struct ShotKitApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @StateObject private var camera = CameraSession()
    @StateObject private var director = MasterDirector()
    private let tilt = MotionTiltProvider()
    /// C1：角度建议（陀螺仪俯仰角 + 场景语义 → 专业机位指导）。
    @State private var angleAdvice: String?

    var body: some View {
        CameraScreen(camera: camera, director: director, angleAdvice: angleAdvice)
            .task {
                wire()
                tilt.onPitchUpdate = { [weak director] pitch in
                    guard let director else { return }
                    angleAdvice = AngleAdvisor.advice(for: director.effectiveMode,
                                                      currentPitch: pitch)
                }
                // 单元测试宿主不启动相机，避免权限弹窗打断测试。
                let isTesting = NSClassFromString("XCTestCase") != nil
                    || ProcessInfo.processInfo.environment.keys.contains { $0.hasPrefix("XCTest") }
                if !isTesting {
                    camera.start()
                    tilt.start()
                }
            }
            .onDisappear {
                camera.stop()
                tilt.stop()
            }
            .onChange(of: director.mode) { _, _ in
                updateCapabilities()
            }
            .onChange(of: director.effectiveMode) { _, _ in
                updateCapabilities()
            }
    }

    private func wire() {
        camera.onAnalysis = { [weak director, weak camera] analysis in
            guard let director, let camera else { return }
            // 手动曝光锁定：锁定时自动构图不得调整曝光（P0-④）。
            guard camera.lockPolicy.autoAdjustmentAllowed else { return }
            director.ingest(analysis, zoom: camera.currentZoom, maxZoom: camera.maxZoom)
            // A1：主体自动对焦驱动——分析主体中心连续对焦。
            let subject = analysis.face ?? analysis.person ?? analysis.salient
            if let subject, subject.width > 0.05, subject.height > 0.05 {
                camera.driveAutoFocus(normalizedPoint: CGPoint(x: subject.midX, y: subject.midY))
            }
            // 视频大师决策驱动（P2-视频大师接线）：每帧分析驱动曝光缓动/切镜/节奏建议。
            camera.driveVideoDirective(cropRect: director.cropPlan?.rect,
                                       zoom: camera.currentZoom,
                                       exposureEV: Float(camera.hud.ev) ?? 0,
                                       motionIntensity: 0,
                                       now: Date.timeIntervalSinceReferenceDate)
        }
        director.onZoomRequest = { [weak camera] zoom in
            camera?.setZoom(zoom, animated: true)
        }
        director.onExposureRequest = { [weak camera] bias in
            camera?.setExposureBias(bias)
        }
        tilt.onUpdate = { [weak director, weak camera] degrees in
            director?.updateMotionTilt(degrees)
            camera?.currentRollDegrees = degrees
        }
        tilt.onStabilityUpdate = { [weak director] stability in
            director?.updateMotionStability(stability)
        }
        director.onMomentCapture = { [weak director, weak camera] in
            guard let director, let camera else { return }
            ShotStats.shared.recordMoment()
            let plan = director.autoFraming && director.isAnalysisFresh ? director.cropPlan : nil
            camera.capture(plan: plan,
                           aspect: director.aspect,
                           look: director.effectiveMode.look,
                           analysis: director.analysis,
                           mode: director.effectiveMode,
                           visible: director.currentVisible(),
                           useBracket: director.shouldUseBracket)
        }
    }

    /// 按场景裁剪分析能力（对标美摄检测能力位掩码）：
    /// auto 需要全能力检测场景；手动模式按场景所需裁剪 Vision 请求。
    private func updateCapabilities() {
        camera.capabilities = director.mode == .auto
            ? .all
            : director.effectiveMode.requiredCapabilities
    }
}
