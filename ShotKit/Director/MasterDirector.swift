import Combine
import Foundation

/// 「片场导演」：每帧决定景别、裁切框、变焦、曝光与构图提示。
final class MasterDirector: ObservableObject {
    @Published var mode: SceneMode = .auto {
        didSet {
            guard mode != oldValue else { return }
            aspect = mode.aspect
            lastScoredPlan = nil
            stabilizer.reset()
            exposureMeter.reset()
            zoomAdvisor.reset()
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
    @Published private(set) var exposureBias: Float = 0
    /// C3：最近一次曝光决策的原因（「脸部提亮」「保住高光」等），拼入取景指导。
    @Published private(set) var exposureReason: String?
    /// v53：评分制构图的获胜理由（「视线向右 · 右侧留白」等）。
    @Published private(set) var compositionReasons: [String] = []
    /// v74：上一帧评分构图（候选滞回用，防横跳）。
    private var lastScoredPlan: ScoredComposition?
    /// P2-9：拍摄端实时警告（遮挡/过曝启发式，专家报告建议在按下快门前提示）。
    @Published private(set) var captureWarnings: [String] = []
    /// v55：主体框跟踪器（ID 稳定 + 速度外推 + 大跳变切换，比简单 EMA 更强）。
    private var faceTracker = BoxTracker(extrapolateFrames: 3, emaSmoothing: 0.3)
    private var bodyTracker = BoxTracker(extrapolateFrames: 3, emaSmoothing: 0.3)

    /// 构图偏好学习：用户选过什么构图，就慢慢往哪个方向调。
    let preference: PreferenceLearner

    init(preferenceStore: UserDefaults = .standard) {
        preference = PreferenceLearner(store: preferenceStore)
    }

    /// 决定性瞬间：人脸质量 × 锐度峰值。
    @Published private(set) var moment = MomentState()
    @Published var autoCaptureEnabled = false {
        didSet { momentDetector.autoCaptureEnabled = autoCaptureEnabled }
    }

    /// 平均分析耗时（EMA），用于设备分级门控。
    private(set) var averageProcessing: TimeInterval = 0.08

    /// 陀螺仪水平（视觉地平线缺失时的兜底）。
    @Published private(set) var motionTilt: CGFloat?
    /// v67：陀螺仪稳定度（0...1，手抖时降低）——接决定性瞬间手抖抑制。
    @Published private(set) var motionStability: CGFloat = 1

    func updateMotionStability(_ value: CGFloat) {
        motionStability = value
    }

    /// 自动捕捉触发（仅决定性瞬间峰值时）。
    var onMomentCapture: (() -> Void)?

    private var momentDetector = MomentDetector()

    func updateMotionTilt(_ degrees: CGFloat) {
        motionTilt = degrees
    }

    /// 大光比场景建议三连拍曝光融合（夜景/逆光），且设备能力达标。
    var shouldUseBracket: Bool {
        guard let analysis else { return false }
        guard DeviceTier.supportsBracket(averageProcessing: averageProcessing,
                                         thermal: ProcessInfo.processInfo.thermalState) else {
            return false
        }
        // v70：好光 → 48MP 单拍（分辨率优先）；暗光/大光比才三连拍（降噪优先）。
        if CaptureQualityStrategy.preferHighResSingleShot(brightness: analysis.brightness,
                                                          shadowClipping: analysis.shadowClipping,
                                                          highlightClipping: analysis.highlightClipping) {
            return false
        }
        return ExposureFusion.shouldBracket(analysis, mode: effectiveMode)
    }

    /// 分析帧是否还新鲜（快门时构图框与画面是否对得上）。
    var isAnalysisFresh: Bool {
        FrameFreshness.isFresh(capturedAt: analysis?.capturedAt)
    }

    /// 取景时的构图教学一行（「为什么这样构图」，与拍后点评同一套逻辑）。
    var liveCoachText: String {
        guard let analysis, let plan = cropPlan else { return "" }
        var coach = CompositionCoach.explain(analysis: analysis, plan: plan, mode: effectiveMode).first ?? ""
        // v53：评分制构图获胜理由优先展示。
        if let first = compositionReasons.first {
            coach = "\(first) · \(coach)"
        }
        // C3：曝光决策说明拼入（大师在说为什么这样调光）。
        if let reason = exposureReason {
            return "\(reason) · \(coach)"
        }
        return coach
    }

    /// 当前帧对应的预览可见区域。
    func currentVisible() -> CGRect {
        guard let analysis else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return PreviewGeometry.visibleRect(videoAspect: analysis.imageAspect, viewAspect: viewportAspect)
    }

    /// 记录用户对构图变体的选择，更新偏好。
    func record(_ variant: CropVariant) {
        switch variant {
        case .safety: preference.record(.safetyChosen)
        case .closeUp: preference.record(.closeUpChosen)
        case .room: preference.record(.roomChosen)
        }
    }

    /// 请求相机平滑变焦。
    var onZoomRequest: ((CGFloat) -> Void)?
    /// 请求相机调整曝光补偿。
    var onExposureRequest: ((Float) -> Void)?

    private var stabilizer = Stabilizer()
    private var exposureMeter = ExposureMeter()
    private var zoomAdvisor = ZoomAdvisor()
    private var occlusionTracker = FaceOcclusionTracker()

    private var lastIngest = Date.distantPast
    private var manualZoomUntil = Date.distantPast

    func updateViewport(aspect: CGFloat) {
        guard aspect > 0, abs(aspect - viewportAspect) > 0.005 else { return }
        viewportAspect = aspect
    }

    /// 用户手动变焦后 6 秒内不抢镜头，尊重用户。
    func noteManualZoom() {
        manualZoomUntil = Date().addingTimeInterval(6)
        zoomAdvisor.cancelPending()
    }

    func ingest(_ raw: FrameAnalysis, zoom: CGFloat, maxZoom: CGFloat) {
        let now = Date()
        guard now.timeIntervalSince(lastIngest) > 0.10 else { return }
        lastIngest = now

        // 0. 陀螺仪兜底：视觉地平线缺失时（暗光）用设备姿态。
        var input = raw
        if input.horizonAngle == nil {
            input.horizonAngle = HorizonFusion.pick(visual: nil, motion: motionTilt)
        }

        // 1. 先去抖，再谈构图。
        let analysis = stabilizer.stabilize(input)

        // 1.4 人脸遮挡降级：手/杯子遮脸时 face 框突变，构图降级用人体/显著性。
        let occluded = occlusionTracker.update(face: analysis.face, now: now)
        var effective = analysis
        if occluded {
            effective.face = nil
            effective.eyeCenter = nil
            effective.faceYaw = nil
            effective.faceQuality = nil
        }

        // 1.5 主体框跟踪稳定（v55）：BoxTracker 短帧丢失外推保持、大跳变直接切换。
        if let face = effective.face {
            let tracked = faceTracker.update(detections: [(box: face, confidence: 1)])
            if let stable = tracked.first { effective.face = stable.box }
        } else {
            _ = faceTracker.update(detections: [])
        }
        if let person = effective.person {
            let tracked = bodyTracker.update(detections: [(box: person, confidence: 1)])
            if let stable = tracked.first { effective.person = stable.box }
        } else {
            _ = bodyTracker.update(detections: [])
        }

        // 1.6 拍摄端实时警告（P0-4/P2-9）：遮挡/过曝启发式，快门前提示。
        var warnings: [String] = []
        if OcclusionEstimator.shouldAvoid(shadowClipping: effective.shadowClipping,
                                          brightness: effective.brightness) {
            warnings.append("边缘遮挡较多，建议靠近或调整机位")
        }
        if effective.highlightClipping > 0.06 {
            warnings.append("高光过曝，点按亮处降低曝光")
        }
        if ReflectionHeuristic.shouldWarn(highlightClipping: effective.highlightClipping,
                                          brightness: effective.brightness) {
            warnings.append("可能玻璃反光，建议贴近玻璃、改变角度或加偏振镜")
        }
        captureWarnings = warnings

        self.analysis = analysis
        averageProcessing = averageProcessing * 0.8 + analysis.processingTime * 0.2

        let scene = mode == .auto ? Self.detect(analysis) : mode
        effectiveMode = scene
        // v62：画幅决策（专家 P1-5）——场景特征 + 主体形状驱动自适应。
        let subjectRect = analysis.person ?? analysis.bodyPose?.extent ?? analysis.salient
        let subjectAspect = subjectRect.map { $0.height > 0 ? $0.width / $0.height : nil } ?? nil
        aspect = AspectAdvisor.advise(mode: scene,
                                      leadingLineStrength: analysis.leadingLine?.strength,
                                      symmetry: analysis.symmetry,
                                      subjectAspectRatio: subjectAspect)

        let imageAspect = analysis.imageAspect
        let visible = PreviewGeometry.visibleRect(videoAspect: imageAspect, viewAspect: viewportAspect)

        // 2. 景别 + 裁切，再平滑裁切框（保证成片比例不变形）。
        // v53：评分制构图——多因素能量函数选最优（取代单一规则链）。
        let scored = CropPlanner.scoredPlan(analysis: effective,
                                            mode: scene,
                                            aspect: aspect,
                                            visible: visible,
                                            analysisAspect: imageAspect,
                                            fillMultiplier: preference.fillAdjustment,
                                            previous: lastScoredPlan)
        lastScoredPlan = scored
        var plan = scored.plan
        plan.rect = stabilizer.smoothCrop(plan.rect,
                                          aspect: aspect.value,
                                          visible: visible,
                                          analysisAspect: imageAspect)
        cropPlan = plan
        if scored.reasons != compositionReasons { compositionReasons = scored.reasons }
        shotSize = plan.shotSize

        // 1.5 决定性瞬间：峰值检测 + 自动捕捉。
        moment = momentDetector.update(faceQuality: analysis.faceQuality,
                                       sharpness: analysis.sharpness,
                                       smile: analysis.smileScore,
                                       eyeOpen: analysis.eyeOpenScore,
                                       stability: motionStability,
                                       now: now.timeIntervalSince1970)
        if moment.captured {
            onMomentCapture?()
        }

        let evaluation = CompositionRules.evaluate(analysis: effective,
                                                   plan: plan,
                                                   mode: scene,
                                                   visible: visible)
        score = evaluation.score
        hints = evaluation.hints

        // 3. 主体加权测光（脸部优先 + 高光保护 + 限速）。
        let decision = exposureMeter.evaluate(analysis,
                                              mode: scene,
                                              now: now,
                                              currentBias: exposureBias)
        if decision.changed {
            exposureBias = decision.bias
            exposureReason = decision.reason
            onExposureRequest?(decision.bias)
        }

        guard autoFraming, now > manualZoomUntil else {
            zoomTarget = nil
            return
        }

        // 4. 变焦只为「别裁太狠」，收敛交给 ZoomAdvisor。
        let visibleArea = max(visible.width * visible.height, 0.001)
        let areaRatio = plan.areaFraction / visibleArea
        let desired = zoom * sqrt(0.62 / max(areaRatio, 0.02))
        zoomTarget = min(desired, scene.maxAutoZoom)

        if let step = zoomAdvisor.update(zoom: zoom,
                                         desired: desired,
                                         confidence: plan.confidence,
                                         maxAutoZoom: scene.maxAutoZoom,
                                         now: now) {
            onZoomRequest?(step)
        }
    }

    static func detect(_ analysis: FrameAnalysis) -> SceneMode {
        // 人脸/全身姿态优先——场景标签永远盖不过「画面里有人」。
        if let face = analysis.face, face.height > 0.06 { return .portrait }
        if analysis.bodyPose?.anklesVisible == true { return .portrait }
        if analysis.brightness < 0.22 { return .night }

        if let category = SceneClassifier.category(from: analysis.sceneLabels) {
            switch category {
            case .food: return .food
            case .pet: return .pet
            case .architecture, .landscape: return .landscape
            }
        }

        if analysis.horizonRow != nil || analysis.horizonAngle != nil || analysis.salient != nil {
            return .landscape
        }
        return .street
    }
}
