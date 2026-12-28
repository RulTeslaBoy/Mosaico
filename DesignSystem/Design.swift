import SwiftUI
import UIKit

enum Design {
    static let signal = UIColor { traits in
        traits.userInterfaceStyle == .dark
          ? UIColor(red: 1, green: 0.31, blue: 0.32, alpha: 1)
          : UIColor(red: 0.81, green: 0.055, blue: 0.105, alpha: 1)
    }
    static let accent = Color(uiColor: signal)
    static let paper = Color(uiColor: .systemBackground)
    static let ink = Color(uiColor: .label)
    static let rule = ink.opacity(0.24)
    static let radius: CGFloat = 8
    static let spacing: CGFloat = 12
    static func motion(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(response: 0.29, dampingFraction: 0.89)
    }
    @MainActor static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
}

struct ArchiveMark: View {
    let number: Int
    let title: String
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Text(String(format: "%02d", number))
                .font(.system(.subheadline, design: .monospaced, weight: .bold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .foregroundStyle(Design.paper).background(Design.accent)
            Text(title.uppercased()).tracking(1.4)
                .font(.system(.caption, design: .monospaced, weight: .semibold))
                .foregroundStyle(Design.ink).padding(.horizontal, 10).padding(.bottom, 4)
            Rectangle().fill(Design.ink).frame(height: 1)
            ForEach(0..<3, id: \.self) { _ in
                Rectangle().fill(Design.accent).frame(width: 3,height: 10)
                    .rotationEffect(.degrees(-25)).padding(.leading, 4)
            }
        }.accessibilityElement(children: .combine)
    }
}

struct Surface: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(12).background(Design.paper)
            .overlay { RoundedRectangle(cornerRadius: Design.radius).strokeBorder(Design.rule) }
    }
}
extension View { func surface() -> some View { modifier(Surface()) } }

struct Dial: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol).font(.body.weight(.medium))
            .frame(width: 33, height: 33)
            .overlay { Circle().strokeBorder(lineWidth: 1) }
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}
