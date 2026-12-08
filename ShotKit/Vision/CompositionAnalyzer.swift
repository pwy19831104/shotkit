import CoreGraphics
import CoreVideo
import Foundation
import Vision

/// 实时「看画面」：人脸、人体、姿态、显著主体、地平线、亮度/裁切/锐度。
/// 所有识别都在后台串行队列跑，同一时刻只处理一帧，慢帧直接丢弃。
final class CompositionAnalyzer {
    private let queue = DispatchQueue(label: "cloud.shotkit.vision", qos: .userInitiated)
    private let lock = NSLock()
    private var busy = false

    private let faceRequest = VNDetectFaceRectanglesRequest()
    /// v68：面部地标（微笑/睁眼信号提取）——随第二层隔帧跑。
    private let landmarksRequest = VNDetectFaceLandmarksRequest()
    private let humanRequest = VNDetectHumanRectanglesRequest()
    private let poseRequest = VNDetectHumanBodyPoseRequest()
    private let saliencyRequest = VNGenerateAttentionBasedSaliencyImageRequest()
    private let horizonRequest = VNDetectHorizonRequest()
    private let classifyRequest = VNClassifyImageRequest()
    private let qualityRequest = VNDetectFaceCaptureQualityRequest()
    private let textRequest: VNRecognizeTextRequest = {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        return request
    }()

    /// 隔帧节流：由热状态 + 实测耗时策略驱动。
    private var frameCounter = 0
    private var lastAccepted = Date.distantPast
    private var averageProcessing: TimeInterval = 0.08

    /// 分析能力位掩码：按场景裁剪 Vision 请求集合（主线程写，分析队列读）。
    var capabilities: AnalysisCapabilities = .all

    /// v68：检测节流门控（E23 接线）——全量人脸/人体检测隔帧跑，
    /// 中间帧用速度外推保持主体（仅分析队列访问）。
    private var trackingGate = TrackingGate(detectionEveryNFrames: 2)
    private var lastFaceAnalysis = FrameAnalysis()
    private var lastPersonBox: CGRect?

    private var currentPolicy: AnalysisThrottle.Policy {
        AnalysisThrottle.policy(thermal: ProcessInfo.processInfo.thermalState,
                                averageProcessing: averageProcessing)
    }

    private static let jointMap: [VNHumanBodyPoseObservation.JointName: BodyPose.Joint] = [
        .nose: .nose,
        .neck: .neck,
        .root: .root,
        .leftEye: .leftEye,
        .rightEye: .rightEye,
        .leftEar: .leftEar,
        .rightEar: .rightEar,
        .leftShoulder: .leftShoulder,
        .rightShoulder: .rightShoulder,
        .leftHip: .leftHip,
        .rightHip: .rightHip,
        .leftKnee: .leftKnee,
        .rightKnee: .rightKnee,
        .leftAnkle: .leftAnkle,
        .rightAnkle: .rightAnkle
    ]

    func submit(_ buffer: CVPixelBuffer,
                orientation: CGImagePropertyOrientation,
                upright: Bool = true,
                completion: @escaping (FrameAnalysis) -> Void) {
        lock.lock()
        if busy {
            lock.unlock()
            return
        }
        busy = true
        lock.unlock()

        let policy = currentPolicy
        let accepted = Date()
        guard accepted.timeIntervalSince(lastAccepted) >= policy.frameInterval else {
            finish()
            return
        }
        lastAccepted = accepted

        queue.async { [weak self] in
            guard let self else { return }
            let started = CFAbsoluteTimeGetCurrent()
            let counter = self.frameCounter
            self.frameCounter += 1
            var analysis = FrameAnalysis()
            analysis.capturedAt = started

            let pixelWidth = CVPixelBufferGetWidth(buffer)
            let pixelHeight = CVPixelBufferGetHeight(buffer)
            if upright {
                // 相机横帧：内容向右倒，竖屏尺寸 = 宽高互换
                analysis.imageSize = CGSize(width: pixelHeight, height: pixelWidth)
            } else {
                analysis.imageSize = CGSize(width: pixelWidth, height: pixelHeight)
            }

            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:])
            let policy = self.currentPolicy
            let capabilities = self.capabilities

