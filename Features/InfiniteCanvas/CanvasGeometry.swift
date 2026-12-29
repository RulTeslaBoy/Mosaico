import CoreGraphics
import Foundation

/// Pure world-coordinate transforms. SwiftData is updated only when a gesture ends.
struct ObjectPose: Equatable {
    var center: CGPoint
    var size: CGSize
    var degrees: Double

    func rotate(_ vector: CGPoint, by angle: Double) -> CGPoint {
        let theta = angle * .pi / 180
        return CGPoint(x: vector.x * cos(theta) - vector.y * sin(theta),
                       y: vector.x * sin(theta) + vector.y * cos(theta))
    }
    func point(_ local: CGPoint) -> CGPoint {
        let v = rotate(local, by: degrees)
        return CGPoint(x: center.x + v.x, y: center.y + v.y)
    }
    var bounds: CGRect {
        let theta = degrees * .pi / 180
        let w = abs(cos(theta)) * size.width + abs(sin(theta)) * size.height
        let h = abs(sin(theta)) * size.width + abs(cos(theta)) * size.height
        return CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
    }
    func translated(_ delta: CGSize) -> Self {
        var copy = self
        copy.center.x += delta.width
        copy.center.y += delta.height
        return copy
    }

    func resized(corner: ResizeCorner, delta: CGSize, proportional: Bool) -> Self {
        // Project movement into the object's local axes. Opposite corner stays fixed.
        let local = rotate(CGPoint(x: delta.width, y: delta.height), by: -degrees)
        let oldW = max(size.width, 1), oldH = max(size.height, 1)
        let width = oldW + corner.x * local.x
        let height = oldH + corner.y * local.y
        var w = min(max(width, 60), 3000)
        var h = min(max(height, 40), 3000)
        if proportional {
            let lower = max(60 / oldW, 40 / oldH)
            let upper = min(3000 / oldW, 3000 / oldH)
            let f = (width * oldW + height * oldH) / (oldW * oldW + oldH * oldH)
            // Existing aspect ratios may be extreme; cap the minimum to preserve them.
            let factor = min(max(f, min(lower, upper)), upper)
            w = oldW * factor
            h = oldH * factor
        }
        let offset = CGPoint(x: corner.x * (w - oldW) / 2, y: corner.y * (h - oldH) / 2)
        return Self(center: point(offset), size: CGSize(width: w, height: h), degrees: degrees)
    }

