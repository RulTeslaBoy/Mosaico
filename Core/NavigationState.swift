import Foundation

struct ReadingPosition: Equatable {
    var offset: Double
    var blockID: UUID?
    var selectionLocation: Int
    var selectionLength: Int
    func clampedSelection(utf16Length: Int) -> NSRange {
        let start = min(max(0, selectionLocation), utf16Length)
        return NSRange(location: start, length: min(max(0, selectionLength), utf16Length - start))
    }
}

struct BoardRoute: Identifiable {
    let id: UUID
}

struct ReadingAnchor: Codable, Equatable {
    let id: UUID
    let delta: CGFloat
    static func capture(_ offset: CGFloat, frames: [UUID: CGRect]) -> Self? {
        guard let item = frames.filter({ $0.value.minY <= offset })
            .max(by: { $0.value.minY < $1.value.minY }) else { return nil }
        return Self(id: item.key, delta: offset - item.value.minY)
    }
    func resolve(_ frames: [UUID: CGRect], fallback: CGFloat) -> CGFloat {
        guard let frame = frames[id] else { return fallback }
        return frame.minY + min(delta, frame.height)
    }
}
