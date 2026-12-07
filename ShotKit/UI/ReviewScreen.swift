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

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 14) {
                // 主预览
                Group {
                    if selected == .safety {
                        Image(uiImage: photo.image)
                            .resizable()
                            .scaledToFit()
                    } else if let render = variantRenders[selected] {
                        Image(uiImage: render)
                            .resizable()
                            .scaledToFit()
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
                )
                .padding(.horizontal, 12)

                // 变体选择条
                HStack(spacing: 10) {
                    ForEach(CropVariant.allCases) { variant in
                        variantButton(variant)
                    }
                }
                .padding(.horizontal, 12)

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

    private func variantButton(_ variant: CropVariant) -> some View {
        let isSelected = selected == variant
        return Button {
            selected = variant
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(.white.opacity(isSelected ? 0.22 : 0.08))
                        .frame(width: 78, height: 78)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(isSelected ? Color.accentGold : .white.opacity(0.2),
                                              lineWidth: isSelected ? 2 : 0.5)
                        )

                    if variant == .safety {
                        Image(uiImage: photo.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else if let render = variantRenders[variant] {
                        Image(uiImage: render)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        ProgressView().tint(.white)
                    }
                }

                HStack(spacing: 3) {
                    Image(systemName: variant.symbol)
                        .font(.system(size: 9, weight: .semibold))
                    Text(variant.title)
                        .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                }
                .foregroundStyle(isSelected ? Color.accentGold : .white.opacity(0.8))
            }
        }
        .buttonStyle(.plain)
    }

    private func renderVariants() {
        for variant in [CropVariant.closeUp, CropVariant.room] {
            let context = photo.context
            let plan = CropPlanner.plan(analysis: context.analysis,
                                        mode: context.mode,
                                        aspect: context.aspect,
                                        visible: context.visible,
                                        analysisAspect: context.analysisAspect,
                                        fillMultiplier: variant.fillMultiplier)
            DispatchQueue.global(qos: .userInitiated).async {
                let rendered = PhotoProcessor.render(image: photo.original,
                                                     crop: plan.rect,
                                                     analysisAspect: context.analysisAspect,
                                                     aspect: context.aspect,
                                                     look: context.look)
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
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                }
            }
        }
    }
}
