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

    var body: some View {
        CameraScreen(camera: camera, director: director)
            .task {
                wire()
                // 单元测试宿主不启动相机，避免权限弹窗打断测试。
                let isTesting = NSClassFromString("XCTestCase") != nil
                    || ProcessInfo.processInfo.environment.keys.contains { $0.hasPrefix("XCTest") }
                if !isTesting {
                    camera.start()
                }
            }
            .onChange(of: director.effectiveMode) { _, mode in
                camera.setExposureBias(mode.exposureBias)
            }
            .onDisappear {
                camera.stop()
            }
    }

    private func wire() {
        camera.onAnalysis = { [weak director, weak camera] analysis in
            guard let director, let camera else { return }
            director.ingest(analysis, zoom: camera.currentZoom, maxZoom: camera.maxZoom)
        }
        director.onZoomRequest = { [weak camera] zoom in
            camera?.setZoom(zoom, animated: true)
        }
    }
}
