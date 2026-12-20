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

// UIKit interpolates each live material to a different strength. Feathering
// between those strengths softens type before it loses contrast. Keep the
// effect views and their ancestors at alpha 1, with a mask on each effect only.
final class ScreenshotPeekBackdrop: UIView {
    private typealias Band = ScreenshotViewerLayout.BlurBand
    private static let gradient: CGGradient? = {
        let colors = (0...16).map { index in
            let t = CGFloat(index) / 16
            return UIColor(white: 1, alpha: 1 - t * t * (3 - 2 * t)).cgColor
        }
        return CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors as CFArray, locations: nil)
    }()

    private static func edgeMask(edge: CGFloat, top: CGFloat) -> UIImage {
        let size = CGSize(width: 2 * edge + 1, height: top + edge + 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            guard let gradient else { return }
            let context = renderer.cgContext
            context.translateBy(x: edge + 0.5, y: top + 0.5)
            for half in [top, -edge] {
                context.saveGState()
                context.scaleBy(x: 1, y: half / edge)
                context.clip(to: CGRect(x: -edge, y: -edge, width: 2 * edge, height: edge))
                // Align both halves with the pixel centers at the stretch seam.
                let origin = CGPoint(x: 0, y: -0.5 / format.scale * edge / abs(half))
                context.drawRadialGradient(gradient, startCenter: origin, startRadius: 2,
                                           endCenter: origin, endRadius: edge - 1, options: .drawsBeforeStartLocation)
                context.restoreGState()
            }
        }
        return image.resizableImage(withCapInsets: UIEdgeInsets(top: top, left: edge, bottom: edge, right: edge),
                                    resizingMode: .stretch)
    }

    private static let masks = ScreenshotViewerLayout.blurBands.map { edgeMask(edge: $0.feather, top: $0.feather) }
    private var clearAbove: CGFloat?
    private var fields: [(band: Band, view: UIVisualEffectView)] = []
    private var intensities: [UIViewPropertyAnimator] = []
    var usesMaterial: Bool { !fields.isEmpty }

    func prepare(in viewport: CGRect, picture: CGRect, reduceTransparency: Bool, clearAbove: CGFloat? = nil) {
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        self.clearAbove = clearAbove
        guard !reduceTransparency else {
            let top = min(viewport.maxY, max(viewport.minY, clearAbove ?? viewport.minY))
            frame = CGRect(x: viewport.minX, y: top, width: viewport.width, height: viewport.maxY - top)
            return
        }
        bounds = CGRect(origin: .zero, size: viewport.size)
        for band in ScreenshotViewerLayout.blurBands {
            let effect = UIVisualEffectView(effect: nil)
            addSubview(effect)
            fields.append((band, effect))
        }
        fitMasks(to: picture)
        focus(on: picture)
    }

    // UIKit copies a mask when installed. Fit it at the destination size
    // once per settled picture, keeping the previous on-screen frame.
    func fitMasks(to picture: CGRect) {
        guard !picture.isEmpty else { return }
        for (index, field) in fields.enumerated() {
            let (band, effect) = field
            let rect = ScreenshotViewerLayout.blurFrame(around: picture, clearAbove: clearAbove, band: band)
            let top = band.upperFeather(available: picture.minY - rect.minY)
            let current = (effect.mask as? UIImageView)?.image
            guard effect.bounds.size != rect.size || current?.capInsets.top != top else { continue }
            let image = top == band.feather ? Self.masks[index] : Self.edgeMask(edge: band.feather, top: top)
            let oldSize = effect.frame.size
            UIView.performWithoutAnimation {
                effect.bounds = CGRect(origin: .zero, size: rect.size)
                let feather = UIImageView(image: image)
                feather.frame = effect.bounds
                effect.mask = feather
                if oldSize != .zero {
                    effect.transform = CGAffineTransform(scaleX: oldSize.width / rect.width,
                                                         y: oldSize.height / rect.height)
                }
            }
        }
    }

    // Hold the interpolated strengths for the session. During motion only
    // centers and transforms change, never the copied masks.
    func activate(expanding: Bool) {
        guard usesMaterial, intensities.isEmpty else { return }
        if expanding { transform = CGAffineTransform(scaleX: 0.001, y: 0.001) }
        for (band, effect) in fields {
            let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) {
                effect.effect = UIBlurEffect(style: .systemUltraThinMaterial)
            }
            animator.pauseAnimation()
            animator.fractionComplete = band.intensity
            intensities.append(animator)
        }
    }

    func focus(on picture: CGRect) {
        guard usesMaterial, !picture.isEmpty else { return }
        center = CGPoint(x: picture.midX, y: picture.midY)
        for (band, effect) in fields {
            let rect = ScreenshotViewerLayout.blurFrame(around: picture, clearAbove: clearAbove, band: band)
            effect.center = CGPoint(x: bounds.midX, y: bounds.midY + rect.midY - picture.midY)
            effect.transform = CGAffineTransform(scaleX: rect.width / effect.bounds.width,
                                                 y: rect.height / effect.bounds.height)
        }
    }

    func reveal() {
        if usesMaterial { transform = .identity }
        else { backgroundColor = .systemBackground }
    }

    // With no return target (including Reduce Motion), clear each live
    // material in place instead of collapsing the field toward a point.
    func fadeOut(duration: TimeInterval) {
        for animator in intensities where animator.state == .active {
            animator.isReversed = true
            animator.continueAnimation(withTimingParameters: UICubicTimingParameters(animationCurve: .easeOut),
                                       durationFactor: duration / animator.duration)
        }
    }

    func stop() {
        for animator in intensities where animator.state == .active { animator.stopAnimation(true) }
        intensities.removeAll()
    }
}

