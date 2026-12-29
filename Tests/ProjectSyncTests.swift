import XCTest
import SwiftData
@testable import Mosaico

final class ProjectSyncTests: XCTestCase {
    @MainActor func testTwoDevicesAndConflict() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try WorkspaceStore.make(inMemory: true)
        let second = try WorkspaceStore.make(inMemory: true)
        let a = first.mainContext, b = second.mainContext
        let project = Folder(name: "工作")
        a.insert(project)
        let note = Note(title: "Título", folderID: project.id)
        let board = Board(folderID: project.id)
        a.insert(note)
        a.insert(board)
        let editor = NoteEditorModel(note: note)
        editor.append(.canvas, context: a, board: board)
        let block = editor.append(.text, context: a)
        block.text = "☑ Día"
        let item = CanvasModel(board: board).add(kind: .text, context: a)
        item.rotation = 25
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        let bytes = Data(UUID().uuidString.utf8)
        try bytes.write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }
        let file = try await AssetStorage.shared.ingest(source)
        let stored = try AssetStorage.url(for: file.path)
        defer { try? FileManager.default.removeItem(at: stored) }
        editor.append(.document, context: a, asset: try AssetRepository.register(file, context: a))
        a.insert(Note(title: "Local"))
        let keyA = UUID().uuidString, keyB = UUID().uuidString
        try await ProjectSync.run(a, directory: folder, defaultsKey: keyA)
        // Force a download even though the test libraries share an app sandbox.
        try FileManager.default.removeItem(at: stored)
        try await ProjectSync.run(b, directory: folder, defaultsKey: keyB)
        XCTAssertEqual(try Data(contentsOf: stored), bytes)
        XCTAssertEqual(try ProjectSync.snapshot(a).documents, try ProjectSync.snapshot(b).documents)
        XCTAssertEqual(try b.fetchCount(FetchDescriptor<Note>()), 1)
        let copy = try XCTUnwrap(b.fetch(FetchDescriptor<Note>()).first)
        copy.title = "Updated"
        try await ProjectSync.run(b, directory: folder, defaultsKey: keyB)
        try await ProjectSync.run(a, directory: folder, defaultsKey: keyA)
        XCTAssertEqual(note.title, "Updated")
        copy.title = "B"
        note.title = "A"
        try await ProjectSync.run(b, directory: folder, defaultsKey: keyB)
        do {
            try await ProjectSync.run(a, directory: folder, defaultsKey: keyA)
            XCTFail("Expected conflict")
        } catch SyncFailure.conflict { XCTAssertEqual(note.title, "A") }
    }

    func testIncompleteMediaStopsSync() {
        let folder = UUID(), note = UUID()
        var catalog = SyncCatalog()
        catalog.documents[folder.uuidString] = .init(id: folder, kind: .project, parent: nil, title: "", entries: [])
        catalog.documents[note.uuidString] = .init(id: note, kind: .note, parent: folder, title: "",
            entries: [.init(id: UUID(), kind: "image", text: "", order: 1, media: "../bad", version: 1)])
        XCTAssertThrowsError(try catalog.validate())
    }
}
