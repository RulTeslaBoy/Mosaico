import Foundation
import CoreGraphics
import ImageIO

struct DecodedImage: @unchecked Sendable {
    // CGImage is immutable; only this retained value crosses isolation.
    let image: CGImage
}
struct AnimationMetadata: Sendable, Equatable {
    let count: Int
    let delays: [Double]
    let width: Int
    let height: Int
    var duration: Double { delays.reduce(0, +) }
    func elapsed(at index: Int) -> Double { delays.prefix(max(0, min(index, count))).reduce(0, +) }
    static func sanitizedDelay(_ value: Double?) -> Double {
        guard let value, value.isFinite, value > 0 else { return 0.1 }
        // Preserve positive delays, including 10 ms. No artificial constant FPS.
        return value
    }
}
enum ImageDecodeError: LocalizedError {
    case unreadable, invalidFrame
    var errorDescription: String? {
        switch self { case .unreadable: tr("Formato de imagen no compatible o archivo dañado.")
        case .invalidFrame: tr("No se pudo decodificar el fotograma.") }
    }
}

actor ImageDecoder {
    static let shared = ImageDecoder()
    private func source(_ url: URL) throws -> CGImageSource {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            throw ImageDecodeError.unreadable
        }
        return source
    }
    func metadata(_ url: URL) throws -> AnimationMetadata {
        let image = try source(url)
        let count = CGImageSourceGetCount(image)
        guard count > 0 else { throw ImageDecodeError.unreadable }
        let first = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any] ?? [:]
        var delays: [Double] = []
        for index in 0..<count {
            try Task.checkCancellation()
            let props = CGImageSourceCopyPropertiesAtIndex(image, index, nil) as? [CFString: Any] ?? [:]
            let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let png = props[kCGImagePropertyPNGDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue
                ?? (png?[kCGImagePropertyAPNGUnclampedDelayTime] as? NSNumber)?.doubleValue
                ?? (png?[kCGImagePropertyAPNGDelayTime] as? NSNumber)?.doubleValue
            delays.append(AnimationMetadata.sanitizedDelay(delay))
        }
        return AnimationMetadata(count: count, delays: delays,
            width: (first[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0,
            height: (first[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0)
    }
    func frame(_ url: URL, index: Int = 0, maxPixel: Int = 1600) throws -> DecodedImage {
        try Task.checkCancellation()
        let image = try source(url)
        guard index >= 0, index < CGImageSourceGetCount(image) else { throw ImageDecodeError.invalidFrame }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, min(maxPixel, 4096)),
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let frame = CGImageSourceCreateThumbnailAtIndex(image, index, options as CFDictionary) else {
            throw ImageDecodeError.invalidFrame
        }
        return DecodedImage(image: frame)
    }
    func exportPNG(_ url: URL, index: Int) throws -> URL {
        let image = try source(url)
        guard index >= 0, index < CGImageSourceGetCount(image),
              let frame = CGImageSourceCreateImageAtIndex(image, index, nil) else { throw ImageDecodeError.invalidFrame }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("frame-\(index + 1)-\(UUID().uuidString).png")
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, "public.png" as CFString, 1, nil) else { throw ImageDecodeError.invalidFrame }
        CGImageDestinationAddImage(destination, frame, nil)
        guard CGImageDestinationFinalize(destination) else { throw ImageDecodeError.invalidFrame }
        return target
    }
}
