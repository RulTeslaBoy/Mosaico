import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation
import ImageIO

// Copy while the provider URL is valid. Never flatten a GIF or PNG through UIImage.
struct MediaTransfer: Transferable {
    let file: ImportedFile
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .gif) { try await receive($0.file) }
        FileRepresentation(importedContentType: .png) { try await receive($0.file) }
        FileRepresentation(importedContentType: .image) { try await receive($0.file) }
        FileRepresentation(importedContentType: .movie) { try await receive($0.file) }
    }
    private static func receive(_ url: URL) async throws -> Self {
        Self(file: try await AssetStorage.shared.ingest(url))
    }
}

struct GalleryImporter: ViewModifier {
    @Binding var presented: Bool
    @Binding var busy: Bool
    @Binding var error: String?
    let receive: @MainActor (ImportedFile, Int) async throws -> Void
    @State private var selection: [PhotosPickerItem] = []
    func body(content: Content) -> some View {
        content.photosPicker(isPresented: $presented, selection: $selection,
                             selectionBehavior: .ordered, matching: .any(of: [.images, .videos]),
                             preferredItemEncoding: .current)
            .onChange(of: selection) { _, items in
                guard !items.isEmpty else { return }
                selection = []
                busy = true
                Task { @MainActor in
                    defer { busy = false }
                    for (index, item) in items.enumerated() {
                        do {
                            guard let transfer = try await item.loadTransferable(type: MediaTransfer.self)
                            else { throw ImageDecodeError.unreadable }
                            try await receive(transfer.file, index)
                        } catch { self.error = error.localizedDescription }
                    }
                }
            }
    }
}

extension ImageDecoder {
    func poster(_ url: URL, video: Bool, maxPixel: Int = 960) async throws -> DecodedImage {
        if !video { return try frame(url, maxPixel: maxPixel) }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
        let result = try await generator.image(at: .zero)
        return DecodedImage(image: result.image)
    }

    func dimensions(_ url: URL, video: Bool) async throws -> CGSize {
        if video {
            let image = try await poster(url, video: true).image
            return CGSize(width: image.width, height: image.height)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { throw ImageDecodeError.unreadable }
        let rotated = (5...8).contains(props[kCGImagePropertyOrientation] as? Int ?? 1)
        return rotated ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }
}
