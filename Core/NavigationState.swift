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
