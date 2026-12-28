import XCTest

final class EditorUITests: XCTestCase {
    @MainActor func testCreateAndOrganizeNote() {
        continueAfterFailure = false
        let app = XCUIApplication()
        func tap(_ name: String) {
            let button = app.buttons[name]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "No apareció el botón \(name)")
            button.tap()
        }
        app.launch()
        XCTAssertTrue(app.navigationBars["Mosaico"].waitForExistence(timeout: 10))
        tap("Crear")
        tap("Nueva nota")
        XCTAssertTrue(app.textViews["Bloque de texto"].waitForExistence(timeout: 5))
        tap("Añadir bloque")
        tap("Texto")
        let fields = app.textViews.matching(identifier: "Bloque de texto")
        XCTAssertTrue(fields.element(boundBy: 1).waitForExistence(timeout: 5))
        tap("Organizar")
        XCTAssertTrue(app.buttons.matching(identifier: "Subir bloque").firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "Bajar bloque").count, 2)
    }
}
