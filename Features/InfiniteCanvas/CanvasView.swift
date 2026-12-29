import SwiftUI
import SwiftData
import UniformTypeIdentifiers

@MainActor @Observable final class CanvasModel {
    let board: Board
    let history: CanvasHistory
    var camera: CanvasCamera
    var error: String?
    init(board: Board) {
        self.board = board
        history = CanvasHistory(board)
        camera = CanvasCamera(center: CGPoint(x: board.cameraX, y: board.cameraY),
                              scale: min(max(board.zoom, Double(CanvasCamera.limits.lowerBound)), Double(CanvasCamera.limits.upperBound)))
    }
    func save(_ context: ModelContext) {
        board.cameraX = camera.center.x; board.cameraY = camera.center.y; board.zoom = camera.scale
        board.updatedAt = Date()
        do { try context.save(); history.record(board) } catch { self.error = error.localizedDescription }
    }
    func add(kind: ElementKind, context: ModelContext, asset: Asset? = nil, position: CGPoint? = nil, dimensions: CGSize? = nil) -> BoardElement {
        let next = (board.objects.map(\.zIndex).max() ?? 0) + 1
        let item = BoardElement(kind: kind, text: kind == .text ? tr("Nueva tarjeta") : "",
                                x: camera.center.x, y: camera.center.y, zIndex: next)
        if let position { item.x = position.x; item.y = position.y }
        if let dimensions {
            let scale = min(1, 260 / max(dimensions.width, dimensions.height))
            item.width = dimensions.width * scale
            item.height = dimensions.height * scale
        }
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
    @GestureState private var pinch: MagnifyGesture.Value?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: Set<UUID> = []
    @State private var layers = false
    @State private var barHeight: CGFloat = 140
    @State private var multiple = false
    @AppStorage("canvas.magneticEdges") private var snapping = true
    @State private var interrupted = false
    @State private var gallery = false
    @State private var dimensions: [UUID: CGSize] = [:]
    @GestureState private var pending: CanvasTransform?
    private var transform: CanvasTransform? { interrupted ? nil : pending }
    private var locked: Bool { !board.lockedIDs.isDisjoint(with: selected) }
    private func fitted(_ item: BoardElement) -> ObjectPose {
        item.pose.fitting(item.assetID.flatMap { dimensions[$0] })
    }
    private let plane = "canvas-plane"
    private var single: BoardElement? {
        guard selected.count == 1 else { return nil }
        return board.objects.first { selected.contains($0.id) }
    }
    @State private var editing: BoardElement?
    @State private var importing = false
    @State private var busy = false
    @State private var renaming = false
    @State private var media: MediaRoute?

    init(board: Board, presented: Bool = false) {
        self.board = board; self.presented = presented
        _model = State(initialValue: CanvasModel(board: board))
    }
    private func adjustZoom(_ factor: CGFloat, _ size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        withAnimation(Design.motion(reduced: reduceMotion)) {
            model.camera = model.camera.zoomed(factor, anchor: center, viewport: size)
        }
        model.save(context)
    }
    private var poses: [UUID: ObjectPose] {
        Dictionary(uniqueKeysWithValues: board.elements.compactMap { item -> (UUID, ObjectPose)? in
            guard ElementKind(rawValue: item.kindRaw) != nil else { return nil }
            return (item.id, fitted(item))
        })
    }
    private func commit(_ result: CanvasTransform) {
        guard board.lockedIDs.isDisjoint(with: result.poses.keys) else { return }
        for item in board.elements {
            if let pose = result.poses[item.id] { item.apply(pose) }
        }
        model.save(context)
    }
    private func moveResult(_ id: UUID, _ translation: CGSize, _ camera: CanvasCamera) -> CanvasTransform {
        let all = poses
        let ids = selected.contains(id) ? selected : board.unit(id)
        let moving = all.filter { ids.contains($0.key) }
        let union = moving.values.reduce(CGRect.null) { $0.union($1.bounds) }
        let delta = CGSize(width: translation.width / camera.scale, height: translation.height / camera.scale)
        let targets = snapping ? all.filter { !ids.contains($0.key) }.values.map(\.bounds) : []
        let aligned = CanvasAlignment.snap(moving: union, delta: delta, targets: targets, scale: camera.scale, magnetic: snapping)
        return CanvasTransform(poses: moving.mapValues { $0.translated(aligned.delta) },
                               vertical: aligned.vertical, horizontal: aligned.horizontal)
    }
    private func canMove(_ item: BoardElement, start: CGPoint, camera: CanvasCamera, size: CGSize) -> Bool {
        guard !interrupted, pinch == nil, fitted(item).contains(camera.world(start, viewport: size)) else { return false }
        return board.lockedIDs.isDisjoint(with: selected.contains(item.id) ? selected : board.unit(item.id))
    }
    private func moveGesture(_ item: BoardElement, _ camera: CanvasCamera, _ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(plane))
            .updating($pending) { value, state, _ in
                guard canMove(item, start: value.startLocation, camera: camera, size: size) else { state = nil; return }
                state = moveResult(item.id, value.translation, camera)
            }.onEnded { value in
                guard canMove(item, start: value.startLocation, camera: camera, size: size) else { return }
                let result = moveResult(item.id, value.translation, camera)
                selected = Set(result.poses.keys)
                commit(result)
            }
    }