@MainActor
@Observable
final class ScreenshotTileRegistry {
    private(set) var tasks: [UUID: GalleryTask] = [:]
    // The page order is fixed during a peek, but rotation can change row membership.
    @ObservationIgnored var rows: [ScreenshotCanvas.Row] = []
    @ObservationIgnored var visibleTiles: [UUID: (source: ScreenshotBackdropSource, image: UIImage)] = [:]

    // Attachments are immutable for a task. Keep only small, discardable gallery images.
    @ObservationIgnored private var aspects: [UUID: CGFloat] = [:]
    @ObservationIgnored private var edges: [UUID: ScreenshotEdge] = [:]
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

    func rowID(containing taskID: UUID) -> UUID? {
        rows.first { $0.contains(taskID) }?.id
    }

    func aspect(for id: UUID, thumbnail: @autoclosure () -> Data?) -> CGFloat {
        if let ratio = aspects[id] { return ratio }
        guard let data = thumbnail(), let ratio = ScreenshotCanvas.aspect(of: data) else { return 1 }
        aspects[id] = ratio
        return ratio
    }

    func edge(for id: UUID) -> ScreenshotEdge? { edges[id] }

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

    func storePreview(_ image: UIImage, for id: UUID, pixels: CGSize, thumbnail: Data, edge: ScreenshotEdge) {
        edges[id] = edge
        let preview = Preview(pixels: pixels, thumbnail: thumbnail, image: image)
        previews.setObject(preview, forKey: id as NSUUID, cost: thumbnail.count + imageCost(image))
    }

    private func imageCost(_ image: UIImage) -> Int {
        guard let cg = image.cgImage else { return Int(image.size.width * image.size.height * 4) }
        return cg.bytesPerRow * cg.height
    }

    func update(_ visible: [GalleryTask]) {
        let updated = Dictionary(uniqueKeysWithValues: visible.map { ($0.id, $0) })
        for id in tasks.keys where updated[id] == nil {
            aspects[id] = nil
            edges[id] = nil
            previews.removeObject(forKey: id as NSUUID)
            visibleTiles[id] = nil
        }
        tasks = updated
    }
}

struct ScreenshotGalleryPages {
    let content: GalleryContent
    let registry: ScreenshotTileRegistry
    let calendar: Calendar
    let reveal: (UUID) -> Void
}
