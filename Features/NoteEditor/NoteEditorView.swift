import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit

struct NoteEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Board.updatedAt, order: .reverse) private var boards: [Board]
    @Bindable var note: Note
    @State private var model: NoteEditorModel
    @State private var organizing = false
    @State private var importing = false
    @State private var busy = false
    @State private var boardPicker = false
    @State private var route: BoardRoute?
    @State private var media: MediaRoute?
    @State private var position = ScrollPosition()
    @State private var offset: Double = 0
    @State private var returnOffset: Double?
    @State private var hasRestored = false
    @State private var previousOrder: [UUID]?
    @State private var pendingDelete: Block?

    init(note: Note) {
        self.note = note
        _model = State(initialValue: NoteEditorModel(note: note))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Sin título", text: $note.title, axis: .vertical)
                    .font(.largeTitle.bold())
                    .onChange(of: note.title) { _, _ in model.changed(context) }
                let ordered = model.blocks
                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, block in
                    HStack(alignment: .top, spacing: 8) {
                        blockView(block).frame(maxWidth: .infinity, alignment: .leading)
                        if organizing {
                            VStack(spacing: 0) {
                                Button { move(block, -1) } label: { Image(systemName: "chevron.up").frame(width: 44, height: 44) }
                                    .disabled(index == 0).accessibilityLabel("Subir bloque")
                                Button { move(block, 1) } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }
                                    .disabled(index == ordered.count - 1).accessibilityLabel("Bajar bloque")
                                Button(role: .destructive) { pendingDelete = block } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                                    .accessibilityLabel("Eliminar bloque")
                            }.buttonStyle(.borderless)
                        }
                    }.id(block.id)
                }
                addMenu
            }.padding(20).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Double.self) { geometry in
            Double(max(0, geometry.contentOffset.y + geometry.contentInsets.top))
        } action: { _, new in offset = new }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(organizing ? "Listo" : "Organizar") {
                    withAnimation(Design.motion(reduced: reduceMotion)) { organizing.toggle() }
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Deshacer orden", systemImage: "arrow.uturn.backward") { restoreOrder() }.disabled(previousOrder == nil)
            }
        }
        .task {
            guard !hasRestored else { return }
            hasRestored = true
            await Task.yield()
            position.scrollTo(y: note.readingOffset)
        }
        .onDisappear { if route == nil && media == nil { saveReading() }; model.flush(context) }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { if route == nil && media == nil { saveReading() }; model.flush(context) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image, .pdf, .movie, .data]) { result in
            switch result {
            case .success(let url): Task { await importAsset(url) }
            case .failure(let error): model.error = error.localizedDescription
            }
        }
        .sheet(isPresented: $boardPicker) {
            NavigationStack {
                List {
                    Button("Crear nuevo lienzo", systemImage: "plus") { createLinkedBoard(); boardPicker = false }
                    Section("Lienzos existentes") {
                        ForEach(boards) { board in
                            Button(board.title) { model.append(.canvas, context: context, board: board); boardPicker = false }
                        }
                    }
                }.navigationTitle("Vincular lienzo")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { boardPicker = false } } }
            }
        }
        .fullScreenCover(item: $route, onDismiss: restoreReading) { route in
            NavigationStack {
                if let board = boards.first(where: { $0.id == route.id }) {
                    CanvasView(board: board, presented: true)
                } else {
                    ContentUnavailableView("Lienzo no disponible", systemImage: "square.dashed")
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { self.route = nil } } }
                }
            }
        }
        .fullScreenCover(item: $media, onDismiss: restoreReading) { item in
            NavigationStack { MediaViewerView(asset: item.asset) }
        }
        .alert("No se pudo completar la operación", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("Aceptar") { model.error = nil }
        } message: { Text(model.error ?? "") }
        .confirmationDialog("¿Eliminar este bloque?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                if let block = pendingDelete { model.remove(block, context: context); previousOrder = nil }
                pendingDelete = nil
            }
            Button("Cancelar", role: .cancel) { pendingDelete = nil }
        } message: { Text("Los archivos y lienzos vinculados se conservan.") }
        .overlay(alignment: .bottom) { if busy { ProgressView("Importando…").surface() } }
    }
    private var addMenu: some View {
        Menu {
            Button("Texto", systemImage: "text.alignleft") { model.append(.text, context: context); previousOrder = nil }
            Button("Imagen o documento", systemImage: "paperclip") { importing = true }
            Button("Lienzo", systemImage: "square.dashed") { boardPicker = true }
        } label: {
            Label("Añadir bloque", systemImage: "plus.circle").frame(maxWidth: .infinity).padding(12)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }.disabled(busy)
    }
    @ViewBuilder private func blockView(_ block: Block) -> some View {
        switch block.kind {
        case .text:
            DynamicTextView(text: block.text, richText: block.richText,
                selection: note.selectedBlockID == block.id ? NSRange(location: note.selectionLocation, length: note.selectionLength) : nil,
                onChange: { text, rich in
                    if block.text != text || block.richText != rich {
                        block.text = text; block.richText = rich; model.changed(context)
                    }
                }, onSelection: { range in
                    note.selectedBlockID = block.id
                    note.selectionLocation = range.location; note.selectionLength = range.length
                }).padding(.vertical, 7)
        case .image, .document:
            if let asset = AssetRepository.find(block.assetID, context: context) {
                Button {
                    captureReading(); media = MediaRoute(asset: asset)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        if block.kind == .image { AssetThumbnail(asset: asset, height: 200) }
                        Label(asset.originalName, systemImage: block.kind == .image ? "photo" : "doc")
                            .font(.subheadline).foregroundStyle(.primary)
                    }.frame(maxWidth: .infinity, alignment: .leading).surface()
                }.buttonStyle(.plain)
            } else { Label("Archivo no disponible", systemImage: "exclamationmark.triangle").surface() }
        case .canvas:
            if let board = boards.first(where: { $0.id == block.targetBoardID }) {
                Button { captureReading(); route = BoardRoute(id: board.id) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        CanvasPreview(board: board).frame(height: 105).clipShape(RoundedRectangle(cornerRadius: 8))
                        HStack {
                            Label(board.title, systemImage: "square.dashed").font(.headline)
                            Spacer(); Image(systemName: "arrow.up.right")
                        }
                        Text("Lienzo vinculado").font(.caption).foregroundStyle(.secondary)
                    }.surface()
                }.buttonStyle(.plain)
            } else { Label("Lienzo no disponible", systemImage: "exclamationmark.triangle").surface() }
        case nil: Label("Bloque de una versión no compatible", systemImage: "questionmark.square").surface()
        }
    }
    private func captureReading() {
        returnOffset = offset
        saveReading()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        model.flush(context)
    }
    private func saveReading() { note.readingOffset = offset }
    private func restoreReading() {
        if let stored = returnOffset { position.scrollTo(y: stored); note.readingOffset = stored }
        returnOffset = nil
    }
    private func move(_ block: Block, _ delta: Int) {
        previousOrder = model.blocks.map(\.id)
        withAnimation(Design.motion(reduced: reduceMotion)) { model.move(block.id, delta: delta, context: context) }
        Design.tick()
    }
    private func restoreOrder() {
        guard let ids = previousOrder, Set(ids) == Set(model.blocks.map(\.id)) else { previousOrder = nil; return }
        withAnimation(Design.motion(reduced: reduceMotion)) {
            let current = model.blocks
            for (id, order) in zip(ids, BlockOrder.normalized(ids.count)) {
                current.first(where: { $0.id == id })?.sortOrder = order
            }
        }
        previousOrder = nil; model.persist(context)
    }
    private func createLinkedBoard() {
        let board = Board(folderID: note.folderID); context.insert(board)
        model.append(.canvas, context: context, board: board); previousOrder = nil
    }
    private func importAsset(_ url: URL) async {
        busy = true; defer { busy = false }
        do {
            let imported = try await AssetStorage.shared.ingest(url)
            let asset = try AssetRepository.register(imported, context: context)
            let kind: BlockKind = UTType(asset.typeIdentifier)?.conforms(to: .image) == true ? .image : .document
            model.append(kind, context: context, asset: asset); previousOrder = nil
        } catch { model.error = error.localizedDescription }
    }
}
