import Foundation

/// 用户构图偏好学习（对标美摄「逻辑回归偏好学习」的轻量版）。
/// 信号来自用户对构图变体的选择：选特写 → 偏好紧凑；选留白 → 偏好宽松。
/// 用 EMA 平滑 + UserDefaults 持久化，端侧零模型成本。
enum PreferenceSignal {
    case closeUpChosen
    case safetyChosen
    case roomChosen
}

final class PreferenceLearner {
    /// 留白偏好 0...1。0 = 紧凑特写，1 = 环境留白，0.5 = 中性。
    private(set) var padding: CGFloat

    private let store: UserDefaults
    private let key = "shotkit.preference.padding"

    init(store: UserDefaults = .standard) {
        self.store = store
        if store.object(forKey: key) != nil {
            padding = CGFloat(store.double(forKey: key)).clamped(to: 0...1)
        } else {
            padding = 0.5
        }
    }

    /// 记录一次选择并持久化。
    @discardableResult
    func record(_ signal: PreferenceSignal) -> CGFloat {
        let delta: CGFloat
        switch signal {
        case .closeUpChosen: delta = -0.15
        case .roomChosen: delta = +0.15
        case .safetyChosen: delta = 0.05 // 选安全方案轻微回归中性
        }
        padding = (padding + delta).clamped(to: 0...1)
        store.set(Double(padding), forKey: key)
        return padding
    }

    /// 映射到主体占比倍率：1.15（紧凑，主体占比更大）...0.85（留白，占比更小）。
    var fillAdjustment: CGFloat {
        1.15 - 0.30 * padding
    }

    var styleName: String {
        switch padding {
        case ..<0.4: "紧凑特写"
        case 0.4..<0.6: "均衡构图"
        default: "环境留白"
        }
    }
}
