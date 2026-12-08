import AVFoundation
import Combine
import Photos
import UIKit

struct CameraHUD: Equatable {
    var shutter = "—"
    var iso = "—"
    var aperture = "—"
    var ev = "0.0"
}

struct CapturedPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
    let caption: String
    /// 未裁切原片（已归一化），用于拍后生成多种构图变体。
    let original: UIImage
    let context: RenderContext
}

/// 拍后重新构图所需的全部上下文。
struct RenderContext {
    var analysis: FrameAnalysis
    var mode: SceneMode
    var aspect: AspectRatio
    var look: LookPreset
    var analysisAspect: CGFloat
    var visible: CGRect
}

enum CameraFailure: LocalizedError {
    case noDevice
    case configuration(String)
    case capture(String)

    var errorDescription: String? {
        switch self {
        case .noDevice: "没有找到可用相机（模拟器不支持拍照）"
        case .configuration(let message): message
        case .capture(let message): message
        }
    }
}

final class CameraSession: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published private(set) var permission: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var hasCamera = false
    @Published private(set) var isRunning = false
    @Published private(set) var lifecycleState: CameraLifecycle.State = .idle
    @Published private(set) var position: AVCaptureDevice.Position = .back
    @Published private(set) var flashMode: AVCaptureDevice.FlashMode = .auto

    // 诊断信息（真机自检页用）
    @Published private(set) var deviceType = "—"
    @Published private(set) var switchOverZooms: [CGFloat] = []
    @Published private(set) var photoMaxDimension = "—"
    @Published private(set) var hasFlash = false
    @Published private(set) var hasTorch = false
    @Published private(set) var isExposureLocked = false
    /// 机型档位策略（P0-②接线）：由机型字符串分类，诊断页展示、变焦档兜底。
    @Published private(set) var deviceProfile: DeviceProfile
    /// 手动曝光锁策略（P0-④接线）：锁一旦激活自动调整一律拒绝。
    var lockPolicy = ExposureLockPolicy()
    /// 最近一次拍摄的处理耗时（快门到保存完成）。
    @Published private(set) var lastProcessingTime: TimeInterval?
    @Published private(set) var currentZoom: CGFloat = 1
    /// v67：当前陀螺仪 roll（RootView 写入）——指标快照接线，不再占位。
    var currentRollDegrees: CGFloat?
    @Published private(set) var minZoom: CGFloat = 1
    @Published private(set) var maxZoom: CGFloat = 5
    @Published private(set) var analysisSize = CGSize(width: 1080, height: 1920)
    @Published private(set) var hud = CameraHUD()
    @Published private(set) var isCapturing = false {
        didSet {
            // v74：拍摄看门狗——开始计时，结束取消（防回调永不到来卡死）。
            if isCapturing {
                DispatchQueue.main.async { [weak self] in self?.armCaptureWatchdog() }
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.captureWatchdog?.invalidate()
                    self?.captureWatchdog = nil
                }
            }
        }
    }
    private var captureWatchdog: Timer?
    @Published private(set) var captureCount = 0
    @Published var lastCapture: CapturedPhoto?
    @Published var lastError: String?

    var onAnalysis: ((FrameAnalysis) -> Void)?

    private let sessionQueue = DispatchQueue(label: "cloud.shotkit.session")
    private let videoQueue = DispatchQueue(label: "cloud.shotkit.video", qos: .userInitiated)
    private let analyzer = CompositionAnalyzer()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    /// 视频大师模式：录制输出（P2-视频大师接线）。
    private let movieOutput = AVCaptureMovieFileOutput()
    private var videoDirector = VideoDirector()
    private var lastCropRect: CGRect?
    private var lastZoom: CGFloat = 1
    private var lastDriveTime: TimeInterval = 0

    @Published private(set) var isRecording = false
    /// 每帧视频大师决策结果（UI 建议条展示）。
    @Published private(set) var videoDirective: VideoDirective?

    private var device: AVCaptureDevice?
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var zoomObservation: NSKeyValueObservation?
    private var hudTimer: Timer?
    private var configured = false
    private var pendingRequest: CaptureRequest?
    private var bracketPhotos: [AVCapturePhoto] = []
    private var bracketTotal = 0

    /// 会话未就绪时缓存的期望状态，就绪/中断恢复后 drain 回放（对标美摄 desired/applied）。
    private var pendingControls = LatestValueControls()

    /// 渲染熔断器：连续失败降级存原图，成功复位（主线程访问）。
    private var renderHealth = RenderHealth()

    private struct CaptureRequest {
        var plan: CropPlan?
        var aspect: AspectRatio
        var look: LookPreset
        var analysisAspect: CGFloat
        var analysis: FrameAnalysis?
        var mode: SceneMode
        var visible: CGRect
        /// 熔断降级：跳过裁切/调色，直接存原图。
        var skipRendering: Bool = false
        /// 前置自拍镜像。
        var mirrored: Bool = false
        /// 是否三连拍 HDR。
        var useBracket: Bool = false

        var caption: String {
            if skipRendering { return "原图" }
            if plan != nil {
                return "\(aspect.title) · 已按大师构图裁切"
            }
            return "原始画面"
        }
    }

    override init() {
        deviceProfile = DeviceProfile.profile(for: Self.modelIdentifier())
        super.init()
        permission = AVCaptureDevice.authorizationStatus(for: .video)

        // 中断恢复：来电/切后台等导致 session 停，结束后回到运行态并回放期望状态。
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionWasInterrupted),
            name: .AVCaptureSessionWasInterrupted,
            object: session)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionInterruptionEnded),
            name: .AVCaptureSessionInterruptionEnded,
            object: session)
    }

    @objc private func sessionWasInterrupted() {
        guard lifecycleState == .running else { return }
        lifecycleState = .interrupted
        DispatchQueue.main.async { self.isRunning = false }
    }

    @objc private func sessionInterruptionEnded() {
        guard lifecycleState == .interrupted else { return }
        lifecycleState = .configuring
        configureAndRun()
    }

    deinit {
        zoomObservation?.invalidate()
        hudTimer?.invalidate()
        if session.isRunning {
            session.stopRunning()
        }
    }

    /// 分析能力位掩码（按场景裁剪 Vision 请求）。
    var capabilities: AnalysisCapabilities = .all {
        didSet {
            guard capabilities != oldValue else { return }
            analyzer.capabilities = capabilities
        }
    }

    // MARK: - Lifecycle

    /// 状态迁移（幂等，非法迁移静默忽略）。
    private func transition(_ event: CameraLifecycle.Event) {
        guard let next = CameraLifecycle.next(lifecycleState, event: event) else { return }
        lifecycleState = next
    }

    func start() {
        guard lifecycleState == .idle || lifecycleState == .stopped else { return }
        transition(.requestStart)
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permission = .authorized
            transition(.permissionGranted)
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.permission = AVCaptureDevice.authorizationStatus(for: .video)
                    if granted {
                        self.transition(.permissionGranted)
                        self.configureAndRun()
                    } else {
                        self.transition(.permissionDenied)
                    }
                }
            }
        default:
            permission = AVCaptureDevice.authorizationStatus(for: .video)
            transition(.permissionDenied)
        }
    }

    func stop() {
        transition(.requestStop)
        hudTimer?.invalidate()
        hudTimer = nil
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    private func configureAndRun() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                do {
                    try self.configure()
                } catch {
                    DispatchQueue.main.async {
                        self.transition(.configureFailed)
                        self.lastError = error.localizedDescription
                    }
                    return
                }
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            DispatchQueue.main.async {
                self.transition(.configureFinished)
                self.isRunning = self.session.isRunning
                self.startHUD()
                self.applyPendingControls()
            }
        }
    }

    private func configure() throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1920x1080

        guard let device = Self.preferredDevice() else { throw CameraFailure.noDevice }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            throw CameraFailure.configuration("无法添加相机输入")
        }
        session.addInput(input)
        self.device = device

        guard session.canAddOutput(photoOutput) else {
            throw CameraFailure.configuration("无法添加拍照输出")
        }
        session.addOutput(photoOutput)
        photoOutput.maxPhotoQualityPrioritization = .quality
        if let largest = device.activeFormat.supportedMaxPhotoDimensions.max(by: {
            Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
        }) {
            photoOutput.maxPhotoDimensions = largest
        }

        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        guard session.canAddOutput(videoOutput) else {
            throw CameraFailure.configuration("无法添加预览分析输出")
        }
        session.addOutput(videoOutput)
        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)

        let observation = device.observe(\.videoZoomFactor, options: [.new]) { [weak self] _, change in
            guard let value = change.newValue else { return }
            DispatchQueue.main.async { self?.currentZoom = value }
        }
        zoomObservation = observation

        let minFactor = device.minAvailableVideoZoomFactor
        let maxFactor = min(device.maxAvailableVideoZoomFactor, 10)
        let exposureOffset = device.exposureTargetOffset
        let aperture = device.lensAperture

        try device.lockForConfiguration()
        if device.isExposurePointOfInterestSupported {
            device.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5)
            device.exposureMode = .continuousAutoExposure
        }
        device.unlockForConfiguration()

        configured = true

        DispatchQueue.main.async {
            self.hasCamera = true
            self.minZoom = minFactor
            self.maxZoom = maxFactor
            self.deviceType = device.deviceType.rawValue
            self.switchOverZooms = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
            // 单摄/模拟器无切换点：用机型档策略表兜底。
            if self.switchOverZooms.isEmpty {
                self.switchOverZooms = self.deviceProfile.zoomStops
            }
            self.photoMaxDimension = Self.maxPhotoDimension(device, output: self.photoOutput)
            self.hasFlash = device.hasFlash
            self.hasTorch = device.hasTorch
            self.hud = CameraHUD(shutter: "—", iso: "—",
                                 aperture: String(format: "f/%.1f", aperture),
                                 ev: String(format: "%+.1f", exposureOffset))
        }
    }

    /// 渲染熔断状态（自检页用）。
    var isRenderBroken: Bool { renderHealth.isOpen }

    /// 切换前后摄像头。切换后变焦范围/诊断信息随新设备更新，pending 控件重放。
    func switchCamera() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let newPosition: AVCaptureDevice.Position = self.position == .back ? .front : .back
            guard let newDevice = Self.preferredDevice(position: newPosition) else { return }

            do {
                let newInput = try AVCaptureDeviceInput(device: newDevice)
                self.session.beginConfiguration()
                for existing in self.session.inputs {
                    self.session.removeInput(existing)
                }
                guard self.session.canAddInput(newInput) else {
                    self.session.commitConfiguration()
                    return
                }
                self.session.addInput(newInput)
                self.session.commitConfiguration()

                self.device = newDevice
                self.zoomObservation?.invalidate()
                let observation = newDevice.observe(\.videoZoomFactor, options: [.new]) { [weak self] _, change in
                    guard let value = change.newValue else { return }
                    DispatchQueue.main.async { self?.currentZoom = value }
                }
                self.zoomObservation = observation

                let minFactor = newDevice.minAvailableVideoZoomFactor
                let maxFactor = min(newDevice.maxAvailableVideoZoomFactor, 10)
                let aperture = newDevice.lensAperture

                try newDevice.lockForConfiguration()
                if newDevice.isExposurePointOfInterestSupported {
                    newDevice.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5)
                    newDevice.exposureMode = .continuousAutoExposure
                }
                newDevice.unlockForConfiguration()

                DispatchQueue.main.async {
                    self.position = newPosition
                    self.minZoom = minFactor
                    self.maxZoom = maxFactor
                    self.currentZoom = 1
                    self.deviceType = newDevice.deviceType.rawValue
                    self.switchOverZooms = newDevice.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
                    if self.switchOverZooms.isEmpty {
                        self.switchOverZooms = self.deviceProfile.zoomStops
                    }
                    self.photoMaxDimension = Self.maxPhotoDimension(newDevice, output: self.photoOutput)
                    self.hasFlash = newDevice.hasFlash
                    self.hasTorch = newDevice.hasTorch
                    self.hud = CameraHUD(shutter: "—", iso: "—",
                                         aperture: String(format: "f/%.1f", aperture),
                                         ev: String(format: "%+.1f", newDevice.exposureTargetOffset))
                    self.applyPendingControls()
                }
            } catch { }
        }
    }

    /// 闪光灯三态循环（auto → on → off）。
    func cycleFlashMode() {
        flashMode = CameraPolicy.flashNext(flashMode, hasFlash: hasFlash, hasTorch: hasTorch)
    }

    private static func maxPhotoDimension(_ device: AVCaptureDevice, output: AVCapturePhotoOutput) -> String {
        let largest = device.activeFormat.supportedMaxPhotoDimensions.max(by: {
            Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
        })
        guard let largest else { return "—" }
        return "\(Int(largest.width))×\(Int(largest.height))"
    }

    private static func preferredDevice(position: AVCaptureDevice.Position = .back) -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera,
            .builtInDualWideCamera,
            .builtInDualCamera,
            .builtInWideAngleCamera
        ]
        for type in types {
            if let device = AVCaptureDevice.default(type, for: .video, position: position) {
                return device
            }
        }
        return nil
    }

    // MARK: - Preview / controls

    func attach(previewLayer: AVCaptureVideoPreviewLayer) {
        self.previewLayer = previewLayer
    }

    /// v76：视频分析/拍照连接跟随界面方向（横屏支持）。
    func updateConnectionOrientation(_ angle: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if let videoConn = self.videoOutput.connection(with: .video),
               videoConn.isVideoRotationAngleSupported(angle) {
                videoConn.videoRotationAngle = angle
            }
            if let photoConn = self.photoOutput.connection(with: .video),
               photoConn.isVideoRotationAngleSupported(angle) {
                photoConn.videoRotationAngle = angle
            }
        }
    }

    func setZoom(_ factor: CGFloat, animated: Bool) {
        // 会话未就绪时缓存，就绪后回放（desired/applied 分离）。
        pendingControls.setZoom(factor)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            let target = factor.clamped(to: device.minAvailableVideoZoomFactor...device.maxAvailableVideoZoomFactor)
            self.pendingControls.clearZoom()
            do {
                try device.lockForConfiguration()
                if animated {
                    device.ramp(toVideoZoomFactor: target, withRate: 8)
                } else {
                    device.videoZoomFactor = target
                }
                device.unlockForConfiguration()
            } catch {
                // 相机被其他 App 占用时可能失败，静默忽略。
            }
        }
    }

    func setExposureBias(_ bias: Float) {
        pendingControls.setExposureBias(bias)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(bias, completionHandler: nil)
                device.unlockForConfiguration()
            } catch { }
        }
    }

    /// 会话就绪/中断恢复后，把缓存的最新期望值一次性回放。
    private func applyPendingControls() {
        let snapshot = pendingControls.drain()
        guard let device else { return }
        do {
            try device.lockForConfiguration()
            if let zoom = snapshot.zoom {
                let target = zoom.clamped(to: device.minAvailableVideoZoomFactor...device.maxAvailableVideoZoomFactor)
                device.videoZoomFactor = target
            }
            if let bias = snapshot.exposureBias {
                device.setExposureTargetBias(bias, completionHandler: nil)
            }
            device.unlockForConfiguration()
        } catch { }
    }

    func focus(at viewPoint: CGPoint, in geometry: PreviewGeometry) {
        lastManualFocusAt = Date()
        guard let layer = previewLayer else { return }
        let devicePoint = layer.captureDevicePointConverted(fromLayerPoint: viewPoint)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    /// 用户手动对焦时间戳（点按对焦后 3 秒内不自动驱动）；自动对焦节流。
    private var lastManualFocusAt: Date = .distantPast
    private var lastAutoFocusAt: Date = .distantPast

    /// A1：主体自动对焦驱动——分析主体中心 → 设备对焦兴趣点（连续对焦）。
    /// 锁定时或用户刚手动对焦后不驱动，尊重用户意图。
    func driveAutoFocus(normalizedPoint: CGPoint) {
        guard lockPolicy.autoAdjustmentAllowed else { return }
        let now = Date()
        guard now.timeIntervalSince(lastManualFocusAt) > 3,
              now.timeIntervalSince(lastAutoFocusAt) > 1 else { return }
        lastAutoFocusAt = now
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    // 分析归一化（CG 语义 y 向上）→ 设备坐标（y 向下，左上原点）
                    device.focusPointOfInterest = CGPoint(x: min(max(normalizedPoint.x, 0), 1),
                                                          y: min(max(1 - normalizedPoint.y, 0), 1))
                    device.focusMode = .continuousAutoFocus
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    /// AE/AF 锁定：先对焦/测光到指定点，短暂延迟后锁定（对齐系统相机行为）。
    func lockFocusAndExposure(at viewPoint: CGPoint, in geometry: PreviewGeometry) {
        focus(at: viewPoint, in: geometry)
        sessionQueue.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.locked) {
                    device.focusMode = .locked
                }
                if device.isExposureModeSupported(.locked) {
                    device.exposureMode = .locked
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.isExposureLocked = true
                    self.lockPolicy.lockExposure()
                }
            } catch { }
        }
    }

    /// 解锁：恢复连续对焦/测光。
    func unlockFocusAndExposure() {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5)
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.isExposureLocked = false
                    self.lockPolicy.unlockExposure()
                }
            } catch { }
        }
    }

    /// v56：48MP 输出——从支持尺寸里选最大高分辨率档（≥6000px，15/16 Pro 主摄 8064×6048）。
    static func highestResolution(among dimensions: [CMVideoDimensions]) -> CMVideoDimensions? {
        dimensions
            .filter { $0.width >= 6000 }
            .max { $0.width < $1.width }
    }

    /// v56：高分辨率拍摄设置（设备不支持时回退默认 12MP）。
    private func makeHighResSettings() -> AVCapturePhotoSettings {
        let settings = AVCapturePhotoSettings()
        settings.photoQualityPrioritization = .quality
        // 支持尺寸来自设备当前格式（iOS 16+），非 photoOutput。
        let supported = device?.activeFormat.supportedMaxPhotoDimensions ?? []
        if let hiRes = Self.highestResolution(among: supported) {
            settings.maxPhotoDimensions = hiRes
        }
        return settings
    }

    /// 机型标识符：模拟器读环境变量，真机读 uname。
    static func modelIdentifier() -> String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           !simulated.isEmpty {
            return simulated
        }
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier
    }

    // MARK: - 视频大师模式（P2 接线）

    /// 每帧驱动视频大师决策：构图变化/变焦速率 → 曝光缓动/切镜时机/节奏建议。
    /// 模拟器可跑（无相机，directive 仅不随帧更新）；真机录帧时同步生效。
    func driveVideoDirective(cropRect: CGRect?, zoom: CGFloat, exposureEV: Float,
                             motionIntensity: CGFloat, now: TimeInterval) {
        var compositionChange: CGFloat = 0
        if let rect = cropRect {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            if let last = lastCropRect {
                let lastCenter = CGPoint(x: last.midX, y: last.midY)
                compositionChange = hypot(center.x - lastCenter.x, center.y - lastCenter.y)
            }
            lastCropRect = rect
        }
        let dt = max(now - lastDriveTime, 0.001)
        let zoomRate = (zoom - lastZoom) / CGFloat(dt)
        lastZoom = zoom
        lastDriveTime = now

        videoDirective = videoDirector.direct(exposure: exposureEV,
                                              compositionChange: compositionChange,
                                              zoomRate: zoomRate,
                                              motionIntensity: motionIntensity,
                                              now: now,
                                              currentRamp: videoDirective?.ramp)
    }

    /// 开始录制（真机生效；模拟器无相机，仅状态与 UI 逻辑可验证）。
    func startRecording() {
        guard !isRecording else { return }
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            let url = Self.temporaryMovieURL()
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
            DispatchQueue.main.async { self.isRecording = true }
        }
    }

    /// 停止录制。
    func stopRecording() {
        guard isRecording else { return }
        sessionQueue.async { [weak self] in
            self?.movieOutput.stopRecording()
            DispatchQueue.main.async { self?.isRecording = false }
        }
    }

    private static func temporaryMovieURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("shotkit-\(Int(Date.timeIntervalSinceReferenceDate)).mov")
    }

    private func startHUD() {
        hudTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, let device = self.device else { return }
            self.hud = CameraHUD(
                shutter: Self.shutterString(device.exposureDuration),
                iso: "\(Int(device.iso.rounded()))",
                aperture: String(format: "f/%.1f", device.lensAperture),
                ev: String(format: "%+.1f", device.exposureTargetOffset)
            )
        }
        RunLoop.main.add(timer, forMode: .common)
        hudTimer = timer
    }

    private static func shutterString(_ duration: CMTime) -> String {
        let seconds = CMTimeGetSeconds(duration)
        guard seconds > 0, seconds.isFinite else { return "—" }
        if seconds >= 1 { return String(format: "%.1fs", seconds) }
        return "1/\(Int((1 / seconds).rounded()))"
    }

    // MARK: - Capture

    /// 连拍队列：拍摄中按快门时保留最新一张请求，当前张保存完成后立即执行。
    private var queuedCapture: CaptureRequest?
    private var captureStartedAt: CFAbsoluteTime?

    func capture(plan: CropPlan?,
                 aspect: AspectRatio,
                 look: LookPreset,
                 analysis: FrameAnalysis?,
                 mode: SceneMode,
                 visible: CGRect,
                 useBracket: Bool = false) {
        let request = CaptureRequest(plan: plan,
                                     aspect: aspect,
                                     look: look,
                                     analysisAspect: max(analysisSize.width, 1) / max(analysisSize.height, 1),
                                     analysis: analysis,
                                     mode: mode,
                                     visible: visible,
                                     skipRendering: renderHealth.isOpen,
                                     mirrored: CameraPolicy.isMirrored(for: position),
                                     useBracket: useBracket)

        guard !isCapturing else {
            queuedCapture = request // 只保留最新一次，连拍不堆积
            return
        }
        isCapturing = true
        captureStartedAt = CFAbsoluteTimeGetCurrent()
        beginCapture(request)
    }

    /// v74：拍摄看门狗——8 秒回调未到（如 48MP 包围曝光不支持）强制复位，防永久加载。
    private func armCaptureWatchdog() {
        captureWatchdog?.invalidate()
        captureWatchdog = Timer.scheduledTimer(withTimeInterval: 8.0, repeats: false) { [weak self] _ in
            guard let self, self.isCapturing else { return }
            self.isCapturing = false
            self.lastError = "拍摄超时，请重试"
            // v78：bracket 状态统一在 sessionQueue 复位，防与 photo 回调数据竞争。
            self.sessionQueue.async {
                self.bracketTotal = 0
                self.bracketPhotos = []
                self.pendingRequest = nil
            }
        }
    }

    private func beginCapture(_ request: CaptureRequest) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.photoOutput.connection(with: .video) != nil else {
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.lastError = "相机还没准备好，稍等一下"
                }
                return
            }
            self.pendingRequest = request

            if request.useBracket,
               self.photoOutput.maxBracketedCapturePhotoCount >= 3,
               let settings = self.makeBracketSettings() {
                self.bracketPhotos = []
                self.bracketTotal = 3
                self.photoOutput.capturePhoto(with: settings, delegate: self)
            } else {
                let settings = makeHighResSettings()
                settings.flashMode = self.hasFlash || self.hasTorch ? self.flashMode : .off
                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    private func makeBracketSettings() -> AVCapturePhotoBracketSettings? {
        guard photoOutput.maxBracketedCapturePhotoCount >= 3 else { return nil }
        let settings = AVCapturePhotoBracketSettings(
            rawPixelFormatType: 0,
            processedFormat: [AVVideoCodecKey: AVVideoCodecType.hevc],
            bracketedSettings: [
                AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: -1.0),
                AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: 0.0),
                AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: 1.0)
            ])
        settings.photoQualityPrioritization = .quality
        settings.isLensStabilizationEnabled = true
        // v74：包围曝光显式用 12MP 级尺寸——48MP 不支持包围曝光，
        // 继承输出 48MP 上限会导致回调永不到来（真机卡快门）。
        if let bracketDim = device?.activeFormat.supportedMaxPhotoDimensions
            .filter({ $0.width <= 4032 })
            .max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
            settings.maxPhotoDimensions = bracketDim
        }
        return settings
    }

    private func finishCapture(_ image: UIImage, fusion: PhotoProcessor.FusionInputs?,
                               request: CaptureRequest?, originalData: Data? = nil) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let normalized = PhotoProcessor.normalized(image)
            let context = RenderContext(
                analysis: request?.analysis ?? FrameAnalysis(),
                mode: request?.mode ?? .auto,
                aspect: request?.aspect ?? .fourFive,
                look: request?.look ?? .natural,
                analysisAspect: request?.analysisAspect ?? 0.5625,
                visible: request?.visible ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            )

            // 熔断降级：跳过渲染直接存原图。
            if request?.skipRendering == true {
                self.save(normalized, original: normalized, caption: "原图", context: context,
                          hdr: request?.useBracket ?? false)
                return
            }

            let rendered = PhotoProcessor.render(
                image: normalized,
                crop: request?.plan?.rect,
                analysisAspect: request?.analysisAspect ?? 0.5625,
                aspect: request?.aspect ?? .fourFive,
                look: request?.look ?? .natural,
                fusion: fusion,
                mirrored: request?.mirrored == true,
                mode: request?.mode ?? .auto,
                analysis: request?.analysis
            )

            // v67：成片 halo 过冲实测 + QC + 指标快照（roll/halo 接线，不再占位）。
            let halo = PhotoProcessor.measureHalo(of: rendered ?? normalized)
            let qc = OutputQC.assess(.init(haloOvershoot: halo,
                                           highlightClipping: request?.analysis?.highlightClipping ?? 0,
                                           shadowClipping: request?.analysis?.shadowClipping ?? 0))
            if case .warn(let reason) = qc {
                DispatchQueue.main.async { self.lastError = "成片提示：\(reason)" }
            }
            if let analysis = request?.analysis {
                let subject = analysis.person ?? analysis.bodyPose?.extent ?? analysis.salient
                let subjectFill: Double
                if let s = subject, let planHeight = request?.plan?.rect.height, planHeight > 0 {
                    subjectFill = Double(s.height / planHeight)
                } else {
                    subjectFill = 0
                }
                ShotStats.shared.recordMetrics(CaptureMetrics(
                    version: "v70",
                    reflectionSuspicion: Double(ReflectionHeuristic.suspicion(
                        highlightClipping: analysis.highlightClipping,
                        brightness: analysis.brightness)),
                    whiteBalanceTarget: Double((request?.mode ?? .auto).whiteBalance.temperature),
                    highlightClipping: Double(analysis.highlightClipping),
                    shadowClipping: Double(analysis.shadowClipping),
                    subjectFillRatio: subjectFill,
                    occlusionRatio: Double(OcclusionEstimator.estimate(
                        shadowClipping: analysis.shadowClipping,
                        brightness: analysis.brightness)),
                    rollDegrees: self.currentRollDegrees.map(Double.init),
                    haloOvershoot: Double(halo),
                    capturedAt: Date()
                ))
            }
            if let rendered {
                DispatchQueue.main.async { self.renderHealth.recordSuccess() }
                self.save(rendered,
                          original: normalized,
                          caption: request?.caption ?? "成片",
                          context: context,
                          hdr: request?.useBracket ?? false)
            } else {
                // 渲染失败：计数熔断 + 回退保存原图（对标美摄渲染失败回退原始输入）。
                DispatchQueue.main.async { self.renderHealth.recordFailure() }
                self.save(normalized, original: normalized, caption: "原图", context: context)
            }
        }
    }

    private func save(_ image: UIImage, original: UIImage, caption: String, context: RenderContext,
                      hdr: Bool = false, originalData: Data? = nil) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard let self else { return }
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.lastError = "没有相册写入权限，去设置里打开"
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                // P1-7：EXIF 保留——成片数据写回原图 metadata；无原始数据则原路径。
                if let originalData,
                   let data = PhotoProcessor.jpegDataWithOriginalMetadata(image, originalData: originalData) {
                    let creationRequest = PHAssetCreationRequest.forAsset()
                    creationRequest.addResource(with: .photo, data: data, options: nil)
                } else {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
            } completionHandler: { success, error in
                DispatchQueue.main.async {
                    self.isCapturing = false
                    if success {
                        self.lastCapture = CapturedPhoto(image: image,
                                                         caption: caption,
                                                         original: original,
                                                         context: context)
                        self.captureCount += 1
                        // 拍摄统计：为真机验收与调优提供数据。
                        ShotStats.shared.recordShot(mode: context.mode, hdr: hdr)
                    } else {
                        self.lastError = error?.localizedDescription ?? "保存失败"
                    }
                    // 连拍队列：当前张结束立即执行排队的下一张
                    if let queued = self.queuedCapture {
                        self.queuedCapture = nil
                        self.isCapturing = true
                        self.captureStartedAt = CFAbsoluteTimeGetCurrent()
                        self.beginCapture(queued)
                    } else if let started = self.captureStartedAt {
                        self.lastProcessingTime = CFAbsoluteTimeGetCurrent() - started
                        self.captureStartedAt = nil
                    }
                }
            }
        }
    }
}

