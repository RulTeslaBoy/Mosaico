import Foundation
import SwiftData
import CryptoKit

enum SyncFailure: LocalizedError {
    case invalid, conflict, pending
    var errorDescription: String? {
        switch self {
        case .invalid: tr("Archivo de sincronización incompleto o incompatible.")
        case .conflict: tr("Hay cambios en ambos dispositivos. Se detuvo la sincronización para conservar ambas versiones.")
        case .pending: tr("Descarga la carpeta en Archivos y vuelve a intentarlo.")
        }
    }
}

// Document identity and the shared media digest are independent of device-local asset IDs.
struct SyncDocument: Codable, Equatable, Sendable {
    enum Kind: String, Codable { case project, note, board }
    struct Entry: Codable, Equatable, Sendable {
        let id: UUID
        let kind: String
        let text: String
        let order: Int64
        let media: String?
        var rich: Data?
        var version: Int?
        var target: UUID?
        var geometry: [Double]?
    }
    let id: UUID
    let kind: Kind
    let parent: UUID?
    let title: String
    let entries: [Entry]

    func digest() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return SHA256.hash(data: try encoder.encode(self)).map { String(format: "%02x", $0) }.joined()
    }
}

struct SyncCatalog: Codable, Sendable {
    struct Media: Codable, Sendable {
        let name: String
        let type: String
        let path: String
    }
    var version = 1
    var id = UUID()
    var documents: [String: SyncDocument] = [:]
    var media: [String: Media] = [:]

    func validate() throws {
        guard version == 1 else { throw SyncFailure.invalid }
        var entries = Set<UUID>()
        for (key, doc) in documents {
            guard key == doc.id.uuidString else { throw SyncFailure.invalid }
            if doc.kind != .project {
                guard let parent = doc.parent, documents[parent.uuidString]?.kind == .project else { throw SyncFailure.invalid }
            }
            for entry in doc.entries {
                guard entries.insert(entry.id).inserted else { throw SyncFailure.invalid }
                if let key = entry.media {
                    guard let file = media[key], key.count == 64, key.allSatisfy(\.isHexDigit),
                          file.path == (file.path as NSString).lastPathComponent,
                          file.path.hasPrefix(key), !file.path.contains("/") else { throw SyncFailure.invalid }
                }
                if doc.kind == .board {
                    guard let g = entry.geometry, g.count == 5, g.allSatisfy({ $0.isFinite && abs($0) < 1e12 }),
                          g[2] > 0, g[3] > 0, entry.order < Int64.max - 100000 else { throw SyncFailure.invalid }
                } else if doc.kind != .note || entry.version != 1 { throw SyncFailure.invalid }
            }
        }
    }
}

struct SyncDelta: Sendable {
    var incoming: [SyncDocument] = []
    var baseline: [String: String] = [:]
    var uploads = Set<String>()
    var downloads = Set<String>()

    static func merge(local: SyncCatalog, remote: inout SyncCatalog, previous: [String: String]) throws -> Self {
        try local.validate()
        try remote.validate()
        var delta = Self()
        delta.baseline = previous
        for key in Set(remote.documents.keys).union(local.documents.keys) {
            let here = local.documents[key], there = remote.documents[key]
            let a = try here?.digest(), b = try there?.digest()
            let old = previous[key]
            if a == b { delta.baseline[key] = a; continue }
            // Document removal stays local. Never resurrect or propagate a deletion silently.
            if here == nil && old != nil { continue }
            if let here, there == nil || b == old {
                remote.documents[key] = here
                delta.baseline[key] = a
                for media in here.entries.compactMap(\.media) {
                    if remote.media[media] == nil { remote.media[media] = local.media[media] }
                    delta.uploads.insert(media)
                }
            } else if let there, a == old {
                delta.incoming.append(there)
                delta.baseline[key] = b
                delta.downloads.formUnion(there.entries.compactMap(\.media))
            } else { throw SyncFailure.conflict }
        }
        try remote.validate()
        return delta
    }
}

