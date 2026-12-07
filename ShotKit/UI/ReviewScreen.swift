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
                    .disabled(selected != .safety && variantRenders[selected] == nil)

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
        }
        .task {
            renderVariants()
        }
    }

    private var saveTitle: String {
        if savedVariants.contains(selected.rawValue) {
            return "已保存"
        }
        return selected == .safety ? "再次保存「\(selected.title)」" : "保存「\(selected.title)」"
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
                    }
                }
            }
        }
    }
}
