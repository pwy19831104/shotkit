import Foundation

/// 手动曝光锁定策略（P0-④）：「关掉自动构图时保留手动曝光锁定」。
/// 状态机：锁一旦激活，任何自动调整（含自动构图/场景切换）都不得覆盖；
/// 开/关自动构图不改变锁状态；只有用户显式解锁才清除。
struct ExposureLockPolicy: Equatable {
    enum Lock: Equatable {
        case unlocked
        case locked
    }

    /// 自动构图开关（false = 手动模式）。
    private(set) var autoCompositionEnabled: Bool
    private(set) var lock: Lock = .unlocked

    init(autoCompositionEnabled: Bool = true) {
        self.autoCompositionEnabled = autoCompositionEnabled
    }

    /// 用户长按锁定 AE/AF。
    mutating func lockExposure() { lock = .locked }

    /// 用户点按解锁。
    mutating func unlockExposure() { lock = .unlocked }

    /// 自动构图/场景切换是否被允许调整曝光与对焦。
    /// 锁定时一律拒绝——即使自动构图开着。
    var autoAdjustmentAllowed: Bool { lock == .unlocked }

    /// 切换自动构图开关（自动⇄手动模式）。
    /// 锁必须保留：手动模式下锁定的曝光在切回自动后继续有效。
    mutating func setAutoComposition(_ enabled: Bool) {
        autoCompositionEnabled = enabled
    }
}