private actor DriveFolder {
    private func coordinate<T>(_ url: URL, operation: (URL) throws -> T) throws -> T {
        var failure: NSError?
        var output: Result<T, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &failure) { location in
            output = Result { try operation(location) }
        }
        if let failure { throw failure }
        guard let output else { throw SyncFailure.pending }
        return try output.get()
    }

    func exchange(_ local: SyncCatalog, at directory: URL, defaultsKey: String) async throws -> (SyncDelta, [String: ImportedFile], String) {
        let access = directory.startAccessingSecurityScopedResource()
        defer { if access { directory.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let root = directory.appendingPathComponent("MosaicoSync-v1", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        guard try root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw SyncFailure.invalid }
        let manifest = root.appendingPathComponent("projects.json")
        let (delta, catalog, key) = try coordinate(manifest) { url in
            var remote = SyncCatalog()
            if fm.fileExists(atPath: url.path) {
                let attrs = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .ubiquitousItemHasUnresolvedConflictsKey])
                guard attrs.isSymbolicLink != true, attrs.ubiquitousItemHasUnresolvedConflicts != true else { throw SyncFailure.conflict }
                remote = try JSONDecoder().decode(SyncCatalog.self, from: Data(contentsOf: url))
            } else if fm.fileExists(atPath: root.appendingPathComponent(".projects.json.icloud").path) {
                throw SyncFailure.pending
            }
            let key = defaultsKey + remote.id.uuidString
            let old = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
            let before = remote.documents
            let plan = try SyncDelta.merge(local: local, remote: &remote, previous: old)
            for hash in plan.uploads {
                guard let localFile = local.media[hash], let file = remote.media[hash] else { throw SyncFailure.invalid }
                let target = root.appendingPathComponent(file.path)
                if !fm.fileExists(atPath: target.path) {
                    try fm.copyItem(at: AssetStorage.url(for: localFile.path), to: target)
                }
            }
            if remote.documents != before {
                try JSONEncoder().encode(remote).write(to: url, options: .atomic)
            }
            return (plan, remote, key)
        }
        var received: [String: ImportedFile] = [:]
        for hash in delta.downloads {
            guard let file = catalog.media[hash] else { throw SyncFailure.invalid }
            let url = root.appendingPathComponent(file.path)
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])).map({
                $0.isRegularFile == true && $0.isSymbolicLink != true
            }) == true else { throw SyncFailure.pending }
            let copy = try await AssetStorage.shared.ingest(url)
            guard copy.hash == hash else { throw SyncFailure.invalid }
            received[hash] = ImportedFile(hash: hash, name: file.name, path: copy.path, type: copy.type, size: copy.size)
        }
        return (delta, received, key)
    }
}

@MainActor enum ProjectSync {
    static func snapshot(_ context: ModelContext) throws -> SyncCatalog {
        var catalog = SyncCatalog()
        var hashes: [UUID: String] = [:]
        for asset in try context.fetch(FetchDescriptor<Asset>()) {
            hashes[asset.id] = asset.sha256
            catalog.media[asset.sha256] = .init(name: asset.originalName, type: asset.typeIdentifier, path: asset.relativePath)
        }
        for folder in try context.fetch(FetchDescriptor<Folder>()) {
            catalog.documents[folder.id.uuidString] = .init(id: folder.id, kind: .project, parent: nil, title: folder.name, entries: [])
        }
        func media(_ id: UUID?) throws -> String? {
            guard let id else { return nil }
            guard let hash = hashes[id] else { throw SyncFailure.invalid }
            return hash
        }
        for note in try context.fetch(FetchDescriptor<Note>()) where note.folderID != nil {
            let items = try note.blocks.sorted { $0.id.uuidString < $1.id.uuidString }.map {
                SyncDocument.Entry(id: $0.id, kind: $0.kindRaw, text: $0.text, order: $0.sortOrder,
                    media: try media($0.assetID), rich: $0.richText, version: $0.payloadVersion, target: $0.targetBoardID)
            }
            catalog.documents[note.id.uuidString] = .init(id: note.id, kind: .note, parent: note.folderID, title: note.title, entries: items)
        }
        for board in try context.fetch(FetchDescriptor<Board>()) where board.folderID != nil {
            let items = try board.elements.sorted { $0.id.uuidString < $1.id.uuidString }.map {
                SyncDocument.Entry(id: $0.id, kind: $0.kindRaw, text: $0.text, order: $0.zIndex,
                    media: try media($0.assetID), geometry: [$0.x, $0.y, $0.width, $0.height, $0.rotation])
            }
            catalog.documents[board.id.uuidString] = .init(id: board.id, kind: .board, parent: board.folderID, title: board.title, entries: items)
        }
        return catalog
    }

