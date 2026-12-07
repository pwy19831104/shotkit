import CoreMotion
import Foundation

/// 陀螺仪水平：暗光下视觉地平线检测不到时，用设备姿态兜底。
/// 竖持拍摄时画面倾斜角 = -attitude.roll（绕设备 X 轴，符号需真机确认）。
final class MotionTiltProvider {
    private let motion = CMMotionManager()
    private(set) var rollDegrees: CGFloat?

    var onUpdate: ((CGFloat) -> Void)?

    func start() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            let degrees = Self.angle(fromRoll: CGFloat(data.attitude.roll))
            self.rollDegrees = degrees
            self.onUpdate?(degrees)
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
    }

    /// 设备 roll（弧度）→ 画面倾斜角（度）。与视觉地平线约定一致：正 = 向左倾。
    static func angle(fromRoll radians: CGFloat) -> CGFloat {
        -radians * 180 / .pi
    }
}

enum HorizonFusion {
    /// 视觉地平线优先；缺失时用陀螺仪兜底。
    static func pick(visual: CGFloat?, motion: CGFloat?) -> CGFloat? {
        visual ?? motion
    }
}
