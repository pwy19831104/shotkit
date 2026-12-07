import Combine
import Foundation

/// 「片场导演」：每帧决定景别、裁切框、变焦与构图提示。
final class MasterDirector: ObservableObject {
    @Published var mode: SceneMode = .auto {
        didSet {
            guard mode != oldValue else { return }
            aspect = mode.aspect
            lastZoomRequest = .distantPast
        }
    }

    @Published var aspect: AspectRatio = .fourFive
    @Published var autoFraming = true

    @Published private(set) var effectiveMode: SceneMode = .auto
    @Published private(set) var analysis: FrameAnalysis?
    @Published private(set) var cropPlan: CropPlan?
    @Published private(set) var shotSize: ShotSize = .mediumShot
    @Published private(set) var score: Int = 0
    @Published private(set) var hints: [String] = []
    @Published private(set) var viewportAspect: CGFloat = 9.0 / 19.5
    @Published private(set) var zoomTarget: CGFloat?

    /// 请求相机平滑变焦。
    var onZoomRequest: ((CGFloat) -> Void)?

    private var lastZoomRequest = Date.distantPast
    private var lastIngest = Date.distantPast
    private var manualZoomUntil = Date.distantPast

    /// 用户手动变焦后 6 秒内不抢镜头，尊重用户。
    func noteManualZoom() {
        manualZoomUntil = Date().addingTimeInterval(6)
    }

    func updateViewport(aspect: CGFloat) {
        guard aspect > 0, abs(aspect - viewportAspect) > 0.005 else { return }
        viewportAspect = aspect
    }

    func ingest(_ analysis: FrameAnalysis, zoom: CGFloat, maxZoom: CGFloat) {
        let now = Date()
        guard now.timeIntervalSince(lastIngest) > 0.10 else { return }
        lastIngest = now

        self.analysis = analysis
        let scene = mode == .auto ? Self.detect(analysis) : mode
        effectiveMode = scene

        let imageAspect = analysis.imageAspect
        let visible = PreviewGeometry.visibleRect(videoAspect: imageAspect, viewAspect: viewportAspect)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: scene,
                                    aspect: aspect,
                                    visible: visible,
                                    analysisAspect: imageAspect)

        let evaluation = CompositionRules.evaluate(analysis: analysis,
                                                   plan: plan,
                                                   mode: scene,
                                                   visible: visible)

        cropPlan = plan
        shotSize = plan.shotSize
        score = evaluation.score
        hints = evaluation.hints

        guard autoFraming, now > manualZoomUntil else {
            zoomTarget = nil
            return
        }

        let visibleArea = max(visible.width * visible.height, 0.001)
        let areaRatio = plan.areaFraction / visibleArea
        var needed: CGFloat?

        // 裁得太狠会掉画质：能光学/数码变焦解决就不靠裁切。
        if areaRatio < 0.55 {
            let factor = sqrt(0.62 / max(areaRatio, 0.02))
            let candidate = (zoom * factor).clamped(to: 1...max(scene.maxAutoZoom, 1))
            if candidate > zoom * 1.25, candidate <= maxZoom {
                needed = candidate
            }
        }

        zoomTarget = needed

        guard let needed,
              now.timeIntervalSince(lastZoomRequest) > 1.4,
              plan.confidence > 0.35 else { return }

        lastZoomRequest = now
        onZoomRequest?(needed)
    }

    static func detect(_ analysis: FrameAnalysis) -> SceneMode {
        if let face = analysis.face, face.height > 0.06 { return .portrait }
        if analysis.horizonAngle != nil || analysis.salient != nil { return .landscape }
        return .street
    }


}
