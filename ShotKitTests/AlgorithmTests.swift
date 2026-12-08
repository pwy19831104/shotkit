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

final class ExposureFusionTests: XCTestCase {
    func testShouldBracketDecision() {
        var highDR = FrameAnalysis()
        highDR.highlightClipping = 0.10
        highDR.shadowClipping = 0.40
        XCTAssertTrue(ExposureFusion.shouldBracket(highDR, mode: .street))

        // v49：始终多帧合成——低光比场景也触发（热状态门控在 shouldUseBracket）
        var shadowsOnly = FrameAnalysis()
        shadowsOnly.highlightClipping = 0.02
        shadowsOnly.shadowClipping = 0.50
        XCTAssertTrue(ExposureFusion.shouldBracket(shadowsOnly, mode: .street))

        var highlightsOnly = FrameAnalysis()
        highlightsOnly.highlightClipping = 0.20
        highlightsOnly.shadowClipping = 0.10
        XCTAssertTrue(ExposureFusion.shouldBracket(highlightsOnly, mode: .street))

        var night = FrameAnalysis()
        night.highlightClipping = 0.0
        night.shadowClipping = 0.40
        XCTAssertTrue(ExposureFusion.shouldBracket(night, mode: .night))

        XCTAssertFalse(ExposureFusion.shouldBracket(nil, mode: .street))
    }

    func testBlendPullsHighlightsFromDarkFrame() {
        let extent = CGRect(x: 0, y: 0, width: 16, height: 16)
        let dark = CIImage(color: CIColor(red: 0.2, green: 0.2, blue: 0.2)).cropped(to: extent)
        let mid = CIImage(color: CIColor(red: 0.95, green: 0.95, blue: 0.95)).cropped(to: extent)
        let bright = CIImage(color: CIColor(red: 0.95, green: 0.95, blue: 0.95)).cropped(to: extent)

        guard let out = ExposureFusion.blendExposures(alignedDark: dark,
                                                     mid: mid,
                                                     alignedBright: bright,
                                                     extent: extent) else {
            XCTFail("融合失败")
            return
        }
        let value = Self.renderCenterPixel(out, extent: extent)
        XCTAssertLessThan(value, 0.35, "高光区应换成暗帧，实际 \(value)")
    }

    func testBlendPullsShadowsFromBrightFrame() {
        let extent = CGRect(x: 0, y: 0, width: 16, height: 16)
        let dark = CIImage(color: CIColor(red: 0.1, green: 0.1, blue: 0.1)).cropped(to: extent)
        let mid = CIImage(color: CIColor(red: 0.1, green: 0.1, blue: 0.1)).cropped(to: extent)
        let bright = CIImage(color: CIColor(red: 0.8, green: 0.8, blue: 0.8)).cropped(to: extent)

        guard let out = ExposureFusion.blendExposures(alignedDark: dark,
                                                     mid: mid,
                                                     alignedBright: bright,
                                                     extent: extent) else {
            XCTFail("融合失败")
            return
        }
        let value = Self.renderCenterPixel(out, extent: extent)
        XCTAssertGreaterThan(value, 0.55, "阴影区应换成亮帧，实际 \(value)")
    }

    func testBlendKeepsMidtones() {
        let extent = CGRect(x: 0, y: 0, width: 16, height: 16)
        let dark = CIImage(color: CIColor(red: 0.2, green: 0.2, blue: 0.2)).cropped(to: extent)
        let mid = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: extent)
        let bright = CIImage(color: CIColor(red: 0.8, green: 0.8, blue: 0.8)).cropped(to: extent)

        guard let out = ExposureFusion.blendExposures(alignedDark: dark,
                                                     mid: mid,
                                                     alignedBright: bright,
                                                     extent: extent) else {
            XCTFail("融合失败")
            return
        }
        let value = Self.renderCenterPixel(out, extent: extent)
        XCTAssertEqual(value, 0.5, accuracy: 0.08, "中间调应基本保持基准帧，实际 \(value)")
    }

    private static func renderCenterPixel(_ image: CIImage, extent: CGRect) -> CGFloat {
        let width = Int(extent.width)
        let height = Int(extent.height)
        let rowBytes = width * 4
        var bitmap = [UInt8](repeating: 0, count: rowBytes * height)
        let context = CIContext(options: [.cacheIntermediates: false])
        context.render(image,
                       toBitmap: &bitmap,
                       rowBytes: rowBytes,
                       bounds: extent,
                       format: .RGBA8,
                       colorSpace: CGColorSpaceCreateDeviceRGB())
        // 取中心像素，避开羽化对边缘的影响。
        let x = width / 2
        let y = height / 2
        let offset = y * rowBytes + x * 4
        let r = Double(bitmap[offset]) / 255.0
        let g = Double(bitmap[offset + 1]) / 255.0
        let b = Double(bitmap[offset + 2]) / 255.0
        return CGFloat(0.299 * r + 0.587 * g + 0.114 * b)
    }
}

final class TextProtectionTests: XCTestCase {
    func testAvoidTextClippingShiftsUp() {
        let rect = CGRect(x: 0.1, y: 0.20, width: 0.8, height: 0.6) // maxY = 0.80
        let text = CGRect(x: 0.3, y: 0.75, width: 0.4, height: 0.08)
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)

        let adjusted = CropPlanner.avoidTextClipping(rect, visible: visible, textRegions: [text])
        XCTAssertEqual(CropPlanner.clippedTextCount(adjusted, textRegions: [text]), 0)
        // 最小位移优先：框底对齐字底，只下移 0.03
        XCTAssertEqual(adjusted.minY, 0.23, accuracy: 0.001)
        // 文字基本完整在框内（带浮点 epsilon，不依赖 CGRect.contains 的精确性）
        XCTAssertGreaterThanOrEqual(adjusted.maxY, text.maxY - 0.001)
        XCTAssertLessThanOrEqual(adjusted.minY, text.minY + 0.001)
    }

    func testTextInsideCropIsNotShifted() {
        let rect = CGRect(x: 0.1, y: 0.10, width: 0.8, height: 0.8)
        let text = CGRect(x: 0.4, y: 0.20, width: 0.2, height: 0.05)
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)

        let adjusted = CropPlanner.avoidTextClipping(rect, visible: visible, textRegions: [text])
        XCTAssertEqual(adjusted, rect)
        XCTAssertEqual(CropPlanner.clippedTextCount(adjusted, textRegions: [text]), 0)
    }

    func testPlanProtectsTextAtBottom() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.22, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.50, y: 0.30)
        analysis.textRegions = [CGRect(x: 0.30, y: 0.78, width: 0.40, height: 0.06)]
        analysis.brightness = 0.5

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: 1080.0 / 1920.0)
        XCTAssertEqual(plan.clippedTextCount, 0)
    }

    func testClippedTextLowersScore() {
        var analysis = FrameAnalysis()
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.5, y: 0.34)
        analysis.brightness = 0.5
        analysis.contrast = 0.25
        analysis.textRegions = [CGRect(x: 0.30, y: 0.78, width: 0.40, height: 0.06)]

        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: visible,
                                    analysisAspect: 1080.0 / 1920.0)
        var bad = plan
        bad.clippedTextCount = 1
        let goodResult = CompositionRules.evaluate(analysis: analysis, plan: plan, mode: .portrait, visible: visible)
        let badResult = CompositionRules.evaluate(analysis: analysis, plan: bad, mode: .portrait, visible: visible)
        XCTAssertGreaterThan(goodResult.score, badResult.score)
        XCTAssertTrue(badResult.hints.contains { $0.contains("文字") })
    }
}

