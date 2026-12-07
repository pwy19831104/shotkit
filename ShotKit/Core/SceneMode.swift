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
}
