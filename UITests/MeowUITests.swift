import XCTest

final class MeowUITests: XCTestCase {
    @MainActor func testMeowAndReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_FIXTURE": "1", "MOSAICO_APPEARANCE": "Light"]
        app.launch()
        let cat = app.buttons["Miau"].firstMatch
        XCTAssertTrue(cat.waitForExistence(timeout: 8))
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        capture("Gato")
        cat.tap()
        let poster = app.buttons["MIAU!"].firstMatch
        XCTAssertTrue(poster.waitForExistence(timeout: 3))
        capture("MIAU")
        XCTAssertTrue(poster.waitForNonExistence(timeout: 7))
        XCTAssertTrue(cat.waitForExistence(timeout: 4))
        cat.tap()
        poster.tap()
        XCTAssertTrue(cat.waitForExistence(timeout: 4))
    }
}
