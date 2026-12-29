import Foundation
import CryptoKit
import UniformTypeIdentifiers
import SwiftData

struct ImportedFile: Sendable {
    let hash: String
    let name: String
    let path: String
    let type: String
    let size: Int64
}
enum AssetStorageError: LocalizedError {
    case invalidPath
    var errorDescription: String? { tr("Ruta de recurso no válida.") }
}
actor AssetStorage {
    static let shared = AssetStorage()
    nonisolated static func root() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("MosaicoAssets", isDirectory: true)
    }
    nonisolated static func url(for relativePath: String) throws -> URL {
        guard !relativePath.isEmpty, relativePath == (relativePath as NSString).lastPathComponent,
              relativePath != ".", relativePath != ".." else { throw AssetStorageError.invalidPath }
        return try root().appendingPathComponent(relativePath)
    }
    func ingest(_ source: URL) throws -> ImportedFile {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let directory = try Self.root()
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appendingPathComponent(".import-" + UUID().uuidString)
        defer { try? fm.removeItem(at: temporary) }
        // Copy first, hash the immutable local copy in bounded chunks.
        try fm.copyItem(at: source, to: temporary)
        let reader = try FileHandle(forReadingFrom: temporary)
        defer { try? reader.close() }
        var hash = SHA256()
        var size: Int64 = 0
        while let chunk = try reader.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk); size += Int64(chunk.count)
        }
        let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
        let ext = source.pathExtension.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let path = ext.isEmpty ? digest : digest + "." + ext
        let target = try Self.url(for: path)
        if !fm.fileExists(atPath: target.path) { try fm.moveItem(at: temporary, to: target) }
        let type = (try? source.resourceValues(forKeys: [.contentTypeKey]).contentType)
            ?? UTType(filenameExtension: ext) ?? .data
        return ImportedFile(hash: digest, name: source.lastPathComponent, path: path, type: type.identifier, size: size)
    }
}

@MainActor enum AssetRepository {
    static func register(_ imported: ImportedFile, context: ModelContext) throws -> Asset {
        let hash = imported.hash
        var query = FetchDescriptor<Asset>(predicate: #Predicate { $0.sha256 == hash })
        query.fetchLimit = 1
        if let existing = try context.fetch(query).first { return existing }
        let asset = Asset(sha256: imported.hash, originalName: imported.name, relativePath: imported.path,
                          typeIdentifier: imported.type, byteCount: imported.size)
        context.insert(asset)
        return asset
    }
    static func find(_ id: UUID?, context: ModelContext) -> Asset? {
        guard let id else { return nil }
        return try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
    }
}
