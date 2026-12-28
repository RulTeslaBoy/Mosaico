import XCTest
import CoreGraphics
@testable import Mosaico

final class CanvasGeometryTests: XCTestCase {
    func testRotatedResizePreservesOppositeCorner() {
        let original = ObjectPose(center: CGPoint(x: 40, y: 50), size: CGSize(width: 200,height: 120), degrees: 45)
        let fixed = ResizeCorner.topLeft.point(in: original)
        let change = original.rotate(CGPoint(x: 35,y: 20), by: original.degrees)
        let new = original.resized(corner: .bottomRight, delta: CGSize(width: change.x,height: change.y), proportional: false)
        XCTAssertEqual(new.size.width, 235, accuracy: 0.001)
        XCTAssertEqual(new.size.height, 140, accuracy: 0.001)
        XCTAssertEqual(ResizeCorner.topLeft.point(in: new).x, fixed.x, accuracy: 0.001)
        XCTAssertEqual(ResizeCorner.topLeft.point(in: new).y, fixed.y, accuracy: 0.001)
    }

    func testResizeLimitsAndRatio() {
        let original = ObjectPose(center: .zero,size: CGSize(width: 200,height: 100),degrees: 0)
        let larger = original.resized(corner: .bottomRight, delta: CGSize(width: 100,height: 40), proportional: true)
        XCTAssertEqual(larger.size.width / larger.size.height, 2, accuracy: 0.001)
        let small = original.resized(corner: .bottomRight, delta: CGSize(width: -999,height: -999), proportional: false)
        XCTAssertEqual(small.size.width, 60)
        XCTAssertEqual(small.size.height, 40)
    }

    func testRotationAndBounds() {
        let original = ObjectPose(center: .zero,size: CGSize(width: 200,height: 100),degrees: 0)
        let result = original.rotated(from: CGPoint(x: 0,y: -100), to: CGPoint(x: 100,y: 0))
        XCTAssertEqual(result.degrees, 90, accuracy: 0.001)
        XCTAssertEqual(result.bounds.width, 100, accuracy: 0.001)
        XCTAssertEqual(result.bounds.height, 200, accuracy: 0.001)
    }

    func testAlignmentAtDifferentZooms() {
        let moving = CGRect(x: 0,y: 0,width: 100,height: 100)
        let target = CGRect(x: 200,y: 250,width: 80,height: 70)
        let delta = CGSize(width: 95,height: 150)
        let snapped = CanvasAlignment.snap(moving: moving, delta: delta, targets: [target], scale: 1)
        XCTAssertEqual(snapped.delta.width, 100)
        XCTAssertEqual(snapped.vertical, 200)
        XCTAssertEqual(snapped.horizontal, 250)
        let zoomed = CanvasAlignment.snap(moving: moving, delta: delta, targets: [target], scale: 2)
        XCTAssertNil(zoomed.vertical)
        XCTAssertEqual(zoomed.delta.width, 95)
        XCTAssertEqual(CanvasAlignment.snap(moving: moving, delta: delta, targets: [], scale: 1).delta, delta)
    }

    func testSelectionAndGroupTranslation() {
        let a = UUID(), b = UUID(), c = UUID()
        let group = CanvasSelection.tapping(b, selected: [a], multiple: true)
        XCTAssertEqual(group, [a,b])
        XCTAssertEqual(CanvasSelection.moving(a, selected: group), group)
        XCTAssertEqual(CanvasSelection.moving(c, selected: group), [c])
        XCTAssertEqual(CanvasSelection.tapping(a, selected: group, multiple: true), [b])
        let first = ObjectPose(center: CGPoint(x: 10,y: 20),size: CGSize(width: 80,height: 40),degrees: 15)
        let second = ObjectPose(center: CGPoint(x: 110,y: 230),size: CGSize(width: 60,height: 40),degrees: 0)
        let diff = CGSize(width: 33,height: -87)
        XCTAssertEqual(second.translated(diff).center.x - first.translated(diff).center.x, 100)
        XCTAssertEqual(second.translated(diff).center.y - first.translated(diff).center.y, 210)
    }
}
