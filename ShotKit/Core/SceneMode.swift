import CoreGraphics

/// 场景模式 = 一套「大师参数」：题材偏好、主体占比、画幅、曝光倾向、成片风格。
/// `food` / `pet` 是自动模式才能进入的「隐式模式」，不出现在手动选择里。
enum SceneMode: String, CaseIterable, Identifiable {
    case auto
    case portrait
    case landscape
    case street
    case night
    case food
    case pet

    var id: String { rawValue }

    /// 用户手动可选的模式（自动识别的 food/pet 不显示）。
    static var manualCases: [SceneMode] {
        [.auto, .portrait, .landscape, .street, .night]
    }

    var title: String {
        switch self {
        case .auto: "自动"
        case .portrait: "人像"
        case .landscape: "风景"
        case .street: "街拍"
        case .night: "夜景"
        case .food: "美食"
        case .pet: "宠物"
        }
    }

    var symbol: String {
        switch self {
        case .auto: "wand.and.stars"
        case .portrait: "person.crop.circle"
        case .landscape: "mountain.2"
        case .street: "figure.walk"
        case .night: "moon.stars"
        case .food: "fork.knife"
        case .pet: "pawprint"
        }
    }

    var subtitle: String {
        switch self {
        case .auto: "自动识别主体"
        case .portrait: "眼神光 · 半身构图"
        case .landscape: "地平线 · 大景深"
        case .street: "环境人像 · 留白"
        case .night: "手持夜景 · 保留高光"
        case .food: "俯拍特写 · 高光柔"
        case .pet: "抓拍 · 眼神对齐"
        }
    }

    /// 是否优先按人脸构图。
    var prefersFace: Bool {
        switch self {
        case .portrait, .auto, .night: true
        case .landscape, .street, .food, .pet: false
        }
    }

    /// 人脸在最终画幅中的目标高度占比。
    var targetFaceFill: CGFloat {
        switch self {
        case .auto: 0.30
        case .portrait: 0.34
        case .landscape: 0.12
        case .street: 0.20
        case .night: 0.34
        case .food: 0.12
        case .pet: 0.15
        }
    }

    /// 人体 / 显著主体在最终画幅中的目标高度占比。
    var targetBodyFill: CGFloat {
        switch self {
        case .auto: 0.55
        case .portrait: 0.70
        case .landscape: 0.24
        case .street: 0.48
        case .night: 0.66
        case .food: 0.55
        case .pet: 0.50
        }
    }

    var aspect: AspectRatio {
        switch self {
        case .auto, .portrait, .street, .pet: .fourFive
        case .landscape, .night, .food: .threeFour
        }
    }

    /// 曝光补偿。iPhone 的自动曝光本身很准，这里只做「大师倾向」的偏移。
    var exposureBias: Float {
        switch self {
        case .auto, .street: 0
        case .portrait: 0.3
        case .landscape: -0.4
        case .night: 0.7
        case .food: 0.2
        case .pet: 0.2
        }
    }

    /// 场景白平衡目标（B1）：色温 K + 色调偏移，替换固定 6500→6750 硬编码。
    /// night 冷调夜色、food 暖调食欲、portrait 肤色保护。
    /// v63：温限 clamp ≤6600K + tint ±4——防全局暖黄罩（专家二轮 P0-2）。
    var whiteBalance: (temperature: CGFloat, tint: CGFloat) {
        let base: (temperature: CGFloat, tint: CGFloat)
        switch self {
        case .auto, .street: base = (6650, 0)
        case .portrait: base = (6600, 0)
        case .landscape: base = (6400, 0)
        case .night: base = (5500, -4)
        case .food: base = (7200, 6)
        case .pet: base = (6500, 0)
        }
        return (min(base.temperature, 6700), max(min(base.tint, 4), -4))
    }

    var look: LookPreset {
        switch self {
        case .auto, .portrait, .night, .food, .pet: .natural
        case .landscape, .street: .cinematic
        }
    }

    /// 自动变焦的上限。超过这个倍率宁可裁切，也不硬拉画质。
    var maxAutoZoom: CGFloat {
        switch self {
        case .auto: 2.6
        case .portrait: 2.8
        case .landscape: 1.6
        case .street: 2.2
        case .night: 3.0
        case .food: 3.0
        case .pet: 2.8
        }
    }

    /// 该场景需要的分析能力（对标美摄检测能力位掩码，按需裁剪 Vision 请求）。
    /// auto 模式必须全开——它靠这些能力检测场景。
    var requiredCapabilities: AnalysisCapabilities {
        switch self {
        case .auto: return .all
        case .portrait: return [.face, .human, .pose, .quality, .saliency]
        case .landscape: return [.saliency, .horizon, .text, .face]
        case .street: return [.face, .human, .saliency, .horizon, .text]
        case .night: return [.face, .human, .quality, .saliency]
        case .food: return [.saliency, .text, .classify]
        case .pet: return [.saliency, .classify, .face]
        }
    }

    /// 场景参数表（自检页/调试用）：当前场景的全部构图参数一键可读。
    var parameterTable: [(String, String)] {
        [
            ("主体优先级", prefersFace ? "人脸优先" : "显著区优先"),
            ("人脸占比", String(format: "%.0f%%", targetFaceFill * 100)),
            ("主体占比", String(format: "%.0f%%", targetBodyFill * 100)),
            ("画幅", aspect.title),
            ("曝光补偿", String(format: "%+.1f EV", exposureBias)),
            ("风格", look.title),
            ("自动变焦上限", String(format: "%.1fx", maxAutoZoom)),
            ("检测能力", requiredCapabilities.description)
        ]
    }
}
