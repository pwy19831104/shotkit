import XCTest

/// 启动冒烟：App 能启动、权限流程能走通、任一相机状态页正常渲染。
/// 模拟器无相机，最终会落到「没有找到可用相机」占位页——这本身就是对状态机与 UI 的验证。
final class CameraSmokeTests: XCTestCase {
    func testLaunchShowsCameraStateUI() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(zh-Hans)"]

        // 处理相机权限系统弹窗
        addUIInterruptionMonitor(withDescription: "camera permission") { alert in
            if alert.buttons.count >= 2 {
                alert.buttons.element(boundBy: 1).tap() // 「允许」
                return true
            }
            return false
        }

        app.launch()
        app.tap() // 触发 interruption monitor

        let loading = app.staticTexts["正在启动相机…"]
        let permission = app.staticTexts["需要相机权限"]
        let noCamera = app.staticTexts["没有找到可用相机（模拟器不支持拍照）"]

        let loadingShown = loading.waitForExistence(timeout: 3)
        let permissionShown = permission.waitForExistence(timeout: 3)
        let noCameraShown = noCamera.waitForExistence(timeout: 6)

        XCTAssertTrue(loadingShown || permissionShown || noCameraShown,
                      "启动后应显示相机加载/权限/无相机占位页之一")
    }
}
