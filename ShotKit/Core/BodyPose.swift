import CoreGraphics

/// 人体关节（归一化、左上原点）。
/// 景别不是「主体多大」，而是「画面从哪儿切开身体」——这是大师和滤镜的区别。
struct BodyPose: Equatable {
    enum Joint: String, CaseIterable {
        case nose, neck, root
        case leftEye, rightEye, leftEar, rightEar
        case leftShoulder, rightShoulder
        case leftHip, rightHip
        case leftKnee, rightKnee
        case leftAnkle, rightAnkle
    }

    var points: [Joint: CGPoint] = [:]
    var confidence: [Joint: CGFloat] = [:]

    func point(_ joint: Joint, minimumConfidence: CGFloat = 0.25) -> CGPoint? {
        guard let point = points[joint], (confidence[joint] ?? 0) >= minimumConfidence else { return nil }
        return point
    }

    private func topmost(_ joints: [Joint], minimumConfidence: CGFloat = 0.25) -> CGFloat? {
        joints.compactMap { point($0, minimumConfidence: minimumConfidence)?.y }.min()
    }

    private func bottommost(_ joints: [Joint], minimumConfidence: CGFloat = 0.25) -> CGFloat? {
        joints.compactMap { point($0, minimumConfidence: minimumConfidence)?.y }.max()
    }

    var headTop: CGFloat? {
        guard let top = topmost([.nose, .leftEye, .rightEye, .leftEar, .rightEar, .neck]) else { return nil }
        return max(0, top - 0.05) // 头发
    }

    var shoulderY: CGFloat? {
        bottommost([.leftShoulder, .rightShoulder]) ?? point(.neck)?.y
    }

    var hipY: CGFloat? {
        point(.root)?.y ?? bottommost([.leftHip, .rightHip])
    }

    var kneeY: CGFloat? {
        bottommost([.leftKnee, .rightKnee])
    }

    var ankleY: CGFloat? {
        bottommost([.leftAnkle, .rightAnkle])
    }

    var anklesVisible: Bool {
        point(.leftAnkle, minimumConfidence: 0.30) != nil
            && point(.rightAnkle, minimumConfidence: 0.30) != nil
    }

    var isFullBody: Bool {
        anklesVisible && headTop != nil
    }

    /// 关节包围盒，补上头发与脚底。
    var extent: CGRect? {
        let visible = Joint.allCases.compactMap { point($0) }
        guard visible.count >= 3 else { return nil }
        let minX = visible.map(\.x).min() ?? 0
        let maxX = visible.map(\.x).max() ?? 0
        let minY = visible.map(\.y).min() ?? 0
        let maxY = visible.map(\.y).max() ?? 0
        let left = max(0, minX - 0.06)
        let right = min(1, maxX + 0.06)
        let top = max(0, minY - 0.07)
        let bottom = min(1, maxY + 0.03)
        guard right > left, bottom > top else { return nil }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// 躯干中心，用于画面平衡。
    var torsoCenter: CGPoint? {
        guard let shoulder = shoulderY, let hip = hipY else { return nil }
        let xs = [.leftShoulder, .rightShoulder, .root, .leftHip, .rightHip]
            .compactMap { point($0)?.x }
        guard !xs.isEmpty else { return nil }
        let x = xs.reduce(0, +) / CGFloat(xs.count)
        return CGPoint(x: x, y: (shoulder + hip) / 2)
    }
}

enum PoseFraming {
    /// 用「裁切线切到哪一节」判定景别。
    static func shotSize(pose: BodyPose, crop: CGRect, face: CGRect?) -> ShotSize? {
        guard pose.extent != nil else { return nil }

        if let ankle = pose.ankleY, crop.maxY >= ankle { return .fullShot }
        if let knee = pose.kneeY, crop.maxY >= knee { return .mediumShot }
        if let hip = pose.hipY, crop.maxY >= hip { return .mediumShot }
        if let shoulder = pose.shoulderY, crop.maxY >= shoulder { return .mediumCloseUp }

        if let face {
            let fill = face.height / max(crop.height, 0.01)
            return ShotSize.from(fill: fill, isFace: true)
        }
        return nil
    }

    /// 裁切线到最近关节的归一化距离。小于 1.5% 就是「切在关节上」。
    static func jointCutDistance(pose: BodyPose, crop: CGRect) -> CGFloat? {
        let joints = [pose.ankleY, pose.kneeY, pose.hipY, pose.shoulderY].compactMap { $0 }
        guard !joints.isEmpty else { return nil }
        return joints.map { abs($0 - crop.maxY) }.min()
    }
}
