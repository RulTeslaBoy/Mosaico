import SwiftUI
import SwiftData
import UniformTypeIdentifiers

@MainActor @Observable final class CanvasModel {
    let board: Board
    var camera: CanvasCamera
    var error: String?
    init(board: Board) {
        self.board = board
        camera = CanvasCamera(center: CGPoint(x: board.cameraX, y: board.cameraY),
                              scale: min(max(board.zoom, Double(CanvasCamera.limits.lowerBound)), Double(CanvasCamera.limits.upperBound)))
    }
    func save(_ context: ModelContext) {
        board.cameraX = camera.center.x; board.cameraY = camera.center.y; board.zoom = camera.scale
        board.updatedAt = Date()
        do { try context.save() } catch { self.error = error.localizedDescription }
    }
    func add(kind: ElementKind, context: ModelContext, asset: Asset? = nil) -> BoardElement {
        let next = (board.elements.map(\.zIndex).max() ?? 0) + 1
        let item = BoardElement(kind: kind, text: kind == .text ? "Nueva tarjeta" : "",
                                x: camera.center.x, y: camera.center.y, zIndex: next)
        item.assetID = asset?.id; item.board = board; context.insert(item)
        save(context); return item
    }
}

struct CanvasView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var board: Board
    var presented: Bool
    @State private var model: CanvasModel
    @GestureState private var pan: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @State private var selected: UUID?
    @State private var editing: BoardElement?
    @State private var importing = false
    @State private var busy = false
    @State private var renaming = false
    @State private var media: MediaRoute?

    init(board: Board, presented: Bool = false) {
        self.board = board; self.presented = presented
        _model = State(initialValue: CanvasModel(board: board))
    }
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let anchor = CGPoint(x: size.width / 2, y: size.height / 2)
            let camera = model.camera.panned(pan).zoomed(pinch, anchor: anchor, viewport: size)
            ZStack {
                DotGrid(camera: camera)
                    .background(Color(uiColor: .systemGroupedBackground))
                    .contentShape(Rectangle())
                    .onTapGesture { selected = nil }
                    .gesture(DragGesture(minimumDistance: 3)
                        .updating($pan) { value, state, _ in state = value.translation }
                        .onEnded { value in
                            model.camera = model.camera.panned(value.translation); model.save(context)
                        })
                ForEach(board.elements.sorted(by: { $0.zIndex < $1.zIndex })) { item in
                    if camera.visibleRect(viewport: size).intersects(CGRect(
                        x: item.x - item.width / 2, y: item.y - item.height / 2,
                        width: item.width, height: item.height)) || selected == item.id {
                        CanvasItemView(item: item, camera: camera, size: size, selected: selected == item.id,
                            asset: AssetRepository.find(item.assetID, context: context),
                            onSelect: { selected = item.id },
                            onOpen: {
                                if item.kindRaw == ElementKind.text.rawValue { editing = item }
                                else if let asset = AssetRepository.find(item.assetID, context: context) { media = MediaRoute(asset: asset) }
                            }, onMove: { translation in
                                item.x += translation.width / camera.scale; item.y += translation.height / camera.scale
                                model.save(context)
                            })
                    }
                }
            }
            .clipped()
            .simultaneousGesture(MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { value in
                    model.camera = model.camera.zoomed(value.magnification, anchor: anchor, viewport: size); model.save(context)
                })
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button { let item = model.add(kind: .text, context: context); selected = item.id; editing = item } label: { Image(systemName: "text.badge.plus") }
                        .accessibilityLabel("Añadir tarjeta")
                    Button { importing = true } label: { Image(systemName: "photo.badge.plus") }.accessibilityLabel("Importar imagen").disabled(busy)
                    Spacer()
                    if let item = board.elements.first(where: { $0.id == selected }) {
                        Menu {
                            Button("Abrir", systemImage: "arrow.up.right") {
                                if item.kindRaw == ElementKind.text.rawValue { editing = item }
                                else if let asset = AssetRepository.find(item.assetID, context: context) { media = MediaRoute(asset: asset) }
                            }
                            Button("Agrandar", systemImage: "plus.magnifyingglass") { item.width = min(3000, item.width * 1.2); item.height = min(3000, item.height * 1.2); model.save(context) }
                            Button("Reducir", systemImage: "minus.magnifyingglass") { item.width = max(60, item.width / 1.2); item.height = max(40, item.height / 1.2); model.save(context) }
                            Button("Traer al frente", systemImage: "square.3.layers.3d.top.filled") { item.zIndex = (board.elements.map(\.zIndex).max() ?? 0) + 1; model.save(context) }
                            Button("Eliminar", systemImage: "trash", role: .destructive) { context.delete(item); selected = nil; model.save(context) }
                        } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Opciones de objeto")
                    }
                    Button { model.camera = CanvasCamera(); model.save(context) } label: {
                        Text("\(Int(model.camera.scale * 100))%").monospacedDigit().font(.subheadline)
                    }.accessibilityLabel("Restablecer cámara")
                }.font(.title3).padding(14).background(.regularMaterial)
            }
        }
        .navigationTitle(board.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presented {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { model.save(context); dismiss() } }
            }
            ToolbarItem(placement: .primaryAction) { Button("Renombrar", systemImage: "pencil") { renaming = true } }
        }
        .alert("Nombre del lienzo", isPresented: $renaming) {
            TextField("Título", text: $board.title)
            Button("Listo") { model.save(context) }
        }
        .sheet(item: $editing, onDismiss: { model.save(context) }) { item in
            NavigationStack { TextElementEditor(item: item) }
        }
        .fullScreenCover(item: $media) { item in NavigationStack { MediaViewerView(asset: item.asset) } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                Task {
                    busy = true; defer { busy = false }
                    do {
                        let imported = try await AssetStorage.shared.ingest(url)
                        let asset = try AssetRepository.register(imported, context: context)
                        selected = model.add(kind: .image, context: context, asset: asset).id
                    } catch { model.error = error.localizedDescription }
                }
            case .failure(let error): model.error = error.localizedDescription
            }
        }
        .alert("No se pudo guardar", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("Aceptar") { model.error = nil }
        } message: { Text(model.error ?? "") }
        .onDisappear { model.save(context) }
        .onChange(of: scenePhase) { _, phase in if phase != .active { model.save(context) } }
    }
}

