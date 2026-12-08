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
        // v75：充足光照（brightness>0.5）→ 48MP 单拍，即使有暗家具——
        // 亮房间的暗物是低 ISO 纯暗（非噪点），阴影感知降噪（v73）已处理。
        // 旧逻辑 shadowClipping<0.15 把「亮房间+黑钢琴」误判为需降噪→12MP→偏软（真机）。
        if brightness > 0.5 && highlightClipping < 0.10 { return true }
        return brightness > 0.45 && shadowClipping < 0.15 && highlightClipping < 0.06
    }
}
