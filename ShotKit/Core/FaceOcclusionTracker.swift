import CoreGraphics
import Foundation

/// 人脸遮挡追踪（对标美摄 AI Face Occlusion）：手/杯子/帽檐遮挡人脸时，
/// face 框会突变（IoU 骤降 + 面积骤减）。突变 + 持续异常 2 帧 → 遮挡窗口 1 秒，
/// 期间构图降级用人体/显著性框；窗口内面积恢复到遮挡前基准 70% 以上连续 2 帧 → 提前解除。
struct FaceOcclusionTracker {
    private(set) var isOccluded = false

    private var lastRect: CGRect?
    /// 遮挡触发瞬间锁定的面积基准（仅用于恢复判定，独立于嫌疑判定生命周期）。
    private var preOcclusionArea: CGFloat?
    /// 嫌疑判定基准（突变前的面积）。
    private var abnormalArea: CGFloat?
    private var abnormalFrames = 0
    private var recoveredFrames = 0
    private var occlusionUntil = Date.distantPast

    /// 更新一帧人脸框，返回是否处于遮挡状态。
    mutating func update(face: CGRect?, now: Date = Date()) -> Bool {
        guard let face else {
            // 无脸：保持窗口状态（窗口内无脸也算遮挡期，避免闪烁）
            lastRect = nil
            abnormalFrames = 0
            abnormalArea = nil
            isOccluded = now < occlusionUntil
            return isOccluded
        }

        if let last = lastRect {
            let ioU = Self.overlap(last, face)
            let jumped = ioU < 0.08 && face.area < last.area * 0.5

            // 1. 异常判定：突变进入嫌疑，嫌疑期内持续异常继续计数。
            if jumped {
                abnormalArea = abnormalArea ?? last.area
                abnormalFrames += 1
            } else if let baseline = abnormalArea, face.area < baseline * 0.6 {
                abnormalFrames += 1
            } else {
                abnormalFrames = 0
                abnormalArea = nil
            }

            if abnormalFrames >= 2 {
                occlusionUntil = now.addingTimeInterval(1.0)
                preOcclusionArea = abnormalArea
                abnormalFrames = 0
                abnormalArea = nil
            }

            // 2. 恢复判定：窗口内面积回到遮挡前基准 70% 以上连续 2 帧 → 提前解除。
            if now < occlusionUntil, let baseline = preOcclusionArea, face.area > baseline * 0.7 {
                recoveredFrames += 1
                if recoveredFrames >= 2 {
                    occlusionUntil = now
                    recoveredFrames = 0
                    preOcclusionArea = nil
                }
            } else {
                recoveredFrames = 0
            }
        }

        lastRect = face
        isOccluded = now < occlusionUntil
        if !isOccluded {
            preOcclusionArea = nil
            recoveredFrames = 0
        }
        return isOccluded
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        guard !intersection.isNull, !intersection.isEmpty else { return 0 }
        let interArea = intersection.width * intersection.height
        let unionArea = a.width * a.height + b.width * b.height - interArea
        return unionArea > 0 ? interArea / unionArea : 0
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
