import XCTest
import CoreImage
@testable import ShotKit

/// 大师 LUT（B3）验证：程序化 LUT 生成 + CIColorCube 应用。
final class MasterLUTTests: XCTestCase {

    func testAllLUTsGenerateValidCube() {
        for lut in MasterLUT.allCases {
            let cube = lut.cube
            XCTAssertEqual(cube.dimension, 16)
            XCTAssertEqual(cube.data.count, 16 * 16 * 16)
            XCTAssertEqual(cube.is3D, true)
        }
    }

    func testLUTValuesClampedToUnitRange() {
        for lut in MasterLUT.allCases {
            for value in lut.cube.data {
                XCTAssertGreaterThanOrEqual(value.x, 0)
                XCTAssertLessThanOrEqual(value.x, 1)
                XCTAssertGreaterThanOrEqual(value.y, 0)
                XCTAssertLessThanOrEqual(value.y, 1)
                XCTAssertGreaterThanOrEqual(value.z, 0)
                XCTAssertLessThanOrEqual(value.z, 1)
            }
        }
    }

    func testApplyProducesImage() {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64))
        let image = renderer.image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        guard let ciImage = CIImage(image: image) else {
            return XCTFail("无法构造 CIImage")
        }
        for lut in MasterLUT.allCases {
            XCTAssertNotNil(MasterLUT.apply(lut.cube, to: ciImage))
        }
    }

    func testTealOrangeShiftsTones() {
        // 暗部（0）应偏青：B 提升、R 压低
        let dark = MasterLUT.tealOrange.cube.data[0]  // r=0,g=0,b=0
        XCTAssertGreaterThan(dark.z, dark.x)
        // 亮部（接近白）应偏橙：R 提升、B 压低
        let bright = MasterLUT.tealOrange.cube.data[4095]  // r=1,g=1,b=1
        XCTAssertGreaterThan(bright.x, bright.z)
    }

    func testJapaneseFreshLiftsShadows() {
        // 黑色输入应被提亮（lift 0.06 左右）
        let black = MasterLUT.japaneseFresh.cube.data[0]
        XCTAssertGreaterThan(black.x, 0.03)
    }

    func testMoodyGrayDesaturates() {
        // 高饱和输入（纯红）应被拉向灰
        let pureRed = MasterLUT.moodyGray.cube.data[15]  // r=1,g=0,b=0（16³：index 15）
        XCTAssertGreaterThan(pureRed.y, 0.08, "纯红在高级灰下 G 通道应被抬升（降饱和）")
    }
}
