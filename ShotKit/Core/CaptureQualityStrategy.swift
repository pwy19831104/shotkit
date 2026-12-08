import Foundation
import CoreGraphics

/// 拍摄质量策略（v70）：好光单拍高分辨率 / 暗光多帧降噪——对标原相机。
/// 光线充足时单帧噪点本来就低，多帧收益小、分辨率收益大（48MP 单拍）；
/// 暗光/大光比时多帧融合降噪保两端（12MP 三连拍）。
/// 修复「恒开三连拍导致 48MP 形同虚设」的结构性问题。
enum CaptureQualityStrategy {
    static func preferHighResSingleShot(brightness: CGFloat,
                                        shadowClipping: CGFloat,
                                        highlightClipping: CGFloat) -> Bool {
        brightness > 0.45 && shadowClipping < 0.15 && highlightClipping < 0.06
    }
}
