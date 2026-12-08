import CoreGraphics
import Foundation

/// 一帧画面的「导演情报」。所有矩形都已转成左上角原点、按画面宽高归一化。
struct FrameAnalysis {
    /// 竖屏方向下的画面尺寸（像素）。
    var imageSize: CGSize = CGSize(width: 1080, height: 1920)
    var face: CGRect?
    /// 画面内全部人脸（按面积降序）。
    var faces: [CGRect] = []
    /// 文字区域（归一化，左上原点）。裁切时必须保护，切字是低级错误。
    var textRegions: [CGRect] = []
    var person: CGRect?
    var salient: CGRect?
    /// 双眼连线中点，归一化坐标。
    var eyeCenter: CGPoint?
    /// 人脸偏航角（弧度）；正负表示看向画面哪一侧。
    var faceYaw: CGFloat?
    /// 人体姿态关键点。
    var bodyPose: BodyPose?
    /// 地平线倾角，单位为度。正值代表画面向左倾。
    var horizonAngle: CGFloat?
    /// 地平线位置，0 = 画面顶部。
    var horizonRow: CGFloat?
    /// 竖直对称性 0...1，高 = 对称场景（建筑/倒影）。
    var symmetry: CGFloat?
    /// 引导线主方向（道路/栏杆/建筑边缘）。
    var leadingLine: LeadingLine?
    /// 平均亮度 0...1。
    var brightness: CGFloat = 0.5
    /// 亮度标准差，用来判断画面是否「发灰」。
    var contrast: CGFloat = 0.2
    /// 脸部平均亮度，用于主体加权测光。
    var faceLuma: CGFloat?
    /// 高光 / 暗部裁切比例 0...1。
    var highlightClipping: CGFloat = 0
    var shadowClipping: CGFloat = 0
    /// 梯度清晰度 0...1，<0.15 视为偏软。
    var sharpness: CGFloat = 0
    /// 人脸拍摄质量 0...1（Vision faceCaptureQuality），决定性瞬间用。
    var faceQuality: CGFloat?
    /// v68：微笑/睁眼评分（Vision 面部地标提取），决定性瞬间表情信号。
    var smileScore: CGFloat?
    var eyeOpenScore: CGFloat?
    /// 最近一次场景分类的前 N 个标签。
    var sceneLabels: [(identifier: String, confidence: CGFloat)] = []
    /// 帧采集时刻（CFAbsoluteTime），快门时校验新鲜度用。
    var capturedAt: TimeInterval = 0
    var processingTime: TimeInterval = 0

    var primarySubject: CGRect? {
        face ?? bodyPose?.extent ?? person ?? salient
    }

    var imageAspect: CGFloat {
        guard imageSize.height > 0 else { return 9.0 / 16.0 }
        return imageSize.width / imageSize.height
    }
}