            // 第一层：主体检测——v68 接入 TrackingGate：隔帧全量，中间帧外推。
            let runDetection = self.trackingGate.shouldRunDetection()
            if runDetection {
                var layerOne: [VNRequest] = []
                if capabilities.contains(.face) { layerOne.append(self.faceRequest) }
                if capabilities.contains(.human) { layerOne.append(self.humanRequest) }
                if !layerOne.isEmpty {
                    do {
                        try handler.perform(layerOne)
                    } catch {
                        // 识别失败也要把亮度信息交出去，构图不是唯一的事。
                    }
                }
            }

            // 第二层：按策略隔帧跑，结果由 Stabilizer 保持。
            if counter.isMultiple(of: policy.poseStride) {
                var layerTwo: [VNRequest] = []
                if capabilities.contains(.pose) { layerTwo.append(self.poseRequest) }
                if capabilities.contains(.saliency) { layerTwo.append(self.saliencyRequest) }
                if capabilities.contains(.horizon) { layerTwo.append(self.horizonRequest) }
                if capabilities.contains(.text) { layerTwo.append(self.textRequest) }
                if capabilities.contains(.quality) { layerTwo.append(self.qualityRequest) }
                if capabilities.contains(.face) { layerTwo.append(self.landmarksRequest) }
                if !layerTwo.isEmpty {
                    do {
                        try handler.perform(layerTwo)
                    } catch { }
                }
            }

            // 第三层：约 2.5s 一次，只用于场景分流。
            if capabilities.contains(.classify),
               policy.classifyStride > 0,
               counter.isMultiple(of: policy.classifyStride) {
                do {
                    try handler.perform([self.classifyRequest])
                } catch { }
            }

            if runDetection {
                let faces = (self.faceRequest.results ?? []).sorted { $0.boundingBox.area > $1.boundingBox.area }
                analysis.faces = faces.map { Self.topLeft($0.boundingBox) }
                if let face = faces.first {
                    analysis.face = Self.topLeft(face.boundingBox)
                    analysis.eyeCenter = Self.eyeCenter(of: face)
                    if let yaw = face.yaw {
                        analysis.faceYaw = CGFloat(yaw.doubleValue)
                    }
                }
                if let human = (self.humanRequest.results ?? []).max(by: { $0.boundingBox.area < $1.boundingBox.area }) {
                    analysis.person = Self.topLeft(human.boundingBox)
                }
                // 喂跟踪器：检测帧更新 ID/速度。
                var detections: [(box: CGRect, confidence: Float)] = []
                if let face = analysis.face { detections.append((face, 1)) }
                if let person = analysis.person { detections.append((person, 1)) }
                _ = self.trackingGate.update(detections: detections)
                self.lastFaceAnalysis = analysis
                self.lastPersonBox = analysis.person
            } else {
                // 中间帧：速度外推保持主体，附属字段沿用上次检测（Stabilizer 再平滑）。
                let tracked = self.trackingGate.extrapolate()
                let previous = self.lastFaceAnalysis
                analysis.faces = previous.faces
                analysis.eyeCenter = previous.eyeCenter
                analysis.faceYaw = previous.faceYaw
                if let lastFace = previous.face {
                    analysis.face = tracked.first { BoxTracker.iou($0.box, lastFace) > 0.2 }?.box ?? lastFace
                }
                if let lastPerson = self.lastPersonBox {
                    analysis.person = tracked.first { BoxTracker.iou($0.box, lastPerson) > 0.2 }?.box ?? lastPerson
                }
            }

            if let bestQuality = self.qualityRequest.results?.max(by: { $0.boundingBox.area < $1.boundingBox.area }) {
                analysis.faceQuality = CGFloat(bestQuality.faceCaptureQuality ?? 0)
            } else if !runDetection {
                analysis.faceQuality = self.lastFaceAnalysis.faceQuality
            }

            // v68：面部地标 → 微笑/睁眼评分（E26 接线）。
            if let landmarks = self.landmarksRequest.results?.max(by: { $0.boundingBox.area < $1.boundingBox.area })?.landmarks {
                let lipPoints = landmarks.outerLips?.normalizedPoints ?? []
                let eyePoints = landmarks.leftEye?.normalizedPoints ?? []
                let scores = ExpressionSignal.scores(outerLips: lipPoints, eye: eyePoints)
                analysis.smileScore = scores.smile
                analysis.eyeOpenScore = scores.eyeOpen
            } else if !runDetection {
                analysis.smileScore = self.lastFaceAnalysis.smileScore
                analysis.eyeOpenScore = self.lastFaceAnalysis.eyeOpenScore
            }