final class CropVariantTests: XCTestCase {
    private func faceAnalysis() -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.50, y: 0.34)
        analysis.brightness = 0.5
        return analysis
    }

    func testVariantsProduceDifferentCropSizes() {
        let analysis = faceAnalysis()
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)

        func plan(_ variant: CropVariant) -> CropPlan {
            CropPlanner.plan(analysis: analysis,
                             mode: .portrait,
                             aspect: .fourFive,
                             visible: visible,
                             analysisAspect: 1080.0 / 1920.0,
                             fillMultiplier: variant.fillMultiplier)
        }

        let safety = plan(.safety)
        let closeUp = plan(.closeUp)
        let room = plan(.room)

        XCTAssertLessThan(closeUp.areaFraction, safety.areaFraction)
        XCTAssertGreaterThan(room.areaFraction, safety.areaFraction)
    }
}

final class PreferenceLearnerTests: XCTestCase {
    func testSignalsMovePadding() {
        let learner = PreferenceLearner(store: UserDefaults(suiteName: "test.pref\(UUID())")!)
        XCTAssertEqual(learner.padding, 0.5, accuracy: 0.001)

        learner.record(.closeUpChosen)
        XCTAssertEqual(learner.padding, 0.35, accuracy: 0.001)
        XCTAssertEqual(learner.fillAdjustment, 1.15 - 0.30 * 0.35, accuracy: 0.001)

        learner.record(.roomChosen)
        XCTAssertEqual(learner.padding, 0.50, accuracy: 0.001)
    }

    func testPaddingIsClamped() {
        let learner = PreferenceLearner(store: UserDefaults(suiteName: "test.pref\(UUID())")!)
        for _ in 0..<10 { learner.record(.roomChosen) }
        XCTAssertEqual(learner.padding, 1.0, accuracy: 0.001)

        for _ in 0..<20 { learner.record(.closeUpChosen) }
        XCTAssertEqual(learner.padding, 0.0, accuracy: 0.001)
    }

    func testPersistenceRoundTrip() {
        let suite = "test.pref.persist\(UUID())"
        let first = PreferenceLearner(store: UserDefaults(suiteName: suite)!)
        first.record(.closeUpChosen)

        let second = PreferenceLearner(store: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(second.padding, 0.35, accuracy: 0.001)
    }

    func testStyleNameBands() {
        let store = UserDefaults(suiteName: "test.pref\(UUID())")!
        let compact = PreferenceLearner(store: store)
        for _ in 0..<3 { compact.record(.closeUpChosen) } // 0.05
        XCTAssertEqual(compact.styleName, "紧凑特写")

        let balanced = PreferenceLearner(store: UserDefaults(suiteName: "test.pref\(UUID())")!)
        XCTAssertEqual(balanced.styleName, "均衡构图")
    }
}

final class GroupFramingTests: XCTestCase {
    func testFacesUnionWithPaddingAndMemberCount() {
        let faces = [
            CGRect(x: 0.30, y: 0.30, width: 0.15, height: 0.20),
            CGRect(x: 0.55, y: 0.28, width: 0.15, height: 0.20)
        ]
        let subject = GroupFraming.subject(faces: faces)
        XCTAssertNotNil(subject)
        XCTAssertEqual(subject!.memberCount, 2)
        XCTAssertLessThanOrEqual(subject!.rect.minX, 0.30)
        XCTAssertGreaterThanOrEqual(subject!.rect.maxX, 0.70)
        XCTAssertLessThanOrEqual(subject!.rect.minY, 0.28)
        XCTAssertGreaterThanOrEqual(subject!.rect.maxY, 0.48)
    }

    func testTinyBackgroundFaceIsIgnored() {
        let faces = [
            CGRect(x: 0.30, y: 0.30, width: 0.20, height: 0.26),
            CGRect(x: 0.55, y: 0.31, width: 0.19, height: 0.25),
            CGRect(x: 0.90, y: 0.10, width: 0.01, height: 0.013) // 远处路人
        ]
        let subject = GroupFraming.subject(faces: faces)
        XCTAssertEqual(subject!.memberCount, 2)
        XCTAssertLessThan(subject!.rect.maxX, 0.85)
    }

    func testGroupCropKeepsAllMembers() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.faces = [
            CGRect(x: 0.30, y: 0.30, width: 0.14, height: 0.18),
            CGRect(x: 0.56, y: 0.29, width: 0.14, height: 0.18)
        ]
        analysis.face = analysis.faces[0]
        analysis.brightness = 0.5

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: 1080.0 / 1920.0)

        XCTAssertTrue(plan.isGroup)
        let margin: CGFloat = 0.005
        for face in analysis.faces {
            XCTAssertTrue(plan.rect.insetBy(dx: -margin, dy: -margin).contains(face),
                          "face \(face) 不在合影裁切框内")
        }
        XCTAssertEqual(GroupFraming.clippedMembers(faces: analysis.faces, crop: plan.rect), 0)
    }

    func testGroupShotSizeIsBodyBased() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.faces = [
            CGRect(x: 0.34, y: 0.30, width: 0.14, height: 0.18),
            CGRect(x: 0.52, y: 0.30, width: 0.14, height: 0.18)
        ]
        analysis.face = analysis.faces[0]
        analysis.brightness = 0.5

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: 1080.0 / 1920.0)
        XCTAssertFalse(plan.subjectIsFace)
        XCTAssertTrue(plan.shotSize == .mediumShot || plan.shotSize == .fullShot || plan.shotSize == .wideShot)
    }
}

final class SceneClassifierTests: XCTestCase {
    func testFoodLabels() {
        let labels = [("pizza", CGFloat(0.9)), ("restaurant", CGFloat(0.4))]
        XCTAssertEqual(SceneClassifier.category(from: labels), .food)
    }

    func testPetLabels() {
        let labels = [("golden_retriever", CGFloat(0.8)), ("dog", CGFloat(0.5))]
        XCTAssertEqual(SceneClassifier.category(from: labels), .pet)
    }

    func testArchitectureAndLandscape() {
        XCTAssertEqual(SceneClassifier.category(from: [("skyscraper", 0.85)]), .architecture)
        XCTAssertEqual(SceneClassifier.category(from: [("alp", 0.7), ("mountain", 0.4)]), .landscape)
    }

    func testLowConfidenceReturnsNil() {
        XCTAssertNil(SceneClassifier.category(from: [("pizza", 0.2), ("restaurant", 0.1)]))
        XCTAssertNil(SceneClassifier.category(from: [("lampshade", 0.9)]))
    }

