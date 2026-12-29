import Foundation
import SwiftData

enum BlockKind: String, Codable, CaseIterable {
    case text, image, document, canvas
}

enum ElementKind: String, Codable { case text, image }

// V1 is frozen after release; introduce a new VersionedSchema when migrating.
enum WorkspaceV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Folder.self, Note.self, Block.self, Board.self, BoardElement.self, Asset.self]
    }

    @Model final class Folder {
        @Attribute(.unique) var id: UUID = UUID()
        var name: String
        var parentID: UUID?
        init(name: String, parentID: UUID? = nil) {
            self.name = name; self.parentID = parentID
        }
    }

    @Model final class Note {
        @Attribute(.unique) var id: UUID = UUID()
        var title: String
        var folderID: UUID?
        var updatedAt: Date = Date()
        var createdAt: Date = Date()
        var readingOffset: Double = 0
        var selectedBlockID: UUID?
        var selectionLocation: Int = 0
        var selectionLength: Int = 0
        @Relationship(deleteRule: .cascade, inverse: \Block.note)
        var blocks: [Block] = []
        init(title: String = tr("Nueva nota"), folderID: UUID? = nil) {
            self.title = title; self.folderID = folderID
        }
    }

    @Model final class Block {
        @Attribute(.unique) var id: UUID = UUID()
        var kindRaw: String
        var sortOrder: Int64
        var text: String = ""
        var payloadVersion: Int = 1
        var richText: Data?
        var note: Note?
        var targetBoardID: UUID?
        var assetID: UUID?
        init(kind: BlockKind, sortOrder: Int64, text: String = "") {
            self.kindRaw = kind.rawValue; self.sortOrder = sortOrder; self.text = text
        }
        var kind: BlockKind? { BlockKind(rawValue: kindRaw) }
    }

    @Model final class Board {
        @Attribute(.unique) var id: UUID = UUID()
        var title: String
        var folderID: UUID?
        var cameraX: Double = 0
        var cameraY: Double = 0
        var zoom: Double = 1
        var updatedAt: Date = Date()
        @Relationship(deleteRule: .cascade, inverse: \BoardElement.board)
        var elements: [BoardElement] = []
        init(title: String = tr("Nuevo lienzo"), folderID: UUID? = nil) {
            self.title = title; self.folderID = folderID
        }
    }

    @Model final class BoardElement {
        @Attribute(.unique) var id: UUID = UUID()
        var kindRaw: String
        var text: String
        var assetID: UUID?
        var x: Double
        var y: Double
        var width: Double = 200
        var height: Double = 130
        var rotation: Double = 0
        var zIndex: Int64
        var board: Board?
        init(kind: ElementKind, text: String = "", x: Double, y: Double, zIndex: Int64) {
            self.kindRaw = kind.rawValue; self.text = text
            self.x = x; self.y = y; self.zIndex = zIndex
        }
    }

    @Model final class Asset {
        @Attribute(.unique) var id: UUID = UUID()
        @Attribute(.unique) var sha256: String
        var originalName: String
        var relativePath: String
        var typeIdentifier: String
        var byteCount: Int64
        var createdAt: Date = Date()
        init(sha256: String, originalName: String, relativePath: String, typeIdentifier: String, byteCount: Int64) {
            self.sha256 = sha256; self.originalName = originalName
            self.relativePath = relativePath; self.typeIdentifier = typeIdentifier; self.byteCount = byteCount
        }
    }
}

typealias Folder = WorkspaceV1.Folder
typealias Note = WorkspaceV1.Note
typealias Block = WorkspaceV1.Block
typealias Board = WorkspaceV1.Board
typealias BoardElement = WorkspaceV1.BoardElement
typealias Asset = WorkspaceV1.Asset

enum WorkspaceMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [WorkspaceV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum WorkspaceStore {
    @MainActor static func make(inMemory: Bool = false) throws -> ModelContainer {
        if !inMemory {
            // Ensure the default store has a parent on first launch.
            _ = try FileManager.default.url(for: .applicationSupportDirectory,
                                            in: .userDomainMask, appropriateFor: nil, create: true)
        }
        let schema = Schema(versionedSchema: WorkspaceV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: WorkspaceMigration.self, configurations: [config])
    }
}
