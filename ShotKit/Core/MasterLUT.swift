import CoreImage
import Foundation
import simd

/// 大师 LUT 预设（B3）：程序化生成的 3D LUT（8³=512 项）+ CIColorCube 渲染。
/// 青橙电影 / 日系清新 / 暗调灰——专业色彩风格，小白一键可得。
enum MasterLUT: String, CaseIterable, Identifiable {
    case tealOrange
    case japaneseFresh
    case moodyGray

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tealOrange: "青橙电影"
        case .japaneseFresh: "日系清新"
        case .moodyGray: "暗调灰"
        }
    }

    var subtitle: String {
        switch self {
        case .tealOrange: "暗部偏青，亮部偏橙，电影感"
        case .japaneseFresh: "提亮降饱和，通透清新"
        case .moodyGray: "低饱和高对比，高级灰"
        }
    }

    /// v52：精度 8³ → 16³（4096 项），消除低精度 LUT 的色阶痕迹（真机反馈）。
    static let dimension = 16

    /// 程序化生成 3D LUT（R 最快变化、B 最慢，与 CIColorCube 约定一致）。
    var cube: CubeLUT {
        var data: [SIMD3<Float>] = []
        let d = Self.dimension
        let n = Float(d - 1)
        for b in 0..<d {
            for g in 0..<d {
                for r in 0..<d {
                    let rf = Float(r) / n
                    let gf = Float(g) / n
                    let bf = Float(b) / n
                    data.append(Self.transform(self, r: rf, g: gf, b: bf))
                }
            }
        }
        return CubeLUT(title: title, dimension: d, is3D: true, data: data)
    }

    private static func transform(_ lut: MasterLUT,
                                  r: Float, g: Float, b: Float) -> SIMD3<Float> {
        let luma = 0.299 * r + 0.587 * g + 0.114 * b
        switch lut {
        case .tealOrange:
            // 青橙：暗部向青（R-、B+），亮部向橙（R+、B-）
            let teal = (1 - luma) * 0.12
            let orange = luma * 0.12
            return SIMD3(clamp(r - teal * 0.5 + orange * 0.9),
                         clamp(g + orange * 0.25),
                         clamp(b + teal * 0.9 - orange * 0.55))
        case .japaneseFresh:
            // 清新：提亮 + 降饱和 + 微青
            let lift: Float = 0.06
            let desat: Float = 0.12
            return SIMD3(clamp(r + (luma - r) * desat + lift - 0.02),
                         clamp(g + (luma - g) * desat + lift),
                         clamp(b + (luma - b) * desat + lift + 0.02))
        case .moodyGray:
            // 高级灰：降饱和 + S 对比
            let desat: Float = 0.35
            let s = luma * luma * (3 - 2 * luma)  // smoothstep
            let base = luma + (s - luma) * 0.25
            return SIMD3(clamp(r + (base - r) * desat),
                         clamp(g + (base - g) * desat),
                         clamp(b + (base - b) * desat))
        }
    }

    private static func clamp(_ v: Float) -> Float { min(max(v, 0), 1) }

    /// CIColorCube 应用（模拟器可跑 CoreImage 验证）。
    /// CIColorCube 期望 RGBA 四元组（dimension³ × 4 floats），需补 alpha=1。
    static func apply(_ lut: CubeLUT, to image: CIImage) -> CIImage? {
        guard let filter = CIFilter(name: "CIColorCube") else { return nil }
        var values: [Float] = []
        values.reserveCapacity(lut.data.count * 4)
        for v in lut.data {
            values.append(contentsOf: [v.x, v.y, v.z, 1.0])
        }
        let data = Data(buffer: UnsafeBufferPointer(start: &values, count: values.count))
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(NSNumber(value: lut.dimension), forKey: "inputCubeDimension")
        filter.setValue(data, forKey: "inputCubeData")
        return filter.outputImage
    }
}
