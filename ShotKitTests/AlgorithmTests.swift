import XCTest
@testable import ShotKit

final class StabilizerTests: XCTestCase {
    func testJitterIsDamped() {
        var stabilizer = Stabilizer()
        var centers: [CGFloat] = []

        for index in 0..<14 {
            var raw = FrameAnalysis()
            let jitter: CGFloat = index.isMultiple(of: 2) ? 0.008 : -0.008
            raw.face = CGRect(x: 0.40 + jitter, y: 0.30, width: 0.20, height: 0.20)
            let out = stabilizer.stabilize(raw)
            centers.append(out.face!.midX)
        }

        let tail = centers.suffix(6)
        let tailMean = tail.reduce(0, +) / CGFloat(tail.count)
        XCTAssertEqual(tailMean, 0.5, accuracy: 0.004)
        XCTAssertLessThan(abs(centers.last! - 0.5), 0.004)
    }

    func testBigJumpSnapsInsteadOfLagging() {
        var stabilizer = Stabilizer()

        var first = FrameAnalysis()
        first.face = CGRect(x: 0.10, y: 0.20, width: 0.20, height: 0.20)
        _ = stabilizer.stabilize(first)

        var second = FrameAnalysis()
        second.face = CGRect(x: 0.65, y: 0.20, width: 0.20, height: 0.20)
        let out = stabilizer.stabilize(second)

        XCTAssertEqual(out.face!.minX, 0.65, accuracy: 0.001)
    }

    func testMissingFaceIsHeldBriefly() {
        var stabilizer = Stabilizer()
        var raw = FrameAnalysis()
        raw.face = CGRect(x: 0.3, y: 0.2, width: 0.2, height: 0.2)
        _ = stabilizer.stabilize(raw)

        let empty = FrameAnalysis()
        XCTAssertNotNil(stabilizer.stabilize(empty).face)
        XCTAssertNotNil(stabilizer.stabilize(empty).face)
        XCTAssertNotNil(stabilizer.stabilize(empty).face)
        XCTAssertNil(stabilizer.stabilize(empty).face)
    }

    func testCropSmoothingKeepsAspect() {
        var stabilizer = Stabilizer()
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let aspect: CGFloat = 0.8
        let analysisAspect: CGFloat = 0.5625
        let ratio = aspect / analysisAspect

        let first = CGRect(x: 0.10, y: 0.20, width: 0.5 * ratio, height: 0.5)
        _ = stabilizer.smoothCrop(first, aspect: aspect, visible: visible, analysisAspect: analysisAspect)
        let second = CGRect(x: 0.12, y: 0.22, width: 0.52 * ratio, height: 0.52)
        let out = stabilizer.smoothCrop(second, aspect: aspect, visible: visible, analysisAspect: analysisAspect)

        XCTAssertEqual(out.width / out.height, ratio, accuracy: 0.02)
    }
}

final class ExposureMeterTests: XCTestCase {
    func testDarkFaceRaisesBias() {
        var meter = ExposureMeter()
        var analysis = FrameAnalysis()
        analysis.faceLuma = 0.20

        let decision = meter.evaluate(analysis,
                                      mode: .portrait,
                                      now: Date(timeIntervalSince1970: 1_000),
                                      currentBias: 0)
        XCTAssertTrue(decision.changed)
        XCTAssertGreaterThan(decision.bias, 0.35)
        XCTAssertEqual(decision.reason, "脸部提亮")
    }

    func testRateLimitPreventsPumping() {
        var meter = ExposureMeter()
        var analysis = FrameAnalysis()
        analysis.faceLuma = 0.20
        let start = Date(timeIntervalSince1970: 1_000)

        let first = meter.evaluate(analysis, mode: .portrait, now: start, currentBias: 0)
        let tooSoon = meter.evaluate(analysis,
                                     mode: .portrait,
                                     now: start.addingTimeInterval(0.3),
                                     currentBias: first.bias)
        XCTAssertFalse(tooSoon.changed)

        let later = meter.evaluate(analysis,
                                   mode: .portrait,
                                   now: start.addingTimeInterval(1.4),
                                   currentBias: first.bias)
        XCTAssertTrue(later.changed)
    }

    func testHighlightsPullBiasDown() {
        var meter = ExposureMeter()
        var analysis = FrameAnalysis()
        analysis.faceLuma = 0.50
        analysis.highlightClipping = 0.30

        let decision = meter.evaluate(analysis,
                                      mode: .portrait,
                                      now: Date(timeIntervalSince1970: 0),
                                      currentBias: 0)
        XCTAssertTrue(decision.changed)
        XCTAssertLessThan(decision.bias, 0)
    }
}

final class ZoomAdvisorTests: XCTestCase {
    func testDeadbandKeepsCameraStill() {
        var advisor = ZoomAdvisor()
        let now = Date(timeIntervalSince1970: 100)
        XCTAssertNil(advisor.update(zoom: 1, desired: 1.05, confidence: 0.9, maxAutoZoom: 3, now: now))
    }

    func testSustainedErrorProducesCappedStep() {
        var advisor = ZoomAdvisor()
        let start = Date(timeIntervalSince1970: 100)

        XCTAssertNil(advisor.update(zoom: 1, desired: 2.0, confidence: 0.9, maxAutoZoom: 3, now: start))
        let step = advisor.update(zoom: 1,
                                  desired: 2.0,
                                  confidence: 0.9,
                                  maxAutoZoom: 3,
                                  now: start.addingTimeInterval(0.5))
        XCTAssertNotNil(step)
        XCTAssertLessThanOrEqual(step!, 1.35)
        XCTAssertGreaterThan(step!, 1.0)

        XCTAssertNil(advisor.update(zoom: 1,
                                    desired: 2.0,
                                    confidence: 0.9,
                                    maxAutoZoom: 3,
                                    now: start.addingTimeInterval(0.8)))
    }