    func testAutoDetectionRoutesScenes() {
        var dark = FrameAnalysis()
        dark.brightness = 0.15
        XCTAssertEqual(MasterDirector.detect(dark), .night)

        var food = FrameAnalysis()
        food.brightness = 0.5
        food.sceneLabels = [("pizza", 0.8)]
        XCTAssertEqual(MasterDirector.detect(food), .food)

        var pet = FrameAnalysis()
        pet.brightness = 0.5
        pet.sceneLabels = [("golden_retriever", 0.8)]
        XCTAssertEqual(MasterDirector.detect(pet), .pet)

        var building = FrameAnalysis()
        building.brightness = 0.5
        building.sceneLabels = [("skyscraper", 0.8)]
        XCTAssertEqual(MasterDirector.detect(building), .landscape)

        var face = FrameAnalysis()
        face.brightness = 0.5
        face.face = CGRect(x: 0.4, y: 0.3, width: 0.2, height: 0.2)
        face.sceneLabels = [("pizza", 0.9)] // 有人脸时食物标签不生效
        XCTAssertEqual(MasterDirector.detect(face), .portrait)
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

// MARK: - A9 引导线/对称 + 黄金分割

final class GeometryFeaturesTests: XCTestCase {
    private func grid(_ fill: (Int, Int) -> CGFloat) -> [[CGFloat]] {
        (0..<16).map { col in (0..<24).map { row in fill(col, row) } }
    }

    func testSymmetricGridScoresHigh() {
        let symmetric = grid { col, row in
            CGFloat(0.3 + Double((col + row) % 3) * 0.05)
        }
        // 镜像一致 → 高分
        XCTAssertGreaterThanOrEqual(GeometryFeatures.symmetry(grid: symmetric)!, 0.95)
    }

    func testAsymmetricGridScoresLower() {
        let asymmetric = grid { col, row in col < 8 ? 0.2 : 0.8 }
        let score = GeometryFeatures.symmetry(grid: asymmetric)!
        XCTAssertLessThan(score, 0.6)
        XCTAssertGreaterThan(score, 0.3)
    }

    func testLeadingLineDetectsRightDownDiagonal() {
        // 左上 → 右下亮带（row ≈ col*1.5）
        let diagonal = grid { col, row in
            abs(CGFloat(row) - CGFloat(col) * 1.5) < 1.2 ? 0.8 : 0.2
        }
        let line = GeometryFeatures.leadingLine(grid: diagonal)
        XCTAssertNotNil(line)
        XCTAssertGreaterThan(line!.strength, 0.35)
        XCTAssertGreaterThan(line!.slope, 0.2)
    }

    func testLeadingLineDetectsRightUpDiagonal() {
        // 左下 → 右上亮带（row ≈ (15-col)*1.5）
        let diagonal = grid { col, row in
            abs(CGFloat(row) - CGFloat(15 - col) * 1.5) < 1.2 ? 0.8 : 0.2
        }
        let line = GeometryFeatures.leadingLine(grid: diagonal)
        XCTAssertNotNil(line)
        XCTAssertLessThan(line!.slope, -0.2)
    }
}

final class GoldenRatioTests: XCTestCase {
    private func landscapeAnalysis() -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        // height 0.12 → cropHeight = 0.5 → cropWidth ≈ 0.67 < 1，锚点才能生效
        analysis.salient = CGRect(x: 0.35, y: 0.44, width: 0.30, height: 0.12)
        analysis.brightness = 0.5
        return analysis
    }

    private func makePlan(for analysis: FrameAnalysis) -> CropPlan {
        CropPlanner.plan(analysis: analysis,
                         mode: .landscape,
                         aspect: .threeFour,
                         visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                         analysisAspect: 1080.0 / 1920.0)
    }

    /// 主体在裁切框内的相对水平位置。
    private func subjectCenter(in plan: CropPlan, subject: CGRect) -> CGFloat {
        (subject.midX - plan.rect.minX) / plan.rect.width
    }

    func testEnvironmentDefaultsToGoldenRatioAnchor() {
        let plan = makePlan(for: landscapeAnalysis())
        XCTAssertEqual(subjectCenter(in: plan, subject: landscapeAnalysis().salient!),
                       0.382, accuracy: 0.02)
    }

    func testLeadingLineRightUpPutsSubjectRight() {
        var analysis = landscapeAnalysis()
        analysis.leadingLine = LeadingLine(slope: -0.6, strength: 0.5)
        let plan = makePlan(for: analysis)
        XCTAssertEqual(subjectCenter(in: plan, subject: analysis.salient!), 0.618, accuracy: 0.02)
    }

    func testLeadingLineRightDownPutsSubjectLeft() {
        var analysis = landscapeAnalysis()
        analysis.leadingLine = LeadingLine(slope: 0.6, strength: 0.5)
        let plan = makePlan(for: analysis)
        XCTAssertEqual(subjectCenter(in: plan, subject: analysis.salient!), 0.382, accuracy: 0.02)
    }

    func testSymmetryOverridesAnchorToCenter() {
        var analysis = landscapeAnalysis()
        analysis.symmetry = 0.9
        analysis.leadingLine = LeadingLine(slope: -0.6, strength: 0.5) // 对称优先级更高
        let plan = makePlan(for: analysis)
        XCTAssertEqual(subjectCenter(in: plan, subject: analysis.salient!), 0.5, accuracy: 0.02)
    }

    func testSymmetryOffsetLowersScoreAndHints() {
        var analysis = landscapeAnalysis()
        analysis.symmetry = 0.9
        let visible = CGRect(x: 0, y: 0, width: 1, height: 1)
        let plan = makePlan(for: analysis)

        // 手工偏移主体到左侧（偏离中线），构造「不对称构图」变体
        var offAnalysis = analysis
        offAnalysis.salient = CGRect(x: 0.05, y: 0.44, width: 0.30, height: 0.12)
        let offPlan = makePlan(for: offAnalysis)

        let centered = CompositionRules.evaluate(analysis: analysis, plan: plan, mode: .landscape, visible: visible)
        let offset = CompositionRules.evaluate(analysis: offAnalysis, plan: offPlan, mode: .landscape, visible: visible)
        XCTAssertGreaterThan(centered.score, offset.score)
        XCTAssertTrue(offset.hints.contains { $0.contains("对称") })
    }

    func testWeakLeadingLineDoesNotMoveAnchor() {
        var analysis = landscapeAnalysis()
        analysis.leadingLine = LeadingLine(slope: -0.6, strength: 0.2) // 低于阈值
        let plan = makePlan(for: analysis)
        XCTAssertEqual(subjectCenter(in: plan, subject: analysis.salient!), 0.382, accuracy: 0.02)
    }
}

// MARK: - v7 热状态降频 / 陀螺仪水平 / 决定性瞬间

final class AnalysisThrottleTests: XCTestCase {
    func testCriticalThermalSlowsEverything() {
        let policy = AnalysisThrottle.policy(thermal: .critical, averageProcessing: 0.05)
        XCTAssertEqual(policy.frameInterval, 0.5)
        XCTAssertEqual(policy.poseStride, 4)
        XCTAssertEqual(policy.classifyStride, 0) // 分类停用
    }

    func testSeriousThermalStopsClassification() {
        let policy = AnalysisThrottle.policy(thermal: .serious, averageProcessing: 0.05)
        XCTAssertEqual(policy.classifyStride, 0)
        XCTAssertEqual(policy.frameInterval, 0.3)
    }

    func testFairThermalKeepsBasics() {
        let policy = AnalysisThrottle.policy(thermal: .fair, averageProcessing: 0.05)
        XCTAssertEqual(policy.frameInterval, 0.2)
        XCTAssertEqual(policy.poseStride, 2)
        XCTAssertEqual(policy.classifyStride, 40)
    }

    func testNominalAdaptsToSlowProcessing() {
        let fast = AnalysisThrottle.policy(thermal: .nominal, averageProcessing: 0.08)
        XCTAssertEqual(fast.frameInterval, 0.12)
        XCTAssertEqual(fast.classifyStride, 20)

        let slow = AnalysisThrottle.policy(thermal: .nominal, averageProcessing: 0.30)
        XCTAssertEqual(slow.frameInterval, 0.25)
        XCTAssertEqual(slow.classifyStride, 40)
    }
}

final class MotionTiltTests: XCTestCase {
    func testRollToDegreesConversion() {
        XCTAssertEqual(MotionTiltProvider.angle(fromRoll: 0), 0, accuracy: 0.001)
        XCTAssertEqual(MotionTiltProvider.angle(fromRoll: .pi / 4), -45, accuracy: 0.001)
        XCTAssertEqual(MotionTiltProvider.angle(fromRoll: -.pi / 6), 30, accuracy: 0.001)
    }

