import XCTest

final class EditorUITests: XCTestCase {
    @MainActor func testCreateAndOrganizeNote() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["Mosaico"].waitForExistence(timeout: 10))
        app.buttons["Crear"].tap()
        app.buttons["Nueva nota"].tap()
        XCTAssertTrue(app.textViews["Bloque de texto"].waitForExistence(timeout: 5))
        app.buttons["Añadir bloque"].tap()
        app.buttons["Texto"].tap()
        app.buttons["Organizar"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "Subir bloque").firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "Bajar bloque").count, 2)
    }
}
