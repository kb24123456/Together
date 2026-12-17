import SwiftUI
import UIKit

@MainActor
final class ScreenshotBackdropSource {
    weak var anchor: UIView?

    // The tab's scroll view and the preview overlay have different hosting roots.
    // Resolve only at transition boundaries.
    func frame(of thumbnail: ScreenshotBackdropSource) -> CGRect? {
        guard let anchor, let window = anchor.window, let view = thumbnail.anchor,
              view.window === window, !view.bounds.isEmpty else { return nil }
        let frame = view.convert(view.bounds, to: anchor)
        guard frame.intersects(anchor.bounds) else { return nil }
        return frame.offsetBy(dx: -anchor.bounds.minX, dy: -anchor.bounds.minY)
    }
}

struct ScreenshotBackdropAnchor: UIViewRepresentable {
    let source: ScreenshotBackdropSource

    func makeUIView(context: Context) -> UIView {
        let anchor = UIView()
        anchor.isUserInteractionEnabled = false
        anchor.isAccessibilityElement = false
        source.anchor = anchor
        return anchor
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

@MainActor
@Observable
final class ScreenshotTileRegistry {
    private(set) var tasks: [UUID: GalleryTask] = [:]
    @ObservationIgnored var visibleIDs: Set<UUID> = []

    // Attachments are immutable for a task. Keep only small, discardable gallery images.
    private let thumbnails = NSCache<NSData, UIImage>()
    private let previews = NSCache<NSUUID, Preview>()

    private final class Preview {
        let pixels: CGSize
        let thumbnail: Data
        let image: UIImage

        init(pixels: CGSize, thumbnail: Data, image: UIImage) {
            self.pixels = pixels
            self.thumbnail = thumbnail
            self.image = image
        }
    }

    init() {
        thumbnails.countLimit = 128
        thumbnails.totalCostLimit = 8 * 1024 * 1024
        previews.countLimit = 24
        previews.totalCostLimit = 20 * 1024 * 1024
    }

    func thumbnail(_ data: Data) -> UIImage? {
        if let image = thumbnails.object(forKey: data as NSData) { return image }
        guard let image = UIImage(data: data) else { return nil }
        thumbnails.setObject(image, forKey: data as NSData, cost: data.count + imageCost(image))
        return image
    }

    func preview(for id: UUID, pixels: CGSize, thumbnail: Data) -> UIImage? {
        guard let preview = previews.object(forKey: id as NSUUID),
              preview.pixels == pixels, preview.thumbnail == thumbnail else { return nil }
        return preview.image
    }

    func storePreview(_ image: UIImage, for id: UUID, pixels: CGSize, thumbnail: Data) {
        let preview = Preview(pixels: pixels, thumbnail: thumbnail, image: image)
        previews.setObject(preview, forKey: id as NSUUID, cost: thumbnail.count + imageCost(image))
    }

    private func imageCost(_ image: UIImage) -> Int {
        guard let cg = image.cgImage else { return Int(image.size.width * image.size.height * 4) }
        return cg.bytesPerRow * cg.height
    }

    // A pushed detail can outlive the canvas query. Refresh just its task.
    func refresh(_ entry: GalleryTask?, for id: UUID) {
        guard entry?.id == id || entry == nil, tasks[id] != entry else { return }
        if entry == nil { previews.removeObject(forKey: id as NSUUID) }
        tasks[id] = entry
    }

    func update(_ visible: [GalleryTask]) {
        let updated = Dictionary(uniqueKeysWithValues: visible.map { ($0.id, $0) })
        for id in tasks.keys where updated[id] == nil { previews.removeObject(forKey: id as NSUUID) }
        tasks = updated
    }
}

struct ScreenshotGalleryPages {
    let ids: [UUID]
    let registry: ScreenshotTileRegistry
    let calendar: Calendar
    let reveal: (UUID) -> Void
}