    func testFusionPrefersVisual() {
        XCTAssertEqual(HorizonFusion.pick(visual: 2.5, motion: -3.0), 2.5)
        XCTAssertEqual(HorizonFusion.pick(visual: nil, motion: -3.0), -3.0)
        XCTAssertNil(HorizonFusion.pick(visual: nil, motion: nil))
    }
}

final class MomentDetectorTests: XCTestCase {
    func testLowQualityNeverPeaks() {
        var detector = MomentDetector()
        let state = detector.update(faceQuality: 0.3, sharpness: 0.2, now: 1_000)
        XCTAssertFalse(state.isPeak)
        XCTAssertFalse(state.captured)
    }

    func testRiseAndFallMarksPeakOnlyAtTop() {
        var detector = MomentDetector()
        let start = TimeInterval(1_000)

        _ = detector.update(faceQuality: 0.5, sharpness: 0.5, now: start)
        let rising = detector.update(faceQuality: 0.7, sharpness: 0.7, now: start + 0.2)
        let peak = detector.update(faceQuality: 0.95, sharpness: 0.9, now: start + 0.4)
        let falling = detector.update(faceQuality: 0.6, sharpness: 0.6, now: start + 0.6)

        XCTAssertTrue(rising.isPeak) // v57：加权质量 0.7 已超新阈值 0.58，上升期也达标
        XCTAssertTrue(peak.isPeak)
        XCTAssertFalse(falling.isPeak)
    }

    func testWindowExpiresOldPeaks() {
        var detector = MomentDetector()
        let start = TimeInterval(1_000)

        _ = detector.update(faceQuality: 0.95, sharpness: 0.95, now: start)
        // 窗口 1.5s 过后，旧峰值过期，较低质量也能成为新峰值（若超阈值）
        let later = detector.update(faceQuality: 0.8, sharpness: 0.8, now: start + 1.6)
        XCTAssertTrue(later.isPeak)
    }

    func testAutoCaptureRespectsCooldown() {
        var detector = MomentDetector()
        detector.autoCaptureEnabled = true
        let start = TimeInterval(1_000)

        let first = detector.update(faceQuality: 0.95, sharpness: 0.95, now: start)
        XCTAssertTrue(first.captured)

        // 冷却期内再峰值也不触发
        let second = detector.update(faceQuality: 0.98, sharpness: 0.98, now: start + 1.0)
        XCTAssertTrue(second.isPeak)
        XCTAssertFalse(second.captured)

        // 冷却过后可再次触发
        let third = detector.update(faceQuality: 0.97, sharpness: 0.97, now: start + 3.0)
        XCTAssertTrue(third.captured)
    }

    func testNoFaceDiscountsSharpness() {
        var detector = MomentDetector()
        let withFace = detector.update(faceQuality: 0.8, sharpness: 0.8, now: 1_000)
        var detector2 = MomentDetector()
        let withoutFace = detector2.update(faceQuality: nil, sharpness: 0.8, now: 1_000)

        XCTAssertEqual(withoutFace.quality, 0.8 * 0.6, accuracy: 0.001)
        XCTAssertGreaterThan(withFace.quality, withoutFace.quality)
    }

    func testAutoCaptureDisabledByDefault() {
        var detector = MomentDetector()
        let state = detector.update(faceQuality: 0.99, sharpness: 0.99, now: 1_000)
        XCTAssertTrue(state.isPeak)
        XCTAssertFalse(state.captured)
    }
}

// MARK: - A19 相册照片一键大师构图

final class StaticPhotoAnalyzerTests: XCTestCase {
    private func makePortrait(left: UIColor, right: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 1080, height: 1920)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            left.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1080, height: 1920))
            right.setFill()
            context.fill(CGRect(x: 540, y: 0, width: 540, height: 1920))
        }
    }

    /// 竖图左白右黑 → 顺时针旋转 90° 后：原图左边（白）在缓冲区顶部（顶部朝右）。
    func testBufferRotatesContentClockwise() {
        let image = makePortrait(left: .white, right: .black)
        guard let staticBuffer = StaticPhotoAnalyzer.makeBuffer(from: image) else {
            XCTFail("buffer 创建失败")
            return
        }
        let buffer = staticBuffer.pixelBuffer

        // 1080×1920 → scale=1，旋转后 1920×1080
        XCTAssertEqual(CVPixelBufferGetWidth(buffer), 1920)
        XCTAssertEqual(CVPixelBufferGetHeight(buffer), 1080)
        XCTAssertEqual(staticBuffer.orientation, .right)
        XCTAssertTrue(staticBuffer.upright)

        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else {
            XCTFail("Y 平面为空")
            return
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let pointer = base.assumingMemoryBound(to: UInt8.self)

        // 旋转后：原图左边（白）→ 缓冲区顶部。顶部行应亮、底部行应暗。
        let topLuma = pointer[0]
        let bottomLuma = pointer[(1080 - 1) * bytesPerRow]
        XCTAssertGreaterThan(topLuma, 180, "顶部应为白色（原图左边）")
        XCTAssertLessThan(bottomLuma, 80, "底部应为黑色（原图右边）")
    }

    func testVariantRenderingProducesAspectRatio() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.5, y: 0.34)
        analysis.brightness = 0.5

        let context = VariantRendering.Context(analysis: analysis,
                                               mode: .portrait,
                                               aspect: .fourFive,
                                               look: .natural,
                                               analysisAspect: 1080.0 / 1920.0,
                                               visible: CGRect(x: 0, y: 0, width: 1, height: 1))

        let image = UIGraphicsImageRenderer(size: CGSize(width: 1080, height: 1920)).image { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1080, height: 1920))
        }

        let rendered = VariantRendering.render(image: image, context: context, variant: .safety)
        XCTAssertNotNil(rendered)
        let ratio = rendered!.size.width / rendered!.size.height
        XCTAssertEqual(ratio, 4.0 / 5.0, accuracy: 0.02)
    }

    func testAnalyzeStaticPhotoCompletes() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1080, height: 1920)).image { context in
            UIColor(white: 0.5, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1080, height: 1920))
        }

        let expectation = expectation(description: "static analysis")
        StaticPhotoAnalyzer.analyze(image) { analysis in
            XCTAssertEqual(analysis.imageAspect, 1080.0 / 1920.0, accuracy: 0.01)
            XCTAssertEqual(analysis.brightness, 0.5, accuracy: 0.06)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 30)
    }
}

// MARK: - B 批：相机生命周期健壮性（对标美摄工程模式）

final class CameraLifecycleTests: XCTestCase {
    func testHappyPathTransitions() {
        XCTAssertEqual(CameraLifecycle.next(.idle, event: .requestStart), .requestingPermission)
        XCTAssertEqual(CameraLifecycle.next(.requestingPermission, event: .permissionGranted), .configuring)
        XCTAssertEqual(CameraLifecycle.next(.configuring, event: .configureFinished), .running)
        XCTAssertEqual(CameraLifecycle.next(.running, event: .requestStop), .stopped)
        XCTAssertEqual(CameraLifecycle.next(.stopped, event: .requestStart), .requestingPermission)
    }

    func testInterruptionCycleRestoresRunning() {
        XCTAssertEqual(CameraLifecycle.next(.running, event: .interruptionBegan), .interrupted)
        XCTAssertEqual(CameraLifecycle.next(.interrupted, event: .interruptionEnded), .configuring)
        XCTAssertEqual(CameraLifecycle.next(.configuring, event: .configureFinished), .running)
    }

