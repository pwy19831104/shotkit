import CoreGraphics

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

func clamp01(_ value: CGFloat) -> CGFloat {
    value.clamped(to: 0...1)
}

extension CGRect {
    var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}
