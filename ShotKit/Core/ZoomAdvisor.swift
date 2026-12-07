import CoreGraphics
import Foundation

/// 自动变焦的收敛控制：死区 → 持续误差 → 限速 → 单步上限。
/// 没有这层，镜头会为了 2% 的构图差来回拉风箱。
struct ZoomAdvisor {
    private(set) var targetZoom: CGFloat = 1

    private var pendingDirection = 0
    private var pendingSince: Date?
    private var lastAction = Date.distantPast

    mutating func reset() {
        targetZoom = 1
        pendingDirection = 0
        pendingSince = nil
        lastAction = .distantPast
    }

    mutating func cancelPending() {
        pendingDirection = 0
        pendingSince = nil
    }

    /// 返回本次建议的变焦倍率；nil 代表保持不动。
    mutating func update(zoom: CGFloat,
                         desired: CGFloat,
                         confidence: CGFloat,
                         maxAutoZoom: CGFloat,
                         now: Date) -> CGFloat? {
        let clampedDesired = desired.clamped(to: 1...max(maxAutoZoom, 1))
        targetZoom = clampedDesired

        guard confidence > 0.35, zoom > 0.05 else { return nil }

        let ratio = clampedDesired / zoom
        let error = log(Double(ratio))
        guard abs(error) > 0.10 else {
            cancelPending()
            return nil
        }

        let direction = error > 0 ? 1 : -1
        if pendingDirection != direction {
            pendingDirection = direction
            pendingSince = now
            return nil
        }

        let settleTime: TimeInterval = direction > 0 ? 0.35 : 0.8
        guard let pendingSince, now.timeIntervalSince(pendingSince) >= settleTime else { return nil }

        let cooldown: TimeInterval = direction > 0 ? 1.2 : 3.0
        guard now.timeIntervalSince(lastAction) >= cooldown else { return nil }

        let step: CGFloat
        if direction > 0 {
            step = min(clampedDesired, zoom * 1.35)
        } else {
            step = max(clampedDesired, zoom / 1.30)
        }

        lastAction = now
        cancelPending()
        return step
    }
}
