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
        app.launchArguments += ["-AppleInterfaceStyle", "Light"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Mosaico"].waitForExistence(timeout: 10))
        tap("Crear")
        tap("Nueva nota")
        XCTAssertTrue(app.textViews["Bloque de texto"].waitForExistence(timeout: 5))
        tap("Añadir bloque")
        tap("Texto")
        let fields = app.textViews.matching(identifier: "Bloque de texto")
        XCTAssertTrue(fields.element(boundBy: 1).waitForExistence(timeout: 5))
        tap("Deshacer")
        XCTAssertTrue(fields.element(boundBy: 1).waitForNonExistence(timeout: 5))
        tap("Rehacer")
        XCTAssertTrue(fields.element(boundBy: 1).waitForExistence(timeout: 5))
        tap("Organizar")
        XCTAssertTrue(app.buttons.matching(identifier: "Subir bloque").firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "Bajar bloque").count, 2)
    }

    @MainActor func testEditorAppearance() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for mode in ["Light", "Dark"] {
            app.launchArguments = ["-AppleInterfaceStyle", mode]
            app.launch()
            app.buttons["Crear"].tap()
            app.buttons["Nueva nota"].tap()
            let field = app.textViews["Bloque de texto"]
            XCTAssertTrue(field.waitForExistence(timeout: 6))
            field.tap()
            field.typeText("Contraste y ritmo visual")
            app.buttons["Organizar"].tap()
            XCTAssertTrue(app.buttons["Bajar bloque"].waitForExistence(timeout: 5))
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Mosaico-" + mode
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }
}