    private func handleResult(_ item: BoardElement, corner: ResizeCorner?,
                              value: DragGesture.Value, camera: CanvasCamera, viewport: CGSize) -> CanvasTransform {
        if selected.count > 1 {
            let group = SelectionGeometry(members: poses.filter { selected.contains($0.key) })
            let result: [UUID: ObjectPose]
            if let corner {
                let delta = CGSize(width: value.translation.width / camera.scale, height: value.translation.height / camera.scale)
                result = group.scaled(corner, delta: delta)
            } else {
                let angle = group.frame.rotated(from: camera.world(value.startLocation, viewport: viewport),
                                                to: camera.world(value.location, viewport: viewport)).degrees
                result = group.rotated(angle)
            }
            return CanvasTransform(poses: result, vertical: nil, horizontal: nil)
        }
        let pose = fitted(item)
        let updated: ObjectPose
        if let corner {
            updated = pose.resized(corner: corner,
                delta: CGSize(width: value.translation.width / camera.scale, height: value.translation.height / camera.scale),
                proportional: item.kindRaw == ElementKind.image.rawValue)
        } else {
            updated = pose.rotated(from: camera.world(value.startLocation, viewport: viewport),
                                   to: camera.world(value.location, viewport: viewport))
        }
        return CanvasTransform(poses: [item.id: updated], vertical: nil, horizontal: nil)
    }
    private func handleGesture(_ item: BoardElement, _ corner: ResizeCorner?,
                               _ camera: CanvasCamera, _ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(plane))
            .updating($pending) { value, state, _ in
                guard !interrupted, pinch == nil, !locked else { state = nil; return }
                state = handleResult(item, corner: corner, value: value, camera: camera, viewport: size)
            }.onEnded { value in
                guard !interrupted, pinch == nil, !locked, !selected.isEmpty else { return }
                commit(handleResult(item, corner: corner, value: value, camera: camera, viewport: size))
            }
    }

    @ViewBuilder private func handles(_ item: BoardElement, _ camera: CanvasCamera, _ size: CGSize) -> some View {
        let pose = selected.count > 1 ? SelectionGeometry(members: displayed.filter { selected.contains($0.key) }).frame :
            (transform?.poses[item.id] ?? fitted(item))
        if selected.count > 1 {
            Rectangle().stroke(Design.accent, style: StrokeStyle(lineWidth: 1, dash: [5,4]))
                .frame(width: pose.size.width * camera.scale, height: pose.size.height * camera.scale)
                .rotationEffect(.degrees(pose.degrees))
        .scaleEffect(camera.scale)
        .position(camera.screen(pose.center, viewport: size)).allowsHitTesting(false)
        }
        if min(pose.size.width, pose.size.height) * camera.scale >= 68 {
            let top = camera.screen(pose.point(CGPoint(x: 0, y: -pose.size.height/2)), viewport: size)
            let rotation = camera.screen(pose.point(CGPoint(x: 0, y: -pose.size.height/2 - 38/camera.scale)), viewport: size)
            Path { path in path.move(to: top); path.addLine(to: rotation) }
                .stroke(Design.accent, lineWidth: 1).allowsHitTesting(false)
            ForEach(ResizeCorner.allCases, id: \.self) { corner in
                Rectangle().fill(Design.paper).overlay { Rectangle().strokeBorder(Design.accent, lineWidth: 1.5) }
                    .frame(width: 10, height: 10)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr("Redimensionar ") + corner.label)
                    .accessibilityIdentifier("resize." + corner.rawValue)
                    .gesture(handleGesture(item, corner, camera, size))
                    .position(camera.screen(corner.point(in: pose), viewport: size))
            }
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Design.accent)
                .frame(width: 24, height: 24).background(Design.paper)
                .overlay { Rectangle().strokeBorder(Design.accent) }
                .frame(width: 44, height: 44).contentShape(Rectangle())
                .accessibilityLabel(tr("Girar objeto")).accessibilityIdentifier("rotate.handle")
                .gesture(handleGesture(item, nil, camera, size))
                .position(rotation)
        }
    }
    @ViewBuilder private func guides(_ camera: CanvasCamera, _ size: CGSize) -> some View {
        if let vertical = transform?.vertical {
            let x = camera.screen(CGPoint(x: vertical, y: 0), viewport: size).x
            Path { path in path.move(to: CGPoint(x: x,y: 0)); path.addLine(to: CGPoint(x: x,y: size.height)) }
                .stroke(Design.accent, style: StrokeStyle(lineWidth: 1, dash: [5,4])).allowsHitTesting(false)
        }
        if let horizontal = transform?.horizontal {
            let y = camera.screen(CGPoint(x: 0, y: horizontal), viewport: size).y
            Path { path in path.move(to: CGPoint(x: 0,y: y)); path.addLine(to: CGPoint(x: size.width,y: y)) }
                .stroke(Design.accent, style: StrokeStyle(lineWidth: 1, dash: [5,4])).allowsHitTesting(false)
        }
    }

    private var displayed: [UUID: ObjectPose] {
        poses.merging(transform?.poses ?? [:]) { _, new in new }
    }

    private var readout: some View {
        Group {
            if let item = single {
                let pose = transform?.poses[item.id] ?? fitted(item)
                Text("\(Int(pose.size.width.rounded())) × \(Int(pose.size.height.rounded()))  /  \(Int(pose.degrees.rounded()))°")
                    .accessibilityIdentifier("canvas.pose")
            } else if selected.count > 1 {
                Text(tr("Escalar o girar conjunto"))
            } else {
                Text(multiple ? tr("Toca para añadir o quitar") : tr("Toca para transformar"))
            }
        }.font(.system(.caption, design: .monospaced)).foregroundStyle(Design.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inspectorButton: some View {
        let asset = AssetRepository.find(single?.assetID, context: context)
        return Button {
            if let asset { media = MediaRoute(asset: asset) }
        } label: { ToolGlyph(symbol: "film.stack") }
            .disabled(asset == nil)
            .accessibilityLabel(tr("Analizar fotogramas"))
    }
    private var lockButton: some View {
        Button {
            model.toggleLock(selected, context: context)
            Design.tick()
        } label: {
            Image(systemName: locked ? "lock.fill" : "lock.open")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.black)
                .frame(width: 30, height: 30).background(.white, in: Circle())
                .overlay { Circle().strokeBorder(Color.black.opacity(0.25)) }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel(locked ? tr("Desbloquear selección") : tr("Bloquear selección"))
    }
    private func addMedia(_ file: ImportedFile, at point: CGPoint, index: Int) async throws {
        let url = try AssetStorage.url(for: file.path)
        let video = UTType(file.type)?.conforms(to: .movie) == true
        let pixels = try await ImageDecoder.shared.dimensions(url, video: video)
        let asset = try AssetRepository.register(file, context: context)
        let offset = CGFloat(index) * 22 / model.camera.scale
        let position = CGPoint(x: point.x + offset, y: point.y + offset)
        dimensions[asset.id] = pixels
        selected = [model.add(kind: .image, context: context, asset: asset, position: position, dimensions: pixels).id]
    }
    private func scaleItem(_ item: BoardElement, _ factor: CGFloat) {
        var pose = fitted(item)
        let limit = 3000 / max(pose.size.width, pose.size.height)
        let lower = min(1, max(60 / pose.size.width, 40 / pose.size.height))
        let value = min(limit, max(lower, factor))
        pose.size = CGSize(width: pose.size.width * value, height: pose.size.height * value)
        commit(CanvasTransform(poses: [item.id: pose], vertical: nil, horizontal: nil))
    }

    private var duplicateButton: some View {
        Button(tr("Duplicar"), systemImage: "plus.square.on.square") {
            selected = model.duplicate(selected, context: context)
            Design.tick()
        }
    }

    private var arrangementMenu: some View {
        let layout = CanvasArrangement(poses: poses.filter { selected.contains($0.key) },
                                       groups: board.relations.filter { $0.kind == .group }.map(\.members))
        return Menu(tr("Alinear y distribuir"), systemImage: "align.horizontal.left") {
            Section(tr("Horizontal")) {
                arrangeButton(tr("Izquierda"), layout, .horizontal, .start)
                arrangeButton(tr("Centro horizontal"), layout, .horizontal, .center)
                arrangeButton(tr("Derecha"), layout, .horizontal, .end)
                arrangeButton(tr("Distribuir horizontalmente"), layout, .horizontal, .spacing)
            }
            Section(tr("Vertical")) {
                arrangeButton(tr("Arriba"), layout, .vertical, .start)
                arrangeButton(tr("Centro vertical"), layout, .vertical, .center)
                arrangeButton(tr("Abajo"), layout, .vertical, .end)
                arrangeButton(tr("Distribuir verticalmente"), layout, .vertical, .spacing)
            }
        }.disabled(layout.count < 2 || locked)
    }

    private func arrangeButton(_ title: String, _ layout: CanvasArrangement,
                               _ axis: CanvasArrangement.Axis, _ mode: CanvasArrangement.Mode) -> some View {
        Button(title) {
            let result = CanvasTransform(poses: layout.adjusted(axis, mode), vertical: nil, horizontal: nil)
            withAnimation(Design.motion(reduced: reduceMotion)) { commit(result) }
            Design.tick()
        }.disabled(mode == .spacing && layout.count < 3)
    }

    private var selectionMenu: some View {
        Menu {
            duplicateButton
            arrangementMenu
            Button(tr("Agrupar"), systemImage: "square.stack") {
                model.link(.group, ids: selected, context: context)
                multiple = false
            }.disabled(selected.first.map { board.unit($0) == selected } ?? false)
            Button(tr("Desagrupar"), systemImage: "square.split.2x1") {
                model.ungroup(selected, context: context)
                selected.removeAll()
            }.disabled(!board.relations.contains { $0.kind == .group && !selected.isDisjoint(with: $0.members) })
            if selected.count == 2 {
                Button(tr("Conectar"), systemImage: "minus") { model.link(.line, ids: selected, context: context) }
                Button(tr("Flecha"), systemImage: "arrow.right") { model.link(.arrow, ids: selected, context: context) }
                Button(tr("Flecha inversa"), systemImage: "arrow.left") {
                    model.link(.arrow, ids: selected, reverse: true, context: context)
                }
            }
            Button(tr("Eliminar selección"), systemImage: "trash", role: .destructive) {
                model.remove(selected, context: context)
                selected.removeAll()
            }
        } label: { ToolGlyph(symbol: "ellipsis") }.accessibilityLabel(tr("Opciones de selección"))
    }

    @ViewBuilder private func tools(_ size: CGSize) -> some View {
        Button {
            selected.removeAll()
            model.step(redo: false, context: context)
        } label: { ToolGlyph(symbol: "arrow.uturn.backward") }
            .accessibilityLabel(tr("Deshacer en lienzo")).disabled(!model.history.canUndo)
        Button {
            selected.removeAll()
            model.step(redo: true, context: context)
        } label: { ToolGlyph(symbol: "arrow.uturn.forward") }
            .accessibilityLabel(tr("Rehacer en lienzo")).disabled(!model.history.canRedo)
        Button { layers = true } label: { ToolGlyph(symbol: "square.3.layers.3d") }
            .accessibilityLabel(tr("Capas"))
        Button {
            let bounds = poses.values.reduce(CGRect.null) { $0.union($1.bounds) }
            let viewport = CGSize(width: size.width, height: max(1, size.height - barHeight))
            var fit = CanvasCamera.fitted(bounds, viewport: viewport)
            if !bounds.isNull { fit.center.y += barHeight / (2 * fit.scale) }
            withAnimation(Design.motion(reduced: reduceMotion)) { model.camera = fit }
            model.save(context)
        } label: { ToolGlyph(symbol: "viewfinder") }.accessibilityLabel(tr("Encuadrar todo"))
    }

    private func drawing(_ camera: CanvasCamera, _ size: CGSize, _ objects: [BoardElement]) -> some View {
        ZStack {
            DotGrid(camera: camera)
                .background(Design.paper)
                .contentShape(Rectangle())
                .onTapGesture { selected.removeAll() }
                .gesture(DragGesture(minimumDistance: 3)
                    .updating($pan) { value, state, _ in state = value.translation }
                    .onEnded { value in
                        guard !interrupted else { return }
                        model.camera = model.camera.panned(value.translation); model.save(context)
                    })
            ConnectorOverlay(relations: board.relations, poses: displayed, camera: camera, size: size)
            ForEach(objects) { item in
                let pose = transform?.poses[item.id] ?? fitted(item)
                let active = selected.contains(item.id) || transform?.poses[item.id] != nil
                if camera.visibleRect(viewport: size).intersects(pose.bounds) || active {
                    CanvasItemView(item: item, pose: pose, camera: camera, size: size, selected: active,
                        asset: AssetRepository.find(item.assetID, context: context),
                        drag: moveGesture(item, camera, size),
                        onDimensions: { id, pixels in dimensions[id] = pixels },
                        onSelect: {
                            guard !interrupted else { return }
                            let unit = board.unit(item.id)
                            if !multiple { selected = unit }
                            else if selected.contains(item.id) { selected.subtract(unit) }
                            else { selected.formUnion(unit) }
                            Design.tick()
                        }, onOpen: {
                            if item.kindRaw == ElementKind.text.rawValue { editing = item }
                            else if let asset = AssetRepository.find(item.assetID, context: context) { media = MediaRoute(asset: asset) }
                        })
                }
            }
            guides(camera, size)
            if !locked, let item = objects.first(where: { selected.contains($0.id) }) { handles(item, camera, size) }
        }
        .coordinateSpace(name: plane)
        .clipped()
    }

    @ViewBuilder private var objectMenu: some View {
        if let item = single {
            Menu {
                Button(tr("Abrir"), systemImage: "arrow.up.right") {
                    if item.kindRaw == ElementKind.text.rawValue { editing = item }
                    else if let asset = AssetRepository.find(item.assetID, context: context) { media = MediaRoute(asset: asset) }
                }
                duplicateButton
                Button(tr("Agrandar"), systemImage: "plus.magnifyingglass") { scaleItem(item, 1.2) }.disabled(locked)
                Button(tr("Reducir"), systemImage: "minus.magnifyingglass") { scaleItem(item, 1/1.2) }.disabled(locked)
                Button(tr("Traer al frente"), systemImage: "square.3.layers.3d.top.filled") { item.zIndex = (board.objects.map(\.zIndex).max() ?? 0) + 1; model.save(context) }
                Button(tr("Eliminar"), systemImage: "trash", role: .destructive) { model.remove([item.id], context: context); selected.removeAll() }
            } label: { ToolGlyph(symbol: "ellipsis") }.accessibilityLabel(tr("Opciones de objeto"))
        } else if selected.count > 1 {
            selectionMenu
        }
    }

    private func panel(_ size: CGSize, count: Int, zoom: Int) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                ArchiveMark(number: selected.isEmpty ? count : selected.count,
                            title: selected.isEmpty ? tr("Objetos") : tr("Selección"))
                    .accessibilityIdentifier("canvas.selection")
                Button {
                    snapping.toggle()
                    Design.tick()
                } label: {
                    Label(snapping ? tr("Magnético") : tr("Libre"), systemImage: snapping ? "align.horizontal.left" : "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.system(.caption, design: .monospaced, weight: .bold))
                        .foregroundStyle(snapping ? Design.accent : Design.ink)
                        .frame(minHeight: 44)
                }.accessibilityLabel(snapping ? tr("Magnético") : tr("Libre"))
                    .accessibilityHint(tr("Alterna el ajuste a los bordes al arrastrar"))
            }
            HStack(spacing: 0) {
                readout
                if !selected.isEmpty { lockButton }
                tools(size)
            }
            HStack(spacing: 0) {
                Button { let item = model.add(kind: .text, context: context); selected = [item.id]; editing = item } label: { ToolGlyph(symbol: "textformat") }
                    .accessibilityLabel(tr("Añadir tarjeta"))
                Menu {
                    Button(tr("Fotos, GIF y videos"), systemImage: "photo.on.rectangle") { gallery = true }
                    Button(tr("Archivos"), systemImage: "folder") { importing = true }
                } label: { ToolGlyph(symbol: "photo.badge.plus") }.accessibilityLabel(tr("Importar multimedia")).disabled(busy)
                inspectorButton
                Spacer()
                objectMenu
                Spacer(minLength: 2)
                Button { adjustZoom(0.8, size) } label: { ToolGlyph(symbol: "minus") }
                    .accessibilityLabel(tr("Alejar"))
                Button {
                    withAnimation(Design.motion(reduced: reduceMotion)) { model.camera = CanvasCamera() }
                    model.save(context)
                } label: {
                    Text("\(zoom)%")
                        .font(.system(.subheadline, design: .monospaced, weight: .bold))
                        .frame(minWidth: 48, minHeight: 44)
                }.accessibilityLabel(tr("Restablecer cámara"))
                Button { adjustZoom(1.25, size) } label: { ToolGlyph(symbol: "plus") }
                    .accessibilityLabel(tr("Acercar"))
            }.buttonStyle(.borderless)
        }.padding(.horizontal, 16).padding(.top, 10).background(Design.paper)
            .overlay(alignment: .top) { Divider() }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
    }

    private var workspace: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let objects = board.objects
            let anchor = CGPoint(x: size.width / 2, y: size.height / 2)
            let camera = model.camera.panned(interrupted ? .zero : pan).zoomed(pinch?.magnification ?? 1,
                anchor: pinch?.startLocation ?? anchor, viewport: size)
            drawing(camera, size, objects)
            .gesture(CanvasTouchMonitor { multi in
                interrupted = multi
                if multi { selected.removeAll(); multiple = false }
            })
            .dropDestination(for: MediaTransfer.self) { transfers, point in
                guard !transfers.isEmpty else { return false }
                let origin = camera.world(point, viewport: size)
                Task {
                    busy = true
                    defer { busy = false }
                    for (index, transfer) in transfers.enumerated() {
                        do { try await addMedia(transfer.file, at: origin, index: index) }
                        catch { model.error = error.localizedDescription }
                    }
                }
                return true
            }
            .simultaneousGesture(MagnifyGesture()
                .onChanged { _ in
                    interrupted = true
                    selected.removeAll()
                    multiple = false
                }
                .updating($pinch) { value, state, _ in state = value }
                .onEnded { value in
                    model.camera = model.camera.zoomed(value.magnification, anchor: value.startLocation, viewport: size); model.save(context)
                })
            .safeAreaInset(edge: .bottom) {
                panel(size, count: objects.count, zoom: Int((camera.scale * 100).rounded()))
            }
        }
    }

    var body: some View {
        workspace
        .navigationTitle(board.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presented {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cerrar")) { model.save(context); dismiss() } }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    multiple.toggle()
                    if !multiple && selected.count > 1 { selected.removeAll() }
                    Design.tick()
                } label: {
                    Image(systemName: multiple ? "checkmark.square.fill" : "checkmark.square")
                        .foregroundStyle(multiple ? Design.accent : Design.ink)
                }.accessibilityLabel(tr("Selección múltiple")).accessibilityAddTraits(multiple ? .isSelected : [])
                Menu {
                    Button(tr("Renombrar"), systemImage: "pencil") { renaming = true }
                    Button(tr("Seleccionar todo"), systemImage: "checkmark.square") {
                        multiple = true
                        selected = Set(board.objects.map(\.id))
                    }
                    Button(tr("Deseleccionar"), systemImage: "square") { selected.removeAll() }
                } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel(tr("Opciones del lienzo"))
            }
        }
        .alert(tr("Nombre del lienzo"), isPresented: $renaming) {
            TextField(tr("Título"), text: $board.title)
            Button(tr("Listo")) { model.save(context) }
        }
        .sheet(isPresented: $layers) { CanvasLayers(model: model, selected: $selected) }
        .sheet(item: $editing, onDismiss: { model.save(context) }) { item in
            NavigationStack { TextElementEditor(item: item) }
        }
        .fullScreenCover(item: $media) { item in NavigationStack { MediaViewerView(asset: item.asset) } }
        .modifier(GalleryImporter(presented: $gallery, busy: $busy, error: $model.error) { file, index in
            try await addMedia(file, at: model.camera.center, index: index)
        })
        .overlay { if busy { ProgressView(tr("Importando…")).surface() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image, .movie]) { result in
            switch result {
            case .success(let url):
                Task {
                    busy = true; defer { busy = false }
                    do {
                        let imported = try await AssetStorage.shared.ingest(url)
                        try await addMedia(imported, at: model.camera.center, index: 0)
                    } catch { model.error = error.localizedDescription }
                }
            case .failure(let error): model.error = error.localizedDescription
            }
        }
        .alert(tr("No se pudo guardar"), isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button(tr("Aceptar")) { model.error = nil }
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
            .navigationTitle(tr("Tarjeta")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Listo")) { dismiss() } } }
    }
}

