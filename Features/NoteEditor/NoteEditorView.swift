import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit

struct NoteEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Board.updatedAt, order: .reverse) private var boards: [Board]
    @Bindable var note: Note
    @State private var model: NoteEditorModel
    @State private var organizing = false
    @State private var gallery = false
    @State private var importing = false
    @State private var busy = false
    @State private var boardPicker = false
    @State private var route: BoardRoute?
    @State private var media: MediaRoute?
    @State private var position = ScrollPosition()
    @State private var offset: Double = 0
    @State private var returnOffset: Double?
    @State private var hasRestored = false
    @State private var frames: [UUID: CGRect] = [:]
    @State private var dropID: UUID?
    private var anchorKey: String { "reading." + note.id.uuidString }
    @State private var pendingDelete: Block?

    let initialBlock: UUID?
    init(note: Note, initialBlock: UUID? = nil) {
        self.initialBlock = initialBlock
        self.note = note
        _model = State(initialValue: NoteEditorModel(note: note))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ArchiveMark(number: model.blocks.count, title: tr("Bloques"))
                    .accessibilityIdentifier(scheme == .dark ? "page.Dark" : "page.Light")
                TextField(tr("Sin título"), text: Binding(get: { note.title }, set: {
                    model.rename($0, context: context)
                }), axis: .vertical)
                    .font(.largeTitle.bold())
                Divider()
                let ordered = model.blocks
                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, block in
                    row(block, index: index, count: ordered.count)
                        .id(block.id)
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named("page"))
                        } action: { rect in frames[block.id] = rect }

                }
                addMenu
            }.padding(20).frame(maxWidth: 720).frame(maxWidth: .infinity)
                .coordinateSpace(name: "page")
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Double.self) { geometry in
            Double(max(0, geometry.contentOffset.y + geometry.contentInsets.top))
        } action: { _, new in offset = new }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(organizing ? tr("Listo") : tr("Organizar")) {
                    endEditing()
                    withAnimation(Design.motion(reduced: reduceMotion)) { organizing.toggle() }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(tr("Deshacer"), systemImage: "arrow.uturn.backward") { history(redo: false) }
                    .disabled(!model.canUndo)
                Button(tr("Rehacer"), systemImage: "arrow.uturn.forward") { history(redo: true) }
                    .disabled(!model.canRedo)
            }
        }
        .background(Design.paper)
        .onChange(of: frames.count, initial: true) { _, count in
            guard !hasRestored, count >= note.blocks.count else { return }
            hasRestored = true
            if let initialBlock, let frame = frames[initialBlock] {
                position.scrollTo(y: max(0, frame.minY - 10))
            } else { restoreReading() }
        }
        .onDisappear { if route == nil && media == nil { saveReading() }; model.flush(context) }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { if route == nil && media == nil { saveReading() }; model.flush(context) }
        }
        .modifier(GalleryImporter(presented: $gallery, busy: $busy, error: $model.error) { file, _ in
            try attach(file)
        })
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image, .pdf, .movie, .data]) { result in
            switch result {
            case .success(let url): Task { await importAsset(url) }
            case .failure(let error): model.error = error.localizedDescription
            }
        }
        .sheet(isPresented: $boardPicker) {
            NavigationStack {
                List {
                    Button(tr("Crear nuevo lienzo"), systemImage: "plus") { createLinkedBoard(); boardPicker = false }
                    Section(tr("Lienzos existentes")) {
                        ForEach(boards) { board in
                            Button(board.title) { model.append(.canvas, context: context, board: board); boardPicker = false }
                        }
                    }
                }.navigationTitle(tr("Vincular lienzo"))
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancelar")) { boardPicker = false } } }
            }
        }
        .fullScreenCover(item: $route, onDismiss: restoreReading) { route in
            NavigationStack {
                if let board = boards.first(where: { $0.id == route.id }) {
                    CanvasView(board: board, presented: true)
                } else {
                    ContentUnavailableView("Lienzo no disponible", systemImage: "square.dashed")
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cerrar")) { self.route = nil } } }
                }
            }
        }
        .fullScreenCover(item: $media, onDismiss: restoreReading) { item in
            NavigationStack { MediaViewerView(asset: item.asset) }
        }
        .alert(tr("No se pudo completar la operación"), isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button(tr("Aceptar")) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .confirmationDialog(tr("¿Eliminar este bloque?"), isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
            Button(tr("Eliminar"), role: .destructive) {
                if let block = pendingDelete { withAnimation(Design.motion(reduced: reduceMotion)) { model.remove(block, context: context) } }
                pendingDelete = nil
            }
            Button(tr("Cancelar"), role: .cancel) { pendingDelete = nil }
        } message: { Text(tr("Los archivos y lienzos vinculados se conservan.")) }
        .overlay(alignment: .bottom) { if busy { ProgressView(tr("Importando…")).surface() } }
    }
    private var addMenu: some View {
        Menu {
            Button(tr("Texto"), systemImage: "text.alignleft") { model.append(.text, context: context) }
            Button(tr("Fotos, GIF y videos"), systemImage: "photo.on.rectangle") { gallery = true }
            Button(tr("Imagen o documento"), systemImage: "paperclip") { importing = true }
            Button(tr("Lienzo"), systemImage: "square.dashed") { boardPicker = true }
        } label: {
            Label(tr("Añadir bloque"), systemImage: "plus.circle").frame(maxWidth: .infinity).padding(12)
                .overlay { RoundedRectangle(cornerRadius: Design.radius).strokeBorder(Design.accent, lineWidth: 1) }
        }.disabled(busy)
    }
    @ViewBuilder private func blockView(_ block: Block) -> some View {
        switch block.kind {
        case .text:
            DynamicTextView(text: block.text, richText: block.richText,
                selection: note.selectedBlockID == block.id ? NSRange(location: note.selectionLocation, length: note.selectionLength) : nil,
                onChange: { text, rich, formatting in
                    model.edit(block, text: text, rich: rich, formatting: formatting, context: context)
                }, onSelection: { range in
                    note.selectedBlockID = block.id
                    note.selectionLocation = range.location; note.selectionLength = range.length
                }).padding(12)
        case .image, .document:
            if let asset = AssetRepository.find(block.assetID, context: context) {
                Button {
                    captureReading(); media = MediaRoute(asset: asset)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        if block.kind == .image { AssetThumbnail(asset: asset, height: 200) }
                        Label(asset.originalName, systemImage: block.kind == .image ? "photo" : "doc")
                            .font(.subheadline).foregroundStyle(.primary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }.buttonStyle(.plain).accessibilityIdentifier("linkedAsset")
            } else { Label(tr("Archivo no disponible"), systemImage: "exclamationmark.triangle").surface() }
        case .canvas:
            if let board = boards.first(where: { $0.id == block.targetBoardID }) {
                Button { captureReading(); route = BoardRoute(id: board.id) } label: {
                    VStack(spacing: 0) {
                        CanvasPreview(board: board).frame(height: 112).clipped()
                        HStack(spacing: 10) {
                            Image(systemName: "square.dashed").foregroundStyle(Design.accent)
                            Text(board.title).font(.headline).lineLimit(2)
                            Spacer(minLength: 0)
                            Text(tr("LIENZO")).font(.system(.caption2, design: .monospaced)).tracking(1)
                            Image(systemName: "arrow.up.right").foregroundStyle(Design.accent)
                        }.padding(12)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("linkedBoard")
            } else { Label(tr("Lienzo no disponible"), systemImage: "exclamationmark.triangle").surface() }
        case nil: Label(tr("Bloque de una versión no compatible"), systemImage: "questionmark.square").surface()
        }
    }
    private func row(_ block: Block, index: Int, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if organizing {
                HStack(spacing: 0) {
                    ToolGlyph(symbol: "line.3.horizontal").foregroundStyle(Design.accent)
                        .accessibilityLabel(tr("Arrastrar bloque"))
                        .draggable(note.id.uuidString + "/" + block.id.uuidString) {
                            ArchiveMark(number: index + 1, title: tr("Mover")).frame(width: 150).surface()
                        }
                    Text(String(format: "%02d", index+1)).font(.system(.caption, design: .monospaced))
                    Spacer()
                    Button { move(block, -1) } label: { ToolGlyph(symbol: "chevron.up") }
                        .disabled(index == 0).accessibilityLabel(tr("Subir bloque"))
                    Button { move(block, 1) } label: { ToolGlyph(symbol: "chevron.down") }
                        .disabled(index == count - 1).accessibilityLabel(tr("Bajar bloque"))
                    Button(role: .destructive) { pendingDelete = block } label: { ToolGlyph(symbol: "trash") }
                        .accessibilityLabel(tr("Eliminar bloque"))
                }.buttonStyle(.borderless)
                    .transition(reduceMotion ? .identity : .opacity)
            }
            blockView(block).allowsHitTesting(!organizing).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, organizing && block.kind != .canvas ? 6 : 0)
        .overlay {
            if organizing || block.kind != nil {
                RoundedRectangle(cornerRadius: Design.radius)
                    .strokeBorder(dropID == block.id ? Design.accent : Design.rule,
                                  lineWidth: dropID == block.id ? 2 : 1)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: String.self) { values, _ in
            guard organizing, values.count == 1, let token = values.first else { return false }
            let parts = token.split(separator: "/")
            guard parts.count == 2, String(parts[0]) == note.id.uuidString,
                  let id = UUID(uuidString: String(parts[1])), id != block.id,
                  model.blocks.contains(where: { $0.id == id }) else { return false }
            withAnimation(Design.motion(reduced: reduceMotion)) {
                model.move(id, to: index, context: context)
            }
            Design.tick()
            return true
        } isTargeted: { active in
            if active { dropID = block.id } else if dropID == block.id { dropID = nil }
        }
    }
    private func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    private func history(redo: Bool) {
        endEditing()
        withAnimation(Design.motion(reduced: reduceMotion)) {
            if redo { model.redo(context) } else { model.undo(context) }
        }
        Design.tick()
    }
    private func captureReading() {
        returnOffset = offset
        saveReading()
        endEditing()
        model.flush(context)
    }
    private func saveReading() {
        note.readingOffset = offset
        let ids = Set(note.blocks.map(\.id))
        let anchor = ReadingAnchor.capture(CGFloat(offset), frames: frames.filter { ids.contains($0.key) })
        UserDefaults.standard.set(anchor.flatMap { try? JSONEncoder().encode($0) }, forKey: anchorKey)
    }
    private func restoreReading() {
        let fallback = CGFloat(returnOffset ?? note.readingOffset)
        let anchor = UserDefaults.standard.data(forKey: anchorKey).flatMap {
            try? JSONDecoder().decode(ReadingAnchor.self, from: $0)
        }
        let target = anchor?.resolve(frames, fallback: fallback) ?? fallback
        position.scrollTo(y: target)
        offset = Double(target)
        returnOffset = nil
    }
    private func move(_ block: Block, _ delta: Int) {
        endEditing()
        withAnimation(Design.motion(reduced: reduceMotion)) { model.move(block.id, delta: delta, context: context) }
        Design.tick()
    }
    private func createLinkedBoard() {
        let board = Board(folderID: note.folderID); context.insert(board)
        model.append(.canvas, context: context, board: board)
    }
    private func importAsset(_ url: URL) async {
        busy = true; defer { busy = false }
        do {
            let imported = try await AssetStorage.shared.ingest(url)
            try attach(imported)
        } catch { model.error = error.localizedDescription }
    }
    private func attach(_ imported: ImportedFile) throws {
            let asset = try AssetRepository.register(imported, context: context)
            let kind: BlockKind = UTType(asset.typeIdentifier)?.conforms(to: .image) == true ? .image : .document
            model.append(kind, context: context, asset: asset)
    }
}
