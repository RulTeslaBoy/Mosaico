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

    @MainActor func testSearchProjects() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for mode in ["Light", "Dark"] {
            app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_FIXTURE": "1", "MOSAICO_APPEARANCE": mode]
            app.launchArguments = ["-AppleLanguages", "(es)", "-AppleLocale", "es_MX"]
            app.launch()
            let advanced = app.buttons["Búsqueda avanzada"]
            XCTAssertTrue(advanced.waitForExistence(timeout: 8))
            let editorial = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Editorial")).firstMatch
            if !editorial.isHittable { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Todos")).firstMatch.swipeLeft() }
            editorial.tap()
            let layout = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Retícula")).firstMatch
            XCTAssertTrue(layout.waitForExistence(timeout: 5))
            advanced.tap()
            app.buttons["Últimos 7 días"].tap()
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Busqueda-" + mode
            shot.lifetime = .keepAlways
            add(shot)
            app.buttons["Listo"].firstMatch.tap()
            XCTAssertTrue(layout.waitForNonExistence(timeout: 5))
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Todos")).firstMatch.tap()
            let search = app.textFields["library.search"]
            search.tap()
            search.typeText("orbita doce")
            let board = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Estudio de movimiento")).firstMatch
            XCTAssertTrue(board.waitForExistence(timeout: 5))
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Paleta")).count, 0)
            app.terminate()
        }
    }

    @MainActor func testSelectProjectItems() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for mode in ["Light", "Dark"] {
            app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_FIXTURE": "1", "MOSAICO_APPEARANCE": mode]
            app.launch()
            let project = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label CONTAINS %@", "Estudio", "movimiento")).firstMatch
            let editorial = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Editorial")).firstMatch
            XCTAssertTrue(editorial.waitForExistence(timeout: 8))
            editorial.swipeLeft()
            project.doubleTap()
            app.buttons["Seleccionar"].tap()
            let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Paleta")).firstMatch
            first.tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Estudio de movimiento")).firstMatch.tap()
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Proyecto-" + mode
            shot.lifetime = .keepAlways
            add(shot)
            app.buttons["Eliminar (2)"].tap()
            app.alerts.buttons["Eliminar"].tap()
            XCTAssertTrue(first.waitForNonExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor func testProjectBlocksAndChecklist() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_FIXTURE": "1"]
        app.launch()
        let project = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Editorial")).firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 8))
        project.doubleTap()
        XCTAssertTrue(app.navigationBars["Editorial"].waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Retícula")).firstMatch.tap()
        app.buttons["Añadir bloque"].tap()
        app.buttons["Texto"].tap()
        let field = app.textViews["Bloque de texto"].firstMatch
        field.tap()
        field.typeText("Revisar")
        app.buttons["Lista de tareas"].firstMatch.tap()
        XCTAssertEqual(field.value as? String, "☐ Revisar")
        field.typeText("\n")
        XCTAssertEqual(field.value as? String, "☐ Revisar\n☐ ")
        field.typeText("Publicar")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Tareas"
        shot.lifetime = .keepAlways
        add(shot)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.22)).tap()
        XCTAssertEqual(field.value as? String, "☑ Revisar\n☐ Publicar")
    }

    @MainActor func testPinchCancelsObjectMovement() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["MOSAICO_UI_TEST": "1", "MOSAICO_FIXTURE": "1"]
        app.launch()
        let note = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Movimiento")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8))
        note.tap()
        app.buttons["linkedBoard"].firstMatch.tap()
        let image = app.descendants(matching: .any)["canvas.item.Órbita.gif"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 8))
        image.tap()
        let lock = app.buttons["Bloquear selección"]
        XCTAssertTrue(lock.waitForExistence(timeout: 5))
        let before = image.frame
        image.pinch(withScale: 1.35, velocity: 1)
        XCTAssertTrue(lock.waitForNonExistence(timeout: 5))
        XCTAssertGreaterThan(image.frame.width, before.width + 5)
        app.buttons["Restablecer cámara"].tap()
        image.tap()
        XCTAssertTrue(lock.waitForExistence(timeout: 5))
        XCTAssertEqual(image.frame.midX, before.midX, accuracy: 2)
        XCTAssertEqual(image.frame.midY, before.midY, accuracy: 2)
        XCTAssertFalse(app.buttons["Deshacer en lienzo"].isEnabled)
    }

    @MainActor func testPointControl() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["MOSAICO_UI_TEST": "1"]
        app.launch()
        app.buttons["Crear"].tap()
        app.buttons["Nueva nota"].tap()
        let field = app.textViews["Bloque de texto"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.tap()
        field.typeText("Mosaico")
        field.doubleTap()
        let points = app.buttons["Más formatos"].firstMatch
        XCTAssertTrue(points.waitForExistence(timeout: 6))
        points.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tamaño en puntos")).firstMatch.tap()
        let number = app.alerts.textFields.firstMatch
        XCTAssertTrue(number.waitForExistence(timeout: 5))
        number.tap()
        number.typeText(XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue + "36")
        app.alerts.buttons["Aplicar"].tap()
        XCTAssertTrue(points.waitForExistence(timeout: 5))
        XCTAssertEqual(points.value as? String, "36 pt")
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
            XCTAssertTrue(app.buttons["Búsqueda avanzada"].waitForExistence(timeout: 8))
            capture("Inicio-" + mode)
            let note = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Movimiento")).firstMatch
            XCTAssertTrue(note.waitForExistence(timeout: 8))
            note.tap()
            tap("linkedBoard")
            tap("Magnético")
            XCTAssertTrue(app.buttons["Libre"].waitForExistence(timeout: 5))
            capture("Libre-" + mode)
            tap("Libre")
            XCTAssertTrue(app.buttons["Magnético"].waitForExistence(timeout: 5))
            tap("Acercar")
            tap("Alejar")
            capture("Lienzo-" + mode)
            let image = app.descendants(matching: .any)["canvas.item.Órbita.gif"].firstMatch
            XCTAssertTrue(image.waitForExistence(timeout: 5))
            image.tap()
            let pose = app.staticTexts["canvas.pose"]
            XCTAssertTrue(pose.waitForExistence(timeout: 5))
            let initial = pose.label
            let handle = app.descendants(matching: .any)["resize.bottomRight"].firstMatch
            XCTAssertTrue(handle.waitForExistence(timeout: 5))
            capture("Tiradores-" + mode)
            tap("Bloquear selección")
            XCTAssertTrue(handle.waitForNonExistence(timeout: 5))
            let lockedFrame = image.frame
            let center = image.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            center.press(forDuration: 0.1, thenDragTo: center.withOffset(CGVector(dx: 36, dy: 25)))
            XCTAssertEqual(image.frame, lockedFrame)
            capture("Candado-" + mode)
            tap("Desbloquear selección")
            XCTAssertTrue(handle.waitForExistence(timeout: 5))
            tap("Analizar fotogramas")
            XCTAssertTrue(app.buttons["Fotograma siguiente"].waitForExistence(timeout: 5))
            tap("Cerrar")
            XCTAssertTrue(handle.waitForExistence(timeout: 5))
            let origin = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.5))
            origin.press(forDuration: 0.10, thenDragTo: origin.withOffset(CGVector(dx: 25,dy: 25)))
            XCTAssertNotEqual(pose.label, initial)
            let rotation = app.descendants(matching: .any)["rotate.handle"].firstMatch
            XCTAssertTrue(rotation.waitForExistence(timeout: 5))
            let before = pose.label
            let knob = rotation.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.5))
            knob.press(forDuration: 0.10, thenDragTo: knob.withOffset(CGVector(dx: 48,dy: 12)))
            XCTAssertNotEqual(pose.label, before)
            capture("Rotacion-" + mode)
            tap("Selección múltiple")
            tap("Opciones del lienzo")
            tap("Seleccionar todo")
            XCTAssertTrue(pose.waitForNonExistence(timeout: 5))
            capture("Seleccion-" + mode)
            let start = image.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.5))
            let oldFrame = image.frame
            let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "canvas.item.Órbita  /")).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            let oldCard = card.frame
            start.press(forDuration: 0.10, thenDragTo: start.withOffset(CGVector(dx: 46,dy: 40)))
            XCTAssertNotEqual(image.frame, oldFrame)
            XCTAssertNotEqual(card.frame, oldCard)
            XCTAssertEqual(image.frame.midX - oldFrame.midX, card.frame.midX - oldCard.midX, accuracy: 2)
            XCTAssertEqual(image.frame.midY - oldFrame.midY, card.frame.midY - oldCard.midY, accuracy: 2)
            tap("Opciones de selección")
            tap("Alinear y distribuir")
            XCTAssertTrue(app.buttons["Centro horizontal"].waitForExistence(timeout: 5))
            capture("Alineacion-" + mode)
            // Accessibility can sample two different frames during a camera animation.
            func checkCenters() {
                let deadline = Date().addingTimeInterval(5)
                var consecutive = 0
                repeat {
                    let difference = abs(image.frame.midX - card.frame.midX)
                    consecutive = difference <= 3 ? consecutive + 1 : 0
                    if consecutive >= 2 { return }
                    RunLoop.current.run(until: Date().addingTimeInterval(0.12))
                } while Date() < deadline
                XCTFail("Centros inestables: \(image.frame.midX) y \(card.frame.midX)")
            }
            tap("Centro horizontal")
            checkCenters()
            tap("Encuadrar todo")
            checkCenters()
            capture("Alineado-" + mode)
            tap("Opciones de selección")
            tap("Flecha")
            tap("Opciones de selección")
            tap("Agrupar")
            tap("Deshacer en lienzo")
            tap("Rehacer en lienzo")
            tap("Encuadrar todo")
            image.tap()
            XCTAssertTrue(app.buttons["Opciones de selección"].waitForExistence(timeout: 5))
            capture("Grupo-" + mode)
            tap("Capas")
            XCTAssertTrue(app.buttons["Quitar conexión"].waitForExistence(timeout: 5))
            capture("Capas-" + mode)
            tap("Listo")
            tap("Opciones de selección")
            tap("Duplicar")
            let images = app.descendants(matching: .any).matching(identifier: "canvas.item.Órbita.gif")
            XCTAssertEqual(images.count, 2)
            tap("Deshacer en lienzo")
            XCTAssertEqual(images.count, 1)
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
