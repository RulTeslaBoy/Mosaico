import XCTest
import SwiftData
import ImageIO
import UniformTypeIdentifiers
@testable import Mosaico

final class CanvasInputTests: XCTestCase {
    func testTightPortraitAndTransformedHitArea() {
        let pose = ObjectPose(center: CGPoint(x: 30, y: 90), size: CGSize(width: 200, height: 130), degrees: 45)
            .fitting(CGSize(width: 100, height: 200))
        XCTAssertEqual(pose.size, CGSize(width: 65, height: 130))
        for scale: CGFloat in [0.15, 0.9, 1, 6] {
            let camera = CanvasCamera(center: CGPoint(x: 42, y: 10), scale: scale)
            let view = CGSize(width: 390, height: 850)
            let outside = camera.screen(pose.point(CGPoint(x: 34, y: 0)), viewport: view)
            let inside = camera.screen(pose.point(CGPoint(x: 32, y: 64)), viewport: view)
            XCTAssertFalse(pose.contains(camera.world(outside, viewport: view)))
            XCTAssertTrue(pose.contains(camera.world(inside, viewport: view)))
        }
    }

    @MainActor func testLockPersistsAndUndoRecovers() throws {
        let container = try WorkspaceStore.make(inMemory: true)
        let context = container.mainContext
        let board = Board()
        context.insert(board)
        let model = CanvasModel(board: board)
        let a = model.add(kind: .text, context: context)
        let b = model.add(kind: .image, context: context, dimensions: CGSize(width: 600, height: 1200))
        XCTAssertEqual(b.width, 130, accuracy: 0.001)
        let ids: Set<UUID> = [a.id, b.id]
        model.toggleLock(ids, context: context)
        let second = ModelContext(container)
        let saved = try XCTUnwrap(second.fetch(FetchDescriptor<Board>()).first)
        XCTAssertEqual(saved.lockedIDs, ids)
        XCTAssertEqual(saved.objects.count, 2)
        model.remove(ids, context: context)
        XCTAssertTrue(board.elements.isEmpty)
        model.step(redo: false, context: context)
        XCTAssertEqual(board.lockedIDs, ids)
        model.toggleLock(ids, context: context)
        XCTAssertTrue(board.lockedIDs.isEmpty)
    }

    func testChecklistAndSizeLimits() {
        XCTAssertEqual(TextTools.size(0), 1)
        XCTAssertEqual(TextTools.size(16), 16)
        XCTAssertEqual(TextTools.size(500), 48)
        XCTAssertEqual(TextTools.mark("☐ tarea", at: 0), "☐")
        XCTAssertEqual(TextTools.mark("🙂\n☑ diseño", at: 3), "☑")
        XCTAssertNil(TextTools.mark("texto", at: 0))
        XCTAssertNil(TextTools.mark("", at: 0))
    }

    @MainActor func testTransparentPNG() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        let color = CGColorSpaceCreateDeviceRGB()
        let canvas = try XCTUnwrap(CGContext(data: nil, width: 30, height: 60, bitsPerComponent: 8,
            bytesPerRow: 120, space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        canvas.clear(CGRect(x: 0, y: 0, width: 30, height: 60))
        canvas.fill(CGRect(x: 10, y: 20, width: 10, height: 20))
        let writer = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(writer, try XCTUnwrap(canvas.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        let size = try await ImageDecoder.shared.dimensions(url, video: false)
        XCTAssertEqual(size, CGSize(width: 30, height: 60))
        let bitmap = try await ImageDecoder.shared.poster(url, video: false, maxPixel: 30)
        canvas.draw(bitmap.image, in: CGRect(origin: .zero, size: size))
        let data = try XCTUnwrap(canvas.data).assumingMemoryBound(to: UInt8.self)
        XCTAssertEqual(data[3], 0)
        XCTAssertEqual(data[(30 * 30 + 15) * 4 + 3], 255)
    }
}
