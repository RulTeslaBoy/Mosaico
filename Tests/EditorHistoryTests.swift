import XCTest
import SwiftData
@testable import Mosaico

final class EditorHistoryTests: XCTestCase {
    @MainActor func testHistory() throws {
        let store = try WorkspaceStore.make(inMemory: true)
        let context = store.mainContext
        let note = Note()
        context.insert(note)
        let model = NoteEditorModel(note: note)
        let block = model.append(.text, context: context)
        let rich = Data([1,2,3])
        model.edit(block, text: "中文🙂", rich: nil, formatting: false, context: context)
        model.edit(block, text: "中文🙂", rich: rich, formatting: true, context: context)
        model.undo(context)
        XCTAssertNil(block.richText)
        XCTAssertEqual(block.text, "中文🙂")
        model.redo(context)
        XCTAssertEqual(block.richText, rich)
        model.undo(context)
        model.rename("Prueba", context: context)
        XCTAssertFalse(model.canRedo)
        XCTAssertNil(model.error)
    }

    @MainActor func testDropAndRestoreLink() throws {
        let store = try WorkspaceStore.make(inMemory: true)
        let context = store.mainContext
        let note = Note()
        let board = Board()
        context.insert(note)
        context.insert(board)
        let model = NoteEditorModel(note: note)
        let link = model.append(.canvas, context: context, board: board)
        let id = link.id
        let a = model.append(.text, context: context)
        let b = model.append(.text, context: context)
        model.move(id, to: 2, context: context)
        XCTAssertEqual(model.blocks.map(\.id), [a.id,b.id,id])
        model.undo(context)
        XCTAssertEqual(model.blocks.first?.id, id)
        model.redo(context)
        model.remove(link, context: context)
        model.undo(context)
        XCTAssertEqual(model.blocks.last?.id, id)
        XCTAssertEqual(model.blocks.last?.targetBoardID, board.id)
        model.redo(context)
        XCTAssertEqual(model.blocks.count, 2)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Board>()), 1)
        XCTAssertNil(model.error)
    }

    func testReadingAfterReflow() throws {
        let id = UUID()
        let anchor = try XCTUnwrap(ReadingAnchor.capture(135, frames: [
            id: CGRect(x: 0, y: 100, width: 300, height: 180)
        ]))
        XCTAssertEqual(anchor.resolve([id: CGRect(x: 0, y: 250, width: 300, height: 160)], fallback: 135), 285)
        XCTAssertEqual(anchor.resolve([:], fallback: 135), 135)
    }
}
