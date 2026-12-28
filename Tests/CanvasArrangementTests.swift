import XCTest
import SwiftData
@testable import Mosaico

final class CanvasArrangementTests: XCTestCase {
    private func pose(_ x: Double, _ y: Double = 0, _ angle: Double = 0) -> ObjectPose {
        ObjectPose(center: CGPoint(x: x, y: y), size: CGSize(width: 100, height: 60), degrees: angle)
    }

    func testRigidGroupAndRotatedEdges() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let poses = [a: pose(0), b: pose(200, 80), c: pose(600, 300, 90)]
        let layout = CanvasArrangement(poses: poses, groups: [[a,b]])
        XCTAssertEqual(layout.count, 2)
        XCTAssertEqual(layout.adjusted(.horizontal, .spacing), poses)
        let result = layout.adjusted(.horizontal, .end)
        let first = try XCTUnwrap(result[a])
        let second = try XCTUnwrap(result[b])
        XCTAssertEqual(second.bounds.maxX, 630, accuracy: 0.001)
        XCTAssertEqual(second.center.x - first.center.x, 200)
        XCTAssertEqual(second.center.y - first.center.y, 80)
        XCTAssertEqual(result[c]?.degrees, 90)
    }

    func testEqualGapsAndOverlap() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let layout = CanvasArrangement(poses: [a: pose(0), b: pose(110, 10, 90), c: pose(500)], groups: [])
        let adjusted = layout.adjusted(.horizontal, .spacing)
        let middle = try XCTUnwrap(adjusted[b])
        XCTAssertEqual(middle.center.x, 250, accuracy: 0.001)
        XCTAssertEqual(middle.center.y, 10)
        let overlap = CanvasArrangement(poses: [a: pose(0), b: pose(0, 1), c: pose(0, 2)], groups: [])
        XCTAssertEqual(overlap.adjusted(.vertical, .spacing)[c]?.center.y, 120)
    }

    func testGeometryAtThreeBoardSizes() throws {
        for count in [100, 500, 1000] {
            let ids = (0..<count).map { _ in UUID() }
            let poses = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0.element, pose(Double($0.offset))) })
            let layout = CanvasArrangement(poses: poses, groups: [])
            let placed = layout.adjusted(.horizontal, .spacing)
            XCTAssertEqual(placed.count, count)
            XCTAssertEqual(placed[ids[count - 1]]?.center.x, Double(count - 1) * 100)
        }
    }

    @MainActor func testDuplicateGroupRemapsOnlyInternalConnections() throws {
        let container = try WorkspaceStore.make(inMemory: true)
        let context = container.mainContext
        let board = Board()
        context.insert(board)
        let model = CanvasModel(board: board)
        let a = model.add(kind: .image, context: context)
        let asset = UUID()
        a.assetID = asset
        let b = model.add(kind: .text, context: context)
        let c = model.add(kind: .text, context: context)
        let original: Set<UUID> = [a.id,b.id]
        model.link(.group, ids: original, context: context)
        model.link(.arrow, ids: original, reverse: true, context: context)
        model.link(.line, ids: [b.id,c.id], context: context)
        let copies = model.duplicate(original, context: context)
        let layers = board.objects.filter { copies.contains($0.id) }
        XCTAssertEqual(copies.count, 2)
        XCTAssertTrue(copies.isDisjoint(with: original))
        XCTAssertEqual(layers.first?.assetID, asset)
        XCTAssertEqual(layers.first?.x, a.x + 24)
        XCTAssertEqual(board.relations.count, 5)
        let arrow = board.relations.first { $0.kind == .arrow && Set($0.members) == copies }
        XCTAssertEqual(arrow?.members, layers.reversed().map(\.id))
        model.step(redo: false, context: context)
        XCTAssertEqual(board.objects.count, 3)
        XCTAssertEqual(board.relations.count, 3)
        model.step(redo: true, context: context)
        XCTAssertEqual(board.unit(try XCTUnwrap(copies.first)), copies)
        XCTAssertNil(model.error)
    }
}
