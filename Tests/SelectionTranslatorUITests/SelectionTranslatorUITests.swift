import XCTest

final class SelectionTranslatorUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testOnboardingShowsPermissionGuide() {
        let app = XCUIApplication()
        app.launchEnvironment["ST_FORCE_ONBOARDING"] = "1"
        app.launchEnvironment["ST_DISABLE_UPDATER"] = "1"
        app.launch()

        let window = app.windows["欢迎使用 划词智写"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        XCTAssertTrue(window.staticTexts["辅助功能"].waitForExistence(timeout: 5))
        XCTAssertTrue(window.staticTexts["屏幕录制"].exists)
        XCTAssertTrue(window.buttons["打开辅助功能设置"].exists)
        XCTAssertTrue(window.buttons["打开屏幕录制设置"].exists)
        XCTAssertTrue(window.links["在访达中显示"].exists)
        XCTAssertTrue(window.descendants(matching: .any)["ApplicationDragSource"].exists)
        window.buttons["下一步"].click()
        XCTAssertTrue(window.buttons["setup.scanOllama"].waitForExistence(timeout: 3))
        window.buttons["下一步"].click()
        XCTAssertTrue(window.buttons["打开示例任务"].waitForExistence(timeout: 3))
        window.buttons["上一步"].click()
        window.buttons["上一步"].click()
        window.buttons["稍后配置"].click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 3))
    }

    func testSettingsShowsReadingAndContextControls() {
        let app = XCUIApplication()
        app.launchEnvironment["ST_SKIP_ONBOARDING"] = "1"
        app.launchEnvironment["ST_DISABLE_UPDATER"] = "1"
        app.launchEnvironment["ST_OPEN_SETTINGS"] = "1"
        app.launchEnvironment["ST_SETTINGS_TAB"] = "translation"
        app.launch()

        XCTAssertTrue(app.windows["设置"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["译文风格"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["术语表"].exists)
        XCTAssertTrue(app.staticTexts["阅读节奏"].exists)

        let dataTab = app.buttons["settings-tab-data"]
        XCTAssertTrue(dataTab.exists)
        dataTab.click()
        XCTAssertTrue(app.staticTexts["按 App 排除"].waitForExistence(timeout: 5))

        app.buttons["settings-tab-context"].click()
        XCTAssertTrue(app.buttons["从 PDF 导入"].waitForExistence(timeout: 5))
    }
}