    func rotated(from start: CGPoint, to end: CGPoint) -> Self {
        guard hypot(start.x - center.x, start.y - center.y) > 0.01,
              hypot(end.x - center.x, end.y - center.y) > 0.01 else { return self }
        let a = atan2(start.y - center.y, start.x - center.x)
        let b = atan2(end.y - center.y, end.x - center.x)
        let raw = degrees + (b - a) * 180 / .pi
        let nearest = (raw / 15).rounded() * 15
        let angle = abs(nearest - raw) <= 2.5 ? nearest : raw
        var copy = self
        copy.degrees = ((angle.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        return copy
    }
}

enum ResizeCorner: String, CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
    var x: CGFloat { self == .topLeft || self == .bottomLeft ? -1 : 1 }
    var y: CGFloat { self == .topLeft || self == .topRight ? -1 : 1 }
    var label: String {
        switch self {
        case .topLeft: tr("superior izquierda")
        case .topRight: tr("superior derecha")
        case .bottomLeft: tr("inferior izquierda")
        case .bottomRight: tr("inferior derecha")
        }
    }
    func point(in pose: ObjectPose) -> CGPoint {
        pose.point(CGPoint(x: x * pose.size.width / 2, y: y * pose.size.height / 2))
    }
}

struct AlignmentResult: Equatable {
    var delta: CGSize
    var vertical: CGFloat?
    var horizontal: CGFloat?
}

enum CanvasAlignment {
    static func snap(moving: CGRect, delta: CGSize, targets: [CGRect], scale: CGFloat, magnetic: Bool = true) -> AlignmentResult {
        guard magnetic else { return AlignmentResult(delta: delta, vertical: nil, horizontal: nil) }
        let rect = moving.offsetBy(dx: delta.width, dy: delta.height)
        let tolerance = 7 / max(scale, 0.01)
        func nearest(_ values: [CGFloat], _ references: [CGFloat]) -> (CGFloat, CGFloat)? {
            var best: (CGFloat, CGFloat)?
            for source in values {
                for target in references {
                    let gap = target - source
                    if abs(gap) <= tolerance && (best == nil || abs(gap) < abs(best!.0) || (abs(gap) == abs(best!.0) && target < best!.1)) {
                        best = (gap, target)
                    }
                }
            }
            return best
        }
        let x = nearest([rect.minX, rect.maxX], targets.flatMap { [$0.minX, $0.maxX] })
        let y = nearest([rect.minY, rect.maxY], targets.flatMap { [$0.minY, $0.maxY] })
        return AlignmentResult(delta: CGSize(width: delta.width + (x?.0 ?? 0), height: delta.height + (y?.0 ?? 0)),
                               vertical: x?.1, horizontal: y?.1)
    }
}

enum CanvasSelection {
    static func tapping(_ id: UUID, selected: Set<UUID>, multiple: Bool) -> Set<UUID> {
        guard multiple else { return [id] }
        var result = selected
        if result.contains(id) { result.remove(id) } else { result.insert(id) }
        return result
    }
    static func moving(_ id: UUID, selected: Set<UUID>) -> Set<UUID> {
        selected.contains(id) ? selected : [id]
    }
}

struct CanvasTransform {
    let poses: [UUID: ObjectPose]
    let vertical: CGFloat?
    let horizontal: CGFloat?
}

struct SelectionGeometry {
    let members: [UUID: ObjectPose]
    var frame: ObjectPose {
        let box = members.values.reduce(CGRect.null) { $0.union($1.bounds) }
        return ObjectPose(center: CGPoint(x: box.midX, y: box.midY), size: box.size, degrees: 0)
    }
    func scaled(_ corner: ResizeCorner, delta: CGSize) -> [UUID: ObjectPose] {
        let box = frame
        let w = box.size.width, h = box.size.height
        let projection = (delta.width * w * corner.x + delta.height * h * corner.y) / max(1, w*w + h*h)
        var lower: CGFloat = 0
        var upper = CGFloat.infinity
        for pose in members.values {
            lower = max(lower, 60 / pose.size.width, 40 / pose.size.height)
            upper = min(upper, 3000 / pose.size.width, 3000 / pose.size.height)
        }
        let factor = min(max(1 + projection, min(1, lower)), max(1, upper))
        let anchor = box.point(CGPoint(x: -corner.x*w/2, y: -corner.y*h/2))
        return members.mapValues { pose in
            let center = CGPoint(x: anchor.x + (pose.center.x - anchor.x)*factor,
                                 y: anchor.y + (pose.center.y - anchor.y)*factor)
            return ObjectPose(center: center, size: CGSize(width: pose.size.width*factor, height: pose.size.height*factor),
                              degrees: pose.degrees)
        }
    }
    func rotated(_ angle: Double) -> [UUID: ObjectPose] {
        var box = frame
        box.degrees = angle
        return members.mapValues { pose in
            let offset = CGPoint(x: pose.center.x - box.center.x, y: pose.center.y - box.center.y)
            return ObjectPose(center: box.point(offset), size: pose.size,
                              degrees: (pose.degrees + angle).truncatingRemainder(dividingBy: 360))
        }
    }
}

extension CanvasCamera {
    static func fitted(_ bounds: CGRect, viewport: CGSize) -> Self {
        guard !bounds.isEmpty else { return Self() }
        let factor = min((viewport.width - 56) / bounds.width, (viewport.height - 56) / bounds.height)
        return Self(center: CGPoint(x: bounds.midX, y: bounds.midY),
                    scale: min(limits.upperBound, max(limits.lowerBound, factor)))
    }
}

extension ObjectPose {
    func edge(toward target: CGPoint) -> CGPoint {
        let ray = rotate(CGPoint(x: target.x - center.x, y: target.y - center.y), by: -degrees)
        let length = max(abs(ray.x) / size.width, abs(ray.y) / size.height) * 2
        guard length > 0 else { return center }
        return point(CGPoint(x: ray.x / length, y: ray.y / length))
    }
}
