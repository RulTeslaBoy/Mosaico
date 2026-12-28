import Foundation
import SwiftData

/// One rigid unit per complete group, otherwise one per ungrouped object.
struct CanvasArrangement {
    enum Axis { case horizontal, vertical }
    enum Mode { case start, center, end, spacing }

    private struct Unit {
        let ids: [UUID]
        let bounds: CGRect
    }
    private let units: [Unit]
    private let poses: [UUID: ObjectPose]
    var count: Int { units.count }

    init(poses: [UUID: ObjectPose], groups: [[UUID]]) {
        self.poses = poses
        var remaining = Set(poses.keys)
        var result: [Unit] = []
        for group in groups where group.count > 1 && remaining.isSuperset(of: group) {
            let box = group.reduce(CGRect.null) { $0.union(poses[$1]?.bounds ?? .null) }
            result.append(Unit(ids: group, bounds: box))
            remaining.subtract(group)
        }
        for id in remaining {
            if let pose = poses[id] { result.append(Unit(ids: [id], bounds: pose.bounds)) }
        }
        units = result
    }

    func adjusted(_ axis: Axis, _ mode: Mode) -> [UUID: ObjectPose] {
        guard count >= (mode == .spacing ? 3 : 2) else { return poses }
        func start(_ rect: CGRect) -> CGFloat { axis == .horizontal ? rect.minX : rect.minY }
        func length(_ rect: CGRect) -> CGFloat { axis == .horizontal ? rect.width : rect.height }
        let box = units.reduce(CGRect.null) { $0.union($1.bounds) }
        let ordered = units.sorted {
            let a = start($0.bounds), b = start($1.bounds)
            return a == b ? $0.ids[0].uuidString < $1.ids[0].uuidString : a < b
        }
        let occupied = ordered.reduce(CGFloat.zero) { $0 + length($1.bounds) }
        // Expand the span if necessary to avoid negative gaps.
        let gap = max(0, (length(box) - occupied) / CGFloat(count - 1))
        var cursor = start(box)
        var result = poses
        for unit in ordered {
            let extent = length(unit.bounds)
            let target: CGFloat
            switch mode {
            case .start: target = start(box)
            case .center: target = start(box) + (length(box) - extent) / 2
            case .end: target = start(box) + length(box) - extent
            case .spacing:
                target = cursor
                cursor += extent + gap
            }
            let shift = target - start(unit.bounds)
            let delta = axis == .horizontal ? CGSize(width: shift, height: 0) : CGSize(width: 0, height: shift)
            for id in unit.ids { result[id] = poses[id]?.translated(delta) }
        }
        return result
    }
}

extension CanvasModel {
    func duplicate(_ selection: Set<UUID>, context: ModelContext) -> Set<UUID> {
        let items = board.objects
        let links = board.relations
        var ids = selection
        for group in links where group.kind == .group && !selection.isDisjoint(with: group.members) {
            ids.formUnion(group.members)
        }
        var replacements: [UUID: UUID] = [:]
        let offset = 24 / camera.scale
        let top = items.last?.zIndex ?? 0
        for item in items where ids.contains(item.id) {
            guard let kind = ElementKind(rawValue: item.kindRaw) else { continue }
            let copy = BoardElement(kind: kind, text: item.text, x: 0, y: 0,
                                    zIndex: top + Int64(replacements.count) + 1)
            copy.apply(item.pose.translated(CGSize(width: offset, height: offset)))
            copy.assetID = item.assetID
            context.insert(copy)
            copy.board = board
            replacements[item.id] = copy.id
        }
        for link in links {
            let members = link.members.compactMap { replacements[$0] }
            guard members.count == link.members.count else { continue }
            insertRelation(link.kind, members: members, context: context)
        }
        save(context)
        return Set(replacements.values)
    }
}
