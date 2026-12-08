import CoreGraphics
import Foundation

/// 「决定性瞬间」检测：人脸质量 × 画面锐度做滑动窗口峰值。
/// 峰值出现时 UI 提示；开启自动捕捉时触发一次快门（冷却防连拍）。
struct MomentState: Equatable {
    /// 当前瞬间质量 0...1。
    var quality: CGFloat = 0
    /// 当前帧是近窗口内的峰值。
    var isPeak: Bool = false
    /// 刚触发自动捕捉。
    var captured: Bool = false
}

struct MomentDetector {
    var window: TimeInterval = 1.5
    /// v57：阈值 0.72 → 0.58（真实场景可达；min 组合太苛刻导致「自动抓拍没反应」）。
    var threshold: CGFloat = 0.58
    var captureCooldown: TimeInterval = 2.5
    var autoCaptureEnabled = false

    private var samples: [(time: TimeInterval, quality: CGFloat)] = []
    private var lastCapture = Date.distantPast

    mutating func reset() {
        samples.removeAll()
        lastCapture = .distantPast
    }

    mutating func update(faceQuality: CGFloat?,
                         sharpness: CGFloat,
                         smile: CGFloat? = nil,
                         eyeOpen: CGFloat? = nil,
                         stability: CGFloat = 1.0,
                         now: TimeInterval) -> MomentState {
        // 质量 = 人脸 × 0.6 + 锐度 × 0.4（v57：min 组合太苛刻，改为加权——
        // 人脸质量重要但锐度不必同等严苛，否则真实场景几乎不触发）。
        // 没人脸时锐度权重打折，避免纯风景频繁触发。
        var quality: CGFloat = faceQuality.map { $0 * 0.6 + sharpness * 0.4 } ?? sharpness * 0.6
        // 表情信号（若有）：微笑/睁眼提升决定性瞬间权重。
        if smile != nil || eyeOpen != nil {
            quality = ExpressionSignal.blended(base: quality, smile: smile, eyeOpen: eyeOpen)
        }
        // v54：手抖抑制——低稳定度打折瞬间质量（模糊瞬间不触发）。
        quality *= 0.6 + 0.4 * min(max(stability, 0), 1)

        samples.removeAll { now - $0.time > window }
        samples.append((now, quality))

        let best = samples.map(\.quality).max() ?? 0
        let isPeak = quality > 0.05 && quality >= best && quality >= threshold

        var captured = false
        if isPeak,
           autoCaptureEnabled,
           now - lastCapture.timeIntervalSince1970 > captureCooldown {
            captured = true
            lastCapture = Date(timeIntervalSince1970: now)
        }

        return MomentState(quality: quality, isPeak: isPeak, captured: captured)
    }
}
