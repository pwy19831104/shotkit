import CoreGraphics
import CoreVideo
import Foundation
import Vision

/// 实时「看画面」：人脸、人体、显著主体、地平线、亮度。
/// 所有识别都在后台串行队列跑，同一时刻只处理一帧，慢帧直接丢弃。
final class CompositionAnalyzer {
    private let queue = DispatchQueue(label: "cloud.shotkit.vision", qos: .userInitiated)
    private let lock = NSLock()
    private var busy = false

    private let faceRequest = VNDetectFaceRectanglesRequest()
    private let humanRequest = VNDetectHumanRectanglesRequest()
    private let saliencyRequest = VNGenerateAttentionBasedSaliencyImageRequest()
    private let horizonRequest = VNDetectHorizonRequest()

    func submit(_ buffer: CVPixelBuffer,
                orientation: CGImagePropertyOrientation,
                completion: @escaping (FrameAnalysis) -> Void) {
        lock.lock()
        if busy {
            lock.unlock()
            return
        }
        busy = true
        lock.unlock()

        queue.async { [weak self] in
            guard let self else { return }
            let started = CFAbsoluteTimeGetCurrent()
            var analysis = FrameAnalysis()

            let pixelWidth = CVPixelBufferGetWidth(buffer)
            let pixelHeight = CVPixelBufferGetHeight(buffer)
            analysis.imageSize = CGSize(width: pixelHeight, height: pixelWidth)

            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:])
            do {
                try handler.perform([self.faceRequest, self.humanRequest, self.saliencyRequest, self.horizonRequest])
            } catch {
                // 识别失败也要把亮度信息交出去，构图不是唯一的事。
            }

            let faces = (self.faceRequest.results ?? []).sorted { $0.boundingBox.area > $1.boundingBox.area }
            if let face = faces.first {
                analysis.face = Self.topLeft(face.boundingBox)
                analysis.eyeCenter = Self.eyeCenter(of: face)
            }

            if let human = (self.humanRequest.results ?? []).max(by: { $0.boundingBox.area < $1.boundingBox.area }) {
                analysis.person = Self.topLeft(human.boundingBox)
            }

            if let salient = self.saliencyRequest.results?.first?.salientObjects?.max(by: { $0.boundingBox.area < $1.boundingBox.area }) {
                analysis.salient = Self.topLeft(salient.boundingBox)
            }

            if let horizon = self.horizonRequest.results?.first {
                analysis.horizonAngle = CGFloat(horizon.angle) * 180 / .pi
            }

            let stats = Self.lumaStats(buffer)
            analysis.brightness = stats.mean
            analysis.contrast = stats.std
            analysis.processingTime = CFAbsoluteTimeGetCurrent() - started

            self.finish()
            DispatchQueue.main.async { completion(analysis) }
        }
    }

    private func finish() {
        lock.lock()
        busy = false
        lock.unlock()
    }

    private static func topLeft(_ box: CGRect) -> CGRect {
        CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
    }

    private static func eyeCenter(of face: VNFaceObservation) -> CGPoint? {
        guard let landmarks = face.landmarks else { return nil }
        var points: [CGPoint] = []
        if let left = landmarks.leftEye?.normalizedPoints { points.append(contentsOf: left) }
        if let right = landmarks.rightEye?.normalizedPoints { points.append(contentsOf: right) }
        guard !points.isEmpty else { return nil }

        let count = CGFloat(points.count)
        let sumX = points.reduce(0) { $0 + $1.x } / count
        let sumY = points.reduce(0) { $0 + $1.y } / count
        let x = face.boundingBox.minX + sumX * face.boundingBox.width
        let yFromBottom = face.boundingBox.minY + sumY * face.boundingBox.height
        return CGPoint(x: x, y: 1 - yFromBottom)
    }

    /// Y 平面稀疏采样，够快也够准。
    private static func lumaStats(_ buffer: CVPixelBuffer) -> (mean: CGFloat, std: CGFloat) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }

        guard CVPixelBufferGetPlaneCount(buffer) > 0,
              let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else {
            return (0.5, 0.2)
        }

        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let pointer = base.assumingMemoryBound(to: UInt8.self)

        var sum: Double = 0
        var sumSquares: Double = 0
        var count: Double = 0

        var y = 0
        while y < height {
            var x = 0
            while x < width {
                let value = Double(pointer[y * bytesPerRow + x]) / 255.0
                sum += value
                sumSquares += value * value
                count += 1
                x += 8
            }
            y += 8
        }

        guard count > 0 else { return (0.5, 0.2) }
        let mean = sum / count
        let variance = max(0, sumSquares / count - mean * mean)
        return (CGFloat(mean), CGFloat(variance.squareRoot()))
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
