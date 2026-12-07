import XCTest
import CoreGraphics
@testable import ShotKit

final class BoxTrackerTests: XCTestCase {

    func testNewDetectionsCreateTracks() {
        var tracker = BoxTracker(emaSmoothing: 0)
        let results = tracker.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9),
            (box: CGRect(x: 0.6, y: 0.2, width: 0.3, height: 0.5), confidence: 0.8)
        ])
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0].id, 1)
        XCTAssertEqual(results[1].id, 2)
        XCTAssertEqual(results[0].box, CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4))
    }

    func testStableIDAcrossFrames() {
        var tracker = BoxTracker(emaSmoothing: 0)
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        let results = tracker.update(detections: [
            (box: CGRect(x: 0.12, y: 0.11, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].id, 1)  // ID 稳定
        XCTAssertEqual(results[0].box.origin.x, 0.12, accuracy: 0.001)
        // 速度估计
        XCTAssertEqual(results[0].velocity.dx, 0.02, accuracy: 0.001)
        XCTAssertEqual(results[0].velocity.dy, 0.01, accuracy: 0.001)
    }

    func testEMASmoothing() {
        var tracker = BoxTracker(emaSmoothing: 0.5)
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        let results = tracker.update(detections: [
            (box: CGRect(x: 0.2, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        // EMA 0.5 → 0.1 + 0.1*0.5 = 0.15
        XCTAssertEqual(results[0].box.origin.x, 0.15, accuracy: 0.001)
    }

    func testVelocityExtrapolationDuringDetectionGaps() {
        var tracker = BoxTracker(extrapolateFrames: 2, emaSmoothing: 0)
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.12, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        // 第 1 帧无检测 → 外推 0.14
        var results = tracker.update(detections: [])
        XCTAssertEqual(results[0].box.origin.x, 0.14, accuracy: 0.001)
        // 第 2 帧无检测 → 外推 0.16
        results = tracker.update(detections: [])
        XCTAssertEqual(results[0].box.origin.x, 0.16, accuracy: 0.001)
        // 第 3 帧无检测 → 超过 extrapolateFrames(2)，不再外推
        results = tracker.update(detections: [])
        XCTAssertEqual(results[0].box.origin.x, 0.16, accuracy: 0.001)
    }

    func testReappearAfterBriefOcclusionKeepsID() {
        var tracker = BoxTracker(maxDisappearFrames: 8, emaSmoothing: 0)
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        _ = tracker.update(detections: [])  // 遮挡 2 帧
        _ = tracker.update(detections: [])
        let results = tracker.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.7)
        ])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].id, 1)  // 重匹配同 ID
        XCTAssertEqual(results[0].confidence, 0.7, accuracy: 0.001)
    }

    func testDeleteAfterLongAbsence() {
        var tracker = BoxTracker(maxDisappearFrames: 3, extrapolateFrames: 0, emaSmoothing: 0)
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        _ = tracker.update(detections: [])
        _ = tracker.update(detections: [])
        _ = tracker.update(detections: [])
        let results = tracker.update(detections: [])  // 第 4 帧无检测 → 删除
        XCTAssertEqual(results.count, 0)
    }

    func testGreedyBestMatchResolvesCompetition() {
        var tracker = BoxTracker(matchThreshold: 0.1, extrapolateFrames: 0, emaSmoothing: 0)
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.10, y: 0.10, width: 0.2, height: 0.4), confidence: 0.9),
            (box: CGRect(x: 0.15, y: 0.10, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        // 新检测只出现一个，与 track2（0.15）IoU 更高
        let results = tracker.update(detections: [
            (box: CGRect(x: 0.16, y: 0.10, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        XCTAssertEqual(results.count, 2)
        let matched = results.first { $0.id == 2 }!
        XCTAssertEqual(matched.box.origin.x, 0.16, accuracy: 0.001)
        XCTAssertEqual(matched.lastSeenFrame, 2)
        // track1 未匹配（lastSeenFrame 仍是 1）
        let orphan = results.first { $0.id == 1 }!
        XCTAssertEqual(orphan.lastSeenFrame, 1)
    }

    func testTrackSortingByID() {
        var tracker = BoxTracker(emaSmoothing: 0)
        _ = tracker.update(detections: [
            (box: CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9),
            (box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.4), confidence: 0.9)
        ])
        let results = tracker.update(detections: [])
        XCTAssertEqual(results.map(\.id), [1, 2])
    }

    func testIOUGeometry() {
        let a = CGRect(x: 0, y: 0, width: 1, height: 1)
        XCTAssertEqual(BoxTracker.iou(a, a), 1, accuracy: 0.0001)
        let half = CGRect(x: 0, y: 0, width: 0.5, height: 1)
        XCTAssertEqual(BoxTracker.iou(a, half), 0.5, accuracy: 0.0001)
        let disjoint = CGRect(x: 2, y: 2, width: 1, height: 1)
        XCTAssertEqual(BoxTracker.iou(a, disjoint), 0, accuracy: 0.0001)
    }
}
