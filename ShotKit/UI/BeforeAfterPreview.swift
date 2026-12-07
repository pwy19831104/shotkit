import SwiftUI

/// 前后对比预览：按住显示原图，松开显示成片。
/// 变体预览（拍后回看、相册编辑、批量结果）共用。
struct BeforeAfterPreview: View {
    let rendered: UIImage
    let original: UIImage
    @Binding var showOriginal: Bool
    var hint = "按住对比原图"

    var body: some View {
        ZStack {
            if showOriginal {
                Image(uiImage: original)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(uiImage: rendered)
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
        )
        .overlay(alignment: .bottom) {
            if !showOriginal {
                Text(hint)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(.bottom, 10)
            }
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.1, pressing: { pressing in
            showOriginal = pressing
        }, perform: {})
    }
}
