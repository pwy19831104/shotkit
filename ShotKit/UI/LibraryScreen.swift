import SwiftUI

/// 作品库：非破坏编辑入口。构图作品可随时重新打开、换 look、换变体。
struct LibraryScreen: View {
    let onClose: () -> Void

    @State private var records: [CompositionRecord] = []
    @State private var editingRecord: CompositionRecord?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 14) {
                header

                if records.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 40, weight: .thin))
                            .foregroundStyle(.white.opacity(0.6))
                        Text("还没有作品")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("拍一张或编辑相册照片，成片会自动存到这里")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    grid
                }
            }
            .padding(.vertical, 14)
        }
        .onAppear {
            load()
        }
        .fullScreenCover(item: $editingRecord) { record in
            LibraryEditorLoader(record: record) {
                editingRecord = nil
                load()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("作品")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
            Text("\(records.count)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)],
                      spacing: 10) {
                ForEach(records) { record in
                    cell(record)
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private func cell(_ record: CompositionRecord) -> some View {
        Button {
            editingRecord = record
        } label: {
            ZStack(alignment: .topTrailing) {
                if let thumb = CompositionLibrary.shared.thumbnail(for: record) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 190)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.white.opacity(0.08))
                        .frame(height: 190)
                        .overlay(
                            Image(systemName: "photo")
                                .foregroundStyle(.white.opacity(0.4))
                        )
                }

                // 删除角标（点击不触发打开）
                Button {
                    CompositionLibrary.shared.delete(record)
                    load()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: "trash.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.85))
                        .background(Circle().fill(.black.opacity(0.55)))
                        .padding(6)
                }
                .buttonStyle(.plain)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func load() {
        records = CompositionLibrary.shared.records()
    }
}

/// 打开作品前加载原图。
struct LibraryEditorLoader: View {
    let record: CompositionRecord
    let onClose: () -> Void

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                PhotoEditorScreen(image: image, onClose: onClose)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task {
            image = CompositionLibrary.shared.loadImage(for: record)
        }
    }
}