private struct CanvasItemView<Move: Gesture>: View {
    let item: BoardElement
    let pose: ObjectPose
    let camera: CanvasCamera
    let size: CGSize
    let selected: Bool
    let asset: Asset?
    let drag: Move
    let onDimensions: (UUID, CGSize) -> Void
    let onSelect: () -> Void
    let onOpen: () -> Void
    var body: some View {
        Group {
            if let asset {
                AssetThumbnail(asset: asset, height: pose.size.height, canvas: true)
                    .task(id: asset.id) {
                        guard let url = try? AssetStorage.url(for: asset.relativePath),
                              let pixels = try? await ImageDecoder.shared.dimensions(url, video: UTType(asset.typeIdentifier)?.conforms(to: .movie) == true),
                              !Task.isCancelled else { return }
                        onDimensions(asset.id, pixels)
                    }
            }
            else {
                VStack(alignment: .leading, spacing: 9) {
                    Rectangle().fill(Design.accent).frame(width: 24, height: 3)
                    Text(item.text).font(.body).foregroundStyle(Design.ink)
                }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: pose.size.width, height: pose.size.height)
        .background(asset == nil ? Design.paper : Color.clear)
        .clipped()
        .overlay {
            if asset == nil {
                RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Design.accent : Design.rule, lineWidth: selected ? 2 : 1)
            }
        }
        .contentShape(Rectangle())
        .gesture(drag)
        .onTapGesture(count: 2, perform: onOpen)
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(asset?.originalName ?? item.text)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: Text(tr("Abrir"))) { onOpen() }
        .accessibilityIdentifier("canvas.item." + (asset?.originalName ?? item.text))
        .rotationEffect(.degrees(pose.degrees))
        .scaleEffect(camera.scale)
        .position(camera.screen(pose.center, viewport: size))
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
    @Environment(\.modelContext) private var context
    let board: Board
    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let items = board.objects
            let bounds = items.reduce(CGRect.null) { box, item in
                box.union(item.pose.bounds)
            }
            let safe = bounds.isNull ? CGRect(x: -100, y: -100, width: 200, height: 200) : bounds.insetBy(dx: -15, dy: -15)
            let camera = CanvasCamera(center: CGPoint(x: safe.midX, y: safe.midY),
                 scale: min(size.width / max(safe.width, 1), size.height / max(safe.height, 1), 1))
            ZStack {
                DotGrid(camera: camera)
                ConnectorOverlay(relations: board.relations, poses: Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.pose) }),
                                 camera: camera, size: size)
                ForEach(items) { item in
                    let height = max(1, item.height * camera.scale)
                    Group {
                        if items.count <= 24, let asset = AssetRepository.find(item.assetID, context: context) {
                            AssetThumbnail(asset: asset, height: height, canvas: true)
                        } else {
                            Rectangle().fill(Design.ink.opacity(0.09))
                                .overlay(alignment: .topLeading) {
                                    Rectangle().fill(Design.accent).frame(width: min(12, item.width * camera.scale), height: 2)
                                }
                        }
                    }
                        .frame(width: max(1, item.width * camera.scale), height: height)
                        .clipped()
                        .rotationEffect(.degrees(item.rotation))
                        .position(camera.screen(CGPoint(x: item.x, y: item.y), viewport: size))
                }
            }
        }.background(Design.paper).accessibilityHidden(true)
    }
}


@MainActor extension BoardElement {
    var pose: ObjectPose {
        ObjectPose(center: CGPoint(x: x, y: y), size: CGSize(width: width, height: height), degrees: rotation)
    }
    func apply(_ pose: ObjectPose) {
        x = pose.center.x
        y = pose.center.y
        width = pose.size.width
        height = pose.size.height
        rotation = pose.degrees
    }
}
