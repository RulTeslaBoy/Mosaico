import XCTest
import SwiftData
@testable import Mosaico

final class ProjectRemovalTests: XCTestCase {
    @MainActor func testSelectionAndSharedBoards() throws {
        let store = try WorkspaceStore.make(inMemory: true)
        let context = store.mainContext
        let project = Folder(name: "A")
        let page = Note(folderID: project.id)
        let outside = Note()
        let shared = Board(folderID: project.id)
        let local = Board(folderID: project.id)
        context.insert(project)
        context.insert(page)
        context.insert(outside)
        context.insert(shared)
        context.insert(local)
        let model = NoteEditorModel(note: page)
        let text = model.append(.text, context: context)
        model.append(.canvas, context: context, board: local)
        let asset = Asset(sha256: "demo", originalName: "Foto.png", relativePath: "demo.png",
                          typeIdentifier: "public.png", byteCount: 5)
        context.insert(asset)
        model.append(.image, context: context, asset: asset)
        NoteEditorModel(note: outside).append(.canvas, context: context, board: shared)
        page.selectedBlockID = text.id
        try ProjectRemoval.apply(project, mode: .selected([.block(page.id, text.id), .board(local.id)]), context: context)
        XCTAssertNil(page.selectedBlockID)
        XCTAssertEqual(page.blocks.count, 1)
        XCTAssertEqual(page.blocks.first?.assetID, asset.id)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Board>()), 1)
        try ProjectRemoval.apply(project, mode: .everything, context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Folder>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Note>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Asset>()), 1)
        XCTAssertNil(shared.folderID)
        XCTAssertEqual(outside.blocks.first?.targetBoardID, shared.id)
    }

    @MainActor func testOnlyFolder() throws {
        let store = try WorkspaceStore.make(inMemory: true)
        let context = store.mainContext
        let project = Folder(name: "A")
        let page = Note(folderID: project.id)
        let board = Board(folderID: project.id)
        context.insert(project)
        context.insert(page)
        context.insert(board)
        try ProjectRemoval.apply(project, mode: .folderOnly, context: context)
        XCTAssertNil(board.folderID)
        XCTAssertNil(page.folderID)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Note>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Board>()), 1)
    }

    func testTaskReturn() {
        let task = "☐ 中文🙂\n☑ Listo" as NSString
        XCTAssertEqual(TextTools.nextTask(task, NSRange(location: task.length, length: 0))?.value, "\n☐ ")
        XCTAssertEqual(TextTools.nextTask("☐ ", NSRange(location: 2, length: 0))?.value, "")
        XCTAssertNil(TextTools.nextTask("Normal", NSRange(location: 6, length: 0)))
    }
}