            if let poseObservation = self.poseRequest.results?.first,
               let recognized = try? poseObservation.recognizedPoints(.all) {
                var pose = BodyPose()
                for (name, point) in recognized {
                    guard point.confidence >= 0.2, let joint = Self.jointMap[name] else { continue }
                    pose.points[joint] = CGPoint(x: point.location.x, y: 1 - point.location.y)
                    pose.confidence[joint] = CGFloat(point.confidence)
                }
                if !pose.points.isEmpty { analysis.bodyPose = pose }
            }

            if let salient = self.saliencyRequest.results?.first?.salientObjects?.max(by: { $0.boundingBox.area < $1.boundingBox.area }) {
                analysis.salient = Self.topLeft(salient.boundingBox)
            }

            if let horizon = self.horizonRequest.results?.first {
                analysis.horizonAngle = CGFloat(horizon.angle) * 180 / .pi
            }

            if let classifications = self.classifyRequest.results {
                analysis.sceneLabels = classifications.prefix(5).map {
                    ($0.identifier, CGFloat($0.confidence))
                }
            }

            if let texts = self.textRequest.results {
                analysis.textRegions = texts.map { Self.topLeft($0.boundingBox) }
            }

            let metrics = Self.lumaMetrics(buffer, face: analysis.face)
            analysis.brightness = metrics.mean
            analysis.contrast = metrics.std
            analysis.highlightClipping = metrics.highlight
            analysis.shadowClipping = metrics.shadow
            analysis.faceLuma = metrics.faceMean
            analysis.sharpness = metrics.sharpness

            if let horizon = HorizonLocator.detect(profile: metrics.rowProfile),
               horizon.confidence > 0.35 {
                analysis.horizonRow = horizon.row
            }

            // 几何特征：对称性 + 引导线主方向。
            if !metrics.grid.isEmpty {
                analysis.symmetry = GeometryFeatures.symmetry(grid: metrics.grid)
                analysis.leadingLine = GeometryFeatures.leadingLine(grid: metrics.grid)
            }

            analysis.processingTime = CFAbsoluteTimeGetCurrent() - started
            averageProcessing = averageProcessing * 0.8 + analysis.processingTime * 0.2

