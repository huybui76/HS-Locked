import AppKit
import ImageIO
import ShowLockCore
import UniformTypeIdentifiers

enum Artwork {
    enum Failure: LocalizedError {
        case invalidImage

        var errorDescription: String? { "Không đọc được ảnh. Hãy chọn một tệp ảnh khác." }
    }

    private static var imageURL: URL {
        let directory = URL.applicationSupportDirectory
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "vn.showlock.ShowLock", isDirectory: true)
        return directory.appendingPathComponent("OverlayArtwork.png", isDirectory: false)
    }

    static var hasCustomImage: Bool { FileManager.default.fileExists(atPath: imageURL.path) }

    static func image(for choice: OverlayAppearance.Background) -> NSImage? {
        switch choice {
        case .hsLogo:
            return Bundle.main.url(forResource: "HSLogo", withExtension: "png").flatMap(NSImage.init(contentsOf:))
        case .custom:
            return NSImage(contentsOf: imageURL) ?? image(for: .hsLogo)
        case .hidden:
            return nil
        }
    }

    static func importImage(at url: URL) throws -> Data {
        // Decode once, respect EXIF orientation and bound rendering memory.
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1200
              ] as CFDictionary) else {
            throw Failure.invalidImage
        }

        let data = NSMutableData()
        guard let encoder = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw Failure.invalidImage
        }
        CGImageDestinationAddImage(encoder, image, nil)
        guard CGImageDestinationFinalize(encoder) else { throw Failure.invalidImage }
        return data as Data
    }

    static func saveCustomImage(_ data: Data) throws {
        try FileManager.default.createDirectory(at: imageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: imageURL, options: .atomic)
    }
}
