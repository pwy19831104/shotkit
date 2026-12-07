import Foundation

/// 分析性能策略：热状态 + 实测处理耗时共同决定采样率。
/// 目标是任何热状态下都保住 60fps 预览——「智能」不能以卡顿为代价。
enum AnalysisThrottle {
    struct Policy: Equatable {
        /// 两次分析提交的最小间隔（秒）。
        var frameInterval: TimeInterval
        /// 第二层（姿态/显著性/地平线/文字/人脸质量）隔帧数。
        var poseStride: Int
        /// 场景分类隔帧数；0 = 完全停用。
        var classifyStride: Int
    }

    static func policy(thermal: ProcessInfo.ThermalState,
                       averageProcessing: TimeInterval) -> Policy {
        switch thermal {
        case .critical:
            // 严重发热：只保留主体跟踪，其余全停。
            return Policy(frameInterval: 0.5, poseStride: 4, classifyStride: 0)
        case .serious:
            return Policy(frameInterval: 0.3, poseStride: 3, classifyStride: 0)
        case .fair:
            return Policy(frameInterval: 0.2, poseStride: 2, classifyStride: 40)
        case .nominal:
            // 即使不热，单帧处理超预算也要自动降频（老机型）。
            if averageProcessing > 0.15 {
                return Policy(frameInterval: 0.25, poseStride: 2, classifyStride: 40)
            }
            return Policy(frameInterval: 0.12, poseStride: 2, classifyStride: 20)
        @unknown default:
            return Policy(frameInterval: 0.2, poseStride: 2, classifyStride: 40)
        }
    }
}
