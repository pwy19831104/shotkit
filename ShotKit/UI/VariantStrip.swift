import SwiftUI

/// 三构图变体选择条（安全 / 特写 / 留白），拍后回看与相册编辑共用。
struct VariantStrip: View {
    let selected: CropVariant
    let safetyImage: UIImage
    let renders: [CropVariant: UIImage]
    let onSelect: (CropVariant) -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach(CropVariant.allCases) { variant in
                variantButton(variant)
            }
        }
        .padding(.horizontal, 12)
    }

    private func variantButton(_ variant: CropVariant) -> some View {
        let isSelected = selected == variant
        return Button {
            onSelect(variant)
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
                        Image(uiImage: safetyImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else if let render = renders[variant] {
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
}
