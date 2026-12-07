import Foundation
import CoreGraphics

/// 按机型分档（P0-②）：硬件探测信号由 UI 层注入（uname 机型字符串），
/// 分档与策略表是纯函数，可模拟器完整单测。
enum DeviceClass: Int, Comparable, CustomStringConvertible {
    case low = 0    // A11 及更早 / SE：保守策略
    case mid = 1    // A12–A15：标准
    case high = 2   // A16+：激进（多帧、高采样）

    static func < (lhs: DeviceClass, rhs: DeviceClass) -> Bool { lhs.rawValue < rhs.rawValue }

    var description: String {
        switch self {
        case .low: return "入门"
        case .mid: return "标准"
        case .high: return "旗舰"
        }
    }

    /// 每档镜头/性能策略表（单一数据源，诊断页展示）。
    var profile: DeviceProfile {
        switch self {
        case .low:
            return DeviceProfile(deviceClass: .low,
                                 zoomStops: [1],
                                 bracketDefault: false,
                                 analysisInterval: 0.3,
                                 burstCapacity: 5)
        case .mid:
            return DeviceProfile(deviceClass: .mid,
                                 zoomStops: [0.5, 1, 2],
                                 bracketDefault: true,
                                 analysisInterval: 0.2,
                                 burstCapacity: 8)
        case .high:
            return DeviceProfile(deviceClass: .high,
                                 zoomStops: [0.5, 1, 2, 5],
                                 bracketDefault: true,
                                 analysisInterval: 0.12,
                                 burstCapacity: 12)
        }
    }
}

/// 机型档位策略：变焦档位 / HDR 默认 / 分析采样率 / 连拍容量。
struct DeviceProfile: Equatable {
    let deviceClass: DeviceClass
    let zoomStops: [CGFloat]
    let bracketDefault: Bool
    let analysisInterval: TimeInterval
    let burstCapacity: Int

    /// 机型字符串（如 "iPhone17,1"）→ 分档。
    /// iPhoneXX,Y 的 XX 主版本：11=XS(A12) … 17=16 系列(A18)。
    static func classify(_ modelIdentifier: String) -> DeviceClass {
        let head = modelIdentifier.split(separator: ",").first.map(String.init) ?? ""
        guard head.hasPrefix("iPhone"),
              let major = Int(head.dropFirst("iPhone".count)) else {
            return .mid  // 模拟器/未知机型：标准档
        }
        switch major {
        case ...11: return .low     // 6s/7/8/X (A9–A11)
        case 12...15: return .mid   // XS…14 (A12–A15)
        default: return .high       // 15+ (A16+)
        }
    }

    static func profile(for modelIdentifier: String) -> DeviceProfile {
        classify(modelIdentifier).profile
    }
}