    func testLowConfidenceNeverZooms() {
        var advisor = ZoomAdvisor()
        let start = Date(timeIntervalSince1970: 100)
        _ = advisor.update(zoom: 1, desired: 2, confidence: 0.1, maxAutoZoom: 3, now: start)
        XCTAssertNil(advisor.update(zoom: 1,
                                    desired: 2,
                                    confidence: 0.1,
                                    maxAutoZoom: 3,
                                    now: start.addingTimeInterval(1)))
    }
}

final class CompositionIntelligenceTests: XCTestCase {
    private let aspect: CGFloat = 1080.0 / 1920.0

    private func faceAnalysis(yaw: CGFloat?) -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.44, y: 0.30, width: 0.12, height: 0.15)
        analysis.eyeCenter = CGPoint(x: 0.50, y: 0.35)
        analysis.faceYaw = yaw
        analysis.brightness = 0.5
        return analysis
    }

    private func fullBodyPose() -> BodyPose {
        var pose = BodyPose()
        func add(_ joint: BodyPose.Joint, _ x: CGFloat, _ y: CGFloat) {
            pose.points[joint] = CGPoint(x: x, y: y)
            pose.confidence[joint] = 0.9
        }
        add(.nose, 0.50, 0.30)
        add(.neck, 0.50, 0.34)
        add(.leftShoulder, 0.43, 0.36)
        add(.rightShoulder, 0.57, 0.36)
        add(.root, 0.50, 0.55)
        add(.leftHip, 0.45, 0.55)
        add(.rightHip, 0.55, 0.55)
        add(.leftKnee, 0.45, 0.70)
        add(.rightKnee, 0.55, 0.70)
        add(.leftAnkle, 0.45, 0.85)
        add(.rightAnkle, 0.55, 0.85)
        return pose
    }

    func testGazeLeavesRoomOnLookingSide() {
        let positive = CropPlanner.plan(analysis: faceAnalysis(yaw: 0.4),
                                        mode: .portrait,
                                        aspect: .fourFive,
                                        visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                        analysisAspect: aspect)
        let positiveCenter = (0.50 - positive.rect.minX) / positive.rect.width
        XCTAssertLessThan(positiveCenter, 0.46)

        let negative = CropPlanner.plan(analysis: faceAnalysis(yaw: -0.4),
                                        mode: .portrait,
                                        aspect: .fourFive,
                                        visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                        analysisAspect: aspect)
        let negativeCenter = (0.50 - negative.rect.minX) / negative.rect.width
        XCTAssertGreaterThan(negativeCenter, 0.54)
    }

    func testFullBodyPoseKeepsFeetInFrame() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        let pose = fullBodyPose()
        analysis.bodyPose = pose
        analysis.person = pose.extent

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: aspect)

        XCTAssertEqual(plan.shotSize, .fullShot)
        XCTAssertGreaterThanOrEqual(plan.rect.maxY, 0.85)
    }

    func testPoseCutLineClassifiesShotSize() {
        let pose = fullBodyPose()

        let full = PoseFraming.shotSize(pose: pose,
                                        crop: CGRect(x: 0, y: 0.1, width: 1, height: 0.8),
                                        face: nil)
        XCTAssertEqual(full, .fullShot)

        let medium = PoseFraming.shotSize(pose: pose,
                                          crop: CGRect(x: 0, y: 0.1, width: 1, height: 0.45),
                                          face: nil)
        XCTAssertEqual(medium, .mediumShot)

        let cut = PoseFraming.jointCutDistance(pose: pose,
                                               crop: CGRect(x: 0, y: 0, width: 1, height: 0.70))
        XCTAssertEqual(cut ?? -1, 0, accuracy: 0.001)
    }

    func testHorizonDetectorFindsRow() {
        var profile = [CGFloat](repeating: 0.2, count: 48)
        for index in 24..<48 { profile[index] = 0.8 }

        let result = HorizonLocator.detect(profile: profile)
        XCTAssertNotNil(result)
        XCTAssertEqual(result!.row, 0.49, accuracy: 0.03)
        XCTAssertGreaterThan(result!.confidence, 0.8)
    }

    func testHorizonPlacedOffCenterInLandscapeCrop() {
        let rect = CropPlanner.centerCrop(aspect: 0.75,
                                          visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                          analysisAspect: aspect,
                                          horizonRow: 0.40,
                                          preferSky: false)
        let horizonInCrop = (0.40 - rect.minY) / rect.height
        XCTAssertEqual(horizonInCrop, 0.36, accuracy: 0.02)
    }

    func testFaceToneAndSharpnessLowerScore() {
        var analysis = faceAnalysis(yaw: nil)
        analysis.faceLuma = 0.52
        analysis.sharpness = 0.9
        analysis.highlightClipping = 0

        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: visible,
                                    analysisAspect: aspect)
        let good = CompositionRules.evaluate(analysis: analysis, plan: plan, mode: .portrait, visible: visible)

        analysis.faceLuma = 0.12
        analysis.sharpness = 0.03
        analysis.highlightClipping = 0.15
        let bad = CompositionRules.evaluate(analysis: analysis, plan: plan, mode: .portrait, visible: visible)

        XCTAssertGreaterThan(good.score, bad.score + 5)
    }
}
