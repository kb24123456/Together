import AppIntents
import ImageIO
import OSLog
import UIKit
import UniformTypeIdentifiers

nonisolated struct ScreenshotCapture: Identifiable, Sendable {
    private static let logger = Logger(subsystem: "com.pigdog.Together", category: "ScreenshotCapture")

    let id = UUID()
    let image: CGImage

    @concurrent
    static func read(_ file: IntentFile) async throws -> Self {
        // A Shortcuts image may only become readable after requesting a concrete representation.
        if let data = try? await file.data(contentType: .png), let image = decode(data) {
            return Self(image: image)
        }
        try Task.checkCancellation()

        // Keep native image inputs working when the provider can't vend a PNG representation.
        if let url = file.fileURL {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if let image = decode(CGImageSourceCreateWithURL(url as CFURL, nil)) {
                return Self(image: image)
            }
        } else if let image = decode(file.data) {
            return Self(image: image)
        }

        let availableTypes = file.availableContentTypes.map(\.identifier).joined(separator: ", ")
        logger.error("Shortcut image could not be decoded; file URL present: \(file.fileURL != nil, privacy: .public); offered types: \(availableTypes, privacy: .public)")
        throw ScreenshotCaptureError.invalidImage
    }

    private static func decode(_ data: Data) -> CGImage? {
        decode(CGImageSourceCreateWithData(data as CFData, nil))
    }

    private static func decode(_ source: CGImageSource?) -> CGImage? {
        guard let source else { return nil }
        // Trust the image decoder rather than asking Launch Services to resolve the decoded type again.
        return thumbnail(from: source, maxPixels: 4096)
    }

    func cropped(to selection: CGRect) -> CGImage? {
        guard let bounds = Self.pixelBounds(for: selection, width: image.width, height: image.height) else { return nil }
        return image.cropping(to: bounds)
    }

    static func pixelBounds(for selection: CGRect, width: Int, height: Int) -> CGRect? {
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        let clipped = selection.intersection(unit)
        guard !clipped.isEmpty else { return nil }
        let left = ceil(clipped.minX * CGFloat(width))
        let top = ceil(clipped.minY * CGFloat(height))
        let right = floor(clipped.maxX * CGFloat(width))
        let bottom = floor(clipped.maxY * CGFloat(height))
        guard left < right, top < bottom else { return nil }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    @concurrent
    static func attachment(from image: CGImage) async throws -> ScreenshotImage {
        guard let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.93),
              let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let thumbnail = thumbnail(from: source, maxPixels: 240),
              let preview = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.93) else {
            throw ScreenshotCaptureError.invalidImage
        }
        return ScreenshotImage(image: jpeg, thumbnail: preview)
    }

    private static func thumbnail(from source: CGImageSource, maxPixels: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

nonisolated enum ScreenshotCaptureError: LocalizedError, CustomLocalizedStringResourceConvertible {
    case invalidImage
    case captureInProgress

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidImage: "无法读取截图，请重新截屏。"
        case .captureInProgress: "请先保存或取消一二中正在编辑的截图。"
        }
    }

    var errorDescription: String? { String(localized: localizedStringResource) }
}
