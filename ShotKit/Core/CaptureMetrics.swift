import Foundation

/// 拍摄指标快照（专家 P2-8「建立客观 gate」）：
/// 每张拍摄采集全部可量化指标——反射残留/色温/高光暗部裁切/主体占比/
/// 遮挡占比/几何偏差/halo 过冲 + 算法版本，支持配对回归与人工盲评。
struct CaptureMetrics: Codable, Equatable {
    var version: String
    var reflectionSuspicion: Double
    var whiteBalanceTarget: Double
    var highlightClipping: Double
    var shadowClipping: Double
    var subjectFillRatio: Double
    var occlusionRatio: Double
    var rollDegrees: Double?
    var haloOvershoot: Double
    var capturedAt: Date

    /// 客观 gate 摘要（诊断页展示用）。
    var summary: String {
        var parts: [String] = [
            "版本 \(version)",
            String(format: "反射 %.0f%%", reflectionSuspicion * 100),
            String(format: "色温 %.0fK", whiteBalanceTarget),
            String(format: "高光裁切 %.1f%%", highlightClipping * 100),
            String(format: "暗部裁切 %.1f%%", shadowClipping * 100),
            String(format: "主体占比 %.0f%%", subjectFillRatio * 100),
            String(format: "遮挡 %.0f%%", occlusionRatio * 100)
        ]
        if let roll = rollDegrees {
            parts.append(String(format: "水平 %.1f°", roll))
        }
        return parts.joined(separator: " · ")
    }
}
