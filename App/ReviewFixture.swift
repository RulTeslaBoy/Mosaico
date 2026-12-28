#if DEBUG
import Foundation
import SwiftData
import CoreGraphics
import ImageIO

// Only used in an in-memory UI test store. No photo library or network access.
@MainActor enum ReviewFixture {
    static func seed(_ context: ModelContext) throws {
        let name = "ui-" + UUID().uuidString + ".gif"
        let url = try AssetStorage.url(for: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let gif = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, 12, nil)
            else { throw ImageDecodeError.unreadable }
        for frame in 0..<12 {
            guard let draw = CGContext(data: nil, width: 720, height: 720, bitsPerComponent: 8, bytesPerRow: 2880,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { throw ImageDecodeError.invalidFrame }
            draw.setFillColor(CGColor(gray: 0.96, alpha: 1))
            draw.fill(CGRect(x: 0, y: 0, width: 720, height: 720))
            draw.translateBy(x: 360, y: 360)
            draw.rotate(by: CGFloat(frame) * .pi / 6)
            draw.setFillColor(CGColor(gray: 0.06, alpha: 1))
            for tick in 0..<60 {
                draw.fill(CGRect(x: -2, y: 267, width: 4, height: tick % 5 == 0 ? 43 : 18))
                draw.rotate(by: .pi / 30)
            }
            draw.fillEllipse(in: CGRect(x: -214, y: -214, width: 428, height: 428))
            draw.setFillColor(CGColor(red: 0.90, green: 0.05, blue: 0.12, alpha: 1))
            draw.fillEllipse(in: CGRect(x: -70, y: 64, width: 140, height: 140))
            guard let image = draw.makeImage() else { throw ImageDecodeError.invalidFrame }
            CGImageDestinationAddImage(gif, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.12]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(gif) else { throw ImageDecodeError.invalidFrame }
        let asset = Asset(sha256: name, originalName: "Órbita.gif", relativePath: name,
                          typeIdentifier: "com.compuserve.gif", byteCount: Int64(try Data(contentsOf: url).count))
        let studio = Folder(name: "Estudio")
        let print = Folder(name: "Editorial")
        context.insert(studio)
        context.insert(print)
        let layout = Note(title: "Retícula y tipografía", folderID: print.id)
        layout.updatedAt = Date().addingTimeInterval(-864000)
        context.insert(layout)
        let palette = Note(title: "Paleta de color", folderID: studio.id)
        palette.updatedAt = Date().addingTimeInterval(-86400)
        context.insert(palette)
        let board = Board(title: "Estudio de movimiento", folderID: studio.id)
        context.insert(asset)
        context.insert(board)
        let image = BoardElement(kind: .image, x: -30, y: -130, zIndex: 1)
        image.width = 250
        image.height = 250
        image.assetID = asset.id
        image.board = board
        context.insert(image)
        let card = BoardElement(kind: .text, text: "Órbita  /  01\n\nUn giro completo en doce fotogramas.", x: 46, y: 164, zIndex: 2)
        card.width = 230
        card.board = board
        context.insert(card)
        let note = Note(title: "Movimiento", folderID: studio.id)
        context.insert(note)
        let model = NoteEditorModel(note: note)
        NoteEditorModel(note: palette).append(.text, context: context).text = "Secuencia de doce fotogramas"
        model.append(.canvas, context: context, board: board)
        model.append(.image, context: context, asset: asset)
        try context.save()
    }
}
#endif
