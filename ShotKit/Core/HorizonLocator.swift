import CoreGraphics

/// 地平线「位置」检测。Vision 只给倾角，不给高度；
/// 风景构图真正重要的是把地平线放在上/下三分线，而不是正中。
enum HorizonLocator {
    struct Result: Equatable {
        var row: CGFloat
        var confidence: CGFloat
    }

    /// profile：沿竖屏画面的行方向，每行平均亮度（索引 0 = 画面顶部）。
    static func detect(profile: [CGFloat]) -> Result? {
        guard profile.count >= 12 else { return nil }

        var smoothed = profile
        for index in 1..<(profile.count - 1) {
            smoothed[index] = (profile[index - 1] + profile[index] * 2 + profile[index + 1]) / 4
        }

        var bestIndex = 0
        var bestDelta: CGFloat = 0
        for index in 1..<smoothed.count {
            let delta = abs(smoothed[index] - smoothed[index - 1])
            if delta > bestDelta {
                bestDelta = delta
                bestIndex = index
            }
        }

        guard bestDelta > 0.045 else { return nil }
        let row = (CGFloat(bestIndex) - 0.5) / CGFloat(smoothed.count)
        guard row > 0.08, row < 0.92 else { return nil }

        return Result(row: row, confidence: clamp01(bestDelta / 0.16))
    }
}
