import CoreGraphics
import Foundation

/// 单帧算法输出里的「毛刺」很多：人脸框抖 2%、地平线跳 5°、裁切框闪。
/// 稳定器做三件事：EMA 平滑、丢失短暂保持、场景切换时立即复位。
struct Stabilizer {
    private var face: CGRect?
    private var faceMisses = 0
    private var person: CGRect?
    private var personMisses = 0
    private var eye: CGPoint?
    private var horizonAngle: CGFloat?
    private var horizonRow: CGFloat?
    private var brightness: CGFloat?
    private var faceLuma: CGFloat?
    private var symmetry: CGFloat?
    private var lineSlope: CGFloat?
    private var lineStrength: CGFloat?
    private var crop: CGRect?

    mutating func reset() {
        face = nil
        faceMisses = 0
        person = nil
        personMisses = 0
        eye = nil
        horizonAngle = nil
        horizonRow = nil
        brightness = nil
        faceLuma = nil
        crop = nil
    }

    mutating func stabilize(_ raw: FrameAnalysis) -> FrameAnalysis {
        var output = raw

        if let new = raw.face {
            faceMisses = 0
            if let old = face, Self.overlap(old, new) > 0.05 {
                face = Self.smooth(old, new, alpha: 0.32)
            } else {
                face = new
            }
        } else {
            faceMisses += 1
            if faceMisses > 3 { face = nil }
        }
        output.face = face

        if let new = raw.person {
            personMisses = 0
            if let old = person, Self.overlap(old, new) > 0.05 {
                person = Self.smooth(old, new, alpha: 0.26)
            } else {
                person = new
            }
        } else {
            personMisses += 1
            if personMisses > 3 { person = nil }
        }
        output.person = person

        if let new = raw.eyeCenter {
            if let old = eye {
                let distance = hypot(new.x - old.x, new.y - old.y)
                eye = distance > 0.15 ? new : CGPoint(
                    x: old.x + (new.x - old.x) * 0.42,
                    y: old.y + (new.y - old.y) * 0.42
                )
            } else {
                eye = new
            }
        }
        output.eyeCenter = eye ?? raw.eyeCenter

        let angle = Self.smoothed(raw.horizonAngle, previous: horizonAngle, alpha: 0.24, snap: 12)
        output.horizonAngle = angle.value
        horizonAngle = angle.stored

        let horizon = Self.smoothed(raw.horizonRow, previous: horizonRow, alpha: 0.20, snap: 0.18)
        output.horizonRow = horizon.value
        horizonRow = horizon.stored

        let exposure = Self.smoothed(raw.brightness, previous: brightness, alpha: 0.24, snap: 0.45)
        output.brightness = exposure.value ?? raw.brightness
        brightness = exposure.stored

        let faceTone = Self.smoothed(raw.faceLuma, previous: faceLuma, alpha: 0.30, snap: 0.45)
        output.faceLuma = faceTone.value
        faceLuma = faceTone.stored

        let symmetryValue = Self.smoothed(raw.symmetry, previous: symmetry, alpha: 0.25, snap: 0.30)
        output.symmetry = symmetryValue.value
        symmetry = symmetryValue.stored

        let slope = Self.smoothed(raw.leadingLine?.slope, previous: lineSlope, alpha: 0.15, snap: 0.80)
        let strength = Self.smoothed(raw.leadingLine?.strength, previous: lineStrength, alpha: 0.25, snap: 0.30)
        lineSlope = slope.stored
        lineStrength = strength.stored
        if let slope = slope.value, let strength = strength.value {
            output.leadingLine = LeadingLine(slope: slope, strength: strength)
        }

        return output
    }

    /// 裁切框单独平滑：只平滑中心与高度，宽度按画幅重算，保证成片比例永不变形。
    mutating func smoothCrop(_ rect: CGRect,
                             aspect: CGFloat,
                             visible: CGRect,
                             analysisAspect: CGFloat) -> CGRect {
        guard let old = crop else {
            crop = rect
            return rect
        }

        let jump = hypot(rect.midX - old.midX, rect.midY - old.midY)
        if jump > 0.20 || abs(rect.height - old.height) > 0.22 {
            crop = rect
            return rect
        }

        let alpha: CGFloat = 0.38
        let centerX = old.midX + (rect.midX - old.midX) * alpha
        let centerY = old.midY + (rect.midY - old.midY) * alpha
        var height = old.height + (rect.height - old.height) * alpha
        var width = height * aspect / max(analysisAspect, 0.01)

        if width > visible.width {
            width = visible.width
            height = width * analysisAspect / max(aspect, 0.01)
        }
        height = min(height, visible.height)
        width = min(width, visible.width)

        var result = CGRect(x: centerX - width / 2,
                            y: centerY - height / 2,
                            width: width,
                            height: height)
        result.origin.x = result.origin.x.clamped(to: visible.minX...max(visible.minX, visible.maxX - result.width))
        result.origin.y = result.origin.y.clamped(to: visible.minY...max(visible.minY, visible.maxY - result.height))

        crop = result
        return result
    }

    // MARK: - Helpers

    private static func smooth(_ old: CGRect, _ new: CGRect, alpha: CGFloat) -> CGRect {
        if hypot(new.midX - old.midX, new.midY - old.midY) > 0.20 { return new }
        return CGRect(
            x: lerp(old.minX, new.minX, alpha),
            y: lerp(old.minY, new.minY, alpha),
            width: lerp(old.width, new.width, alpha),
            height: lerp(old.height, new.height, alpha)
        )
    }

    private static func smoothed(_ new: CGFloat?,
                                 previous: CGFloat?,
                                 alpha: CGFloat,
                                 snap: CGFloat) -> (value: CGFloat?, stored: CGFloat?) {
        guard let new else { return (nil, nil) }
        guard let previous else { return (new, new) }
        if abs(new - previous) > snap { return (new, new) }
        let value = previous + (new - previous) * alpha
        return (value, value)
    }

    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        guard !intersection.isNull, !intersection.isEmpty else { return 0 }
        let interArea = intersection.width * intersection.height
        let unionArea = a.width * a.height + b.width * b.height - interArea
        return unionArea > 0 ? interArea / unionArea : 0
    }
}
