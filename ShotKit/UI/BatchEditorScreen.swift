import Photos
import SwiftUI

/// 相册批量大师构图：多选照片 → 逐张静态分析 + 安全构图 → 网格前后对比 → 全部保存。
struct BatchEditorScreen: View {
    let images: [UIImage]
    let onClose: () -> Void

    private struct Result: Identifiable {
        let id = UUID()
        let original: UIImage
        var rendered: UIImage?
        let context: VariantRendering.Context
        let score: Int?
    }

    @State private var results: [Result] = []
    @State private var done = 0
    @State private var finished = false
    @State private var savedCount = 0
    @State private var showOriginalID: UUID?
    @State private var look: LookPreset = .natural
    @State private var renderGeneration = 0

    private var processor = BatchProcessor()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 12) {
                header

                lookBar

                if results.isEmpty && !finished {
                    VStack(spacing: 14) {
                        ProgressView(value: Double(done), total: Double(images.count))
                            .tint(Color.accentGold)
                            .padding(.horizontal, 40)
                        Text("大师正在处理 \(done)/\(images.count) 张…")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    resultGrid
                }

                bottomBar
            }
            .padding(.vertical, 14)
        }
        .task {
            startBatch()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("批量大师构图")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
            if finished {
                Text("\(results.count) 张")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 16)
    }

    private var lookBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(LookPreset.allCases) { preset in
                    Button {
                        look = preset
                        rebuildAll()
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

    private var resultGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)],
                      spacing: 10) {
                ForEach(results) { result in
                    VStack(spacing: 4) {
                        if let rendered = result.rendered {
                            BeforeAfterPreview(rendered: rendered,
                                               original: result.original,
                                               showOriginal: Binding(
                                                   get: { showOriginalID == result.id },
                                                   set: { showOriginalID = $0 ? result.id : nil }
                                               ),
                                               hint: "按住对比")
                                .frame(height: 210)
                        } else {
                            // 分析失败：原图兜底
                            Image(uiImage: result.original)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 210)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }

                        // 分数 + 点评首条
                        if let score = result.score {
                            let coach = CompositionCoach.explain(
                                analysis: result.context.analysis,
                                plan: VariantRendering.plan(for: result.context, variant: .safety),
                                mode: result.context.mode).first
                            HStack(spacing: 6) {
                                Text("\(score)")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.accentGold)
                                if let coach {
                                    Text(coach)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.6))
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 16) {
            Button(action: saveAll) {
                Text(saveTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(finished ? Color.white : Color.white.opacity(0.3), in: Capsule())
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
            .disabled(!finished || savedCount >= results.count)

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

    private var saveTitle: String {
        finished ? "全部保存（已存 \(savedCount)）" : "处理中…"
    }

    // MARK: - Batch

    private func startBatch() {
        processor.onProgress = { completed, _ in
            done = completed
        }
        processor.onComplete = {
            finished = true
        }

        processor.run(items: images) { image, doneCallback in
            StaticPhotoAnalyzer.analyze(image) { analysis in
                let mode = MasterDirector.detect(analysis)
                let context = VariantRendering.Context(analysis: analysis,
                                                       mode: mode,
                                                       aspect: mode.aspect,
                                                       look: mode.look,
                                                       analysisAspect: analysis.imageAspect,
                                                       visible: CGRect(x: 0, y: 0, width: 1, height: 1))
                let plan = VariantRendering.plan(for: context, variant: .safety)
                let score = CompositionRules.evaluate(analysis: analysis,
                                                      plan: plan,
                                                      mode: mode,
                                                      visible: context.visible).score

                DispatchQueue.global(qos: .userInitiated).async {
                    let rendered = VariantRendering.render(image: image,
                                                           context: context,
                                                           variant: .safety)
                    DispatchQueue.main.async {
                        results.append(Result(original: image,
                                              rendered: rendered,
                                              context: context,
                                              score: score))
                        doneCallback()
                    }
                }
            }
        }
    }

    /// look 切换：用各结果的构图上下文重渲染（generation 防旧任务覆盖）。
    private func rebuildAll() {
        renderGeneration += 1
        let generation = renderGeneration
        for index in results.indices {
            var context = results[index].context
            context.look = look
            let original = results[index].original
            DispatchQueue.global(qos: .userInitiated).async {
                let rendered = VariantRendering.render(image: original,
                                                       context: context,
                                                       variant: .safety)
                DispatchQueue.main.async {
                    guard generation == self.renderGeneration else { return }
                    results[index].rendered = rendered
                }
            }
        }
    }

    private func saveAll() {
        let targets = results.compactMap(\.rendered)
        guard !targets.isEmpty else { return }

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                for image in targets {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
            } completionHandler: { success, _ in
                DispatchQueue.main.async {
                    if success {
                        savedCount = targets.count
                        // 批量统计
                        ShotStats.shared.recordBatch(targets.count)
                        // 非破坏编辑闭环：批量成片原图也入作品库，随时重构图。
                        for result in results where result.rendered != nil {
                            CompositionLibrary.shared.add(image: result.original,
                                                          aspect: .fourFive,
                                                          look: .natural)
                        }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                }
            }
        }
    }
}
