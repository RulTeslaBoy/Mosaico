import XCTest
import SwiftData
import CoreGraphics
import ImageIO
@testable import Mosaico

final class WorkspaceTests: XCTestCase {
    func testOrderBoundaryAndIdentity() {
        let a = UUID(), b = UUID(), c = UUID()
        XCTAssertEqual(BlockOrder.moving([a,b,c], from: 1, by: -1), [b,a,c])
        XCTAssertEqual(BlockOrder.moving([a,b,c], from: 0, by: -1), [a,b,c])
        XCTAssertEqual(BlockOrder.moving([a,b,c], from: 2, by: 1), [a,b,c])
        XCTAssertEqual(BlockOrder.normalized(3), [1024,2048,3072])
    }
    func testCameraRoundTripAndAnchor() {
        let size = CGSize(width: 390, height: 844)
        let camera = CanvasCamera(center: CGPoint(x: 125, y: -42), scale: 0.8)
        let world = CGPoint(x: -50, y: 500)
        let result = camera.world(camera.screen(world, viewport: size), viewport: size)
        XCTAssertEqual(result.x, world.x, accuracy: 0.001)
        XCTAssertEqual(result.y, world.y, accuracy: 0.001)
        let anchor = CGPoint(x: 50, y: 300)
        let fixed = camera.world(anchor, viewport: size)
        let zoomed = camera.zoomed(2, anchor: anchor, viewport: size)
        XCTAssertEqual(zoomed.screen(fixed, viewport: size).x, anchor.x, accuracy: 0.001)
        XCTAssertEqual(zoomed.screen(fixed, viewport: size).y, anchor.y, accuracy: 0.001)
        XCTAssertEqual(camera.zoomed(100, anchor: anchor, viewport: size).scale, 6)
    }
    func testSelectionClampUTF16() {
        let text = "中文🙂"
        let state = ReadingPosition(offset: 12, blockID: nil, selectionLocation: 2, selectionLength: 100)
        XCTAssertEqual(state.clampedSelection(utf16Length: text.utf16.count), NSRange(location: 2, length: 2))
    }
    func testVariableFrameDurations() {
        let metadata = AnimationMetadata(count: 3, delays: [0.03,0.15,0.4], width: 8, height: 8)
        XCTAssertEqual(metadata.duration, 0.58, accuracy: 0.0001)
        XCTAssertEqual(metadata.elapsed(at: 2), 0.18, accuracy: 0.0001)
        XCTAssertEqual(AnimationMetadata.sanitizedDelay(0.01), 0.01)
        XCTAssertEqual(AnimationMetadata.sanitizedDelay(nil), 0.1)
    }
    @MainActor func testPersistenceAndNonOwningLinks() throws {
        let container = try WorkspaceStore.make(inMemory: true)
        let context = container.mainContext
        let note = Note(title: "Prueba")
        let board = Board(title: "Moodboard")
        context.insert(note); context.insert(board)
        let editor = NoteEditorModel(note: note)
        let a = editor.append(.text, context: context)
        let b = editor.append(.canvas, context: context, board: board)
        editor.move(b.id, delta: -1, context: context)
        XCTAssertEqual(editor.blocks.map(\.id), [b.id,a.id])
        XCTAssertEqual(b.targetBoardID, board.id)
        editor.remove(b, context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Board>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Block>()), 1)
    }
    @MainActor func testInvalidMoveAndSelectionCleanup() throws {
        let container = try WorkspaceStore.make(inMemory: true)
        let context = container.mainContext
        let note = Note()
        context.insert(note)
        let editor = NoteEditorModel(note: note)
        let text = editor.append(.text, context: context)
        note.selectedBlockID = text.id
        note.selectionLocation = 3
        note.selectionLength = 2
        let previous = note.updatedAt
        editor.move(text.id, delta: -1, context: context)
        XCTAssertEqual(note.updatedAt, previous)
        editor.remove(text, context: context)
        XCTAssertNil(editor.error)
        XCTAssertNil(note.selectedBlockID)
        XCTAssertEqual(note.selectionLocation, 0)
        XCTAssertEqual(note.selectionLength, 0)
    }

    @MainActor func testGIFDecodeAndExtraction() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gif")
        defer { try? FileManager.default.removeItem(at: url) }
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, 2, nil))
        for (color, delay) in [(CGColor(red: 1, green: 0, blue: 0, alpha: 1), 0.10),
                              (CGColor(red: 0, green: 0, blue: 1, alpha: 1), 0.25)] {
            let context = try XCTUnwrap(CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 80,
                                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(color); context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
            let image = try XCTUnwrap(context.makeImage())
            CGImageDestinationAddImage(destination, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { return XCTFail("GIF fixture failed") }
        let decoder = ImageDecoder()
        let metadata = try await decoder.metadata(url)
        guard metadata.count == 2, metadata.delays.count == 2 else { return XCTFail("Expected two GIF frames and delays") }
        XCTAssertEqual(metadata.delays[0], 0.10, accuracy: 0.02)
        XCTAssertEqual(metadata.delays[1], 0.25, accuracy: 0.02)
        let frame = try await decoder.frame(url, index: 1)
        XCTAssertGreaterThan(frame.image.width, 0)
        XCTAssertEqual(frame.image.width, frame.image.height)
        let png = try await decoder.exportPNG(url, index: 1)
        defer { try? FileManager.default.removeItem(at: png) }
        let exported = try await decoder.metadata(png)
        XCTAssertEqual(exported.width, 20)
        XCTAssertEqual(exported.height, 20)
        XCTAssertEqual(exported.count, 1)
    }
}
