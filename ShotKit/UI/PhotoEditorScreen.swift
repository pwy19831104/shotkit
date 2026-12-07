import Photos
import PhotosUI
import SwiftUI

/// 相册照片一键大师构图（对标美摄「编辑期智能构图」）。
/// 选图 → 静态分析 → 三种变体点选保存。
struct PhotoEditorScreen: View {
    let image: UIImage
    let onClose: () -> Void

    @State private var context: VariantRendering.Context?
    @State private var renders: [CropVariant: UIImage] = [:]
    @State private var selected: CropVariant = .safety
    @State private var savedVariants: Set<String> = []
    @State private var score: Int?
    @State private var hint: String?
    @State private var showOriginal = false
    @State private var look: LookPreset = .natural
    @State private var storedAnalysis: FrameAnalysis?
    @State private var storedMode: SceneMode = .auto
    @State private var renderGeneration = 0
    @State private var saveError: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if context != nil {
                VStack(spacing: 14) {
                    header

                    lookBar

                    Group {
                        if let render = renders[selected] {
                            BeforeAfterPreview(rendered: render,
                                               original: image,
                                               showOriginal: $showOriginal)
                        } else if selected == .safety {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                        } else {
                            ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, 12)

                    VariantStrip(selected: selected,
                                 safetyImage: image,
                                 renders: renders) { variant in
                        selected = variant
                    }

                    // 大师点评：为什么这样裁
                    if !coachText.isEmpty {
                        Text(coachText)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                    }

                    // 分享当前成片
                    if let shareImage = currentRender {
                        ShareLink(item: Image(uiImage: shareImage),
                                  preview: SharePreview("大师构图", image: Image(uiImage: shareImage))) {
                            Label("分享", systemImage: "square.and.arrow.up")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.8))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(.black.opacity(0.36), in: Capsule())
                        }
                    }

                    HStack(spacing: 12) {
                        Button(action: saveAllVariants) {
                            Text("全部保存")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(canSaveAll ? Color.white.opacity(0.16) : Color.white.opacity(0.06),
                                            in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .disabled(!canSaveAll)

                        Button(action: saveSelected) {
                            Text(saveTitle)
                                .font(.system(size: 13, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(.white, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                        .disabled(selected != .safety && renders[selected] == nil)

                        Button(action: onClose) {
                            Text("完成")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(.white.opacity(0.16), in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.vertical, 16)
            } else {
                VStack(spacing: 14) {
                    ProgressView().tint(.white)
                    Text("大师正在分析这张照片…")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .task {
            analyze()
        }
        .alert("保存失败", isPresented: saveErrorBinding) {
            Button("好", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "请检查相册权限后重试")
        }
    }

    private var saveErrorBinding: Binding<Bool> {
        Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })
    }

    private var lookBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(LookPreset.allCases) { preset in
                    Button {
                        look = preset
                        rebuildContextAndRender()
                    } label: {
                        VStack(spacing: 2) {
                            Text(preset.title)
                                .font(.system(size: 12, weight: look == preset ? .bold : .medium))
                            Text(preset.subtitle)
                                .font(.system(size: 9))
                                .opacity(0.6)
                        }
                        .foregroundStyle(look == preset ? Color.black : Color.white.opacity(0.8))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(look == preset ? Color.accentGold : Color.black.opacity(0.34), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .padding(.horizontal, 16)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("相册大师构图")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
            if let score {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles").font(.system(size: 10, weight: .semibold))
                    Text("\(score)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("大师分")
                        .font(.system(size: 9, weight: .medium))
                }
                .foregroundStyle(Color.accentGold)
            }
        }
        .padding(.horizontal, 16)
    }

    private var saveTitle: String {
        if savedVariants.contains(selected.rawValue) {
            return "已保存"
        }
        return selected == .safety ? "保存原图" : "保存「\(selected.title)」"
    }

    private var canSaveAll: Bool {
        renders[.safety] != nil && renders[.closeUp] != nil && renders[.room] != nil
    }

    /// 一键保存三变体。
    private func saveAllVariants() {
        guard canSaveAll,
              let safety = renders[.safety],
              let closeUp = renders[.closeUp],
              let room = renders[.room] else { return }
        let images = [safety, closeUp, room]

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                for image in images {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
            } completionHandler: { success, _ in
                DispatchQueue.main.async {
                    if success {
                        for variant in CropVariant.allCases {
                            savedVariants.insert(variant.rawValue)
                        }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                }
            }
        }
    }

    /// 当前选中变体的成片（分享用）。
    private var currentRender: UIImage? {
        if selected == .safety, renders[.safety] == nil { return image }
        return renders[selected]
    }

    private var coachText: String {
        guard let storedAnalysis else { return "" }
        let context = VariantRendering.Context(analysis: storedAnalysis,
                                               mode: storedMode,
                                               aspect: storedMode.aspect,
                                               look: look,
                                               analysisAspect: storedAnalysis.imageAspect,
                                               visible: CGRect(x: 0, y: 0, width: 1, height: 1))
        let plan = VariantRendering.plan(for: context, variant: selected)
        return CompositionCoach.explain(analysis: storedAnalysis,
                                        plan: plan,
                                        mode: storedMode)
            .prefix(2)
            .joined(separator: " · ")
    }

    private func analyze() {
        StaticPhotoAnalyzer.analyze(image) { analysis in
            let mode = MasterDirector.detect(analysis)
            DispatchQueue.main.async {
                storedAnalysis = analysis
                storedMode = mode
                if look == .natural, mode.look != .natural {
                    look = mode.look // 首次分析用场景推荐 look
                }
                rebuildContextAndRender()

                let context = VariantRendering.Context(analysis: analysis,
                                                       mode: mode,
                                                       aspect: mode.aspect,
                                                       look: look,
                                                       analysisAspect: analysis.imageAspect,
                                                       visible: CGRect(x: 0, y: 0, width: 1, height: 1))
                let plan = VariantRendering.plan(for: context, variant: .safety)
                let result = CompositionRules.evaluate(analysis: analysis,
                                                       plan: plan,
                                                       mode: mode,
                                                       visible: context.visible)
                score = result.score
                hint = result.hints.first
            }
        }
    }

    /// look 切换或分析完成时重建上下文并重渲染全部变体（generation 防旧任务覆盖）。
    private func rebuildContextAndRender() {
        guard let storedAnalysis else { return }
        let mode = storedMode
        let context = VariantRendering.Context(analysis: storedAnalysis,
                                               mode: mode,
                                               aspect: mode.aspect,
                                               look: look,
                                               analysisAspect: storedAnalysis.imageAspect,
                                               visible: CGRect(x: 0, y: 0, width: 1, height: 1))
        self.context = context
        renderGeneration += 1
        let generation = renderGeneration
        renders = [:]

        for variant in CropVariant.allCases {
            DispatchQueue.global(qos: .userInitiated).async {
                let rendered = VariantRendering.render(image: image,
                                                       context: context,
                                                       variant: variant)
                if let rendered {
                    DispatchQueue.main.async {
                        guard generation == self.renderGeneration else { return }
                        renders[variant] = rendered
                    }
                }
            }
        }
    }

    private func saveSelected() {
        let imageToSave: UIImage
        if selected == .safety, renders[.safety] == nil {
            imageToSave = image
        } else {
            guard let render = renders[selected] else { return }
            imageToSave = render
        }

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: imageToSave)
            } completionHandler: { success, _ in
                DispatchQueue.main.async {
                    if success {
                        savedVariants.insert(selected.rawValue)
                        // 非破坏编辑：原图副本入库，随时可重新构图。
                        if let context {
                            CompositionLibrary.shared.add(image: image,
                                                          aspect: context.aspect,
                                                          look: look)
                        }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } else {
                        saveError = "请检查相册权限后重试"
                    }
                }
            }
        }
    }
}

/// 相册入口：选图 → 单张编辑 / 多张批量。
struct PhotoLibraryFlow: View {
    let onClose: () -> Void

    @State private var pickerPresented = true
    @State private var pickedImage: UIImage?
    @State private var pickedImages: [UIImage] = []

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image = pickedImage {
                PhotoEditorScreen(image: image, onClose: onClose)
            } else if !pickedImages.isEmpty {
                BatchEditorScreen(images: pickedImages, onClose: onClose)
            } else {
                Color.clear
            }
        }
        .sheet(isPresented: $pickerPresented, onDismiss: {
            if pickedImage == nil && pickedImages.isEmpty { onClose() }
        }) {
            PhotoPicker { images in
                if images.count == 1 {
                    pickedImage = images[0]
                } else {
                    pickedImages = images
                }
            }
        }
    }
}

struct PhotoPicker: UIViewControllerRepresentable {
    var onPick: ([UIImage]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 0 // 多选（0 = 不限）
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: ([UIImage]) -> Void

        init(onPick: @escaping ([UIImage]) -> Void) {
            self.onPick = onPick
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard !results.isEmpty else { return }

            let group = DispatchGroup()
            var images: [UIImage?] = Array(repeating: nil, count: results.count)
            let lock = NSLock()

            for (index, result) in results.enumerated()
            where result.itemProvider.canLoadObject(ofClass: UIImage.self) {
                group.enter()
                result.itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                    defer { group.leave() }
                    lock.lock()
                    images[index] = object as? UIImage
                    lock.unlock()
                }
            }

            group.notify(queue: .main) {
                let loaded = images.compactMap { $0 }
                if !loaded.isEmpty {
                    self.onPick(loaded)
                }
            }
        }
    }
}
