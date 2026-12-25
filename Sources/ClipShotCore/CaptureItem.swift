import Foundation
import CoreGraphics
import CryptoKit
import ImageIO

public enum CaptureSource: Codable, Equatable, Sendable {
    case clipboard
    case watchedFolder(URL)
    case openedFile(URL)
}

public struct CaptureItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let source: CaptureSource
    public let imageData: Data
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let backingScale: Double
    public let contentHash: String

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        source: CaptureSource,
        imageData: Data,
        pixelWidth: Int,
        pixelHeight: Int,
        backingScale: Double = 2.0,
        contentHash: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.source = source
        self.imageData = imageData
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.backingScale = backingScale
        self.contentHash = contentHash ?? Self.sha256Hex(for: imageData)
    }

    public static func sha256Hex(for data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func make(from rawImageData: Data, source: CaptureSource, backingScale: Double = 2.0) -> CaptureItem? {
        guard let cgImage = decodeCGImage(from: rawImageData) else { return nil }
        return make(from: cgImage, source: source, backingScale: backingScale)
    }

    public static func make(from cgImage: CGImage, source: CaptureSource, backingScale: Double = 2.0) -> CaptureItem? {
        guard let pngData = AnnotationRenderer.encode(
            cgImage: cgImage,
            format: .png,
            jpegQuality: 1.0,
            exportScale: .twoX
        ) else {
            return nil
        }
        return CaptureItem(
            source: source,
            imageData: pngData,
            pixelWidth: cgImage.width,
            pixelHeight: cgImage.height,
            backingScale: backingScale
        )
    }

    public func makeCGImage() -> CGImage? {
        Self.decodeCGImage(from: imageData)
    }

    public static func decodeCGImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    public var dimensionsText: String {
        "\(pixelWidth) × \(pixelHeight)"
    }
}
