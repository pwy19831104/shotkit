import XCTest
import CoreGraphics
import UIKit
@testable import ShotKit

/// 人像横向拉伸诊断：实证测量整条人像路径的几何保真度。
final class PortraitGeometryTests: XCTestCase {

    private let analysisAspect: CGFloat = 1080.0 / 1920.0  // 9:16
    private let visible = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// 人像模式裁切框（planner + stabilizer 多帧）的像素宽高比必须 = 4:5。
    func testPortraitCropRectPixelAspectAcrossFrames() {
        var stabilizer = Stabilizer()
        for i in 0..<8 {
            var analysis = FrameAnalysis()
            analysis.imageSize = CGSize(width: 1080, height: 1920)
            // 人脸轻微移动，模拟连续帧
            let dx = CGFloat(i) * 0.005
            analysis.face = CGRect(x: 0.4 + dx, y: 0.3, width: 0.2, height: 0.25)
            let scored = CropPlanner.scoredPlan(analysis: analysis, mode: .portrait,
                                                aspect: .fourFive, visible: visible,
                                                analysisAspect: analysisAspect)
            let rect = stabilizer.smoothCrop(scored.plan.rect, aspect: AspectRatio.fourFive.value,
                                             visible: visible, analysisAspect: analysisAspect)
            let pixelAspect = (rect.width * 1080) / (rect.height * 1920)
            XCTAssertEqual(pixelAspect, 0.8, accuracy: 0.02,
                           "第 \(i) 帧人像裁切框像素宽高比偏离 4:5 → 成片画幅变形")
        }
    }

    /// render 全帧裁切：照片里的正方形必须保持正方形（无拉伸）。
    func testRenderFullFramePreservesSquare() {
        assertSquarePreserved(crop: CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    /// render 人像裁切：正方形保持正方形。
    func testRenderPortraitCropPreservesSquare() {
        // 9:16 分析坐标下 4:5 像素宽高比的裁切框：width/height = 0.8/0.5625 = 1.422
        // 取 height=0.6 → width=0.853，居中
        let h: CGFloat = 0.6, w: CGFloat = h * 0.8 / analysisAspect
        assertSquarePreserved(crop: CGRect(x: (1 - w) / 2, y: 0.2, width: w, height: h))
    }

    private func assertSquarePreserved(crop: CGRect) {
        // 300×400 竖照片（3:4），中心画 100×100 红正方形
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400), format: format)
        let photo = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 400))
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 100, y: 150, width: 100, height: 100))
        }
        guard let rendered = PhotoProcessor.render(image: photo, crop: crop,
                                                   analysisAspect: analysisAspect,
                                                   aspect: .fourFive, look: .natural),
              let cg = rendered.cgImage else {
            return XCTFail("render 失败")
        }
        // 测红色区域 bbox 宽高比——测量网格必须按输出宽高比，否则测量本身引入拉伸。
        let outW = CGFloat(cg.width), outH = CGFloat(cg.height)
        let side = 200
        let gridH = max(1, Int((CGFloat(side) * outH / outW).rounded()))
        var px = [UInt8](repeating: 0, count: side * gridH * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let bmp = CGContext(data: &px, width: side, height: gridH, bitsPerComponent: 8,
                            bytesPerRow: side * 4, space: cs,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bmp.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: gridH))
        var minX = side, maxX = 0, minY = gridH, maxY = 0
        for y in 0..<gridH {
            for x in 0..<side {
                let o = (y * side + x) * 4
                if px[o] > 150 && px[o + 1] < 120 && px[o + 2] < 120 {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                }
            }
        }
        guard maxX > minX, maxY > minY else { return XCTFail("未检测到红色正方形") }
        let w = CGFloat(maxX - minX), h = CGFloat(maxY - minY)
        // 正方形渲染后宽高比应 ≈ 1（允许 Lanczos/采样误差）
        XCTAssertEqual(w / h, 1.0, accuracy: 0.08,
                       "正方形被拉伸成 \(w)×\(h)（比 \(w / h)）——几何失真")
    }
}