// MARK: - Video frames

extension CameraSession: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // 节流交给 Analyzer 的热状态策略，这里只做缓冲与提数。
        // 方向跟随真实设备旋转（v42 修复）：恒竖假设在横拍时导致裁切拉伸。
        let orientation = CameraPolicy.orientation(for: position,
                                                   rotationAngle: connection.videoRotationAngle)
        let upright = CameraPolicy.uprightSize(bufferWidth: CVPixelBufferGetWidth(buffer),
                                               bufferHeight: CVPixelBufferGetHeight(buffer),
                                               orientation: orientation)

        analyzer.submit(buffer, orientation: orientation) { [weak self] analysis in
            guard let self else { return }
            if self.analysisSize != upright {
                self.analysisSize = upright
            }
            self.onAnalysis?(analysis)
        }
    }
}

// MARK: - Photo capture

extension CameraSession: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        // v78：bracket 状态全部在 sessionQueue 串行访问，防与 beginCapture/看门狗数据竞争。
        sessionQueue.async { [weak self] in
            guard let self else { return }
            // 三连拍路径：按顺序收集 dark / mid / bright。
            if self.bracketTotal > 0 {
                if let error {
                    self.bracketPhotos = []
                    self.bracketTotal = 0
                    self.pendingRequest = nil
                    DispatchQueue.main.async {
                        self.isCapturing = false
                        self.lastError = "连拍失败：\(error.localizedDescription)"
                    }
                    return
                }
                self.bracketPhotos.append(photo)
                if self.bracketPhotos.count >= self.bracketTotal {
                    let photos = self.bracketPhotos
                    let request = self.pendingRequest
                    self.bracketPhotos = []
                    self.bracketTotal = 0
                    self.pendingRequest = nil
                    self.finishBracket(photos, request: request)
                }
                return
            }

            let request = self.pendingRequest
            self.pendingRequest = nil

            if let error {
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.lastError = "拍摄失败：\(error.localizedDescription)"
                }
                return
            }
            guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else {
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.lastError = "找不到照片数据"
                }
                return
            }
            self.finishCapture(image, fusion: nil, request: request, originalData: data)
        }
    }

    private func finishBracket(_ photos: [AVCapturePhoto], request: CaptureRequest?) {
        let images = photos.compactMap { photo -> UIImage? in
            guard let data = photo.fileDataRepresentation() else { return nil }
            return UIImage(data: data)
        }
        // photos[0] = -1EV, photos[1] = 0EV（基准）, photos[2] = +1EV
        guard images.count == 3 else {
            DispatchQueue.main.async {
                self.isCapturing = false
                self.lastError = "多帧拍摄失败"
            }
            return
        }
        finishCapture(images[1],
                      fusion: PhotoProcessor.FusionInputs(dark: images[0], bright: images[2]),
                      request: request,
                      originalData: photos[1].fileDataRepresentation())
    }
}

// MARK: - 视频录制回调

extension CameraSession: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput,
                    didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection],
                    error: Error?) {
        DispatchQueue.main.async {
            self.isRecording = false
            // 真机接入点：保存到相册（PHPhotoLibrary）或交给成片管线。
            if let error {
                self.lastError = "录制失败：\(error.localizedDescription)"
            }
        }
    }
}
