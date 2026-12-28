import SwiftUI

/// A short, silent interlude exclusive to alternativa/miau.
struct MeowPoster: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var appeared = false
    @State private var fading = false

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width / 980, proxy.size.height / 540)
            ZStack {
                Color(red: 0.044, green: 0.04, blue: 0.052).ignoresSafeArea()
                ZStack {
                    ForEach(0..<5, id: \.self) { index in
                        let x = Self.centers[index]
                        Self.ink(Self.marks[index])
                            .scaleEffect(reduced || appeared ? 1 : 0.16, anchor: UnitPoint(x: x / 900, y: 0.5))
                            .offset(y: reduced || appeared ? 0 : (index.isMultiple(of: 2) ? -95 : 95))
                            .opacity(appeared ? 1 : 0)
                            .animation(reduced ? .linear(duration: 0.12) :
                                .spring(response: 0.35, dampingFraction: 0.66).delay(Double(index) * 0.085), value: appeared)
                    }
                    Self.ink(Self.marks[5])
                        .opacity(appeared ? 1 : 0)
                        .scaleEffect(reduced || appeared ? 1 : 0.65)
                        .animation(reduced ? .linear(duration: 0.12) :
                            .easeOut(duration: 0.19).delay(0.44), value: appeared)
                }
                .frame(width: 900, height: 400)
                .rotationEffect(.degrees(-9))
                .scaleEffect(unit)
                .opacity(fading ? 0 : 1)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea().statusBarHidden()
        .contentShape(Rectangle()).onTapGesture { dismiss() }
        .accessibilityElement(children: .ignore).accessibilityLabel("MIAU!")
        .accessibilityHint("Toca para cerrar").accessibilityAddTraits(.isButton)
        .accessibilityAction { dismiss() }.accessibilityAction(.escape) { dismiss() }
        .task {
            appeared = true
            do {
                try await Task.sleep(for: .seconds(3.5))
                withAnimation(.easeIn(duration: 0.18)) { fading = true }
                try await Task.sleep(for: .milliseconds(190))
                dismiss()
            } catch { return }
        }
    }

    private static let centers: [CGFloat] = [155, 338, 478, 665, 816]
    // Original hand-cut glyphs. Each outline is in the same 900 × 400 design space.
    private static let marks: [[[CGFloat]]] = [
        [[31,338, 69,72, 59,55, 132,37, 174,172, 252,65, 292,78, 253,326,
          191,352, 219,182, 151,272, 115,159, 90,313, 57,318]],
        [[291,136, 310,90, 397,82, 387,124, 368,131, 345,263, 370,256,
          354,304, 261,317, 278,272, 294,269, 318,132]],
        [[364,327, 454,73, 518,45, 557,305, 495,327, 487,260, 442,269, 427,311],
         [455,220, 477,144, 484,213]],
        [[551,100, 621,77, 607,252, 626,268, 654,247, 685,86, 741,71,
          707,274, 620,334, 553,287, 565,128]],
        [[743,245, 791,36, 873,16, 794,236],
         [726,308, 742,261, 790,254, 798,298, 751,332]],
        [[4,234, 19,219, 17,297], [18,188, 38,158, 27,217],
         [817,229, 869,169, 880,194], [823,247, 899,227, 890,247],
         [261,354, 305,332, 553,341, 639,364, 436,357, 206,382],
         [132,15, 161,11, 171,68], [188,60, 203,10, 226,24]]
    ]

    private static func ink(_ contours: [[CGFloat]]) -> some View {
        Path { path in
            for outline in contours {
                path.move(to: CGPoint(x: outline[0], y: outline[1]))
                for i in stride(from: 2, to: outline.count, by: 2) {
                    path.addLine(to: CGPoint(x: outline[i], y: outline[i+1]))
                }
                path.closeSubpath()
            }
        }.fill(Color(red: 1, green: 0.105, blue: 0.16), style: FillStyle(eoFill: true))
    }
}
