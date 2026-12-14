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

// Only visible gallery tiles register. A recycled tile cannot unregister its successor.
@MainActor
final class ScreenshotTileRegistry {
    var tiles: [UUID: ScreenshotBackdropSource] = [:]
}

struct ScreenshotGalleryPages {
    let ids: [UUID]
    let registry: ScreenshotTileRegistry
    let reveal: (UUID) -> Void
}
