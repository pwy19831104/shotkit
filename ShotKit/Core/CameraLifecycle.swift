import Foundation

/// 相机生命周期状态机（对标美摄 SessionOwner 的显式状态模型）。
/// 迁移必须幂等：非法迁移返回 nil，调用方不做任何事。
enum CameraLifecycle {
    enum State: Equatable {
        case idle
        case requestingPermission
        case configuring
        case running
        case interrupted
        case stopped
    }

    enum Event: Equatable {
        case requestStart
        case permissionGranted
        case permissionDenied
        case configureFinished
        case configureFailed
        case interruptionBegan
        case interruptionEnded
        case requestStop
    }

    static func next(_ current: State, event: Event) -> State? {
        switch (current, event) {
        case (.idle, .requestStart): return .requestingPermission
        case (.requestingPermission, .permissionGranted): return .configuring
        case (.requestingPermission, .permissionDenied): return .idle
        case (.requestingPermission, .requestStop): return .stopped
        case (.configuring, .configureFinished): return .running
        case (.configuring, .configureFailed): return .idle
        case (.configuring, .requestStop): return .stopped
        case (.running, .interruptionBegan): return .interrupted
        case (.running, .requestStop): return .stopped
        case (.interrupted, .interruptionEnded): return .configuring
        case (.interrupted, .requestStop): return .stopped
        case (.stopped, .requestStart): return .requestingPermission
        // 幂等由调用侧 guard 保证；未列出的迁移一律非法。
        default: return nil
        }
    }
}

/// 最新值控件（对标美摄 LatestValueQueue）：
/// 高频控制值（变焦、曝光补偿）每键只留一个 pending 槽位，
/// 会话未就绪时写入 pending，就绪后 drain 成快照回放到相机。
struct LatestValueControls: Equatable {
    private(set) var zoom: CGFloat?
    private(set) var exposureBias: Float?

    mutating func setZoom(_ value: CGFloat) {
        zoom = value
    }

    mutating func setExposureBias(_ value: Float) {
        exposureBias = value
    }

    mutating func clearZoom() {
        zoom = nil
    }

    mutating func drain() -> LatestValueControls {
        let snapshot = self
        zoom = nil
        exposureBias = nil
        return snapshot
    }
}

enum FrameFreshness {
    /// 分析帧可接受的最大年龄。超过后构图框与画面可能错位（对标美摄 100ms 配对上限，
    /// 我们按 8fps 分析节奏放宽到 150ms）。
    static let maxAge: TimeInterval = 0.15

    /// 快门/自动捕捉时，分析结果是否还新鲜可用。
    static func isFresh(capturedAt: TimeInterval?, now: TimeInterval = CFAbsoluteTimeGetCurrent()) -> Bool {
        guard let capturedAt else { return false }
        return now - capturedAt <= maxAge
    }
}
