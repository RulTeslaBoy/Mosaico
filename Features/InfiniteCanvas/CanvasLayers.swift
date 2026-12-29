import SwiftUI
import SwiftData

struct ConnectorOverlay: View {
    let relations: [CanvasRelation]
    let poses: [UUID: ObjectPose]
    let camera: CanvasCamera
    let size: CGSize

    var body: some View {
        Path { path in
            for link in relations where link.kind != .group {
                guard let a = poses[link.members[0]], let b = poses[link.members[1]] else { continue }
                let start = camera.screen(a.edge(toward: b.center), viewport: size)
                let end = camera.screen(b.edge(toward: a.center), viewport: size)
                let dx = end.x - start.x, dy = end.y - start.y
                guard dx * (b.center.x - a.center.x) + dy * (b.center.y - a.center.y) > 0 else { continue }
                path.move(to: start)
                path.addLine(to: end)
                if link.kind == .arrow {
                    let angle = atan2(dy, dx)
                    let length = min(11, hypot(dx, dy) * 0.45)
                    for angle in [angle - 0.5, angle + 0.5] {
                        path.move(to: end)
                        path.addLine(to: CGPoint(x: end.x - length*cos(angle), y: end.y - length*sin(angle)))
                    }
                }
            }
        }.stroke(Design.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct CanvasLayers: View {
    let model: CanvasModel
    @Binding var selected: Set<UUID>
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    private func title(_ item: BoardElement) -> String {
        if let asset = AssetRepository.find(item.assetID, context: context) { return asset.originalName }
        return item.text.split(separator: "\n").first.map(String.init) ?? tr("Tarjeta")
    }
    var body: some View {
        let items = model.board.objects
        let links = model.board.relations.filter { $0.kind != .group }
        NavigationStack {
            List {
                Section(tr("Del frente al fondo")) {
                    ForEach(Array(items.reversed())) { item in
                        HStack(spacing: 0) {
                            Button {
                                selected = model.board.unit(item.id)
                                dismiss()
                            } label: {
                                Label(title(item), systemImage: model.board.unit(item.id).count > 1 ? "square.stack" : "square")
                                    .lineLimit(1).foregroundStyle(selected.contains(item.id) ? Design.accent : Design.ink)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            Button { model.shift(item.id, by: 1, context: context) } label: { ToolGlyph(symbol: "arrow.up") }
                                .accessibilityLabel(tr("Subir capa")).disabled(item.id == items.last?.id)
                            Button { model.shift(item.id, by: -1, context: context) } label: { ToolGlyph(symbol: "arrow.down") }
                                .accessibilityLabel(tr("Bajar capa")).disabled(item.id == items.first?.id)
                        }.buttonStyle(.borderless).listRowBackground(Design.paper)
                    }
                }
                if !links.isEmpty {
                    Section(tr("Conexiones")) {
                        ForEach(links) { link in
                            if let a = items.first(where: { $0.id == link.members[0] }),
                               let b = items.first(where: { $0.id == link.members[1] }) {
                                HStack {
                                    Text(title(a)).lineLimit(1)
                                    Image(systemName: link.kind == .arrow ? "arrow.right" : "minus").foregroundStyle(Design.accent)
                                    Text(title(b)).lineLimit(1)
                                    Spacer()
                                    Button { model.remove([link.id], context: context) } label: { ToolGlyph(symbol: "trash") }
                                        .accessibilityLabel(tr("Quitar conexión"))
                                }.listRowBackground(Design.paper)
                            }
                        }
                    }
                }
            }.listStyle(.plain).background(Design.paper).navigationTitle(tr("Capas"))
                .toolbar { Button(tr("Listo")) { dismiss() } }
        }
    }
}