            self.finish()
            DispatchQueue.main.async { completion(analysis) }
        }
    }

    private func finish() {
        lock.lock()
        busy = false
        lock.unlock()
    }

    // MARK: - Geometry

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

    // MARK: - Luma

    private struct LumaMetrics {
        var mean: CGFloat = 0.5
        var std: CGFloat = 0.2
        var highlight: CGFloat = 0
        var shadow: CGFloat = 0
        var faceMean: CGFloat?
        var sharpness: CGFloat = 0
        var rowProfile: [CGFloat] = []
        /// 16 列 × 24 行亮度粗网格（竖屏坐标），供对称/引导线检测。
        var grid: [[CGFloat]] = []
    }

    /// 一次遍历同时算：均值、方差、高光/暗部裁切、梯度锐度、行亮度剖面、脸部 ROI 亮度。
    private static func lumaMetrics(_ buffer: CVPixelBuffer, face: CGRect?) -> LumaMetrics {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }

        guard CVPixelBufferGetPlaneCount(buffer) > 0,
              let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else {
            return LumaMetrics()
        }

        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let pointer = base.assumingMemoryBound(to: UInt8.self)

        var metrics = LumaMetrics()
        var sum: Double = 0
        var sumSquares: Double = 0
        var count: Double = 0
        var highlights: Double = 0
        var shadows: Double = 0
        var gradient: Double = 0
        var gradientSamples: Double = 0

        // 16 列 × 24 行粗网格（竖屏坐标：col = 竖屏列，row = 竖屏行）
        let gridCols = 16
        let gridRows = 24
        var gridSums = [[Double]](repeating: [Double](repeating: 0, count: gridRows), count: gridCols)
        var gridCounts = [[Int]](repeating: [Int](repeating: 0, count: gridRows), count: gridCols)

        let step = 8
        var y = 0
        while y < height - step {
            var x = 0
            while x < width - step {
                let value = Double(pointer[y * bytesPerRow + x]) / 255.0
                sum += value
                sumSquares += value * value
                count += 1
                if value >= 0.92 { highlights += 1 }
                if value <= 0.06 { shadows += 1 }

                // 传感器 x → 竖屏行，传感器 y → 竖屏列
                let gridCol = min(gridCols - 1, y * gridCols / height)
                let gridRow = min(gridRows - 1, x * gridRows / width)
                gridSums[gridCol][gridRow] += value
                gridCounts[gridCol][gridRow] += 1

                let dx = abs(Double(pointer[y * bytesPerRow + x + 4]) - Double(pointer[y * bytesPerRow + x])) / 255.0
                let dy = abs(Double(pointer[(y + 4) * bytesPerRow + x]) - Double(pointer[y * bytesPerRow + x])) / 255.0
                gradient += dx + dy
                gradientSamples += 2
                x += step
            }
            y += step
        }

        if count > 0 {
            let mean = sum / count
            metrics.mean = CGFloat(mean)
            metrics.std = CGFloat(max(0, sumSquares / count - mean * mean).squareRoot())
            metrics.highlight = CGFloat(highlights / count)
            metrics.shadow = CGFloat(shadows / count)
        }
        if gradientSamples > 0 {
            metrics.sharpness = clamp01(CGFloat((gradient / gradientSamples) / 0.05))
        }

        metrics.rowProfile = rowProfile(width: width, height: height,
                                       bytesPerRow: bytesPerRow, pointer: pointer,
                                       bins: 48)

        metrics.grid = (0..<gridCols).map { col in
            (0..<gridRows).map { row in
                CGFloat(gridSums[col][row] / Double(max(gridCounts[col][row], 1)))
            }
        }

        if let face {
            // 竖屏归一化 → 传感器横屏归一化（Vision .right 旋转的逆变换）
            let bufferRect = CGRect(x: face.minY,
                                    y: 1 - face.maxX,
                                    width: face.height,
                                    height: face.width)
            metrics.faceMean = meanLuma(in: bufferRect,
                                        width: width,
                                        height: height,
                                        bytesPerRow: bytesPerRow,
                                        pointer: pointer)
        }

        return metrics
    }

    /// 沿竖屏画面的「行」方向取平均亮度，供地平线定位使用。
    private static func rowProfile(width: Int,
                                   height: Int,
                                   bytesPerRow: Int,
                                   pointer: UnsafePointer<UInt8>,
                                   bins: Int) -> [CGFloat] {
        var sums = [Double](repeating: 0, count: bins)
        var counts = [Int](repeating: 0, count: bins)

        var x = 0
        while x < width {
            let bin = min(bins - 1, x * bins / width)
            var y = 0
            var value = 0.0
            var samples = 0
            while y < height {
                value += Double(pointer[y * bytesPerRow + x])
                samples += 1
                y += 16
            }
            if samples > 0 {
                sums[bin] += value / Double(samples) / 255.0
                counts[bin] += 1
            }
            x += 8
        }

        return (0..<bins).map { index in
            CGFloat(sums[index] / Double(max(counts[index], 1)))
        }
    }

    private static func meanLuma(in rect: CGRect,
                                 width: Int,
                                 height: Int,
                                 bytesPerRow: Int,
                                 pointer: UnsafePointer<UInt8>) -> CGFloat? {
        let x0 = max(0, Int(rect.minX * CGFloat(width)))
        let x1 = min(width, Int(rect.maxX * CGFloat(width)))
        let y0 = max(0, Int(rect.minY * CGFloat(height)))
        let y1 = min(height, Int(rect.maxY * CGFloat(height)))
        guard x1 > x0, y1 > y0 else { return nil }

        var sum: Double = 0
        var count: Double = 0
        var y = y0
        while y < y1 {
            var x = x0
            while x < x1 {
                sum += Double(pointer[y * bytesPerRow + x]) / 255.0
                count += 1
                x += 4
            }
            y += 4
        }
        guard count > 0 else { return nil }
        return CGFloat(sum / count)
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
