import Photos
import SwiftUI

/// 拍后选择页：主图 + 三种大师构图变体，点选即保存。
/// 「拍一张，给三种构图」——对标美摄 3-5 方案点选体验。
struct ReviewScreen: View {
    let photo: CapturedPhoto
    let onClose: () -> Void
    let onChoose: (CropVariant) -> Void

    @State private var variantRenders: [CropVariant: UIImage] = [:]
    @State private var selected: CropVariant = .safety
    @State private var savedVariants: Set<String> = []
    @State private var showOriginal = false
    @State private var saveError: String?

    private var context: VariantRendering.Context {
        let context = photo.context
        return VariantRendering.Context(analysis: context.analysis,
                                        mode: context.mode,
                                        aspect: context.aspect,
                                        look: context.look,
                                        analysisAspect: context.analysisAspect,
                                        visible: context.visible)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 14) {
                // 主预览：按住对比原图
                Group {
                    if selected == .safety {
                        BeforeAfterPreview(rendered: photo.image,
                                           original: photo.original,
                                           showOriginal: $showOriginal)
                    } else if let render = variantRenders[selected] {
                        BeforeAfterPreview(rendered: render,
                                           original: photo.original,
                                           showOriginal: $showOriginal)
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(.horizontal, 12)

                VariantStrip(selected: selected,
                             safetyImage: photo.image,
                             renders: variantRenders) { variant in
                    selected = variant
                }

                // 大师点评：为什么这样裁
                if !coachText.isEmpty {
                    Text(coachText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .transition(.opacity)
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
                    .disabled(selected != .safety && variantRenders[selected] == nil)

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
        }
        .task {
            renderVariants()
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

    private var saveTitle: String {
        if savedVariants.contains(selected.rawValue) {
            return "已保存"
        }
        return selected == .safety ? "再次保存「\(selected.title)」" : "保存「\(selected.title)」"
    }

    private var canSaveAll: Bool {
        variantRenders[.closeUp] != nil && variantRenders[.room] != nil
    }

    /// 一键保存三变体（安全 + 特写 + 留白）。
    private func saveAllVariants() {
        guard canSaveAll,
              let closeUp = variantRenders[.closeUp],
              let room = variantRenders[.room] else { return }
        let images = [photo.image, closeUp, room]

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
                            onChoose(variant)
                        }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                }
            }
        }
    }

    /// 当前选中变体的成片（分享用）。
    private var currentRender: UIImage? {
        if selected == .safety { return photo.image }
        return variantRenders[selected]
    }

    private var coachText: String {
        let plan = VariantRendering.plan(for: context, variant: selected)
        return CompositionCoach.explain(analysis: photo.context.analysis,
                                        plan: plan,
                                        mode: photo.context.mode)
            .prefix(2)
            .joined(separator: " · ")
    }

    private func renderVariants() {
        for variant in [CropVariant.closeUp, CropVariant.room] {
            DispatchQueue.global(qos: .userInitiated).async {
                let rendered = VariantRendering.render(image: photo.original,
                                                       context: context,
                                                       variant: variant)
                if let rendered {
                    DispatchQueue.main.async {
                        variantRenders[variant] = rendered
                    }
                }
            }
        }
    }

    private func saveSelected() {
        let image: UIImage
        if selected == .safety {
            image = photo.image
        } else {
            guard let render = variantRenders[selected] else { return }
            image = render
        }

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { success, _ in
                DispatchQueue.main.async {
                    if success {
                        savedVariants.insert(selected.rawValue)
                        onChoose(selected)
                        // 非破坏编辑：原图副本入库，随时可重新构图。
                        CompositionLibrary.shared.add(image: photo.original,
                                                      aspect: photo.context.aspect,
                                                      look: photo.context.look)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } else {
                        saveError = "请检查相册权限后重试"
                    }
                }
            }
        }
    }
}
