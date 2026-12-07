import CoreGraphics

/// 景别。大师取景的核心单位：主体该占画面多大，决定了「这是什么镜头」。
enum ShotSize: String, CaseIterable, Identifiable {
    case extremeCloseUp
    case closeUp
    case mediumCloseUp
    case mediumShot
    case fullShot
    case wideShot

    var id: String { rawValue }

    var title: String {
        switch self {
        case .extremeCloseUp: "大特写"
        case .closeUp: "特写"
        case .mediumCloseUp: "半身"
        case .mediumShot: "中景"
        case .fullShot: "全身"
        case .wideShot: "远景"
        }
    }

    var english: String {
        switch self {
        case .extremeCloseUp: "ECU"
        case .closeUp: "CU"
        case .mediumCloseUp: "MCU"
        case .mediumShot: "MS"
        case .fullShot: "FS"
        case .wideShot: "WS"
        }
    }

    var symbol: String {
        switch self {
        case .extremeCloseUp: "person.crop.circle"
        case .closeUp: "person.crop.square"
        case .mediumCloseUp: "person.fill"
        case .mediumShot: "figure.stand"
        case .fullShot: "figure.walk"
        case .wideShot: "mountain.2"
        }
    }

    /// 由主体在最终画幅中的高度占比反推景别。
    static func from(fill: CGFloat, isFace: Bool) -> ShotSize {
        if isFace {
            switch fill {
            case 0.62...: return .extremeCloseUp
            case 0.40..<0.62: return .closeUp
            case 0.24..<0.40: return .mediumCloseUp
            case 0.14..<0.24: return .mediumShot
            case 0.08..<0.14: return .fullShot
            default: return .wideShot
            }
        }
        switch fill {
        case 0.70...: return .fullShot
        case 0.45..<0.70: return .mediumShot
        default: return .wideShot
        }
    }
}
