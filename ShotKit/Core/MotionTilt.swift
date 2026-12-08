import CoreMotion
import Foundation

/// 水平仪信号平滑：EMA 低通 + 死区。静止时滤噪声（稳）、转动时快速跟随（灵）。
struct TiltSmoother {
    private(set) var smoothed: CGFloat?
    let emaAlpha: CGFloat
    let deadbandDegrees: CGFloat

    init(emaAlpha: CGFloat = 0.35, deadbandDegrees: CGFloat = 0.1) {
        self.emaAlpha = emaAlpha
        self.deadbandDegrees = deadbandDegrees
    }

    /// 输入新角度，返回应展示的值；死区内返回 nil（不更新 UI，消除微抖）。
    mutating func update(_ degrees: CGFloat) -> CGFloat? {
        guard let previous = smoothed else {
            smoothed = degrees
            return degrees
        }
        let candidate = previous + (degrees - previous) * emaAlpha
        guard abs(candidate - previous) >= deadbandDegrees else { return nil }
        smoothed = candidate
        return candidate
    }

    mutating func reset() { smoothed = nil }
}

/// 陀螺仪水平：暗光下视觉地平线检测不到时，用设备姿态兜底。
/// 竖持拍摄时画面倾斜角 = -attitude.roll（绕设备 X 轴，符号需真机确认）。
final class MotionTiltProvider {
    private let motion = CMMotionManager()
    private var smoother = TiltSmoother()
    private(set) var rollDegrees: CGFloat?
    private(set) var pitchDegrees: CGFloat?

    var onUpdate: ((CGFloat) -> Void)?
    /// C1：俯仰角更新（正 = 俯拍，镜头向下）。
    var onPitchUpdate: ((CGFloat) -> Void)?

    func start() {
        guard motion.isDeviceMotionAvailable else { return }
        // 60Hz 采样跟手（v45：10Hz 时水平仪跳动滞后）；稳靠 EMA+死区。
        motion.deviceMotionUpdateInterval = 1.0 / 60.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            let degrees = Self.angle(fromRoll: CGFloat(data.attitude.roll))
            guard let smoothed = self.smoother.update(degrees) else { return }
            self.rollDegrees = smoothed
            self.onUpdate?(smoothed)
            let pitch = Self.pitch(fromPitch: CGFloat(data.attitude.pitch))
            self.pitchDegrees = pitch
            self.onPitchUpdate?(pitch)
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        smoother.reset()
    }

    /// 设备 roll（弧度）→ 画面倾斜角（度）。与视觉地平线约定一致：正 = 向左倾。
    static func angle(fromRoll radians: CGFloat) -> CGFloat {
        -radians * 180 / .pi
    }

    /// 设备 pitch（弧度）→ 俯仰角（度）。正 = 俯拍（镜头向下）。
    static func pitch(fromPitch radians: CGFloat) -> CGFloat {
        radians * 180 / .pi
    }
}

enum HorizonFusion {
    /// 视觉地平线优先；缺失时用陀螺仪兜底。
    static func pick(visual: CGFloat?, motion: CGFloat?) -> CGFloat? {
        visual ?? motion
    }
}
