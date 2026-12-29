import SwiftUI
import SwiftData

enum ProjectItem: Hashable {
    case note(UUID), block(UUID, UUID), board(UUID)
}

@MainActor enum ProjectRemoval {
    enum Mode { case folderOnly, everything, selected(Set<ProjectItem>) }

    static func apply(_ project: Folder, mode: Mode, context: ModelContext) throws {
        let notes = try context.fetch(FetchDescriptor<Note>())
        let pages = notes.filter { $0.folderID == project.id }
        let boards = try context.fetch(FetchDescriptor<Board>()).filter { $0.folderID == project.id }
        let shared = Set(notes.filter { $0.folderID != project.id }.flatMap { $0.blocks.compactMap(\.targetBoardID) })
        let selection: Set<ProjectItem>
        let removeFolder: Bool
        switch mode {
        case .folderOnly:
            selection = []
            removeFolder = true
        case .everything:
            selection = Set(pages.map { .note($0.id) } + boards.map { .board($0.id) })
            removeFolder = true
        case .selected(let ids):
            selection = ids
            removeFolder = false
        }
        let removedBoards = Set(boards.filter { selection.contains(.board($0.id)) }.map(\.id))
        try context.save()
        do {
            for note in pages {
                if selection.contains(.note(note.id)) {
                    context.delete(note)
                    continue
                }
                if removeFolder { note.folderID = nil }
                for block in note.blocks {
                    guard selection.contains(.block(note.id, block.id)) ||
                            block.targetBoardID.map(removedBoards.contains) == true else { continue }
                    if note.selectedBlockID == block.id {
                        note.selectedBlockID = nil
                        note.selectionLocation = 0
                        note.selectionLength = 0
                    }
                    context.delete(block)
                    note.updatedAt = Date()
                }
            }
            for board in boards {
                if removedBoards.contains(board.id) && !shared.contains(board.id) { context.delete(board) }
                else if removeFolder || removedBoards.contains(board.id) { board.folderID = nil }
            }
            if removeFolder { context.delete(project) }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

struct ProjectContents: View {
    let project: Folder
    let pages: [Note]
    let boards: [Board]
    let newNote: () -> Void
    let newBoard: () -> Void
    let open: (ProjectItem) -> Void
    @Environment(\.modelContext) private var context
    @State private var selecting = false
    @State private var selected: Set<ProjectItem> = []
    @State private var confirm = false
    @State private var error: String?

    private struct Row: Identifiable {
        let id: ProjectItem
        let title: String
        let subtitle: String
        let symbol: String
        var target: ProjectItem? = nil
    }

    private struct Sections {
        var notes: [Row] = []
        var texts: [Row] = []
        var canvases: [Row] = []
        var files: [Row] = []
    }

    private var sections: Sections {
        var result = Sections()
        let owned = boards.filter { $0.folderID == project.id }
        let ids = Set(owned.map(\.id))
        for board in owned {
            result.canvases.append(Row(id: .board(board.id), title: board.title,
                                       subtitle: quantity(board.objects.count, "objeto", "objetos"), symbol: "square.dashed"))
        }
        for note in pages where note.folderID == project.id {
            let name = note.title.isEmpty ? tr("Sin título") : note.title
            result.notes.append(Row(id: .note(note.id), title: name, subtitle: quantity(note.blocks.count, "bloque", "bloques"), symbol: "doc.text"))
            for block in note.blocks.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                let id = ProjectItem.block(note.id, block.id)
                switch block.kind {
                case .text:
                    result.texts.append(Row(id: id, title: block.text.isEmpty ? tr("Bloque vacío") : String(block.text.prefix(120)),
                                            subtitle: name, symbol: "text.alignleft"))
                case .canvas:
                    if let target = block.targetBoardID, ids.contains(target) { continue }
                    let linked = boards.first { $0.id == block.targetBoardID }
                    result.canvases.append(Row(id: id, title: linked?.title ?? tr("Lienzo no disponible"),
                                               subtitle: tr("Enlace · ") + name, symbol: "link", target: linked.map { .board($0.id) }))
                case .image, .document, nil:
                    let title = AssetRepository.find(block.assetID, context: context)?.originalName ?? tr("Archivo no disponible")
                    result.files.append(Row(id: id, title: title, subtitle: name, symbol: block.kind == .image ? "photo" : "doc"))
                }
            }
        }
        return result
    }

    private func section(_ title: String, _ rows: [Row]) -> some View {
        Section {
            ForEach(rows) { row in
                Button {
                    if !selecting { open(row.target ?? row.id) }
                    else if !selected.insert(row.id).inserted { selected.remove(row.id) }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: selecting ? (selected.contains(row.id) ? "checkmark.circle.fill" : "circle") : row.symbol)
                            .foregroundStyle(Design.accent).frame(width: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.title).font(.body).lineLimit(2).foregroundStyle(Design.ink)
                            Text(row.subtitle).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                    }.contentShape(Rectangle()).frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityAddTraits(selected.contains(row.id) ? .isSelected : [])
            }
            if rows.isEmpty { Text(tr("Sin elementos")).font(.subheadline).foregroundStyle(.secondary) }
        } header: {
            ArchiveMark(number: rows.count, title: title).textCase(nil).padding(.vertical, 6)
        }
    }

    var body: some View {
        let groups = sections
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 24) {
                List {
                    section(tr("Notas"), groups.notes)
                    section(tr("Bloques de texto"), groups.texts)
                }
                List {
                    section(tr("Lienzos"), groups.canvases)
                    section(tr("Archivos y fotos"), groups.files)
                }
            }.frame(minWidth: 740, maxWidth: 1280).padding(.horizontal, 16)
            List {
            section(tr("Notas"), groups.notes)
            section(tr("Bloques de texto"), groups.texts)
            section(tr("Lienzos"), groups.canvases)
            section(tr("Archivos y fotos"), groups.files)
            }
        }.listStyle(.plain).navigationTitle(project.name)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if !selecting {
                        Menu {
                            Button(tr("Nueva nota"), systemImage: "doc.badge.plus", action: newNote)
                            Button(tr("Nuevo lienzo"), systemImage: "square.dashed", action: newBoard)
                        } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                        .accessibilityLabel(tr("Crear en proyecto")).accessibilityIdentifier("project.add")
                    }
                    Button(selecting ? tr("Cancelar") : tr("Seleccionar")) {
                        selected.removeAll()
                        selecting.toggle()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    Button(role: .destructive) { confirm = true } label: {
                        Label(tr("Eliminar") + " (\(selected.count))", systemImage: "trash")
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }.disabled(selected.isEmpty).background(Design.paper)
                }
            }
            .alert(tr("¿Eliminar la selección?"), isPresented: $confirm) {
                Button(tr("Eliminar"), role: .destructive) {
                    do {
                        try ProjectRemoval.apply(project, mode: .selected(selected), context: context)
                        selected.removeAll()
                        selecting = false
                    } catch { self.error = error.localizedDescription }
                }
                Button(tr("Cancelar"), role: .cancel) {}
            } message: {
                Text(tr("Eliminar una nota incluye sus bloques. Se quitarán los enlaces locales a los lienzos eliminados. Se conservan los originales y los lienzos usados fuera del proyecto. No se puede deshacer."))
            }
            .alert(tr("Error al eliminar"), isPresented: Binding(get: { error != nil }, set: { _ in error = nil })) {
                Button(tr("Aceptar")) {}
            } message: { Text(error ?? "") }
    }
}