    func testIllegalTransitionsReturnNil() {
        // 未请求就开始配置、运行中重复开始等非法迁移
        XCTAssertNil(CameraLifecycle.next(.idle, event: .configureFinished))
        XCTAssertNil(CameraLifecycle.next(.running, event: .permissionGranted))
        XCTAssertNil(CameraLifecycle.next(.interrupted, event: .interruptionBegan))
        XCTAssertNil(CameraLifecycle.next(.stopped, event: .interruptionEnded))
        // 中断结束但当前不是 interrupted：忽略
        XCTAssertNil(CameraLifecycle.next(.running, event: .interruptionEnded))
    }

    func testFailureTransitions() {
        XCTAssertEqual(CameraLifecycle.next(.configuring, event: .configureFailed), .idle)
        XCTAssertEqual(CameraLifecycle.next(.requestingPermission, event: .permissionDenied), .idle)
    }
}

final class LatestValueControlsTests: XCTestCase {
    func testLatestValueWins() {
        var controls = LatestValueControls()
        controls.setZoom(2.0)
        controls.setZoom(3.0)
        controls.setExposureBias(0.3)
        controls.setExposureBias(0.7)

        let snapshot = controls.drain()
        XCTAssertEqual(snapshot.zoom, 3.0)
        XCTAssertEqual(snapshot.exposureBias, 0.7)
        // drain 后清空
        XCTAssertNil(controls.drain().zoom)
    }

    func testClearZoomOnly() {
        var controls = LatestValueControls()
        controls.setZoom(2.0)
        controls.setExposureBias(0.3)
        controls.clearZoom()
        let snapshot = controls.drain()
        XCTAssertNil(snapshot.zoom)
        XCTAssertEqual(snapshot.exposureBias, 0.3)
    }
}

final class FrameFreshnessTests: XCTestCase {
    func testFreshFrameIsAccepted() {
        let now = CFAbsoluteTimeGetCurrent()
        XCTAssertTrue(FrameFreshness.isFresh(capturedAt: now - 0.05, now: now))
        XCTAssertTrue(FrameFreshness.isFresh(capturedAt: now - 0.15, now: now))
    }

    func testStaleFrameIsRejected() {
        let now = CFAbsoluteTimeGetCurrent()
        XCTAssertFalse(FrameFreshness.isFresh(capturedAt: now - 0.2, now: now))
        XCTAssertFalse(FrameFreshness.isFresh(capturedAt: now - 2.0, now: now))
    }

    func testMissingTimestampIsRejected() {
        XCTAssertFalse(FrameFreshness.isFresh(capturedAt: nil))
    }
}

// MARK: - v10 设备分级门控 + 渲染熔断

final class DeviceTierTests: XCTestCase {
    func testNominalAllowsFastDevice() {
        XCTAssertTrue(DeviceTier.supportsBracket(averageProcessing: 0.10, thermal: .nominal))
        XCTAssertTrue(DeviceTier.supportsBracket(averageProcessing: 0.30, thermal: .nominal))
    }

    func testNominalBlocksSlowDevice() {
        XCTAssertFalse(DeviceTier.supportsBracket(averageProcessing: 0.35, thermal: .nominal))
    }

    func testSeriousThermalAlwaysBlocks() {
        XCTAssertFalse(DeviceTier.supportsBracket(averageProcessing: 0.05, thermal: .serious))
        XCTAssertFalse(DeviceTier.supportsBracket(averageProcessing: 0.05, thermal: .critical))
    }

    func testFairThermalHasTighterBudget() {
        XCTAssertTrue(DeviceTier.supportsBracket(averageProcessing: 0.15, thermal: .fair))
        XCTAssertFalse(DeviceTier.supportsBracket(averageProcessing: 0.25, thermal: .fair))
    }
}

final class RenderHealthTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)

    func testSingleFailureDoesNotTrip() {
        var health = RenderHealth()
        health.recordFailure(now: start)
        health.recordFailure(now: start.addingTimeInterval(1))
        XCTAssertFalse(health.isOpen)
        XCTAssertEqual(health.recentFailures, 2)
    }

    func testThirdFailureTripsBreaker() {
        var health = RenderHealth()
        health.recordFailure(now: start)
        health.recordFailure(now: start.addingTimeInterval(1))
        let tripped = health.recordFailure(now: start.addingTimeInterval(2))
        XCTAssertTrue(tripped)
        XCTAssertTrue(health.isOpen)
    }

    func testSuccessResetsBreaker() {
        var health = RenderHealth()
        health.recordFailure(now: start)
        health.recordFailure(now: start.addingTimeInterval(1))
        health.recordFailure(now: start.addingTimeInterval(2))
        XCTAssertTrue(health.isOpen)

        health.recordSuccess()
        XCTAssertFalse(health.isOpen)
        XCTAssertEqual(health.recentFailures, 0)
    }

    func testWindowExpiryResetsFailureCount() {
        var health = RenderHealth()
        health.recordFailure(now: start)
        health.recordFailure(now: start.addingTimeInterval(1))
        // 窗口 30s 过期后，失败计数清零，再失败不熔断
        health.recordFailure(now: start.addingTimeInterval(31))
        XCTAssertEqual(health.recentFailures, 1)
        XCTAssertFalse(health.isOpen)
    }
}

// MARK: - v11 相册批量

final class BatchProcessorTests: XCTestCase {
    func testProcessesAllItemsInOrder() {
        let processor = BatchProcessor()
        var processed: [Int] = []
        let lock = NSLock()
        let done = expectation(description: "done")

        processor.onComplete = { done.fulfill() }
        processor.run(items: [1, 2, 3]) { item, next in
            lock.lock()
            processed.append(item)
            lock.unlock()
            next()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(processed, [1, 2, 3])
    }

    func testProgressCallbacks() {
        let processor = BatchProcessor()
        var progress: [(Int, Int)] = []
        let lock = NSLock()
        let done = expectation(description: "done")

        processor.onProgress = { completed, total in
            lock.lock()
            progress.append((completed, total))
            lock.unlock()
        }
        processor.onComplete = { done.fulfill() }
        processor.run(items: [1, 2]) { _, next in next() }
        wait(for: [done], timeout: 5)

        XCTAssertEqual(progress.count, 2)
        XCTAssertEqual(progress.last?.0, 2)
        XCTAssertEqual(progress.last?.1, 2)
    }

    func testCancelStopsBatch() {
        let processor = BatchProcessor()
        var processed = 0
        let done = expectation(description: "done")

        processor.onComplete = { done.fulfill() }
        processor.run(items: [1, 2, 3, 4]) { item, next in
            processed += 1
            if item == 2 { processor.cancel() }
            next()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(processed, 2)
    }
}

// MARK: - v12 横屏照片 + 新 look

final class LandscapePhotoTests: XCTestCase {
    private func makeLandscape(left: UIColor, right: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 1200, height: 800)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            left.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 800))
            right.setFill()
            context.fill(CGRect(x: 600, y: 0, width: 600, height: 800))
        }
    }

    func testLandscapeBufferKeepsOrientation() {
        let image = makeLandscape(left: .white, right: .black)
        guard let staticBuffer = StaticPhotoAnalyzer.makeBuffer(from: image) else {
            XCTFail("buffer 创建失败")
            return
        }
        // 1200×800 → scale=1，不旋转：buffer 保持横图、upright=false、orientation .up
        XCTAssertEqual(CVPixelBufferGetWidth(staticBuffer.pixelBuffer), 1200)
        XCTAssertEqual(CVPixelBufferGetHeight(staticBuffer.pixelBuffer), 800)
        XCTAssertEqual(staticBuffer.orientation, .up)
        XCTAssertFalse(staticBuffer.upright)

        let buffer = staticBuffer.pixelBuffer
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else {
            XCTFail("Y 平面为空")
            return
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let pointer = base.assumingMemoryBound(to: UInt8.self)
        // 不旋转：左边白（列 0）、右边黑（最后一列）
        let leftLuma = pointer[bytesPerRow * 400]
        let rightLuma = pointer[bytesPerRow * 400 + 1199]
        XCTAssertGreaterThan(leftLuma, 180, "左边应为白色")
        XCTAssertLessThan(rightLuma, 80, "右边应为黑色")
    }

    func testLandscapeAnalyzeReportsWideAspect() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 800)).image { context in
            UIColor(white: 0.5, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 800))
        }
        let expectation = expectation(description: "landscape analysis")
        StaticPhotoAnalyzer.analyze(image) { analysis in
            XCTAssertGreaterThan(analysis.imageAspect, 1.0)
            XCTAssertEqual(analysis.imageAspect, 1.5, accuracy: 0.05)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 30)
    }
}

