import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @Query(sort: \Board.updatedAt, order: .reverse) private var boards: [Board]
    @Query(sort: \Folder.name) private var folders: [Folder]
    @State private var search = ""
    @State private var folder: UUID?
    @State private var pendingRemoval: Folder?
    @State private var newFolder = false
    @State private var folderName = ""
    @State private var error: String?
    @State private var route = NavigationPath()

    @State private var filters = ProjectSearch()
    @State private var showOptions = false
    @FocusState private var typing: Bool

    private struct Entry: Identifiable {
        let id: UUID
        let title: String
        let date: Date
        let destination: Destination
        let board: Board?
    }

    private var results: [Entry] {
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        var files: [Entry] = []
        if filters.scope != .boards {
            for note in notes where (folder == nil || note.folderID == folder) && filters.includes(note.updatedAt) {
                if filters.matches(words, title: note.title, body: note.blocks.map(\.text)) {
                    files.append(Entry(id: note.id, title: note.title, date: note.updatedAt, destination: .note(note.id), board: nil))
                }
            }
        }
        if filters.scope != .notes {
            for board in boards where (folder == nil || board.folderID == folder) && filters.includes(board.updatedAt) {
                if filters.matches(words, title: board.title, body: board.elements.compactMap {
                    $0.kindRaw == ElementKind.text.rawValue ? $0.text : nil
                }) {
                    files.append(Entry(id: board.id, title: board.title, date: board.updatedAt, destination: .board(board.id), board: board))
                }
            }
        }
        return files.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
            TextField("Buscar por palabras", text: $search)
                .focused($typing).submitLabel(.search).autocorrectionDisabled()
                .accessibilityIdentifier("library.search")
            if !search.isEmpty {
                Button { search = "" } label: { ToolGlyph(symbol: "xmark") }.accessibilityLabel("Borrar búsqueda")
            }
            Button { typing = false; showOptions = true } label: {
                ToolGlyph(symbol: "slider.horizontal.3")
                    .foregroundStyle(filters.active ? Design.paper : Design.accent)
                    .background(filters.active ? Design.accent : Design.paper)
            }.accessibilityLabel("Búsqueda avanzada")
        }.padding(.leading, 12).overlay { Rectangle().strokeBorder(Design.rule).allowsHitTesting(false) }
    }

    private var projects: some View {
        let counts = Dictionary(grouping: notes.compactMap(\.folderID) + boards.compactMap(\.folderID), by: { $0 })
        return VStack(spacing: 12) {
            ArchiveMark(number: folders.count, title: "Proyectos")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    Button { folder = nil } label: {
                        ProjectCard(title: "Todos", number: 0, count: notes.count + boards.count, active: folder == nil)
                    }
                    ForEach(Array(folders.enumerated()), id: \.element.id) { index, project in
                        ProjectCard(title: project.name, number: index + 1, count: counts[project.id]?.count ?? 0,
                                    active: folder == project.id)
                            .onTapGesture(count: 2) { openBlocks(project) }
                            .onTapGesture { folder = project.id }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { folder = project.id }
                            .accessibilityAction(named: "Abrir bloques") { openBlocks(project) }
                            .contextMenu {
                                Button("Abrir bloques", systemImage: "list.bullet") { openBlocks(project) }
                                Button("Borrar proyecto", systemImage: "trash", role: .destructive) { pendingRemoval = project }
                            }
                    }
                    Button { newFolder = true } label: {
                        Label("Nuevo proyecto", systemImage: "plus").font(.subheadline.bold())
                            .foregroundStyle(Design.accent).frame(minHeight: 100).padding(.horizontal, 12)
                    }
                }.padding(1).buttonStyle(.plain)
            }.scrollIndicators(.hidden)
        }
    }

    private func move(_ file: Entry, to target: UUID?) {
        if let board = file.board { board.folderID = target }
        else { notes.first { $0.id == file.id }?.folderID = target }
        save()
    }

    private func row(_ file: Entry) -> some View {
        Button { route.append(file.destination) } label: {
            HStack(spacing: 14) {
                Group {
                    if let board = file.board { CanvasPreview(board: board) }
                    else { Image(systemName: "text.alignleft").font(.title2).foregroundStyle(Design.accent) }
                }.frame(width: 64, height: 56).clipped().overlay { Rectangle().strokeBorder(Design.rule) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(file.title.isEmpty ? "Sin título" : file.title).font(.headline).lineLimit(2)
                    HStack {
                        Text(file.board == nil ? "NOTA" : "LIENZO").foregroundStyle(Design.accent)
                        Text(file.date, format: .dateTime.day().month(.abbreviated).year()).foregroundStyle(.secondary)
                    }.font(.system(.caption, design: .monospaced))
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.subheadline)
            }.padding(.vertical, 13).contentShape(Rectangle())
        }.buttonStyle(.plain).overlay(alignment: .bottom) { Divider() }
            .contextMenu {
                Menu("Mover a proyecto", systemImage: "folder") {
                    Button("Sin proyecto") { move(file, to: nil) }
                    ForEach(folders) { project in Button(project.name) { move(file, to: project.id) } }
                }
            }
    }

    var body: some View {
        NavigationStack(path: $route) {
            let files = results
            ScrollView {
                VStack(spacing: 24) {
                    searchBar
                    if filters.active {
                        Button("Quitar filtros", systemImage: "xmark") { filters = ProjectSearch() }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    projects
                    LazyVStack(spacing: 0) {
                        ArchiveMark(number: files.count, title: search.isEmpty && !filters.active ? "Recientes" : "Resultados")
                            .padding(.bottom, 6)
                        ForEach(files) { file in row(file) }
                        if files.isEmpty {
                            if filters.active || !search.isEmpty {
                                ContentUnavailableView("Sin coincidencias", systemImage: "magnifyingglass",
                                    description: Text("Prueba otras palabras o cambia los filtros."))
                                Button("Limpiar búsqueda") { search = ""; filters = ProjectSearch() }
                            } else {
                                ContentUnavailableView("Empieza un proyecto", systemImage: "square.and.pencil",
                                    description: Text("Pulsa + para crear una nota o un lienzo."))
                            }
                        }
                    }
                }.padding(.horizontal, 18).padding(.vertical, 12)
            }.scrollDismissesKeyboard(.interactively).background(Design.paper)
            .navigationTitle("Mosaico")
            .sheet(isPresented: $showOptions) { SearchOptions(filters: $filters) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Nueva nota", systemImage: "doc.badge.plus") { createNote() }
                        Button("Nuevo lienzo", systemImage: "square.dashed") { createBoard() }
                        Button("Nuevo proyecto", systemImage: "folder.badge.plus") { newFolder = true }
                    } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                    .accessibilityLabel("Crear")
                }
            }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .project(let id):
                    projectIndex(id)
                case .block(let noteID, let blockID):
                    if let note = notes.first(where: { $0.id == noteID }) {
                        NoteEditorView(note: note, initialBlock: blockID)
                    }
                case .note(let id):
                    if let note = notes.first(where: { $0.id == id }) { NoteEditorView(note: note) }
                    else { ContentUnavailableView("Nota no encontrada", systemImage: "doc") }
                case .board(let id):
                    if let board = boards.first(where: { $0.id == id }) { CanvasView(board: board) }
                    else { ContentUnavailableView("Lienzo no encontrado", systemImage: "square.dashed") }
                }
            }
            .alert("¿Borrar proyecto?", isPresented: Binding(get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }), presenting: pendingRemoval) { project in
                Button("Borrar proyecto", role: .destructive) {
                    for note in notes where note.folderID == project.id { note.folderID = nil }
                    for board in boards where board.folderID == project.id { board.folderID = nil }
                    folder = nil
                    context.delete(project)
                    save()
                }
                Button("Cancelar", role: .cancel) {}
            } message: { _ in Text("Las notas y los lienzos se conservarán en Todos.") }
            .alert("Nuevo proyecto", isPresented: $newFolder) {
                TextField("Nombre", text: $folderName)
                Button("Crear") {
                    let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { let project = Folder(name: name); context.insert(project); folder = project.id; save() }
                    folderName = ""
                }
                Button("Cancelar", role: .cancel) { folderName = "" }
            }
            .alert("No se pudo guardar", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Aceptar") { error = nil }
            } message: { Text(error ?? "") }
        }
    }
    private enum Destination: Hashable { case note(UUID), board(UUID), project(UUID), block(UUID, UUID) }
    private func openBlocks(_ project: Folder) {
        folder = project.id
        route.append(Destination.project(project.id))
    }
    private func projectIndex(_ id: UUID) -> some View {
        let pages = notes.filter { $0.folderID == id }
        let canvases = boards.filter { $0.folderID == id }
        return List {
            ForEach(pages) { note in
                Section {
                    Button { route.append(Destination.note(note.id)) } label: {
                        Label(note.title, systemImage: "doc.text").font(.headline)
                    }
                    ForEach(note.blocks.sorted { $0.sortOrder < $1.sortOrder }) { block in
                        Button {
                            if let target = block.targetBoardID, boards.contains(where: { $0.id == target }) {
                                route.append(Destination.board(target))
                            } else { route.append(Destination.block(note.id, block.id)) }
                        } label: {
                            Text(blockName(block)).lineLimit(2).foregroundStyle(Design.ink)
                        }
                    }
                }
            }
            if !canvases.isEmpty {
                Section("Lienzos") {
                    ForEach(canvases) { board in
                        Button(board.title, systemImage: "square.dashed") { route.append(Destination.board(board.id)) }
                    }
                }
            }
        }.listStyle(.plain).navigationTitle(folders.first { $0.id == id }?.name ?? "Bloques")
            .overlay {
                if pages.isEmpty && canvases.isEmpty { ContentUnavailableView("Proyecto vacío", systemImage: "folder") }
            }
    }
    private func blockName(_ block: Block) -> String {
        if let board = boards.first(where: { $0.id == block.targetBoardID }) { return board.title }
        if let asset = AssetRepository.find(block.assetID, context: context) { return asset.originalName }
        return block.text.isEmpty ? "Bloque vacío" : String(block.text.prefix(120))
    }
    private func save() { do { try context.save() } catch { self.error = error.localizedDescription } }
    private func createNote() {
        let note = Note(folderID: folder); context.insert(note)
        let block = Block(kind: .text, sortOrder: BlockOrder.stride)
        block.note = note; context.insert(block)
        save(); route.append(Destination.note(note.id))
    }
    private func createBoard() {
        let board = Board(folderID: folder); context.insert(board)
        save(); route.append(Destination.board(board.id))
    }
}
