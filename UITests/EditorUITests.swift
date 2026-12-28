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
        app.launchEnvironment["MOSAICO_UI_TEST"] = "1"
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
            app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_APPEARANCE": mode]
            app.launchArguments = ["-AppleLanguages", "(es)", "-AppleLocale", "es_MX"]
            app.launch()
            app.buttons["Crear"].tap()
            app.buttons["Nueva nota"].tap()
            let field = app.textViews["Bloque de texto"]
            XCTAssertTrue(field.waitForExistence(timeout: 6))
            let mark = app.descendants(matching: .any)["page." + mode]
            XCTAssertTrue(mark.waitForExistence(timeout: 5))
            field.tap()
            field.typeText("Dirección de arte")
            app.buttons["Listo"].firstMatch.tap()
            app.buttons["Añadir bloque"].tap()
            app.buttons["Lienzo"].tap()
            app.buttons["Crear nuevo lienzo"].tap()
            app.buttons["Añadir bloque"].tap()
            app.buttons["Texto"].tap()
            let second = app.textViews.matching(identifier: "Bloque de texto").element(boundBy: 1)
            XCTAssertTrue(second.waitForExistence(timeout: 5))
            second.tap()
            second.typeText("Explorar el contraste entre fotografía en blanco y negro y detalles en rojo.")
            app.buttons["Organizar"].tap()
            XCTAssertTrue(app.buttons.matching(identifier: "Bajar bloque").firstMatch.waitForExistence(timeout: 5))
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Mosaico-" + mode
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }

    @MainActor func testCanvasAndGIF() {
        continueAfterFailure = false
        let app = XCUIApplication()
        func tap(_ name: String) {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 8), name)
            button.tap()
        }
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        for mode in ["Light", "Dark"] {
            app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_FIXTURE": "1", "MOSAICO_APPEARANCE": mode]
            app.launch()
            let note = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Movimiento")).firstMatch
            XCTAssertTrue(note.waitForExistence(timeout: 8))
            note.tap()
            tap("linkedBoard")
            tap("Acercar")
            tap("Alejar")
            capture("Lienzo-" + mode)
            tap("Cerrar")
            tap("linkedAsset")
            tap("Fotograma siguiente")
            tap("Fotograma siguiente")
            tap("Fotograma siguiente")
            XCTAssertTrue(app.buttons["Extraer PNG"].waitForExistence(timeout: 5))
            capture("Visor-" + mode)
            tap("Extraer PNG")
            XCTAssertTrue(app.buttons["Compartir"].waitForExistence(timeout: 5))
            tap("Cerrar")
            app.terminate()
        }
    }
}
