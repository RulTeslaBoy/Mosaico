import SwiftUI
import UIKit

enum Design {
    static let accent = Color(red: 0.20, green: 0.43, blue: 0.43)
    static let radius: CGFloat = 14
    static let spacing: CGFloat = 12
    static func motion(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(response: 0.32, dampingFraction: 0.86)
    }
    @MainActor static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
}

struct Surface: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(12)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: Design.radius))
    }
}
extension View { func surface() -> some View { modifier(Surface()) } }