final class NewLookTests: XCTestCase {
    func testFilmAndNoirRender() {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600), format: format).image { context in
            UIColor(red: 0.6, green: 0.4, blue: 0.3, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 600))
        }

        let film = PhotoProcessor.render(image: image, crop: nil, analysisAspect: 0.5625,
                                         aspect: .fourFive, look: .film)
        let noir = PhotoProcessor.render(image: image, crop: nil, analysisAspect: 0.5625,
                                         aspect: .fourFive, look: .noir)
        XCTAssertNotNil(film)
        XCTAssertNotNil(noir)
        // v48：短边低于 2800 阈值时 Lanczos 上采样（2 倍封顶）——400×600 → 800×1200
        XCTAssertEqual(film!.size.width, 800)
        XCTAssertEqual(film!.size.height, 1200)
    }
}

// MARK: - v13 非破坏编辑

final class CompositionLibraryTests: XCTestCase {
    private func makeTempLibrary() -> (CompositionLibrary, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("shotkit-test-\(UUID().uuidString)")
        return (CompositionLibrary(directory: dir), dir)
    }

    private func makeImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400), format: format).image { context in
            UIColor.systemOrange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 400))
        }
    }

    func testAddLoadDeleteRoundTrip() {
        let (library, _) = makeTempLibrary()
        let image = makeImage()

        let record = library.add(image: image, aspect: .fourFive, look: .film)
        XCTAssertNotNil(record)
        XCTAssertEqual(library.records().count, 1)
        XCTAssertEqual(record!.aspect, .fourFive)
        XCTAssertEqual(record!.look, .film)

        let loaded = library.loadImage(for: record!)
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded!.size.width, 300)

        let thumb = library.thumbnail(for: record!)
        XCTAssertNotNil(thumb)

        library.delete(record!)
        XCTAssertTrue(library.records().isEmpty)
        XCTAssertNil(library.loadImage(for: record!))
    }

    func testRecordsSortedNewestFirst() {
        let (library, _) = makeTempLibrary()
        let image = makeImage()

        guard let older = library.add(image: image, aspect: .oneOne, look: .mono) else {
            XCTFail("add 失败")
            return
        }
        Thread.sleep(forTimeInterval: 0.05)
        guard let newer = library.add(image: image, aspect: .threeFour, look: .noir) else {
            XCTFail("add 失败")
            return
        }

        let records = library.records()
        XCTAssertEqual(records.first?.id, newer.id)
        XCTAssertEqual(records.last?.id, older.id)
    }

    func testReloadFromDiskPersists() {
        let (library, dir) = makeTempLibrary()
        _ = library.add(image: makeImage(), aspect: .fourFive, look: .natural)

        // 新实例从同一目录读取
        let reloaded = CompositionLibrary(directory: dir)
        XCTAssertEqual(reloaded.records().count, 1)
    }
}

// MARK: - v14 前后摄像头 + 闪光灯

final class CameraPolicyTests: XCTestCase {
    func testFrontIsMirrored() {
        XCTAssertTrue(CameraPolicy.isMirrored(for: .front))
        XCTAssertFalse(CameraPolicy.isMirrored(for: .back))
        XCTAssertEqual(CameraPolicy.orientation(for: .front), .rightMirrored)
        XCTAssertEqual(CameraPolicy.orientation(for: .back), .right)
    }

    func testFlashCycle() {
        XCTAssertEqual(CameraPolicy.flashNext(.auto, hasFlash: true, hasTorch: false), .on)
        XCTAssertEqual(CameraPolicy.flashNext(.on, hasFlash: true, hasTorch: false), .off)
        XCTAssertEqual(CameraPolicy.flashNext(.off, hasFlash: true, hasTorch: false), .auto)
    }

    func testFlashUnsupportedIsAlwaysOff() {
        XCTAssertEqual(CameraPolicy.flashNext(.auto, hasFlash: false, hasTorch: false), .off)
        XCTAssertEqual(CameraPolicy.flashNext(.on, hasFlash: false, hasTorch: false), .off)
    }

    func testTorchCountsAsSupport() {
        XCTAssertEqual(CameraPolicy.flashNext(.off, hasFlash: false, hasTorch: true), .auto)
    }
}

// MARK: - v15 导演全链路

final class MasterDirectorTests: XCTestCase {
    private func makeDirector() -> MasterDirector {
        let store = UserDefaults(suiteName: "test.director.\(UUID().uuidString)")!
        let director = MasterDirector(preferenceStore: store)
        director.updateViewport(aspect: 9.0 / 19.5)
        return director
    }

