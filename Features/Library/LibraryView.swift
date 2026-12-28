import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @Query(sort: \Board.updatedAt, order: .reverse) private var boards: [Board]
    @Query(sort: \Folder.name) private var folders: [Folder]
    @State private var search = ""
    @State private var folder: UUID?
    @State private var newFolder = false
    @State private var folderName = ""
    @State private var error: String?
    @State private var route = NavigationPath()

    private var filteredNotes: [Note] {
        notes.filter { note in
            (folder == nil || note.folderID == folder) &&
            (search.isEmpty || note.title.localizedStandardContains(search) ||
             note.blocks.contains { $0.text.localizedStandardContains(search) })
        }
    }
    private var filteredBoards: [Board] {
        boards.filter { (folder == nil || $0.folderID == folder) &&
            (search.isEmpty || $0.title.localizedStandardContains(search)) }
    }
    var body: some View {
        NavigationStack(path: $route) {
            List {
                if !folders.isEmpty {
                    Section("Carpetas") {
                        Picker("Ver", selection: $folder) {
                            Text("Todas").tag(UUID?.none)
                            ForEach(folders) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                }
                Section("Notas") {
                    ForEach(filteredNotes) { note in
                        Button { route.append(Destination.note(note.id)) } label: {
                            Label { VStack(alignment: .leading, spacing: 4) {
                                Text(note.title.isEmpty ? "Sin título" : note.title).font(.headline)
                                Text(note.updatedAt, style: .relative).font(.caption).foregroundStyle(.secondary)
                            } } icon: { Image(systemName: "doc.text").foregroundStyle(Design.accent) }
                        }.buttonStyle(.plain)
                    }
                    if filteredNotes.isEmpty { Text("Sin notas").foregroundStyle(.secondary) }
                }
                Section("Lienzos") {
                    ForEach(filteredBoards) { board in
                        Button { route.append(Destination.board(board.id)) } label: {
                            Label(board.title, systemImage: "square.dashed")
                        }.buttonStyle(.plain)
                    }
                    if filteredBoards.isEmpty { Text("Sin lienzos").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Mosaico")
            .searchable(text: $search, prompt: "Buscar notas y lienzos")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Nueva nota", systemImage: "doc.badge.plus") { createNote() }
                        Button("Nuevo lienzo", systemImage: "square.dashed") { createBoard() }
                        Button("Nueva carpeta", systemImage: "folder.badge.plus") { newFolder = true }
                    } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                    .accessibilityLabel("Crear")
                }
            }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .note(let id):
                    if let note = notes.first(where: { $0.id == id }) { NoteEditorView(note: note) }
                    else { ContentUnavailableView("Nota no encontrada", systemImage: "doc") }
                case .board(let id):
                    if let board = boards.first(where: { $0.id == id }) { CanvasView(board: board) }
                    else { ContentUnavailableView("Lienzo no encontrado", systemImage: "square.dashed") }
                }
            }
            .alert("Nueva carpeta", isPresented: $newFolder) {
                TextField("Nombre", text: $folderName)
                Button("Crear") {
                    let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { context.insert(Folder(name: name)); save() }
                    folderName = ""
                }
                Button("Cancelar", role: .cancel) { folderName = "" }
            }
            .alert("No se pudo guardar", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Aceptar") { error = nil }
            } message: { Text(error ?? "") }
        }
    }
    private enum Destination: Hashable { case note(UUID), board(UUID) }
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