private struct TextElementEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var item: BoardElement
    var body: some View {
        TextEditor(text: $item.text).padding()
            .navigationTitle("Tarjeta").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
    }
}

private struct CanvasItemView: View {
    let item: BoardElement
    let camera: CanvasCamera
    let size: CGSize
    let selected: Bool
    let asset: Asset?
    let onSelect: () -> Void
    let onOpen: () -> Void
    let onMove: (CGSize) -> Void
    @GestureState private var translation: CGSize = .zero
    var body: some View {
        Group {
            if let asset { AssetThumbnail(asset: asset, height: item.height) }
            else { Text(item.text).font(.body).foregroundStyle(.primary).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        }
        .frame(width: item.width, height: item.height)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Design.accent : .secondary.opacity(0.20), lineWidth: selected ? 2 : 1) }
        .rotationEffect(.degrees(item.rotation))
        .scaleEffect(camera.scale)
        .position(camera.screen(CGPoint(x: item.x, y: item.y), viewport: size))
        .offset(translation)
        .gesture(DragGesture(minimumDistance: 4).updating($translation) { value, state, _ in state = value.translation }
            .onEnded { value in onSelect(); onMove(value.translation) })
        .onTapGesture(count: 2, perform: onOpen)
        .onTapGesture(perform: onSelect)
        .accessibilityLabel(asset?.originalName ?? item.text)
        .accessibilityAction(named: Text("Abrir")) { onOpen() }
    }
}

struct DotGrid: View {
    var camera: CanvasCamera
    var body: some View {
        SwiftUI.Canvas { context, size in
            let spacing = max(12, 28 * camera.scale)
            let origin = camera.screen(.zero, viewport: size)
            let x = (origin.x.truncatingRemainder(dividingBy: spacing) + spacing).truncatingRemainder(dividingBy: spacing)
            let y = (origin.y.truncatingRemainder(dividingBy: spacing) + spacing).truncatingRemainder(dividingBy: spacing)
            var path = Path()
            for i in stride(from: x, to: size.width, by: spacing) {
                for j in stride(from: y, to: size.height, by: spacing) {
                    path.addEllipse(in: CGRect(x: i, y: j, width: 1.4, height: 1.4))
                }
            }
            context.fill(path, with: .color(.secondary.opacity(0.35)))
        }.accessibilityHidden(true)
    }
}

struct CanvasPreview: View {
    let board: Board
    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let items = board.elements
            let bounds = items.reduce(CGRect.null) { box, item in
                box.union(CGRect(x: item.x-item.width/2, y: item.y-item.height/2, width: item.width, height: item.height))
            }
            let safe = bounds.isNull ? CGRect(x: -100, y: -100, width: 200, height: 200) : bounds.insetBy(dx: -15, dy: -15)
            let camera = CanvasCamera(center: CGPoint(x: safe.midX, y: safe.midY),
                 scale: min(size.width / max(safe.width, 1), size.height / max(safe.height, 1), 1))
            ZStack {
                DotGrid(camera: camera)
                ForEach(items.sorted(by: { $0.zIndex < $1.zIndex })) { item in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(item.kindRaw == ElementKind.image.rawValue ? Design.accent.opacity(0.45) : Color(uiColor: .secondarySystemGroupedBackground))
                        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(.secondary.opacity(0.3)) }
                        .frame(width: max(1, item.width * camera.scale), height: max(1, item.height * camera.scale))
                        .position(camera.screen(CGPoint(x: item.x, y: item.y), viewport: size))
                }
            }
        }.background(Color(uiColor: .systemGroupedBackground)).accessibilityHidden(true)
    }
}