    private func faceAnalysis() -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.50, y: 0.34)
        analysis.capturedAt = CFAbsoluteTimeGetCurrent()
        analysis.brightness = 0.5
        return analysis
    }

    func testAutoDetectsPortraitFromFace() {
        let director = makeDirector()
        director.mode = .auto
        director.ingest(faceAnalysis(), zoom: 1, maxZoom: 5)
        XCTAssertEqual(director.effectiveMode, .portrait)
    }

    func testIngestProducesCropPlanAndScore() {
        let director = makeDirector()
        director.mode = .portrait
        director.ingest(faceAnalysis(), zoom: 1, maxZoom: 5)
        XCTAssertNotNil(director.cropPlan)
        XCTAssertGreaterThan(director.score, 50)
    }

    func testManualZoomSuppressesAutoZoom() {
        let director = makeDirector()
        director.mode = .portrait
        var zoomRequested = false
        director.onZoomRequest = { _ in zoomRequested = true }
        director.noteManualZoom()

        var distant = faceAnalysis()
        distant.face = CGRect(x: 0.47, y: 0.44, width: 0.06, height: 0.08)
        director.ingest(distant, zoom: 1, maxZoom: 5)
        XCTAssertFalse(zoomRequested, "手动变焦后 6 秒内不应自动变焦")
    }

    func testAutoZoomRequestedWhenCropTooSmall() {
        let director = makeDirector()
        director.mode = .portrait
        let expectation = expectation(description: "auto zoom")
        director.onZoomRequest = { zoom in
            XCTAssertGreaterThan(zoom, 1.0)
            expectation.fulfill()
        }

        // face 高 0.16：confidence 0.16/0.45 ≈ 0.36 > 0.35（ZoomAdvisor 门槛）
        // 且 crop 面积 < 55%（触发变焦条件）
        var distant = faceAnalysis()
        distant.face = CGRect(x: 0.42, y: 0.40, width: 0.16, height: 0.16)
        distant.eyeCenter = nil
        director.ingest(distant, zoom: 1, maxZoom: 5)
        // ZoomAdvisor 需要同向持续 0.35s：0.5s 后第二次 ingest 触发
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            director.ingest(distant, zoom: 1, maxZoom: 5)
        }
        wait(for: [expectation], timeout: 3)
    }

    func testMomentPeakTriggersCapture() {
        let director = makeDirector()
        director.autoCaptureEnabled = true
        let expectation = expectation(description: "moment capture")
        director.onMomentCapture = { expectation.fulfill() }

        var peak = faceAnalysis()
        peak.faceQuality = 0.99
        peak.sharpness = 0.99
        director.ingest(peak, zoom: 1, maxZoom: 5)
        wait(for: [expectation], timeout: 3)
    }

    func testStaleFrameIsNotFresh() {
        let director = makeDirector()
        var stale = faceAnalysis()
        stale.capturedAt = 0 // 远古帧
        director.ingest(stale, zoom: 1, maxZoom: 5)
        XCTAssertFalse(director.isAnalysisFresh)
    }

    func testFreshFrameIsFresh() {
        let director = makeDirector()
        director.ingest(faceAnalysis(), zoom: 1, maxZoom: 5) // capturedAt = 现在
        XCTAssertTrue(director.isAnalysisFresh)
    }

    func testPreferenceShiftsPlanSize() {
        // face 高 0.14：crop 宽度不擦 visible 上限，偏好差异可见
        var analysis = faceAnalysis()
        analysis.face = CGRect(x: 0.43, y: 0.35, width: 0.14, height: 0.14)
        analysis.eyeCenter = CGPoint(x: 0.50, y: 0.40)

        let compactDirector = makeDirector()
        compactDirector.mode = .portrait
        compactDirector.record(.closeUp) // 偏好紧凑 → 主体占比更大 → 裁切更小
        compactDirector.ingest(analysis, zoom: 1, maxZoom: 5)
        let compactArea = compactDirector.cropPlan!.areaFraction

        let roomDirector = makeDirector()
        roomDirector.mode = .portrait
        roomDirector.record(.room) // 偏好留白 → 裁切更大
        roomDirector.ingest(analysis, zoom: 1, maxZoom: 5)
        let roomArea = roomDirector.cropPlan!.areaFraction

        XCTAssertLessThan(compactArea, roomArea)
    }
}

// MARK: - v16 构图教学点评

final class CompositionCoachTests: XCTestCase {
    private let aspect: CGFloat = 1080.0 / 1920.0

    func testGazeExplainsLeadRoomOnLookingSide() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.faceYaw = 0.4 // 看向右方 → 主体偏左 → 右侧留白
        analysis.brightness = 0.5

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: aspect)
        let text = CompositionCoach.explain(analysis: analysis, plan: plan, mode: .portrait).joined()
        XCTAssertTrue(text.contains("视线向右"))
        XCTAssertTrue(text.contains("右侧留白"))
        XCTAssertTrue(text.contains("景别"))
    }

    func testSymmetryExplainsCenter() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.salient = CGRect(x: 0.30, y: 0.40, width: 0.40, height: 0.30)
        analysis.symmetry = 0.9
        analysis.brightness = 0.5

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .landscape,
                                    aspect: .threeFour,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: aspect)
        let text = CompositionCoach.explain(analysis: analysis, plan: plan, mode: .landscape).joined()
        XCTAssertTrue(text.contains("对称"))
    }

    func testGroupExplainsMembersKept() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.faces = [
            CGRect(x: 0.30, y: 0.30, width: 0.14, height: 0.18),
            CGRect(x: 0.56, y: 0.29, width: 0.14, height: 0.18)
        ]
        analysis.face = analysis.faces[0]
        analysis.brightness = 0.5

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: aspect)
        let text = CompositionCoach.explain(analysis: analysis, plan: plan, mode: .portrait).joined()
        XCTAssertTrue(text.contains("合影"))
    }

    func testHeadroomExplained() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.brightness = 0.5

        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: aspect)
        let text = CompositionCoach.explain(analysis: analysis, plan: plan, mode: .portrait).joined()
        XCTAssertTrue(text.contains("头部留白"))
        XCTAssertTrue(text.contains("成片用原画面"))
    }
}

// MARK: - v19 性能基准

final class PerformanceTests: XCTestCase {
    private func faceAnalysis() -> FrameAnalysis {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.eyeCenter = CGPoint(x: 0.5, y: 0.34)
        analysis.brightness = 0.5
        return analysis
    }

    /// 不设 baseline（CI 波动），仅供性能回归观测。
    func testCropPlannerThroughput() {
        let analysis = faceAnalysis()
        measure {
            for _ in 0..<200 {
                _ = CropPlanner.plan(analysis: analysis,
                                     mode: .portrait,
                                     aspect: .fourFive,
                                     visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                     analysisAspect: 1080.0 / 1920.0)
            }
        }
    }

    func testCompositionRulesThroughput() {
        let analysis = faceAnalysis()
        let plan = CropPlanner.plan(analysis: analysis,
                                    mode: .portrait,
                                    aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: 1080.0 / 1920.0)
        measure {
            for _ in 0..<200 {
                _ = CompositionRules.evaluate(analysis: analysis,
                                              plan: plan,
                                              mode: .portrait,
                                              visible: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
        }
    }
}

// MARK: - v23 作品库容量管理

extension CompositionLibraryTests {
    func testCapacityLimitRemovesOldest() {
        let (library, dir) = makeTempLibrary()
        let image = makeImage()

        for _ in 0..<(CompositionLibrary.maxRecords + 5) {
            _ = library.add(image: image, aspect: .oneOne, look: .mono)
        }

        XCTAssertEqual(library.records().count, CompositionLibrary.maxRecords)
        // 目录文件数 = 100 原图 + 100 缩略图 + index.json（最旧 5 张已清理）
        let files = try! FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(files.count, CompositionLibrary.maxRecords * 2 + 1)
        // 所有保留记录的文件仍可加载
        for record in library.records() {
            XCTAssertNotNil(library.loadImage(for: record))
            XCTAssertNotNil(library.thumbnail(for: record))
        }
    }
}

// MARK: - v24 算法性能补齐

extension PerformanceTests {
    func testStabilizerThroughput() {
        var stabilizer = Stabilizer()
        measure {
            for _ in 0..<500 {
                var analysis = FrameAnalysis()
                analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
                analysis.eyeCenter = CGPoint(x: 0.5, y: 0.34)
                analysis.horizonAngle = 1.5
                analysis.brightness = 0.5
                _ = stabilizer.stabilize(analysis)
            }
        }
    }

    func testGeometryFeaturesThroughput() {
        let grid = (0..<16).map { col in (0..<24).map { row in CGFloat((col + row) % 3) * 0.1 + 0.3 } }
        measure {
            for _ in 0..<200 {
                _ = GeometryFeatures.symmetry(grid: grid)
                _ = GeometryFeatures.leadingLine(grid: grid)
            }
        }
    }

    func testHorizonLocatorThroughput() {
        var profile = [CGFloat](repeating: 0.2, count: 48)
        for index in 24..<48 { profile[index] = 0.8 }
        measure {
            for _ in 0..<200 {
                _ = HorizonLocator.detect(profile: profile)
            }
        }
    }

    func testGroupFramingThroughput() {
        let faces = [
            CGRect(x: 0.30, y: 0.30, width: 0.15, height: 0.20),
            CGRect(x: 0.55, y: 0.28, width: 0.15, height: 0.20)
        ]
        measure {
            for _ in 0..<500 {
                _ = GroupFraming.subject(faces: faces)
            }
        }
    }

    func testCompositionCoachThroughput() {
        var analysis = FrameAnalysis()
        analysis.imageSize = CGSize(width: 1080, height: 1920)
        analysis.face = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
        analysis.faceYaw = 0.4
        analysis.brightness = 0.5
        let plan = CropPlanner.plan(analysis: analysis, mode: .portrait, aspect: .fourFive,
                                    visible: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    analysisAspect: 1080.0 / 1920.0)
        measure {
            for _ in 0..<500 {
                _ = CompositionCoach.explain(analysis: analysis, plan: plan, mode: .portrait)
            }
        }
    }

    func testExposureFusionThroughput() {
        let extent = CGRect(x: 0, y: 0, width: 16, height: 16)
        let dark = CIImage(color: CIColor(red: 0.2, green: 0.2, blue: 0.2)).cropped(to: extent)
        let mid = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: extent)
        let bright = CIImage(color: CIColor(red: 0.8, green: 0.8, blue: 0.8)).cropped(to: extent)
        let context = CIContext(options: [.cacheIntermediates: false])
        measure {
            for _ in 0..<10 {
                guard let out = ExposureFusion.blendExposures(alignedDark: dark,
                                                              mid: mid,
                                                              alignedBright: bright,
                                                              extent: extent) else { continue }
                var bitmap = [UInt8](repeating: 0, count: 16 * 16 * 4)
                context.render(out, toBitmap: &bitmap, rowBytes: 64, bounds: extent,
                               format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            }
        }
    }
}

// MARK: - v26 能力位掩码 + 遮挡降级 + 场景参数表

final class FaceOcclusionTrackerTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)
    private let normal = CGRect(x: 0.38, y: 0.28, width: 0.24, height: 0.22)
    private let tiny = CGRect(x: 0.70, y: 0.70, width: 0.08, height: 0.08)

