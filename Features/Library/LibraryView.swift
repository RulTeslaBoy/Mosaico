import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @Query(sort: \Board.updatedAt, order: .reverse) private var boards: [Board]
    @Query(sort: \Folder.name) private var folders: [Folder]
    @Environment(\.horizontalSizeClass) private var horizontal
    @State private var preferences = false
    @AppStorage("language") private var language = "es"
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
            TextField(tr("Buscar por palabras"), text: $search)
                .focused($typing).submitLabel(.search).autocorrectionDisabled()
                .accessibilityIdentifier("library.search")
            if !search.isEmpty {
                Button { search = "" } label: { ToolGlyph(symbol: "xmark") }.accessibilityLabel(tr("Borrar búsqueda"))
            }
            Button { typing = false; showOptions = true } label: {
                ToolGlyph(symbol: "slider.horizontal.3")
                    .foregroundStyle(filters.active ? Design.paper : Design.accent)
                    .background(filters.active ? Design.accent : Design.paper)
            }.accessibilityLabel(tr("Búsqueda avanzada"))
        }.padding(.leading, 12).overlay { Rectangle().strokeBorder(Design.rule).allowsHitTesting(false) }
    }

    private var projects: some View {
        let counts = Dictionary(grouping: notes.compactMap(\.folderID) + boards.compactMap(\.folderID), by: { $0 })
        return VStack(spacing: 12) {
            ArchiveMark(number: folders.count, title: tr("Proyectos"))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    Button { folder = nil } label: {
                        ProjectCard(title: tr("Todos"), number: 0, count: notes.count + boards.count, active: folder == nil)
                    }
                    ForEach(Array(folders.enumerated()), id: \.element.id) { index, project in
                        ProjectCard(title: project.name, number: index + 1, count: counts[project.id]?.count ?? 0,
                                    active: folder == project.id)
                            .onTapGesture(count: 2) { openBlocks(project) }
                            .onTapGesture { folder = project.id }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { folder = project.id }
                            .accessibilityAction(named: Text(tr("Abrir bloques"))) { openBlocks(project) }
                            .contextMenu {
                                Button(tr("Abrir bloques"), systemImage: "list.bullet") { openBlocks(project) }
                                Button(tr("Borrar proyecto"), systemImage: "trash", role: .destructive) { pendingRemoval = project }
                            }
                    }
                    Button { newFolder = true } label: {
                        Label(tr("Nuevo proyecto"), systemImage: "plus").font(.subheadline.bold())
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
                    Text(file.title.isEmpty ? tr("Sin título") : file.title).font(.headline).lineLimit(2)
                    HStack {
                        Text(file.board == nil ? tr("NOTA") : tr("LIENZO")).foregroundStyle(Design.accent)
                        Text(file.date, format: .dateTime.day().month(.abbreviated).year()).foregroundStyle(.secondary)
                    }.font(.system(.caption, design: .monospaced))
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.subheadline)
            }.padding(.vertical, 13).contentShape(Rectangle())
        }.buttonStyle(.plain).overlay(alignment: .bottom) { Divider() }
            .contextMenu {
                Menu(tr("Mover a proyecto"), systemImage: "folder") {
                    Button(tr("Sin proyecto")) { move(file, to: nil) }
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
                        Button(tr("Quitar filtros"), systemImage: "xmark") { filters = ProjectSearch() }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    projects
                    LazyVStack(spacing: 0) {
                        ArchiveMark(number: files.count, title: search.isEmpty && !filters.active ? tr("Recientes") : tr("Resultados"))
                            .padding(.bottom, 6)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: horizontal == .regular ? 340 : 240), spacing: 28)], spacing: 0) {
                            ForEach(files) { file in row(file) }
                        }
                        if files.isEmpty {
                            if filters.active || !search.isEmpty {
                                ContentUnavailableView("Sin coincidencias", systemImage: "magnifyingglass",
                                    description: Text(tr("Prueba otras palabras o cambia los filtros.")))
                                Button(tr("Limpiar búsqueda")) { search = ""; filters = ProjectSearch() }
                            } else {
                                ContentUnavailableView("Empieza un proyecto", systemImage: "square.and.pencil",
                                    description: Text(tr("Pulsa + para crear una nota o un lienzo.")))
                            }
                        }
                    }
                }.frame(maxWidth: 1180).padding(.horizontal, horizontal == .regular ? 36 : 18).padding(.vertical, 12).frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively).background(Design.paper)
            .id(language)
            .navigationTitle("Mosaico")
            .sheet(isPresented: $showOptions) { SearchOptions(filters: $filters) }
            .sheet(isPresented: $preferences) { PreferencesView() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { preferences = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel(tr("Configuración")).accessibilityIdentifier("preferences")
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button(tr("Nueva nota"), systemImage: "doc.badge.plus") { createNote(in: folder) }
                        Button(tr("Nuevo lienzo"), systemImage: "square.dashed") { createBoard(in: folder) }
                        Button(tr("Nuevo proyecto"), systemImage: "folder.badge.plus") { newFolder = true }
                    } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                    .accessibilityLabel(tr("Crear"))
                }
            }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .project(let id):
                    if let project = folders.first(where: { $0.id == id }) {
                        ProjectContents(project: project, pages: notes, boards: boards,
                                        newNote: { createNote(in: id) }, newBoard: { createBoard(in: id) }) { item in
                            switch item {
                            case .note(let id): route.append(Destination.note(id))
                            case .board(let id): route.append(Destination.board(id))
                            case .block(let note, let block): route.append(Destination.block(note, block))
                            }
                        }
                    }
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
            .alert(tr("¿Borrar proyecto?"), isPresented: Binding(get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }), presenting: pendingRemoval) { project in
                Button(tr("Borrar solo proyecto")) { remove(project, mode: .folderOnly) }
                Button(tr("Borrar proyecto y contenido"), role: .destructive) { remove(project, mode: .everything) }
                Button(tr("Cancelar"), role: .cancel) {}
            } message: { _ in
                Text(tr("Borrar solo el proyecto conserva sus documentos en Todos. Borrar el contenido elimina sus notas, bloques y lienzos sin posibilidad de deshacer. Los archivos originales y los lienzos usados fuera del proyecto se conservan."))
            }
            .alert(tr("Nuevo proyecto"), isPresented: $newFolder) {
                TextField(tr("Nombre"), text: $folderName)
                Button(tr("Crear")) {
                    let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { let project = Folder(name: name); context.insert(project); folder = project.id; save() }
                    folderName = ""
                }
                Button(tr("Cancelar"), role: .cancel) { folderName = "" }
            }
            .alert(tr("No se pudo guardar"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(tr("Aceptar")) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
    private enum Destination: Hashable { case note(UUID), board(UUID), project(UUID), block(UUID, UUID) }
    private func openBlocks(_ project: Folder) {
        folder = project.id
        route.append(Destination.project(project.id))
    }
    private func remove(_ project: Folder, mode: ProjectRemoval.Mode) {
        do {
            try ProjectRemoval.apply(project, mode: mode, context: context)
            folder = nil
        } catch { self.error = error.localizedDescription }
    }
    private func save() { do { try context.save() } catch { self.error = error.localizedDescription } }
    private func createNote(in folder: UUID?) {
        let note = Note(folderID: folder); context.insert(note)
        let block = Block(kind: .text, sortOrder: BlockOrder.stride)
        block.note = note; context.insert(block)
        save(); route.append(Destination.note(note.id))
    }
    private func createBoard(in folder: UUID?) {
        let board = Board(folderID: folder); context.insert(board)
        save(); route.append(Destination.board(board.id))
    }
}
