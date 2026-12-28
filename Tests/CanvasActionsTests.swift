import XCTest
import SwiftData
@testable import Mosaico

final class CanvasActionsTests: XCTestCase {
    func testCombinedTransform() throws {
        let a = UUID(), b = UUID()
        let pose = ObjectPose(center: .zero, size: CGSize(width: 100, height: 80), degrees: 0)
        let group = SelectionGeometry(members: [a: pose, b: pose.translated(CGSize(width: 200, height: 0))])
        let resized = group.scaled(.bottomRight, delta: CGSize(width: 300, height: 80))
        let first = try XCTUnwrap(resized[a])
        XCTAssertEqual(first.bounds.origin, pose.bounds.origin)
        XCTAssertEqual(first.size.width, 200)
        let second = try XCTUnwrap(resized[b])
        XCTAssertEqual(second.center.x - first.center.x, 400)
        let turned = try XCTUnwrap(group.rotated(90)[a])
        XCTAssertEqual(turned.center.y, -100, accuracy: 0.001)
        XCTAssertEqual(turned.degrees, 90)
        XCTAssertEqual(turned.edge(toward: CGPoint(x: 400, y: -100)).x, 140, accuracy: 0.001)
    }

    func testFit() {
        let viewport = CGSize(width: 356, height: 600)
        XCTAssertEqual(CanvasCamera.fitted(.null, viewport: viewport), CanvasCamera())
        let camera = CanvasCamera.fitted(CGRect(x: -200, y: 0, width: 600, height: 300), viewport: viewport)
        XCTAssertEqual(camera.scale, 0.5)
        XCTAssertEqual(camera.center, CGPoint(x: 100, y: 150))
    }

    @MainActor func testRelationsHistoryAndLayers() throws {
        let container = try WorkspaceStore.make(inMemory: true)
        let context = container.mainContext
        let board = Board()
        context.insert(board)
        let model = CanvasModel(board: board)
        let a = model.add(kind: .text, context: context).id
        let b = model.add(kind: .text, context: context).id
        let ids: Set<UUID> = [a,b]
        model.link(.group, ids: ids, context: context)
        model.link(.arrow, ids: ids, context: context)
        let reopened = ModelContext(container)
        let saved = try XCTUnwrap(reopened.fetch(FetchDescriptor<Board>()).first)
        XCTAssertEqual(saved.unit(a), ids)
        XCTAssertEqual(saved.relations.count, 2)
        model.shift(a, by: 1, context: context)
        XCTAssertEqual(board.objects.map(\.id), [b,a])
        model.remove(ids, context: context)
        XCTAssertTrue(board.elements.isEmpty)
        model.step(redo: false, context: context)
        XCTAssertEqual(board.objects.map(\.id), [b,a])
        XCTAssertEqual(board.unit(a), ids)
        XCTAssertEqual(board.relations.first(where: { $0.kind == .arrow })?.members, [a,b])
        model.step(redo: true, context: context)
        XCTAssertTrue(board.elements.isEmpty)
        model.step(redo: false, context: context)
        model.ungroup(ids, context: context)
        XCTAssertFalse(model.history.canRedo)
        XCTAssertEqual(board.unit(a), [a])
        XCTAssertEqual(board.relations.count, 1)
        XCTAssertNil(model.error)
    }
}
