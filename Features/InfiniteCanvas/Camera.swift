import CoreGraphics

struct CanvasCamera: Equatable {
    var center = CGPoint.zero
    var scale: CGFloat = 1
    static let limits: ClosedRange<CGFloat> = 0.15...6
    func screen(_ point: CGPoint, viewport: CGSize) -> CGPoint {
        CGPoint(x: (point.x - center.x) * scale + viewport.width / 2,
                y: (point.y - center.y) * scale + viewport.height / 2)
    }
    func world(_ point: CGPoint, viewport: CGSize) -> CGPoint {
        CGPoint(x: (point.x - viewport.width / 2) / scale + center.x,
                y: (point.y - viewport.height / 2) / scale + center.y)
    }
    func panned(_ translation: CGSize) -> Self {
        Self(center: CGPoint(x: center.x - translation.width / scale, y: center.y - translation.height / scale), scale: scale)
    }
    func zoomed(_ factor: CGFloat, anchor: CGPoint, viewport: CGSize) -> Self {
        let next = min(max(scale * factor, Self.limits.lowerBound), Self.limits.upperBound)
        let fixed = world(anchor, viewport: viewport)
        return Self(center: CGPoint(x: fixed.x - (anchor.x - viewport.width / 2) / next,
                                    y: fixed.y - (anchor.y - viewport.height / 2) / next), scale: next)
    }
    func visibleRect(viewport: CGSize, margin: CGFloat = 200) -> CGRect {
        let a = world(.zero, viewport: viewport)
        return CGRect(x: a.x, y: a.y, width: viewport.width / scale, height: viewport.height / scale)
            .insetBy(dx: -margin / scale, dy: -margin / scale)
    }
}
