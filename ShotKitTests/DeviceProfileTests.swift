import XCTest
@testable import ShotKit

final class DeviceProfileTests: XCTestCase {

    func testClassifyLowEnd() {
        // A9–A11：6s(8,1)、7(9,1)、8(10,1)、X(10,3)
        XCTAssertEqual(DeviceProfile.classify("iPhone8,1"), .low)
        XCTAssertEqual(DeviceProfile.classify("iPhone9,1"), .low)
        XCTAssertEqual(DeviceProfile.classify("iPhone10,3"), .low)
        XCTAssertEqual(DeviceProfile.classify("iPhone11,2"), .low)
    }

    func testClassifyMidRange() {
        // A12–A15：XS(11,2 注意 11,2 是 XS A12)、12(13,2)、14(15,2)
        XCTAssertEqual(DeviceProfile.classify("iPhone12,1"), .mid)
        XCTAssertEqual(DeviceProfile.classify("iPhone13,2"), .mid)
        XCTAssertEqual(DeviceProfile.classify("iPhone15,2"), .mid)
    }

    func testClassifyHighEnd() {
        // A16+：15(16,1)、16 Pro(17,1)、17(18,x)
        XCTAssertEqual(DeviceProfile.classify("iPhone16,1"), .high)
        XCTAssertEqual(DeviceProfile.classify("iPhone17,1"), .high)
        XCTAssertEqual(DeviceProfile.classify("iPhone18,3"), .high)
    }

    func testUnknownFallsBackToMid() {
        XCTAssertEqual(DeviceProfile.classify("x86_64"), .mid)
        XCTAssertEqual(DeviceProfile.classify("iPad13,1"), .mid)
        XCTAssertEqual(DeviceProfile.classify(""), .mid)
    }

    func testProfileStrategyTable() {
        // 入门：单摄、无 HDR 默认、慢采样、小连拍
        let low = DeviceProfile.classify("iPhone9,1").profile
        XCTAssertEqual(low.zoomStops, [1])
        XCTAssertFalse(low.bracketDefault)
        XCTAssertEqual(low.analysisInterval, 0.3)
        XCTAssertEqual(low.burstCapacity, 5)

        // 标准：双摄、HDR 默认开
        let mid = DeviceProfile.classify("iPhone13,2").profile
        XCTAssertEqual(mid.zoomStops, [0.5, 1, 2])
        XCTAssertTrue(mid.bracketDefault)

        // 旗舰：三摄（含 5x）、快采样、大连拍
        let high = DeviceProfile.classify("iPhone17,1").profile
        XCTAssertEqual(high.zoomStops, [0.5, 1, 2, 5])
        XCTAssertTrue(high.bracketDefault)
        XCTAssertEqual(high.analysisInterval, 0.12)
        XCTAssertEqual(high.burstCapacity, 12)
    }

    func testProfileConvenienceAccessor() {
        let profile = DeviceProfile.profile(for: "iPhone17,1")
        XCTAssertEqual(profile.deviceClass, .high)
    }
}
