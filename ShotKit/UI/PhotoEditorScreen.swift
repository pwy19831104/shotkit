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

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if context != nil {
                VStack(spacing: 14) {
                    header

                    Group {
                        if selected == .safety {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                        } else if let render = renders[selected] {
                            BeforeAfterPreview(rendered: render,
                                               original: image,
                                               showOriginal: $showOriginal)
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

                    HStack(spacing: 16) {
                        Button(action: saveSelected) {
                            Text(saveTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(.white, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                        .disabled(selected != .safety && renders[selected] == nil)

                        Button(action: onClose) {
                            Text("完成")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(.white.opacity(0.16), in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 28)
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

    private func analyze() {
        StaticPhotoAnalyzer.analyze(image) { analysis in
            let mode = MasterDirector.detect(analysis)
            let context = VariantRendering.Context(analysis: analysis,
                                                   mode: mode,
                                                   aspect: mode.aspect,
                                                   look: mode.look,
                                                   analysisAspect: analysis.imageAspect,
                                                   visible: CGRect(x: 0, y: 0, width: 1, height: 1))
            DispatchQueue.main.async {
                self.context = context
                let plan = VariantRendering.plan(for: context, variant: .safety)
                let result = CompositionRules.evaluate(analysis: analysis,
                                                       plan: plan,
                                                       mode: mode,
                                                       visible: context.visible)
                score = result.score
                hint = result.hints.first

                for variant in [CropVariant.closeUp, CropVariant.room] {
                    DispatchQueue.global(qos: .userInitiated).async {
                        let rendered = VariantRendering.render(image: image,
                                                               context: context,
                                                               variant: variant)
                        if let rendered {
                            DispatchQueue.main.async {
                                renders[variant] = rendered
                            }
                        }
                    }
                }
            }
        }
    }

    private func saveSelected() {
        let imageToSave: UIImage
        if selected == .safety {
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
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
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
