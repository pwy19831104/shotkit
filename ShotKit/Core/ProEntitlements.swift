import Foundation

/// Pro 权益单一数据源（P2，对标 FluxKit ProFeature 模式）：
/// 付费墙 / 权益对照页 / 功能门控都读这一处，不散落硬编码。
/// StoreKit 购买接入在真机验收阶段完成，本层为纯逻辑可单测。
enum ProEntitlements {
    /// 免费可用的内置风格数量（LookPreset 前 N 个：自然/电影）。
    static let freeLookCount = 2
    /// 批量处理张数上限。
    static let batchLimitFree = 3
    static let batchLimitPro = 20
    /// 作品库容量上限。
    static let libraryLimitFree = 100
    static let libraryLimitPro = 1000

    /// 风格是否免费可用（按 LookPreset.allCases 索引）。
    static func isLookFree(index: Int) -> Bool { index < freeLookCount }

    /// 有效批量上限。
    static func effectiveBatchLimit(isPro: Bool) -> Int {
        isPro ? batchLimitPro : batchLimitFree
    }

    /// 有效作品库容量上限。
    static func effectiveLibraryLimit(isPro: Bool) -> Int {
        isPro ? libraryLimitPro : libraryLimitFree
    }

    /// 权益对照表（付费墙/设置页 UI 数据源）。
    struct Tier: Equatable, Identifiable {
        let id: String
        let name: String
        let features: [String]
    }

    static let freeTier = Tier(id: "free", name: "免费", features: [
        "自然、电影两款内置风格",
        "批量处理 \(batchLimitFree) 张",
        "作品库 \(libraryLimitFree) 张"
    ])

    static let proTier = Tier(id: "pro", name: "Pro", features: [
        "全部风格：胶片/黑白/硬调 + 商店 LUT",
        "批量处理 \(batchLimitPro) 张",
        "作品库 \(libraryLimitPro) 张",
        "持续更新的订阅专属新风格"
    ])

    static let tiers: [Tier] = [freeTier, proTier]
}