    func testSuddenShrinkTriggersOcclusion() {
        var tracker = FaceOcclusionTracker()
        XCTAssertFalse(tracker.update(face: normal, now: start))
        XCTAssertFalse(tracker.update(face: tiny, now: start.addingTimeInterval(0.1)))
        XCTAssertTrue(tracker.update(face: tiny, now: start.addingTimeInterval(0.2)))
    }

    func testNormalMotionDoesNotTrigger() {
        var tracker = FaceOcclusionTracker()
        let moving = CGRect(x: 0.40, y: 0.30, width: 0.22, height: 0.21)
        _ = tracker.update(face: normal, now: start)
        for index in 1...5 {
            XCTAssertFalse(tracker.update(face: moving, now: start.addingTimeInterval(Double(index) * 0.1)))
        }
    }

    func testStableRecoveryClearsOcclusion() {
        var tracker = FaceOcclusionTracker()
        _ = tracker.update(face: normal, now: start)
        _ = tracker.update(face: tiny, now: start.addingTimeInterval(0.1))
        XCTAssertTrue(tracker.update(face: tiny, now: start.addingTimeInterval(0.2)))
        _ = tracker.update(face: normal, now: start.addingTimeInterval(0.3))
        XCTAssertFalse(tracker.update(face: normal, now: start.addingTimeInterval(0.4)))
    }

    func testOcclusionWindowExpires() {
        var tracker = FaceOcclusionTracker()
        _ = tracker.update(face: normal, now: start)
        _ = tracker.update(face: tiny, now: start.addingTimeInterval(0.1))
        XCTAssertTrue(tracker.update(face: tiny, now: start.addingTimeInterval(0.2)))
        XCTAssertFalse(tracker.update(face: normal, now: start.addingTimeInterval(1.5)))
    }
}

final class AnalysisCapabilitiesTests: XCTestCase {
    func testOptionSetOperations() {
        let faceOnly: AnalysisCapabilities = [.face]
        XCTAssertTrue(faceOnly.contains(.face))
        XCTAssertFalse(faceOnly.contains(.horizon))
        XCTAssertTrue(AnalysisCapabilities.all.contains(.classify))
        XCTAssertEqual(AnalysisCapabilities.all.description,
                       "人脸/人体/姿态/显著性/地平线/文字/质量/分类/跟踪")
    }

    func testSceneCapabilityPruning() {
        XCTAssertEqual(SceneMode.auto.requiredCapabilities, .all)
        XCTAssertFalse(SceneMode.portrait.requiredCapabilities.contains(.horizon))
        XCTAssertFalse(SceneMode.portrait.requiredCapabilities.contains(.classify))
        XCTAssertTrue(SceneMode.portrait.requiredCapabilities.contains(.face))
        XCTAssertTrue(SceneMode.landscape.requiredCapabilities.contains(.horizon))
        XCTAssertFalse(SceneMode.landscape.requiredCapabilities.contains(.quality))
        XCTAssertTrue(SceneMode.night.requiredCapabilities.contains(.quality))
    }

    func testParameterTableIsComplete() {
        let table = SceneMode.portrait.parameterTable
        XCTAssertEqual(table.count, 8)
        XCTAssertTrue(table.contains { $0.0 == "检测能力" })
        XCTAssertTrue(table.contains { $0.0 == "画幅" })
    }
}

// MARK: - v27 拍摄统计 + Stabilizer 复位

final class ShotStatsTests: XCTestCase {
    private func makeStats() -> ShotStats {
        let suite = "test.stats.\(UUID().uuidString)"
        let stats = ShotStats(store: UserDefaults(suiteName: suite)!)
        stats.reset()
        return stats
    }

    func testRecordShotCounts() {
        let stats = makeStats()
        stats.recordShot(mode: .portrait, hdr: false)
        stats.recordShot(mode: .portrait, hdr: true)
        stats.recordShot(mode: .landscape, hdr: false)

        XCTAssertEqual(stats.totalShots, 3)
        XCTAssertEqual(stats.hdrShots, 1)
        XCTAssertEqual(stats.modeCount(.portrait), 2)
        XCTAssertEqual(stats.modeCount(.landscape), 1)
        XCTAssertEqual(stats.modeCounts().count, 2)
    }

    func testMomentAndBatch() {
        let stats = makeStats()
        stats.recordMoment()
        stats.recordMoment()
        stats.recordBatch(10)
        XCTAssertEqual(stats.momentCaptures, 2)
        XCTAssertEqual(stats.batchImages, 10)
    }

    func testPersistenceRoundTrip() {
        let suite = "test.stats.persist.\(UUID().uuidString)"
        let first = ShotStats(store: UserDefaults(suiteName: suite)!)
        first.reset()
        first.recordShot(mode: .night, hdr: true)

        let second = ShotStats(store: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(second.totalShots, 1)
        XCTAssertEqual(second.hdrShots, 1)
        XCTAssertEqual(second.modeCount(.night), 1)
    }
}

final class StabilizerResetTests: XCTestCase {
    func testResetAdoptsNewFaceImmediately() {
        var stabilizer = Stabilizer()
        var first = FrameAnalysis()
        first.face = CGRect(x: 0.10, y: 0.20, width: 0.20, height: 0.20)
        _ = stabilizer.stabilize(first)

        stabilizer.reset()
        var second = FrameAnalysis()
        second.face = CGRect(x: 0.65, y: 0.20, width: 0.20, height: 0.20)
        let out = stabilizer.stabilize(second)
        XCTAssertEqual(out.face!.minX, 0.65, accuracy: 0.001)
    }

    func testResetClearsMissingFaceHold() {
        var stabilizer = Stabilizer()
        var first = FrameAnalysis()
        first.face = CGRect(x: 0.30, y: 0.30, width: 0.20, height: 0.20)
        _ = stabilizer.stabilize(first)

        stabilizer.reset()
        let out = stabilizer.stabilize(FrameAnalysis())
        XCTAssertNil(out.face)
    }
}
