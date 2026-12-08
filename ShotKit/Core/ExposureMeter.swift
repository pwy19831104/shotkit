import CoreGraphics
import Foundation

/// 主体加权测光。
/// 手机自动测光会把画面往「平均灰」拉，逆光人像必死。这里按脸/高光单独算 EV，
/// 再限速、半步逼近，避免画面来回呼吸。
struct ExposureMeter {
    private var lastChange = Date.distantPast

    mutating func reset() {
        lastChange = .distantPast
    }

    struct Decision: Equatable {
        var bias: Float
        var changed: Bool
        var reason: String?
    }

    mutating func evaluate(_ analysis: FrameAnalysis,
                           mode: SceneMode,
                           now: Date,
                           currentBias: Float) -> Decision {
        let target = Self.targetLuma(for: mode)
        var push: CGFloat = 0
        var reason: String?

        if let faceLuma = analysis.faceLuma {
            if faceLuma < target - 0.05 {
                push += (target - faceLuma) * 1.8
                reason = "脸部提亮"
            } else if faceLuma > target + 0.10 {
                push -= (faceLuma - target - 0.10) * 1.4
                reason = "脸部压暗"
            }
        } else if analysis.brightness < target - 0.08 {
            // B4：无脸场景向场景目标亮度收敛（不只救 <0.30 的极暗）。
            push += (target - 0.08 - analysis.brightness) * 1.2
            reason = "整体提亮"
        } else if analysis.brightness > target + 0.15 {
            push -= (analysis.brightness - target - 0.15) * 1.0
            reason = "整体压暗"
        }

        if analysis.highlightClipping > 0.04 {
            push -= min(0.8, (analysis.highlightClipping - 0.04) * 6)
            reason = "保住高光"
        }

        if mode == .night, analysis.shadowClipping > 0.35 {
            push += 0.2
            reason = "夜色提暗部"
        }

        let raw = mode.exposureBias + Float(push)
        let desired = raw.clamped(to: -2...2)

        guard abs(desired - currentBias) > 0.12 else {
            return Decision(bias: currentBias, changed: false, reason: nil)
        }
        guard now.timeIntervalSince(lastChange) > 1.2 else {
            return Decision(bias: currentBias, changed: false, reason: nil)
        }

        lastChange = now
        let next = currentBias + (desired - currentBias) * 0.55
        return Decision(bias: next, changed: true, reason: reason)
    }

    static func targetLuma(for mode: SceneMode) -> CGFloat {
        switch mode {
        case .portrait, .auto: 0.52
        case .landscape: 0.46
        case .street: 0.48
        case .night: 0.42
        case .food, .pet: 0.50
        }
    }
}
