import Foundation
import CoreGraphics

/// 帧间检测框跟踪（对标美摄检测+跟踪混合策略：全量 Vision 检测隔帧跑，
/// 中间帧用便宜的框匹配跟踪兜底，减少请求次数、保持构图平滑）。
/// 纯逻辑、无 Vision 依赖，可在模拟器完整单测。
struct TrackedSubject: Equatable {
    let id: Int
    var box: CGRect          // 归一化坐标 (0...1)
    var confidence: Float
    var velocity: CGVector   // 每帧位移（归一化）
    var lastSeenFrame: Int
}

struct BoxTracker {
    private(set) var tracks: [TrackedSubject] = []
    private var nextID = 1
    private var frameIndex = 0

    let maxDisappearFrames: Int   // 消失多少帧后彻底删除
    let matchThreshold: CGFloat   // 跟踪-检测 IoU 匹配阈值
    let extrapolateFrames: Int    // 无检测时最多外推多少帧
    let emaSmoothing: CGFloat     // 位置 EMA 平滑（0 = 不平滑）

    init(maxDisappearFrames: Int = 8,
         matchThreshold: CGFloat = 0.3,
         extrapolateFrames: Int = 3,
         emaSmoothing: CGFloat = 0.35) {
        self.maxDisappearFrames = maxDisappearFrames
        self.matchThreshold = matchThreshold
        self.extrapolateFrames = extrapolateFrames
        self.emaSmoothing = emaSmoothing
    }

    /// 输入当前帧检测框（可含置信度），返回带稳定 ID 的跟踪结果。
    /// 匹配贪心按 IoU；未匹配的跟踪按速度外推（限 extrapolateFrames 帧），
    /// 之后保留等待重匹配，直到 maxDisappearFrames 后删除。
    mutating func update(detections: [(box: CGRect, confidence: Float)]) -> [TrackedSubject] {
        frameIndex += 1

        var unmatchedDetections = Array(detections.indices)
        var matchedTrackIndices = Set<Int>()

        // 1. 贪心 IoU 匹配
        var pending = true
        while pending {
            pending = false
            var best: (iou: CGFloat, track: Int, detection: Int)?
            for t in tracks.indices where !matchedTrackIndices.contains(t) {
                for d in unmatchedDetections {
                    let score = BoxTracker.iou(tracks[t].box, detections[d].box)
                    if score >= matchThreshold && (best == nil || score > best!.iou) {
                        best = (score, t, d)
                        pending = true
                    }
                }
            }
            if let match = best {
                matchedTrackIndices.insert(match.track)
                unmatchedDetections.removeAll { $0 == match.detection }
            }
        }

        // 2. 更新已匹配的跟踪（EMA 平滑 + 速度估计）
        for t in tracks.indices where matchedTrackIndices.contains(t) {
            // 找到对应 detection（重跑一遍匹配，数量小无妨）
            var matchedBox: CGRect?
            var matchedConfidence: Float = 0
            for d in detections.indices {
                let score = BoxTracker.iou(tracks[t].box, detections[d].box)
                if score >= matchThreshold && (matchedBox == nil ||
                    score > BoxTracker.iou(matchedBox!, detections[d].box)) {
                    matchedBox = detections[d].box
                    matchedConfidence = detections[d].confidence
                }
            }
            guard let box = matchedBox else { continue }
            let oldBox = tracks[t].box
            let newBox = CGRect(x: oldBox.origin.x + (box.origin.x - oldBox.origin.x) * (1 - emaSmoothing),
                                y: oldBox.origin.y + (box.origin.y - oldBox.origin.y) * (1 - emaSmoothing),
                                width: oldBox.width + (box.width - oldBox.width) * (1 - emaSmoothing),
                                height: oldBox.height + (box.height - oldBox.height) * (1 - emaSmoothing))
            tracks[t].velocity = CGVector(dx: newBox.midX - oldBox.midX,
                                          dy: newBox.midY - oldBox.midY)
            tracks[t].box = newBox
            tracks[t].confidence = matchedConfidence
            tracks[t].lastSeenFrame = frameIndex
        }

        // 3. 未匹配跟踪：外推（限帧数），之后保留等重匹配
        for t in tracks.indices where !matchedTrackIndices.contains(t) {
            let missing = frameIndex - tracks[t].lastSeenFrame
            if missing <= extrapolateFrames, tracks[t].velocity != .zero {
                tracks[t].box = tracks[t].box.offsetBy(dx: tracks[t].velocity.dx,
                                                       dy: tracks[t].velocity.dy)
            }
        }

        // 4. 删除长期消失的跟踪
        tracks.removeAll { frameIndex - $0.lastSeenFrame > maxDisappearFrames }

        // 5. 未匹配检测：新建跟踪
        for d in unmatchedDetections {
            tracks.append(TrackedSubject(id: nextID,
                                         box: detections[d].box,
                                         confidence: detections[d].confidence,
                                         velocity: .zero,
                                         lastSeenFrame: frameIndex))
            nextID += 1
        }

        return tracks.sorted { $0.id < $1.id }
    }

    /// 两个归一化矩形的 IoU。
    static func iou(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        guard !intersection.isNull, !intersection.isEmpty else { return 0 }
        let union = a.width * a.height + b.width * b.height - intersection.width * intersection.height
        guard union > 0 else { return 0 }
        return intersection.width * intersection.height / union
    }
}
