import XCTest
import simd
@testable import ShotKit

final class CubeLUTTests: XCTestCase {

    func testParse3DLUT() {
        let text = """
        # 示例 LUT
        TITLE "暖调胶片"
        LUT_3D_SIZE 2
        0.0 0.0 0.0
        0.5 0.0 0.0
        0.0 0.5 0.0
        0.5 0.5 0.0
        0.0 0.0 0.5
        0.5 0.0 0.5
        0.0 0.5 0.5
        1.0 1.0 1.0
        """
        let lut = CubeLUT.parse(text)
        XCTAssertNotNil(lut)
        XCTAssertEqual(lut?.title, "暖调胶片")
        XCTAssertEqual(lut?.dimension, 2)
        XCTAssertEqual(lut?.is3D, true)
        XCTAssertEqual(lut?.data.count, 8)
        XCTAssertEqual(lut?.data[7], SIMD3<Float>(1, 1, 1))
        XCTAssertEqual(lut?.data[1], SIMD3<Float>(0.5, 0, 0))
    }

    func testParse1DLUT() {
        let text = """
        LUT_1D_SIZE 3
        0.0 0.0 0.0
        0.5 0.5 0.5
        1.0 1.0 1.0
        """
        let lut = CubeLUT.parse(text)
        XCTAssertNotNil(lut)
        XCTAssertEqual(lut?.dimension, 3)
        XCTAssertEqual(lut?.is3D, false)
        XCTAssertEqual(lut?.data.count, 3)
    }

    func testCaseInsensitiveAndDomainTolerance() {
        let text = """
        title "test"
        lut_3d_size 2
        DOMAIN_MIN 0.0 0.0 0.0
        DOMAIN_MAX 1.0 1.0 1.0
        0.0 0.0 0.0
        1.0 0.0 0.0
        0.0 1.0 0.0
        1.0 1.0 0.0
        0.0 0.0 1.0
        1.0 0.0 1.0
        0.0 1.0 1.0
        1.0 1.0 1.0
        """
        let lut = CubeLUT.parse(text)
        XCTAssertNotNil(lut)
        XCTAssertEqual(lut?.title, "test")
        XCTAssertEqual(lut?.data.count, 8)
    }

    func testDataLengthMismatchFails() {
        let text = """
        LUT_3D_SIZE 2
        0.0 0.0 0.0
        1.0 1.0 1.0
        """
        XCTAssertNil(CubeLUT.parse(text))
    }

    func testMalformedLinesAreSkippedButLengthEnforced() {
        // 垃圾行被跳过；剩余有效数据不足 → nil
        let text = """
        LUT_3D_SIZE 2
        not a number line
        0.0 0.0 0.0
        1.0 0.0 0.0
        0.0 1.0 0.0
        1.0 1.0 0.0
        0.0 0.0 1.0
        1.0 0.0 1.0
        0.0 1.0 1.0
        """
        XCTAssertNil(CubeLUT.parse(text))
    }

    func testEmptyAndMissingSizeFail() {
        XCTAssertNil(CubeLUT.parse(""))
        XCTAssertNil(CubeLUT.parse("0.0 0.0 0.0\n1.0 1.0 1.0"))
        XCTAssertNil(CubeLUT.parse("LUT_3D_SIZE 0\n0.0 0.0 0.0"))
    }

    func testTabSeparatedData() {
        let text = "LUT_1D_SIZE 2\n0.0\t0.0\t0.0\n1.0\t1.0\t1.0\n"
        let lut = CubeLUT.parse(text)
        XCTAssertNotNil(lut)
        XCTAssertEqual(lut?.data.count, 2)
    }
}
