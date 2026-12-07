import CoreGraphics

/// 输出画幅。数值均为「宽 / 高」，因此竖拍时都小于 1。
enum AspectRatio: String, CaseIterable, Identifiable, Codable {
    case fourFive
    case threeFour
    case twoThree
    case oneOne
    case nineSixteen

    var id: String { rawValue }

    var value: CGFloat {
        switch self {
        case .fourFive: 4.0 / 5.0
        case .threeFour: 3.0 / 4.0
        case .twoThree: 2.0 / 3.0
        case .oneOne: 1
        case .nineSixteen: 9.0 / 16.0
        }
    }

    var title: String {
        switch self {
        case .fourFive: "4:5"
        case .threeFour: "3:4"
        case .twoThree: "2:3"
        case .oneOne: "1:1"
        case .nineSixteen: "9:16"
        }
    }

    var next: AspectRatio {
        let all = AspectRatio.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }
}
