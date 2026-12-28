import Observation
import SwiftData
import Foundation

// Relationship records use the existing V1 string discriminator and UUID references.
struct CanvasRelation: Identifiable {
    enum Kind: String {
        case group = "group.v1", line = "line.v1", arrow = "arrow.v1"
    }
    let id: UUID
    let kind: Kind
    let members: [UUID]

    @MainActor init?(_ item: BoardElement) {
        guard let kind = Kind(rawValue: item.kindRaw) else { return nil }
        let parts = item.text.split(separator: ",")
        let ids = parts.compactMap { UUID(uuidString: String($0)) }
        guard ids.count == parts.count, Set(ids).count == ids.count,
              ids.count >= 2, kind == .group || ids.count == 2 else { return nil }
        self.id = item.id
        self.kind = kind
        members = ids
    }
}

@MainActor extension WorkspaceV1.Board {
    var objects: [BoardElement] {
        elements.filter { ElementKind(rawValue: $0.kindRaw) != nil }
            .sorted { $0.zIndex == $1.zIndex ? $0.id.uuidString < $1.id.uuidString : $0.zIndex < $1.zIndex }
    }
    var lockedIDs: Set<UUID> {
        Set(elements.compactMap { $0.kindRaw == "lock.v1" ? UUID(uuidString: $0.text) : nil })
    }
    var relations: [CanvasRelation] { elements.compactMap { CanvasRelation($0) } }
    func unit(_ id: UUID) -> Set<UUID> {
        guard let group = relations.first(where: { $0.kind == .group && $0.members.contains(id) }) else { return [id] }
        return Set(group.members).intersection(objects.map(\.id))
    }
}

private struct ElementState: Equatable {
    let id: UUID
    let kind: String
    let text: String
    let asset: UUID?
    let pose: ObjectPose
    let order: Int64
    @MainActor init(_ item: BoardElement) {
        id = item.id
        kind = item.kindRaw
        text = item.text
        asset = item.assetID
        pose = item.pose
        order = item.zIndex
    }
    @MainActor func restore(_ item: BoardElement) {
        item.kindRaw = kind
        item.text = text
        item.assetID = asset
        item.apply(pose)
        item.zIndex = order
    }
}

@MainActor @Observable final class CanvasHistory {
    private typealias Snapshot = [UUID: ElementState]
    private var past: [Snapshot] = []
    private var future: [Snapshot] = []
    private var current: Snapshot
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    init(_ board: Board) { current = Self.capture(board) }
    private static func capture(_ board: Board) -> Snapshot {
        Dictionary(uniqueKeysWithValues: board.elements.map { ($0.id, ElementState($0)) })
    }
    func record(_ board: Board) {
        let next = Self.capture(board)
        guard next != current else { return }
        past.append(current)
        if past.count > 40 { past.removeFirst() }
        current = next
        future.removeAll()
    }
    func step(_ board: Board, redo: Bool, context: ModelContext) {
        if redo {
            guard let next = future.popLast() else { return }
            past.append(current)
            current = next
        } else {
            guard let previous = past.popLast() else { return }
            future.append(current)
            current = previous
        }
        let existing = Dictionary(uniqueKeysWithValues: board.elements.map { ($0.id, $0) })
        for (id, item) in existing where current[id] == nil {
            item.board = nil
            context.delete(item)
        }
        for (id, state) in current {
            if let item = existing[id] {
                if ElementState(item) != state { state.restore(item) }
            } else {
                let item = BoardElement(kind: .text, x: 0, y: 0, zIndex: 0)
                item.id = id
                state.restore(item)
                context.insert(item)
                item.board = board
            }
        }
    }
}

extension CanvasModel {
    func step(redo: Bool, context: ModelContext) {
        history.step(board, redo: redo, context: context)
        save(context)
    }
    func shift(_ id: UUID, by delta: Int, context: ModelContext) {
        var items = board.objects
        guard let index = items.firstIndex(where: { $0.id == id }),
              items.indices.contains(index + delta) else { return }
        items.swapAt(index, index + delta)
        for (i, item) in items.enumerated() { item.zIndex = Int64(i + 1) }
        save(context)
    }
    private func discard(_ ids: Set<UUID>, context: ModelContext) {
        for item in board.elements where ids.contains(item.id) {
            item.board = nil
            context.delete(item)
        }
    }
    private func lockRecords(_ ids: Set<UUID>) -> Set<UUID> {
        Set(board.elements.compactMap { item -> UUID? in
            guard item.kindRaw == "lock.v1", let target = UUID(uuidString: item.text), ids.contains(target) else { return nil }
            return item.id
        })
    }
    func toggleLock(_ ids: Set<UUID>, context: ModelContext) {
        let records = lockRecords(ids)
        if !records.isEmpty { discard(records, context: context) }
        else {
            for id in ids {
                let record = BoardElement(kind: .text, text: id.uuidString, x: 0, y: 0, zIndex: 0)
                record.kindRaw = "lock.v1"
                context.insert(record)
                record.board = board
            }
        }
        save(context)
    }
    func remove(_ ids: Set<UUID>, context: ModelContext) {
        let related = board.relations.filter { !ids.isDisjoint(with: $0.members) }
        discard(ids.union(lockRecords(ids)).union(related.map(\.id)), context: context)
        save(context)
    }
    func ungroup(_ ids: Set<UUID>, context: ModelContext) {
        let groups = board.relations.filter { $0.kind == .group && !ids.isDisjoint(with: $0.members) }
        discard(Set(groups.map(\.id)), context: context)
        save(context)
    }
    func link(_ kind: CanvasRelation.Kind, ids: Set<UUID>, reverse: Bool = false, context: ModelContext) {
        var members = board.objects.map(\.id).filter { ids.contains($0) }
        guard members.count >= 2, kind == .group || members.count == 2 else { return }
        let replaced = board.relations.filter { relation in
            if kind == .group { return relation.kind == .group && !ids.isDisjoint(with: relation.members) }
            return relation.kind != .group && Set(relation.members) == ids
        }
        discard(Set(replaced.map(\.id)), context: context)
        if reverse { members.reverse() }
        insertRelation(kind, members: members, context: context)
        save(context)
    }
    func insertRelation(_ kind: CanvasRelation.Kind, members: [UUID], context: ModelContext) {
        let item = BoardElement(kind: .text, text: members.map(\.uuidString).joined(separator: ","), x: 0, y: 0, zIndex: 0)
        item.kindRaw = kind.rawValue
        context.insert(item)
        item.board = board
    }
}
