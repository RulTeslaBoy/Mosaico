import Foundation
import SwiftData
import Observation

@MainActor @Observable final class NoteEditorModel {
    private struct SavedBlock {
        let id: UUID
        let kind: String
        let version: Int
        let text: String
        let rich: Data?
        let asset: UUID?
        let board: UUID?
        init(_ block: Block) {
            id = block.id
            kind = block.kindRaw
            version = block.payloadVersion
            text = block.text
            rich = block.richText
            asset = block.assetID
            board = block.targetBoardID
        }
    }
    private enum Edit {
        case title(String)
        case text(UUID, String, Data?)
        case place(UUID, Int)
        case remove(UUID)
        case insert(SavedBlock, Int)
    }
    private var past: [Edit] = []
    private var future: [Edit] = []
    private var group: UUID?
    private var lastEdit = ContinuousClock.now
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }
    private func record(_ edit: Edit, typing key: UUID? = nil) {
        let now = ContinuousClock.now
        if key == nil || key != group || lastEdit.duration(to: now) > .milliseconds(650) {
            past.append(edit)
            if past.count > 60 { past.removeFirst() }
        }
        lastEdit = now
        group = key
        future.removeAll()
    }
    func rename(_ title: String, context: ModelContext) {
        guard title != note.title else { return }
        record(.title(note.title), typing: note.id)
        note.title = title
        changed(context)
    }
    func edit(_ block: Block, text: String, rich: Data?, formatting: Bool, context: ModelContext) {
        guard block.text != text || block.richText != rich else { return }
        record(.text(block.id, block.text, block.richText), typing: formatting ? nil : block.id)
        block.text = text
        block.richText = rich
        changed(context)
    }
    func undo(_ context: ModelContext) {
        if let action = past.popLast(), let inverse = apply(action, context) { future.append(inverse) }
    }
    func redo(_ context: ModelContext) {
        if let action = future.popLast(), let inverse = apply(action, context) { past.append(inverse) }
    }
    private func apply(_ action: Edit, _ context: ModelContext) -> Edit? {
        group = nil
        var list = blocks
        let inverse: Edit
        switch action {
        case .title(let value):
            inverse = .title(note.title)
            note.title = value
        case let .text(id, value, rich):
            guard let block = list.first(where: { $0.id == id }) else { return nil }
            inverse = .text(id, block.text, block.richText)
            block.text = value
            block.richText = rich
        case let .place(id, destination):
            guard let source = list.firstIndex(where: { $0.id == id }),
                  list.indices.contains(destination), source != destination else { return nil }
            inverse = .place(id, source)
            let moving = list.remove(at: source)
            list.insert(moving, at: destination)
            normalize(list)
        case .remove(let id):
            guard let index = list.firstIndex(where: { $0.id == id }) else { return nil }
            let block = list[index]
            inverse = .insert(SavedBlock(block), index)
            if note.selectedBlockID == id {
                note.selectedBlockID = nil
                note.selectionLocation = 0
                note.selectionLength = 0
            }
            context.delete(block)
        case let .insert(saved, index):
            guard !list.contains(where: { $0.id == saved.id }) else { return nil }
            let block = Block(kind: .text, sortOrder: 0, text: saved.text)
            block.id = saved.id
            block.kindRaw = saved.kind
            block.payloadVersion = saved.version
            block.richText = saved.rich
            block.assetID = saved.asset
            block.targetBoardID = saved.board
            block.note = note
            context.insert(block)
            list.insert(block, at: min(index,list.count))
            normalize(list)
            inverse = .remove(saved.id)
        }
        persist(context)
        return inverse
    }
    private func normalize(_ list: [Block]) {
        for (item, rank) in zip(list, BlockOrder.normalized(list.count)) where item.sortOrder != rank {
            item.sortOrder = rank
        }
    }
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
        record(.remove(block.id))
        persist(context)
        return block
    }
    func move(_ id: UUID, delta: Int, context: ModelContext) {
        let current = blocks
        guard let index = current.firstIndex(where: { $0.id == id }) else { return }
        guard (delta == -1 || delta == 1), current.indices.contains(index + delta) else { return }
        move(id, to: index + delta, context: context)
    }
    func move(_ id: UUID, to index: Int, context: ModelContext) {
        if let inverse = apply(.place(id, index), context) { record(inverse) }
    }
    func remove(_ block: Block, context: ModelContext) {
        if let inverse = apply(.remove(block.id), context) { record(inverse) }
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
