import Foundation
import CoreGraphics

/// 角度建议引擎（C1）：场景语义 + 当前俯仰角 → 专业拍摄角度指导。
/// 俯仰角正 = 俯拍（镜头向下），负 = 仰拍。纯逻辑可单测。
enum AngleAdvisor {
    /// 场景的目标俯仰角（度）。
    static func targetPitch(for mode: SceneMode) -> CGFloat {
        switch mode {
        case .food: return 45            // 俯拍 45° 美食标准机位
        case .landscape: return -10      // 微仰（含建筑纵深感）
        case .portrait, .street, .pet, .night, .auto: return 0  // 眼平/平视
        }
    }

    /// 当前俯仰角与目标的差距 → 具体指导文案。
    static func advice(for mode: SceneMode, currentPitch: CGFloat) -> String {
        let target = targetPitch(for: mode)
        let delta = target - currentPitch

        // v74：角度差过大说明场景模式假设与实际拍摄不符（如风景模式拍键盘特写），
        // 抑制建议，避免「抬高 97°」这类荒谬引导（真机反馈）。
        guard abs(delta) <= 30 else { return "" }

        if abs(delta) <= 8 {
            switch mode {
            case .food: return "俯拍 45° 到位，保持机位"
            case .landscape: return "仰角到位，构图突出纵深"
            default: return "机位水平，构图稳定"
            }
        }
        if delta > 0 {
            switch mode {
            case .food: return String(format: "镜头再俯低 %.0f°（美食俯拍 45°）", abs(delta))
            case .landscape: return String(format: "镜头再俯低 %.0f°（微仰角）", abs(delta))
            default: return String(format: "镜头再俯低 %.0f° 至平视", abs(delta))
            }
        } else {
            switch mode {
            case .landscape: return String(format: "镜头抬高 %.0f°（微仰凸显纵深）", abs(delta))
            default: return String(format: "镜头抬高 %.0f° 至平视（眼平机位）", abs(delta))
            }
        }
    }
}
