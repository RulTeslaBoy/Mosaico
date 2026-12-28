import XCTest
@testable import Mosaico

final class ProjectSearchTests: XCTestCase {
    func testWordsAcrossFields() {
        var search = ProjectSearch()
        let words = ["orbita", "rojo"]
        XCTAssertTrue(search.matches(words, title: "Órbita", body: ["Fondo", "Rojo"]))
        XCTAssertFalse(search.matches(words, title: "Órbita", body: []))
        search.titlesOnly = true
        XCTAssertFalse(search.matches(words, title: "Órbita", body: ["rojo"]))
        search.anyWord = true
        XCTAssertTrue(search.matches(words, title: "ÓRBITA", body: []))
        XCTAssertTrue(search.matches([], title: "", body: []))
    }

    func testInclusiveDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -21600))
        let day = calendar.startOfDay(for: Date())
        var search = ProjectSearch()
        search.from = day.addingTimeInterval(3600)
        search.through = day.addingTimeInterval(7200)
        XCTAssertTrue(search.includes(day, calendar: calendar))
        XCTAssertTrue(search.includes(day.addingTimeInterval(86399), calendar: calendar))
        XCTAssertFalse(search.includes(day.addingTimeInterval(-1), calendar: calendar))
        XCTAssertFalse(search.includes(day.addingTimeInterval(86400), calendar: calendar))
    }

    func testOnlyEdgesAndFreeMovement() {
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        let target = CGRect(x: 150, y: 250, width: 80, height: 80)
        let delta = CGSize(width: 48, height: 153)
        let free = CanvasAlignment.snap(moving: box, delta: delta, targets: [target], scale: 1, magnetic: false)
        XCTAssertEqual(free.delta, delta)
        XCTAssertNil(free.vertical)
        XCTAssertNil(free.horizontal)
        let snapped = CanvasAlignment.snap(moving: box, delta: delta, targets: [target], scale: 1)
        XCTAssertEqual(snapped.delta, CGSize(width: 50, height: 150))
        let centers = CanvasAlignment.snap(moving: box, delta: CGSize(width: 139, height: 239), targets: [target], scale: 1)
        XCTAssertNil(centers.vertical)
        XCTAssertNil(centers.horizontal)
    }
}