    static func run(_ context: ModelContext, directory: URL, defaultsKey: String = "mosaico.sync.") async throws {
        try context.save()
        let local = try snapshot(context)
        let (delta, copies, key) = try await DriveFolder().exchange(local, at: directory, defaultsKey: defaultsKey)
        guard try snapshot(context).documents == local.documents else { throw SyncFailure.conflict }
        try context.save()
        do {
            var assets: [String: UUID] = [:]
            for (hash, file) in copies { assets[hash] = try AssetRepository.register(file, context: context).id }
            try apply(delta.incoming, assets: assets, context: context)
            try context.save()
            UserDefaults.standard.set(delta.baseline, forKey: key)
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func apply(_ documents: [SyncDocument], assets: [String: UUID], context: ModelContext) throws {
        let folders = try context.fetch(FetchDescriptor<Folder>())
        let notes = try context.fetch(FetchDescriptor<Note>())
        let boards = try context.fetch(FetchDescriptor<Board>())
        let blocks = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Block>()).map { ($0.id, $0) })
        let elements = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<BoardElement>()).map { ($0.id, $0) })
        let available = Set(folders.map(\.id) + documents.filter { $0.kind == .project }.map(\.id))
        for doc in documents {
            if let parent = doc.parent, !available.contains(parent) { throw SyncFailure.conflict }
            let keep = Set(doc.entries.map(\.id))
            switch doc.kind {
            case .project:
                let folder = folders.first { $0.id == doc.id } ?? Folder(name: doc.title)
                if folder.modelContext == nil { folder.id = doc.id; context.insert(folder) }
                folder.name = doc.title
            case .note:
                let note = notes.first { $0.id == doc.id } ?? Note(folderID: doc.parent)
                guard note.folderID != nil else { throw SyncFailure.conflict }
                if note.modelContext == nil { note.id = doc.id; context.insert(note) }
                note.title = doc.title; note.folderID = doc.parent; note.updatedAt = Date()
                for block in note.blocks where !keep.contains(block.id) { context.delete(block) }
                if let id = note.selectedBlockID, !keep.contains(id) { note.selectedBlockID = nil }
                for item in doc.entries {
                    let block = blocks[item.id] ?? Block(kind: .text, sortOrder: item.order)
                    if block.modelContext == nil { block.id = item.id; context.insert(block) }
                    else if block.note?.id != doc.id { throw SyncFailure.conflict }
                    block.note = note; block.sortOrder = item.order; block.kindRaw = item.kind
                    block.text = item.text; block.richText = item.rich; block.targetBoardID = item.target
                    block.assetID = item.media.flatMap { assets[$0] }
                }
            case .board:
                let board = boards.first { $0.id == doc.id } ?? Board(folderID: doc.parent)
                guard board.folderID != nil else { throw SyncFailure.conflict }
                if board.modelContext == nil { board.id = doc.id; context.insert(board) }
                board.title = doc.title; board.folderID = doc.parent; board.updatedAt = Date()
                for element in board.elements where !keep.contains(element.id) { context.delete(element) }
                for item in doc.entries {
                    guard let g = item.geometry else { throw SyncFailure.invalid }
                    let element = elements[item.id] ?? BoardElement(kind: .text, x: 0, y: 0, zIndex: item.order)
                    if element.modelContext == nil { element.id = item.id; context.insert(element) }
                    else if element.board?.id != doc.id { throw SyncFailure.conflict }
                    element.board = board; element.kindRaw = item.kind; element.text = item.text
                    element.zIndex = item.order; element.assetID = item.media.flatMap { assets[$0] }
                    element.x = g[0]; element.y = g[1]; element.width = g[2]; element.height = g[3]; element.rotation = g[4]
                }
            }
        }
    }
}
