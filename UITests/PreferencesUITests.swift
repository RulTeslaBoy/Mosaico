import XCTest

final class PreferencesUITests: XCTestCase {
    @MainActor func testSettingsAndProjectCreation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_FIXTURE": "1"]
        app.launch()
        func tap(_ label: String) {
            let target = app.buttons[label].firstMatch
            XCTAssertTrue(target.waitForExistence(timeout: 8), label)
            target.tap()
        }
        func capture(_ title: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = title
            image.lifetime = .keepAlways
            add(image)
        }
        tap("preferences")
        tap("English")
        tap("Dark")
        XCTAssertTrue(app.buttons["Sync projects"].firstMatch.waitForExistence(timeout: 5))
        capture("Settings")
        tap("简体中文")
        tap("浅色")
        XCTAssertTrue(app.buttons["同步项目"].firstMatch.waitForExistence(timeout: 5))
        capture("Chinese")
        tap("完成")
        let editorial = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Editorial")).firstMatch
        XCTAssertTrue(editorial.waitForExistence(timeout: 5))
        capture("Library")
        editorial.doubleTap()
        tap("project.add")
        XCTAssertTrue(app.buttons["新建画布"].firstMatch.waitForExistence(timeout: 5))
        capture("Add")
        tap("新建笔记")
        XCTAssertTrue(app.textViews["文本块"].firstMatch.waitForExistence(timeout: 8))
    }
}
