import CoreGraphics

/// 场景模式 = 一套「大师参数」：题材偏好、主体占比、画幅、曝光倾向、成片风格。
enum SceneMode: String, CaseIterable, Identifiable {
    case auto
    case portrait
    case landscape
    case street
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "自动"
        case .portrait: "人像"
        case .landscape: "风景"
        case .street: "街拍"
        case .night: "夜景"
        }
    }

    var symbol: String {
        switch self {
        case .auto: "wand.and.stars"
        case .portrait: "person.crop.circle"
        case .landscape: "mountain.2"
        case .street: "figure.walk"
        case .night: "moon.stars"
        }
    }

    var subtitle: String {
        switch self {
        case .auto: "自动识别主体"
        case .portrait: "眼神光 · 半身构图"
        case .landscape: "地平线 · 大景深"
        case .street: "环境人像 · 留白"
        case .night: "手持夜景 · 保留高光"
        }
    }

    /// 是否优先按人脸构图。
    var prefersFace: Bool {
        switch self {
        case .portrait, .auto, .night: true
        case .landscape, .street: false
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
        }
    }

    var aspect: AspectRatio {
        switch self {
        case .auto: .fourFive
        case .portrait: .fourFive
        case .landscape: .threeFour
        case .street: .fourFive
        case .night: .threeFour
        }
    }

    /// 曝光补偿。iPhone 的自动曝光本身很准，这里只做「大师倾向」的偏移。
    var exposureBias: Float {
        switch self {
        case .auto: 0
        case .portrait: 0.3
        case .landscape: -0.4
        case .street: 0
        case .night: 0.7
        }
    }

    var look: LookPreset {
        switch self {
        case .auto, .portrait, .night: .natural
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
        }
    }
}
