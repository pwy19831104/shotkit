import Foundation

/// 分析能力位掩码（对标美摄 HUMAN_DETECTION_FEATURE_* 声明式能力开关）。
/// 按场景/热状态动态裁剪 Vision 请求集合——「声明需要什么」而非「按固定节奏全跑」。
struct AnalysisCapabilities: OptionSet, CustomStringConvertible {
    let rawValue: Int

    static let face = AnalysisCapabilities(rawValue: 1 << 0)
    static let human = AnalysisCapabilities(rawValue: 1 << 1)
    static let pose = AnalysisCapabilities(rawValue: 1 << 2)
    static let saliency = AnalysisCapabilities(rawValue: 1 << 3)
    static let horizon = AnalysisCapabilities(rawValue: 1 << 4)
    static let text = AnalysisCapabilities(rawValue: 1 << 5)
    static let quality = AnalysisCapabilities(rawValue: 1 << 6)
    static let classify = AnalysisCapabilities(rawValue: 1 << 7)
    static let tracking = AnalysisCapabilities(rawValue: 1 << 8)

    static let all: AnalysisCapabilities = [
        .face, .human, .pose, .saliency, .horizon, .text, .quality, .classify, .tracking
    ]

    var description: String {
        var names: [String] = []
        if contains(.face) { names.append("人脸") }
        if contains(.human) { names.append("人体") }
        if contains(.pose) { names.append("姿态") }
        if contains(.saliency) { names.append("显著性") }
        if contains(.horizon) { names.append("地平线") }
        if contains(.text) { names.append("文字") }
        if contains(.quality) { names.append("质量") }
        if contains(.classify) { names.append("分类") }
        if contains(.tracking) { names.append("跟踪") }
        return names.isEmpty ? "无" : names.joined(separator: "/")
    }
}
