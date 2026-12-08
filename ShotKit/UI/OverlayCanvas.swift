import SwiftUI

/// 取景叠加层：暗角外框 = 大师裁切；三分线、主体框、眼睛线、水平仪。
struct OverlayCanvas: View {
    let analysis: FrameAnalysis?
    let plan: CropPlan?
    let geometry: PreviewGeometry

    private let gold = Color(red: 0.98, green: 0.78, blue: 0.36)

    var body: some View {
        Canvas { context, size in
            guard geometry.viewSize.width > 1 else { return }
            let full = CGRect(origin: .zero, size: size)
            let crop: CGRect
            if let plan {
                crop = geometry.viewRect(plan.rect)
            } else {
                crop = full
            }

            // 框外压暗，直接告诉用户「成片只看这一块」
            if plan != nil {
                var dim = Path(full)
                dim.addRect(crop)
                context.fill(dim, with: .color(.black.opacity(0.25)), style: FillStyle(eoFill: true))
            }

            // 三分线
            var thirds = Path()
            for index in 1...2 {
                let x = crop.minX + crop.width * CGFloat(index) / 3
                let y = crop.minY + crop.height * CGFloat(index) / 3
                thirds.move(to: CGPoint(x: x, y: crop.minY))
                thirds.addLine(to: CGPoint(x: x, y: crop.maxY))
                thirds.move(to: CGPoint(x: crop.minX, y: y))
                thirds.addLine(to: CGPoint(x: crop.maxX, y: y))
            }
            context.stroke(thirds, with: .color(.white.opacity(0.18)), lineWidth: 0.7)

            // 四角框线
            context.stroke(Self.corners(crop), with: .color(gold.opacity(0.95)), lineWidth: 2)

            guard let analysis else { return }

            if let face = analysis.face {
                let rect = geometry.viewRect(face)
                context.stroke(Path(roundedRect: rect, cornerRadius: 5),
                               with: .color(gold.opacity(0.9)),
                               style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }

            if let person = analysis.person, plan?.subjectIsFace != true {
                let rect = geometry.viewRect(person)
                context.stroke(Path(roundedRect: rect, cornerRadius: 8),
                               with: .color(.white.opacity(0.4)),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
            }

            if let eye = analysis.eyeCenter, plan != nil {
                let point = geometry.viewPoint(eye)
                var line = Path()
                line.move(to: CGPoint(x: crop.minX + crop.width * 0.12, y: point.y))
                line.addLine(to: CGPoint(x: crop.maxX - crop.width * 0.12, y: point.y))
                context.stroke(line, with: .color(gold.opacity(0.5)),
                               style: StrokeStyle(lineWidth: 0.8, dash: [2, 5]))
                context.fill(Path(ellipseIn: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5)),
                             with: .color(gold))
            }

            if let angle = analysis.horizonAngle, abs(angle) > 0.6 {
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let half = size.width * 0.2
                let radians = -angle * .pi / 180
                var level = Path()
                level.move(to: CGPoint(x: center.x - cos(radians) * half,
                                       y: center.y - sin(radians) * half))
                level.addLine(to: CGPoint(x: center.x + cos(radians) * half,
                                          y: center.y + sin(radians) * half))
                let color: Color = abs(angle) > 2.5 ? .orange : .green
                context.stroke(level, with: .color(color), lineWidth: 2)
                context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)),
                             with: .color(color))
            }
        }
        .allowsHitTesting(false)
    }

    private static func corners(_ rect: CGRect, length: CGFloat = 20) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))

        path.move(to: CGPoint(x: rect.maxX - length, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + length))

        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - length))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - length, y: rect.maxY))

        path.move(to: CGPoint(x: rect.minX + length, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - length))
        return path
    }
}
