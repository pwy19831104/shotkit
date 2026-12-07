import Foundation

/// 设备分级门控（对标美摄 AdvancedBuffingSkin4 仅高 CPU 机型展示）。
/// 用「实测 Vision 处理耗时 + 热状态」判断重活是否值得开——不做硬件探测。
enum DeviceTier {
    /// HDR 三连拍可用性：热状态不能严重，处理耗时不能超预算。
    static func supportsBracket(averageProcessing: TimeInterval,
                                thermal: ProcessInfo.ThermalState) -> Bool {
        switch thermal {
        case .critical, .serious:
            // 发热严重：任何重活都不开。
            return false
        case .fair:
            // 微热：只有机器够快才开。
            return averageProcessing <= 0.20
        case .nominal:
            return averageProcessing <= 0.30
        @unknown default:
            return true
        }
    }
}

/// 渲染熔断器：连续失败超过阈值后打开熔断（跳过裁切/融合直接存原图），
/// 成功一次即恢复；时间窗口外失败自动清零（偶发失败不累计）。
struct RenderHealth {
    static let failureLimit = 3
    static let window: TimeInterval = 30

    private(set) var recentFailures = 0
    private var windowStart: Date?
    private(set) var isOpen = false

    /// 记录一次失败。返回是否触发熔断。
    @discardableResult
    mutating func recordFailure(now: Date = Date()) -> Bool {
        if let start = windowStart {
            if now.timeIntervalSince(start) > Self.window {
                windowStart = now
                recentFailures = 0
            }
        } else {
            windowStart = now
        }
        recentFailures += 1
        isOpen = recentFailures >= Self.failureLimit
        return isOpen
    }

    /// 成功一次即复位。
    mutating func recordSuccess() {
        recentFailures = 0
        windowStart = nil
        isOpen = false
    }
}
