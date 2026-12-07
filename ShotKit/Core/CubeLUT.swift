import Foundation
import simd

/// .cube LUT 解析器（P2 风格商店 LUT 管线核心，Adobe/Resolve 通用格式）。
/// 纯解析器可单测；渲染接 CIColorCube（模拟器可跑 CoreImage 验证）。
/// 解析宽容：跳过注释/空行/域信息，容错大小写，但数据长度必须与尺寸声明一致。
struct CubeLUT: Equatable {
    let title: String
    /// 3D LUT 边长（LUT_3D_SIZE n）或 1D 长度（LUT_1D_SIZE n）。
    let dimension: Int
    let is3D: Bool
    /// RGB 三元组（3D：R 最快变化、B 最慢；1D：单行映射）。
    let data: [SIMD3<Float>]

    static func parse(_ text: String) -> CubeLUT? {
        var title = ""
        var dimension = 0
        var is3D = true
        var values: [SIMD3<Float>] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let upper = line.uppercased()

            if upper.hasPrefix("TITLE") {
                title = line.dropFirst("TITLE".count)
                    .trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: "\"", with: "")
            } else if upper.hasPrefix("LUT_3D_SIZE") {
                dimension = Int(line.dropFirst("LUT_3D_SIZE".count)
                    .trimmingCharacters(in: .whitespaces)) ?? 0
                is3D = true
            } else if upper.hasPrefix("LUT_1D_SIZE") {
                dimension = Int(line.dropFirst("LUT_1D_SIZE".count)
                    .trimmingCharacters(in: .whitespaces)) ?? 0
                is3D = false
            } else if upper.hasPrefix("DOMAIN_MIN") || upper.hasPrefix("DOMAIN_MAX") {
                continue  // 域信息忽略（保持宽容）
            } else {
                let parts = line
                    .split(whereSeparator: { $0 == " " || $0 == "\t" })
                    .compactMap { Float($0) }
                if parts.count == 3 {
                    values.append(SIMD3(parts[0], parts[1], parts[2]))
                }
            }
        }

        let expected = is3D ? dimension * dimension * dimension : dimension
        guard dimension > 0, values.count == expected else { return nil }
        return CubeLUT(title: title, dimension: dimension, is3D: is3D, data: values)
    }
}
