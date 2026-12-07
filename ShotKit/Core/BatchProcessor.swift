import Foundation

/// 串行批处理器：逐个执行任务，支持异步任务（任务完成后调用 done 推进）。
/// 进度与完成回调回主线程；支持取消。用于相册批量大师构图。
final class BatchProcessor {
    private let queue = DispatchQueue(label: "cloud.shotkit.batch", qos: .userInitiated)
    private var cancelled = false

    /// 进度回调（已完成数, 总数），主线程。
    var onProgress: ((Int, Int) -> Void)?
    /// 全部完成或取消时回调，主线程。
    var onComplete: (() -> Void)?

    func cancel() {
        cancelled = true
    }

    /// 逐任务执行。`process(item, done)`：任务处理完调用 `done()` 推进下一项。
    func run<T>(items: [T], process: @escaping (T, @escaping () -> Void) -> Void) {
        let total = items.count
        var index = 0
        cancelled = false

        queue.async { [weak self] in
            guard let self else { return }

            func next() {
                guard !self.cancelled, index < total else {
                    DispatchQueue.main.async { self.onComplete?() }
                    return
                }
                let item = items[index]
                index += 1
                process(item) {
                    DispatchQueue.main.async { self.onProgress?(index, total) }
                    next()
                }
            }

            next()
        }
    }
}
