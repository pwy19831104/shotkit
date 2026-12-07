import CoreGraphics

/// 一次拍摄给三种大师构图，用户点选，而非强制一种裁切。
enum CropVariant: String, CaseIterable, Identifiable {
    case safety
    case closeUp
    case room

    var id: String { rawValue }

    var title: String {
        switch self {
        case .safety: "安全构图"
        case .closeUp: "冲击力特写"
        case .room: "环境留白"
        }
    }

    var symbol: String {
        switch self {
        case .safety: "checkmark.seal"
        case .closeUp: "viewfinder"
        case .room: "rectangle.dashed"
        }
    }

    /// 主体目标占比的倍率。特写更紧、留白更松。
    var fillMultiplier: CGFloat {
        switch self {
        case .safety: 1.0
        case .closeUp: 1.35
        case .room: 0.65
        }
    }
}
