import SwiftUI
import UIKit

struct CameraScreen: View {
    @ObservedObject var camera: CameraSession
    @ObservedObject var director: MasterDirector
    /// C1：角度建议（RootView 由陀螺仪俯仰角 + 场景语义生成）。
    var angleAdvice: String? = nil

    @State private var focusReticle: CGPoint?
    @State private var showReticle = false
    @State private var lastTapPoint: CGPoint?
    @State private var flash = false
    @State private var pinchBaseZoom: CGFloat?
    @State private var recentPhoto: CapturedPhoto?
    @State private var showLibrary = false
    @State private var showCompositions = false
    @State private var isVideoMode = false
    @State private var showDiagnostics = false
    @AppStorage("shotkit.onboarding.done") private var onboardingDone = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.hasCamera {
                viewfinder
                chrome
            } else if camera.permission == .denied || camera.permission == .restricted {
                PermissionView()
            } else {
                CameraLoadingView(error: camera.lastError)
            }

            if flash {
                Color.white.opacity(0.75).ignoresSafeArea().allowsHitTesting(false)
            }
        }
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .onChange(of: camera.isCapturing) { _, capturing in
            guard capturing else { return }
            flash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
                withAnimation(.easeOut(duration: 0.24)) { flash = false }
            }
        }
        .onChange(of: camera.captureCount) { _, _ in
            recentPhoto = camera.lastCapture
        }
        .alert("提示", isPresented: errorBinding) {
            Button("好", role: .cancel) { camera.lastError = nil }
        } message: {
            Text(camera.lastError ?? "")
        }
        .fullScreenCover(item: $camera.lastCapture) { photo in
            ReviewScreen(photo: photo,
                         onClose: { camera.lastCapture = nil },
                         onChoose: { variant in director.record(variant) })
        }
        .fullScreenCover(isPresented: $showLibrary) {
            PhotoLibraryFlow { showLibrary = false }
        }
        .fullScreenCover(isPresented: $showCompositions) {
            LibraryScreen { showCompositions = false }
        }
        .sheet(isPresented: $showDiagnostics) {
            DiagnosticsScreen(camera: camera, director: director) {
                showDiagnostics = false
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { camera.lastError != nil },
                set: { if !$0 { camera.lastError = nil } })
    }

    // MARK: - Viewfinder

    private var viewfinder: some View {
        GeometryReader { proxy in
            let geometry = PreviewGeometry(viewSize: proxy.size, analysisSize: camera.analysisSize)

            ZStack {
                CameraPreview(camera: camera)

                OverlayCanvas(analysis: director.analysis,
                              plan: director.autoFraming ? director.cropPlan : nil,
                              geometry: geometry)

                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { point in
                        if camera.isExposureLocked {
                            // 锁定中点按解锁
                            camera.unlockFocusAndExposure()
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } else {
                            lastTapPoint = point
                            camera.focus(at: point, in: geometry)
                            focusReticle = point
                            withAnimation(.easeOut(duration: 0.16)) { showReticle = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                                withAnimation(.easeOut(duration: 0.2)) { showReticle = false }
                            }
                        }
                    }
                    .onLongPressGesture(minimumDuration: 0.5) {
                        // 长按：在最近对焦点（或画面中心）锁定 AE/AF
                        let point = lastTapPoint ?? CGPoint(x: proxy.size.width / 2,
                                                             y: proxy.size.height / 2)
                        camera.lockFocusAndExposure(at: point, in: geometry)
                        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    }
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                director.noteManualZoom()
                                if pinchBaseZoom == nil { pinchBaseZoom = camera.currentZoom }
                                let base = pinchBaseZoom ?? camera.currentZoom
                                camera.setZoom(base * value.magnification, animated: false)
                            }
                            .onEnded { _ in pinchBaseZoom = nil }
                    )

                if showReticle, let point = focusReticle {
                    FocusReticle()
                        .position(point)
                        .transition(.scale(scale: 1.2).combined(with: .opacity))
                        .allowsHitTesting(false)
                }

                // 首次启动引导
                if !onboardingDone {
                    VStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Color.accentGold)
                        Text("对准人物或风景")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                        Text("大师自动识别主体、选景别、调曝光\n构图完成后按下快门即可")
                            .font(.system(size: 12))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.7))
                        Button("开始创作") {
                            withAnimation(.easeOut(duration: 0.25)) {
                                onboardingDone = true
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.accentGold)
                        .foregroundStyle(.black)
                        .font(.system(size: 14, weight: .semibold))
                    }
                    .padding(24)
                    .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 44)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }

                // AE/AF 锁定徽标
                if camera.isExposureLocked {
                    HStack(spacing: 5) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("AE/AF 锁定 · 点按解锁")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(Color.accentGold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.55), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 96)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .onAppear {
                director.updateViewport(aspect: proxy.size.width / max(proxy.size.height, 1))
            }
            .onChange(of: proxy.size) { _, size in
                director.updateViewport(aspect: size.width / max(size.height, 1))
            }
        }
        .ignoresSafeArea()
    }

    // MARK: - Chrome

    private var chrome: some View {
        VStack(spacing: 10) {
            topBar
            Spacer(minLength: 0)
            hintBar
            zoomRow
            bottomBar
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var topBar: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                // 去 Spacer：让模式条吃满剩余宽度，露出全部 5 个模式（v46 修复「只有人像」）。
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(SceneMode.manualCases) { item in
                            modeChip(item)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .layoutPriority(1)
                scoreBadge
                Button {
                    isVideoMode.toggle()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: isVideoMode ? "video.fill" : "video")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isVideoMode ? Color.black : Color.white.opacity(0.8))
                        .padding(7)
                        .background(isVideoMode ? Color.accentGold : Color.black.opacity(0.36), in: Circle())
                }
                Button {
                    showDiagnostics = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(7)
                        .background(.black.opacity(0.36), in: Circle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                shotBadge
                Spacer(minLength: 0)
                parameterHUD
            }
        }
    }

    private func modeChip(_ item: SceneMode) -> some View {
        let active = director.mode == item
        return Button {
            withAnimation(.easeOut(duration: 0.18)) { director.mode = item }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: item.symbol).font(.system(size: 10, weight: .semibold))
                Text(item.title).font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(active ? Color.black : Color.white.opacity(0.9))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(active ? Color.accentGold : Color.black.opacity(0.34), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(active ? 0 : 0.1), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private var scoreBadge: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: CGFloat(director.score) / 100)
                    .stroke(ScoreColor.color(for: director.score),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 22, height: 22)

            Text("\(director.score)")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
            Text("大师分")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))

            // 决定性瞬间峰值指示
            Image(systemName: "bolt.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(director.moment.isPeak ? Color.accentGold : .white.opacity(0.18))
                .scaleEffect(director.moment.isPeak ? 1.25 : 1.0)
                .animation(.easeOut(duration: 0.25), value: director.moment.isPeak)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.black.opacity(0.36), in: Capsule())
    }

    private var parameterHUD: some View {
        HStack(spacing: 8) {
            Text(camera.hud.shutter)
            Text("ISO \(camera.hud.iso)")
            Text(camera.hud.aperture)
            Text("\(camera.hud.ev) EV")
        }
        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
        .foregroundStyle(.white.opacity(0.5))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    /// 闪光灯三态图标。
    private var flashSymbol: String {
        switch camera.flashMode {
        case .auto: return "bolt.badge.a"
        case .on: return "bolt.fill"
        case .off: return "bolt.slash"
        @unknown default: return "bolt.slash"
        }
    }

    private var shotBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: director.shotSize.symbol)
                .font(.system(size: 11, weight: .semibold))
            Text("\(director.shotSize.title) · \(director.shotSize.english)")
                .font(.system(size: 12, weight: .semibold))
            if let zoom = director.zoomTarget, abs(zoom - camera.currentZoom) > 0.2 {
                Text(String(format: "→%.1fx", zoom))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.accentGold)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.black.opacity(0.36), in: Capsule())
    }

    private var hintBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                if let hint = director.hints.first {
                    HStack(spacing: 6) {
                        Image(systemName: hintIcon(hint)).font(.system(size: 11, weight: .semibold))
                        Text(hint).font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(.white)
                } else if director.moment.isPeak {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill").font(.system(size: 11, weight: .semibold))
                        Text("最佳瞬间，现在！").font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(Color.accentGold)
                }
                if isVideoMode {
                    VideoMasterBar(camera: camera)
                }
                // C2：景别标签
                if let shotSize = director.cropPlan?.shotSize {
                    Text("景别：\(shotSize.title)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentGold)
                }
                // C1：角度建议
                if let angleAdvice, !angleAdvice.isEmpty {
                    Text(angleAdvice)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                // P2-9：实时拍摄警告（遮挡/过曝）
                if let first = director.captureWarnings.first {
                    Text(first)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)
                }

                // 构图教学：为什么这样裁（拍后点评同源）
                if !director.liveCoachText.isEmpty {
                    Text(director.liveCoachText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.black.opacity(0.5), in: Capsule())
            .transition(.move(edge: .bottom).combined(with: .opacity))

            Spacer(minLength: 0)

            Button {
                withAnimation(.easeOut(duration: 0.2)) { director.autoCaptureEnabled.toggle() }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: director.autoCaptureEnabled ? "bolt.circle.fill" : "bolt.circle")
                        .font(.system(size: 11, weight: .semibold))
                    // v57：实时显示瞬间质量，开启后能看到检测在工作。
                    Text(director.autoCaptureEnabled
                         ? String(format: "自动抓拍 · %.0f%%", director.moment.quality * 100)
                         : "自动抓拍")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(director.autoCaptureEnabled ? Color.accentGold : Color.white.opacity(0.6))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.black.opacity(0.36), in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                camera.cycleFlashMode()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: flashSymbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(camera.flashMode == .off ? Color.white.opacity(0.6) : Color.accentGold)
                    .padding(9)
                    .background(.black.opacity(0.36), in: Circle())
            }
            .buttonStyle(.plain)

            Button {
                camera.switchCamera()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(9)
                    .background(.black.opacity(0.36), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .animation(.easeOut(duration: 0.2), value: director.hints.first)
        .animation(.easeOut(duration: 0.2), value: director.moment.isPeak)
    }

    private var zoomRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(zoomSteps, id: \.self) { factor in
                    Button {
                        camera.setZoom(factor, animated: true)
                        director.noteManualZoom()
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Text(zoomLabel(factor))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(isActiveZoom(factor) ? Color.accentGold : .white.opacity(0.75))
                            .frame(width: 42, height: 30)
                            .background(
                                Circle()
                                    .fill(isActiveZoom(factor) ? Color.white.opacity(0.12) : .clear)
                                    .frame(width: 30, height: 30)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .background(.black.opacity(0.36), in: Capsule())

            Spacer(minLength: 0)

            Button {
                director.aspect = director.aspect.next
            } label: {
                Text(director.aspect.title)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.36), in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                showLibrary = true
            } label: {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.36), in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                showCompositions = true
            } label: {
                Image(systemName: "square.stack")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.36), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var bottomBar: some View {
        HStack {
            Button {
                if let photo = recentPhoto { camera.lastCapture = photo }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(.white.opacity(0.1))
                        .frame(width: 48, height: 48)
                    if let photo = recentPhoto {
                        Image(uiImage: photo.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    } else {
                        Image(systemName: "photo")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .disabled(recentPhoto == nil)

            Spacer()

            Button(action: shoot) {
                ZStack {
                    Circle().stroke(.white.opacity(0.9), lineWidth: 3).frame(width: 78, height: 78)
                    Circle().fill(.white).frame(width: 66, height: 66)
                    if camera.isCapturing {
                        ProgressView().tint(.black)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(camera.isCapturing)
            .overlay(alignment: .top) {
                if director.shouldUseBracket {
                    Text("HDR 多帧")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.accentGold)
                        .offset(y: -14)
                        .allowsHitTesting(false)
                }
            }

            Spacer()

            Button {
                withAnimation(.easeOut(duration: 0.2)) { director.autoFraming.toggle() }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: director.autoFraming ? "viewfinder.circle.fill" : "viewfinder.circle")
                        .font(.system(size: 23, weight: .semibold))
                    Text("大师取景")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(director.autoFraming ? Color.accentGold : Color.white.opacity(0.65))
                .frame(width: 52)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }

    private var zoomSteps: [CGFloat] {
        let candidates: [CGFloat] = [0.5, 1, 2, 3, 5]
        let steps = candidates.filter { $0 >= camera.minZoom - 0.01 && $0 <= camera.maxZoom + 0.01 }
        return steps.isEmpty ? [1] : steps
    }

    private func zoomLabel(_ factor: CGFloat) -> String {
        let rounded = (factor * 10).rounded() / 10
        if rounded == rounded.rounded() { return "\(Int(rounded))x" }
        return String(format: "%.1fx", rounded)
    }

    private func isActiveZoom(_ factor: CGFloat) -> Bool {
        abs(camera.currentZoom - factor) < 0.18
    }

    /// 方向性引导图标：把文字提示升级成「看得懂的动作」。
    private func hintIcon(_ hint: String) -> String {
        if hint.contains("靠近") { return "plus.magnifyingglass" }
        if hint.contains("后退") { return "minus.magnifyingglass" }
        if hint.contains("端平") || hint.contains("歪") { return "level" }
        if hint.contains("抬高") || hint.contains("出画") { return "arrow.up" }
        if hint.contains("压") { return "arrow.down" }
        if hint.contains("文字") { return "character.cursor.ibeam" }
        if hint.contains("高光") || hint.contains("曝") || hint.contains("暗") { return "sun.max" }
        if hint.contains("切掉") || hint.contains("边缘") { return "person.2" }
        if hint.contains("软") || hint.contains("拿稳") { return "hand.raised" }
        return "sparkles"
    }

    private func shoot() {
        guard !camera.isCapturing else {
            // 快门忙碌：轻触觉反馈，不静默吞掉
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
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

// MARK: - Empty states

struct CameraLoadingView: View {
    let error: String?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.aperture")
                .font(.system(size: 44, weight: .thin))
                .foregroundStyle(.white.opacity(0.7))
            if let error {
                Text(error)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            } else {
                ProgressView().tint(.white)
                Text("正在启动相机…")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

struct PermissionView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.metering.unknown")
                .font(.system(size: 46, weight: .thin))
                .foregroundStyle(.white.opacity(0.75))
            Text("需要相机权限")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
            Text("ShotKit 用相机实时识别主体、自动裁切景别。照片只在本机处理，不会上传。")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            Button("去设置打开") {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(.black)
        }
    }
}

// MARK: - 视频大师模式条（P2-视频大师接线）

/// 视频模式建议条：决策提示 + 录制按钮。
/// 模拟器可完整验证 UI 与状态流转；真实录制需真机相机。
struct VideoMasterBar: View {
    @ObservedObject var camera: CameraSession

    var body: some View {
        VStack(spacing: 6) {
            if let directive = camera.videoDirective {
                Text(adviceText(directive))
                    .font(.system(size: 11, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.42), in: Capsule())
            }
            Button {
                if camera.isRecording {
                    camera.stopRecording()
                } else {
                    camera.startRecording()
                }
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(camera.isRecording ? Color.red : Color.white)
                        .frame(width: 10, height: 10)
                    Text(camera.isRecording ? "停止录制" : "开始录制")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(camera.isRecording ? Color.red : Color.black)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(camera.isRecording ? Color.white : Color.accentGold, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func adviceText(_ directive: VideoDirective) -> String {
        var parts: [String] = []
        switch directive.zoomAdvice {
        case .tooFast: parts.append("变焦过快，放慢节奏")
        case .slowPush: parts.append("可缓慢推近")
        case .slowPull: parts.append("可缓慢拉远")
        case .holdZoom: break
        }
        switch directive.stabilityAdvice {
        case .useSupport: parts.append("建议上稳定器")
        case .steady: break
        }
        switch directive.timing.advice {
        case .readyToCut: parts.append("画面已静止，可收镜")
        case .hold, .keepRolling: break
        }
        return parts.isEmpty ? "画面稳定，保持当前构图" : parts.joined(separator: " · ")
    }
}
