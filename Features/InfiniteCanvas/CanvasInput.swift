import SwiftUI
import UIKit

extension ObjectPose {
    func contains(_ world: CGPoint) -> Bool {
        let local = rotate(CGPoint(x: world.x - center.x, y: world.y - center.y), by: -degrees)
        return abs(local.x) <= size.width / 2 && abs(local.y) <= size.height / 2
    }

    func fitting(_ pixels: CGSize?) -> Self {
        guard let pixels, pixels.width > 0, pixels.height > 0 else { return self }
        let factor = min(size.width / pixels.width, size.height / pixels.height)
        var result = self
        result.size = CGSize(width: pixels.width * factor, height: pixels.height * factor)
        return result
    }
}

// Observe the second finger before MagnifyGesture crosses its recognition threshold.
// Never claim touches. Keep the cancelled sequence blocked until a fresh first touch.
struct CanvasTouchMonitor: UIGestureRecognizerRepresentable {
    let update: (Bool) -> Void
    final class Monitor: UIGestureRecognizer {
        var report: ((Bool) -> Void)?
        var fingers = Set<UITouch>()
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            fingers.formUnion(touches)
            report?(fingers.count > 1)
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            fingers.subtract(touches)
            if fingers.isEmpty { state = .failed }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            state = .failed
        }
        override func reset() { fingers.removeAll(); super.reset() }
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    }
    func makeUIGestureRecognizer(context: Context) -> Monitor {
        let monitor = Monitor(target: nil, action: nil)
        monitor.cancelsTouchesInView = false
        monitor.report = update
        return monitor
    }
    func updateUIGestureRecognizer(_ recognizer: Monitor, context: Context) { recognizer.report = update }
    func handleUIGestureRecognizerAction(_ recognizer: Monitor, context: Context) {}
}
