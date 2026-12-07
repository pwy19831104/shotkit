import CoreGraphics

/// 构图几何特征：对称性与引导线。
/// 全部在 16×24 亮度粗网格上计算（分析器顺手聚合），无额外 Vision 请求。

/// 引导线主方向。画面坐标（左上原点，y 向下）：
/// slope > 0 = 向右下延伸（主体应偏左），slope < 0 = 向右上延伸（主体应偏右）。
struct LeadingLine: Equatable {
    var slope: CGFloat
    /// 0...1，主方向票数占比。低于 0.3 视为不可靠。
    var strength: CGFloat
}

enum GeometryFeatures {
    /// 竖直对称性：关于画面竖直中线做镜像，比较两侧亮度差。
    /// 1 = 完全对称。对称场景（建筑/倒影）应锁中线构图。
    static func symmetry(grid: [[CGFloat]]) -> CGFloat? {
        guard !grid.isEmpty else { return nil }
        let cols = grid.count
        guard cols >= 4 else { return nil }

        var total: CGFloat = 0
        var count: CGFloat = 0

        for col in 0..<(cols / 2) {
            let mirror = cols - 1 - col
            guard mirror < grid.count else { continue }
            for row in 0..<grid[col].count {
                let difference = abs(grid[col][row] - grid[mirror][row])
                total += difference
                count += 1
            }
        }

        guard count > 0 else { return nil }
        return clamp01(1 - total / max(count, 1))
    }

    /// 简化 Hough：对梯度幅值高的网格点，按其边缘法线方向投票，
    /// 票数最高的方向即引导线主方向。8 个方向 bin，成本几乎为零。
    static func leadingLine(grid: [[CGFloat]]) -> LeadingLine? {
        let cols = grid.count
        guard cols >= 4 else { return nil }
        let rows = grid[0].count
        guard rows >= 4 else { return nil }

        var votes = [CGFloat](repeating: 0, count: 8)
        var total = 0

        for col in 1..<(cols - 1) {
            for row in 1..<(rows - 1) {
                let gx = grid[col + 1][row] - grid[col - 1][row]
                let gy = grid[col][row + 1] - grid[col][row - 1]
                let magnitude = hypot(gx, gy)
                guard magnitude > 0.10 else { continue }

                // 法线方向角（边缘方向 + 90°），映射到 8 个 bin
                let angle = atan2(gy, gx) + .pi / 2
                let bin = Int(((angle / .pi) * 8).rounded()) % 8
                let normalized = bin >= 0 ? bin : bin + 8
                votes[normalized] += magnitude
                total += 1
            }
        }

        guard total > 8 else { return nil }
        guard let bestIndex = votes.indices.max(by: { votes[$0] < votes[$1] }) else { return nil }
        let strength = total > 0 ? votes[bestIndex] / CGFloat(total) : 0
        guard strength > 0.30 else { return nil }

        // bin 角度 → 直线斜率。bin 0 = 水平，bin 2 = 45°（右下），bin 4 = 竖直，bin 6 = 45°（右上）。
        let angle = CGFloat(bestIndex) * .pi / 8
        let dx = cos(angle)
        let dy = sin(angle) // 网格 row 向下 = 画面 y 向下，dy 取正
        let slope = abs(dx) < 0.01 ? CGFloat.infinity : dy / dx

        return LeadingLine(slope: slope, strength: strength)
    }
}
