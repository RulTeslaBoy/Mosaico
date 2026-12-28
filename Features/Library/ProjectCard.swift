import SwiftUI

struct ProjectCard: View {
    let title: String
    let number: Int
    let count: Int
    let active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(String(format: "%02d", number)).font(.system(.caption, design: .monospaced, weight: .bold))
                Spacer()
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { _ in
                        Rectangle().frame(width: 3, height: 11).rotationEffect(.degrees(-24))
                    }
                }.foregroundStyle(active ? Design.paper : Design.accent)
            }
            Text(title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
            Text(count == 1 ? "1 archivo" : "\(count) archivos").font(.system(.caption, design: .monospaced))
        }
        .padding(14).padding(.top, 6).frame(width: 155, alignment: .leading)
        .foregroundStyle(active ? Design.paper : Design.ink)
        .background(ProjectTab().fill(active ? Design.ink : Design.paper))
        .overlay(ProjectTab().stroke(active ? Design.ink : Design.rule, lineWidth: 1))
        .contentShape(Rectangle())
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct ProjectTab: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 56, y: 0))
        path.addLine(to: CGPoint(x: 66, y: 10))
        path.addLine(to: CGPoint(x: rect.width, y: 10))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}
