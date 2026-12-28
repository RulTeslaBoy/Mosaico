import Foundation

enum BlockOrder {
    static let stride: Int64 = 1024
    static func normalized(_ count: Int) -> [Int64] {
        (0..<count).map { Int64($0 + 1) * stride }
    }
    static func moving<T>(_ values: [T], from: Int, by delta: Int) -> [T] {
        guard values.indices.contains(from), delta == -1 || delta == 1,
              values.indices.contains(from + delta) else { return values }
        var copy = values
        copy.swapAt(from, from + delta)
        return copy
    }
}
