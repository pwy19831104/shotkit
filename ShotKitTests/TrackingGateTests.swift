import XCTest
import CoreGraphics
@testable import ShotKit

final class TrackingGateTests: XCTestCase {

    func testDetectionCadence() {
        var gate = TrackingGate(detectionEveryNFrames: 3)
        // 帧 1 检测，帧 2/3 不检测，帧 4 检测…
        XCTAssertTrue(gate.shouldRunDetection())
        XCTAssertFalse(gate.shouldRunDetection())
        XCTAssertFalse(gate.shouldRunDetection())
        XCTAssertTrue(gate.shouldRunDetection())
        XCTAssertFalse(gate.shouldRunDetection())
        XCTAssertFalse(gate.shouldRunDetection())
        XCTAssertTrue(gate.shouldRunDetection())
    }

    func testDetectionEveryFrame() {
        var gate = TrackingGate(detectionEveryNFrames: 1)
        for _ in 0..<5 {
            XCTAssertTrue(gate.shouldRunDetection())
        }
    }

    func testUpdateThenExtrapolateMovesBox() {
        var gate = TrackingGate(detectionEveryNFrames: 3,
                                tracker: BoxTracker(extrapolateFrames: 2, emaSmoothing: 0))
        XCTAssertTrue(gate.shouldRunDetection())
        _ = gate.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        // 中间帧 1：外推（速度 0，不动）
        var boxes = gate.extrapolate()
        XCTAssertEqual(boxes.count, 1)
        XCTAssertEqual(boxes[0].box.origin.x, 0.1, accuracy: 0.001)

        // 第二次检测：框向右移 0.02 → 速度 0.02
        XCTAssertFalse(gate.shouldRunDetection())
        XCTAssertFalse(gate.shouldRunDetection())
        XCTAssertTrue(gate.shouldRunDetection())
        _ = gate.update(detections: [
            (box: CGRect(x: 0.12, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        // 中间帧外推 → 0.14
        boxes = gate.extrapolate()
        XCTAssertEqual(boxes[0].box.origin.x, 0.14, accuracy: 0.001)
    }

    func testTracksPersistAcrossExtrapolationGap() {
        var gate = TrackingGate(detectionEveryNFrames: 4,
                                tracker: BoxTracker(maxDisappearFrames: 8,
                                                    extrapolateFrames: 3,
                                                    emaSmoothing: 0))
        XCTAssertTrue(gate.shouldRunDetection())
        _ = gate.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        // 3 个中间帧 + 第 4 帧检测（间隔 3 帧外推）
        XCTAssertFalse(gate.shouldRunDetection())
        _ = gate.extrapolate()
        XCTAssertFalse(gate.shouldRunDetection())
        _ = gate.extrapolate()
        XCTAssertFalse(gate.shouldRunDetection())
        _ = gate.extrapolate()
        XCTAssertTrue(gate.shouldRunDetection())
        let boxes = gate.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.7)
        ])
        // 重匹配同 ID
        XCTAssertEqual(boxes.count, 1)
        XCTAssertEqual(boxes[0].id, 1)
    }

    func testGateFeedthroughMatchesTracker() {
        // 门控不改变跟踪语义：同样输入下 Gate 与裸 BoxTracker 结果一致
        var gate = TrackingGate(detectionEveryNFrames: 2,
                                tracker: BoxTracker(emaSmoothing: 0))
        var raw = BoxTracker(emaSmoothing: 0)
        let detections: [(box: CGRect, confidence: Float)] = [
            (box: CGRect(x: 0.2, y: 0.2, width: 0.3, height: 0.3), confidence: 0.9),
            (box: CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.4), confidence: 0.8)
        ]
        _ = gate.update(detections: detections)
        let rawResult = raw.update(detections: detections)
        let gateResult = gate.tracker.tracks
        XCTAssertEqual(gateResult, rawResult)
    }

    func testDetectionEveryNFramesClampedToOne() {
        let gate = TrackingGate(detectionEveryNFrames: 0)
        XCTAssertEqual(gate.detectionEveryNFrames, 1)
    }

    func testBoxTrackerThroughput() {
        // 吞吐基准：1000 帧 × 3 检测框（老机型预算内应 < 0.05s）
        var tracker = BoxTracker(emaSmoothing: 0)
        let detections: [(box: CGRect, confidence: Float)] = [
            (box: CGRect(x: 0.2, y: 0.2, width: 0.3, height: 0.3), confidence: 0.9),
            (box: CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.4), confidence: 0.8),
            (box: CGRect(x: 0.1, y: 0.5, width: 0.15, height: 0.2), confidence: 0.7)
        ]
        measure {
            for _ in 0..<1000 {
                _ = tracker.update(detections: detections)
            }
        }
    }
}
