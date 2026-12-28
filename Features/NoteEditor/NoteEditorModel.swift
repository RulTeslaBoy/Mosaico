import Foundation
import SwiftData
import Observation

@MainActor @Observable final class NoteEditorModel {
    let note: Note
    var error: String?
    private var saveTask: Task<Void, Never>?
    init(note: Note) { self.note = note }
    var blocks: [Block] {
        note.blocks.sorted { $0.sortOrder == $1.sortOrder ? $0.id.uuidString < $1.id.uuidString : $0.sortOrder < $1.sortOrder }
    }
    @discardableResult func append(_ kind: BlockKind, context: ModelContext, asset: Asset? = nil, board: Board? = nil) -> Block {
        let block = Block(kind: kind, sortOrder: (blocks.last?.sortOrder ?? 0) + BlockOrder.stride)
        block.assetID = asset?.id; block.targetBoardID = board?.id
        block.note = note
        context.insert(block)
        persist(context)
        return block
    }
    func move(_ id: UUID, delta: Int, context: ModelContext) {
        let current = blocks
        guard let index = current.firstIndex(where: { $0.id == id }) else { return }
        guard (delta == -1 || delta == 1), current.indices.contains(index + delta) else { return }
        let reordered = BlockOrder.moving(current, from: index, by: delta)
        // Assign deterministic order in a single save; IDs and payloads remain unchanged.
        for (block, order) in zip(reordered, BlockOrder.normalized(reordered.count)) { block.sortOrder = order }
        persist(context)
    }
    func remove(_ block: Block, context: ModelContext) {
        // The destination and original asset are intentionally retained.
        if note.selectedBlockID == block.id {
            note.selectedBlockID = nil
            note.selectionLocation = 0
            note.selectionLength = 0
        }
        context.delete(block)
        persist(context)
    }
    func changed(_ context: ModelContext) {
        note.updatedAt = Date()
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            self?.flush(context)
        }
    }
    func persist(_ context: ModelContext) { note.updatedAt = Date(); flush(context) }
    func flush(_ context: ModelContext) {
        saveTask?.cancel(); saveTask = nil
        do { try context.save() } catch { self.error = error.localizedDescription }
    }
}
