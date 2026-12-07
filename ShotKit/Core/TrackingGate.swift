import Foundation
import CoreGraphics

/// 检测节流 + 跟踪兜底门控（E13 的决策组合器，纯逻辑可单测）。
/// 全量 Vision 检测每 N 帧跑一次，中间帧用 BoxTracker 外推保持构图框平滑——
/// 真机接入：CompositionAnalyzer.submit 里 `gate.shouldRunDetection()`
/// 为真时跑 Vision 并 `gate.update(...)`，为假时直接用 `gate.extrapolate()`。
struct TrackingGate {
    /// 每 N 帧做一次全量检测（N=1 表示每帧都检测）。
    let detectionEveryNFrames: Int
    private(set) var tracker: BoxTracker
    private var frameIndex = 0

    init(detectionEveryNFrames: Int, tracker: BoxTracker = BoxTracker()) {
        self.detectionEveryNFrames = max(1, detectionEveryNFrames)
        self.tracker = tracker
    }

    /// 每帧先问：这一帧要不要跑全量检测（第 1、N+1、2N+1… 帧为真）。
    mutating func shouldRunDetection() -> Bool {
        frameIndex += 1
        return frameIndex % detectionEveryNFrames == 1 % detectionEveryNFrames
    }

    /// 检测帧：喂入检测框，更新跟踪并返回带稳定 ID 的结果。
    @discardableResult
    mutating func update(detections: [(box: CGRect, confidence: Float)]) -> [TrackedSubject] {
        tracker.update(detections: detections)
    }

    /// 中间帧：无检测，用速度外推并返回当前框（限 BoxTracker.extrapolateFrames）。
    @discardableResult
    mutating func extrapolate() -> [TrackedSubject] {
        tracker.update(detections: [])
    }
}
