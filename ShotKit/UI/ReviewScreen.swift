import SwiftUI

struct ReviewScreen: View {
    let photo: CapturedPhoto
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 18) {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
                    )
                    .padding(.horizontal, 16)

                VStack(spacing: 6) {
                    Text("已保存到相册")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(photo.caption)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }

                Button(action: onClose) {
                    Text("完成")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(.white, in: Capsule())
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 40)
            }
            .padding(.vertical, 20)
        }
    }
}
