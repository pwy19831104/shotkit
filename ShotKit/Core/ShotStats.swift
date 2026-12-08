import Foundation

/// 拍摄统计（UserDefaults 持久化）：为真机验收与后续调优提供数据支撑。
struct ShotStats {
    private let store: UserDefaults

    static let shared = ShotStats()

    init(store: UserDefaults = .standard) {
        self.store = store
    }

    var totalShots: Int { store.integer(forKey: "shotkit.stats.total") }
    var hdrShots: Int { store.integer(forKey: "shotkit.stats.hdr") }
    var momentCaptures: Int { store.integer(forKey: "shotkit.stats.moment") }
    var batchImages: Int { store.integer(forKey: "shotkit.stats.batch") }

    func modeCount(_ mode: SceneMode) -> Int {
        store.integer(forKey: "shotkit.stats.mode.\(mode.rawValue)")
    }

    func modeCounts() -> [(mode: SceneMode, count: Int)] {
        SceneMode.allCases
            .map { ($0, modeCount($0)) }
            .filter { $0.count > 0 }
            .sorted { $0.count > $1.count }
    }

    /// v66：最近一次拍摄的客观指标快照（专家 P2-8 配对回归门控）。
    var lastMetrics: CaptureMetrics? {
        guard let data = store.data(forKey: "shotkit.stats.lastMetrics") else { return nil }
        return try? JSONDecoder().decode(CaptureMetrics.self, from: data)
    }

    func recordMetrics(_ metrics: CaptureMetrics) {
        if let data = try? JSONEncoder().encode(metrics) {
            store.set(data, forKey: "shotkit.stats.lastMetrics")
        }
    }

    func recordShot(mode: SceneMode, hdr: Bool) {
        store.set(totalShots + 1, forKey: "shotkit.stats.total")
        store.set(modeCount(mode) + 1, forKey: "shotkit.stats.mode.\(mode.rawValue)")
        if hdr {
            store.set(hdrShots + 1, forKey: "shotkit.stats.hdr")
        }
    }

    func recordMoment() {
        store.set(momentCaptures + 1, forKey: "shotkit.stats.moment")
    }

    func recordBatch(_ count: Int) {
        store.set(batchImages + count, forKey: "shotkit.stats.batch")
    }

    func reset() {
        for key in ["total", "hdr", "moment", "batch"] {
            store.removeObject(forKey: "shotkit.stats.\(key)")
        }
        for mode in SceneMode.allCases {
            store.removeObject(forKey: "shotkit.stats.mode.\(mode.rawValue)")
        }
    }
}
