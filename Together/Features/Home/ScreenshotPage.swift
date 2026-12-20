import SwiftData
import UIKit

// The native scroll views own momentum, paging, pinching and rubber banding.
// Decide the axis once when each recognizer begins, never in scrollViewDidScroll.
final class ScreenshotPager: UIScrollView {
    weak var current: ScreenshotPage? {
        didSet {
            guard current !== oldValue else { return }
            oldValue?.shadow.isHidden = true
            current?.shadow.isHidden = false
        }
    }
    var onClose: (() -> Void)?
    var onStep: ((Int) -> Void)?
    override func accessibilityIncrement() { onStep?(1) }
    override func accessibilityDecrement() { onStep?(-1) }
    override func accessibilityActivate() -> Bool {
        onClose?()
        return true
    }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        if gesture === panGestureRecognizer {
            guard panGestureRecognizer.numberOfTouches < 2 else { return false }
            return current?.drag(panGestureRecognizer.velocity(in: self)) == .page
        }
        return super.gestureRecognizerShouldBegin(gesture)
    }
}

private final class ScreenshotReader: UIScrollView {
    func drag(_ velocity: CGPoint) -> ScreenshotViewerLayout.Drag {
        ScreenshotViewerLayout.drag(velocity: velocity, zoom: zoomScale, offset: contentOffset.y,
                                    overflow: max(0, contentSize.height - bounds.height))
    }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        if gesture === panGestureRecognizer, panGestureRecognizer.numberOfTouches < 2 {
            return drag(panGestureRecognizer.velocity(in: self)) == .read
        }
        return super.gestureRecognizerShouldBegin(gesture)
    }
}

final class ScreenshotPage: UIView, UIScrollViewDelegate {
    // Stretch the flat edges of a single soft shadow. Its center is clear so
    // translucent images never pick up a dark backing during the transition.
    private static let shadowInset: CGFloat = 36
    private static let shadowImage: UIImage = {
        let inset = shadowInset
        let radius = ScreenshotViewerLayout.maximumRadius
        let edge = inset + radius
        let side = 2 * edge + 1
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { renderer in
            let context = renderer.cgContext
            let rect = CGRect(x: inset, y: inset, width: 2 * radius + 1, height: 2 * radius + 1)
            // Cast from outside the bitmap so the antialiased fill cannot
            // leave a dark one-pixel outline around the rounded corners.
            let caster = rect.offsetBy(dx: -side, dy: 6)
            context.saveGState()
            context.setShadow(offset: CGSize(width: side, height: 0), blur: 22,
                              color: UIColor.black.withAlphaComponent(0.16).cgColor)
            context.addPath(CGPath(roundedRect: caster, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
            context.restoreGState()
            context.setBlendMode(.clear)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
        return image.resizableImage(withCapInsets: UIEdgeInsets(top: edge, left: edge, bottom: edge, right: edge),
                                    resizingMode: .stretch)
    }()

    fileprivate let shadow = UIImageView(image: ScreenshotPage.shadowImage)
    let picture = UIImageView()
    private let clip = UIView()
    private let reader = ScreenshotReader()
    var onZoom: ((Bool) -> Void)?
    var onFrameChange: (() -> Void)?
    private var enlarged = false
    private var loading: Task<Void, Never>?
    private let status = UILabel()
    private let id: UUID
    private let container: ModelContainer
    private let pixels: CGSize
    private let anchorY: CGFloat?
    private var naturalSize = CGSize.zero
    private var fullResolution = false
    var visibleFrame: CGRect { clip.frame }
    var cornerRadius: CGFloat { clip.layer.cornerRadius }

    init(frame: CGRect, scale: CGFloat, anchorY: CGFloat?, id: UUID, preview: UIImage?, container: ModelContainer) {
        pixels = CGSize(width: frame.width * scale, height: frame.height * scale)
        self.anchorY = anchorY
        self.id = id
        self.container = container
        super.init(frame: frame)
        shadow.isHidden = true
        shadow.frame = .zero
        shadow.accessibilityElementsHidden = true
        addSubview(shadow)
        clip.clipsToBounds = true
        clip.layer.cornerCurve = .continuous
        addSubview(clip)
        reader.frame = bounds
        reader.contentInsetAdjustmentBehavior = .never
        reader.showsVerticalScrollIndicator = false
        reader.showsHorizontalScrollIndicator = false
        reader.maximumZoomScale = 5
        reader.scrollsToTop = false
        reader.clipsToBounds = false
        reader.delegate = self
        clip.addSubview(reader)
        reader.addSubview(picture)
        status.text = "正在载入截图…"
        status.font = .preferredFont(forTextStyle: .body)
        status.adjustsFontForContentSizeCategory = true
        status.textAlignment = .center
        status.numberOfLines = 0
        status.frame = bounds
        addSubview(status)
        if let preview { display(preview) }
        load(full: false)
    }

    // Decode neighbors at display resolution. Only the active page needs original pixels for zoom.
    private func load(full: Bool) {
        loading?.cancel()
        fullResolution = full
        loading = Task { [weak self, id, container, pixels] in
            let image = await ScreenshotPeek.loadImage(taskID: id, container: container,
                                                       size: full ? nil : pixels, preserveLongImages: true)
            guard !Task.isCancelled, let self else { return }
            if let image {
                display(image)
            } else {
                fullResolution = false
                status.text = "暂时无法载入截图"
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func cancel() {
        loading?.cancel()
        reader.stopScrollingAndZooming()
        reader.delegate = nil
    }

    private func display(_ image: UIImage) {
        status.isHidden = true
        picture.image = image
        // A late decode must not reset a pinch or a long document's reading position.
        if naturalSize == .zero {
            naturalSize = ScreenshotViewerLayout.fittedSize(image.size, in: bounds.size)
            picture.bounds = CGRect(origin: .zero, size: naturalSize)
            reader.contentSize = naturalSize
            centerPicture()
            onFrameChange?()
        }
    }

    func reset() {
        reader.setZoomScale(1, animated: false)
        reader.setContentOffset(.zero, animated: false)
        centerPicture()
        updateZoomState()
    }

    func drag(_ velocity: CGPoint) -> ScreenshotViewerLayout.Drag { reader.drag(velocity) }

    // The same image remains mounted from the first visible pixel through return,
    // including when a long image has scrolled away from the top or was pinched.
    func place(at thumbnail: CGRect? = nil, radius: CGFloat = 0) {
        guard naturalSize != .zero else { return }
        let image = picture.convert(picture.bounds, to: reader)
            .offsetBy(dx: -reader.bounds.minX, dy: -reader.bounds.minY)
        let placement = ScreenshotViewerLayout.Placement(viewport: bounds.size, image: image, anchorY: anchorY,
                                                         thumbnail: thumbnail, sourceRadius: radius)
        setClip(placement.frame, radius: placement.radius)
        shadow.alpha = thumbnail == nil ? 1 : 0
        reader.center = placement.contentCenter
        reader.transform = CGAffineTransform(scaleX: placement.scale, y: placement.scale)
    }

    private func setClip(_ frame: CGRect, radius: CGFloat) {
        shadow.frame = frame.insetBy(dx: -Self.shadowInset, dy: -Self.shadowInset)
        clip.center = CGPoint(x: frame.midX, y: frame.midY)
        clip.bounds = CGRect(origin: .zero, size: frame.size)
        clip.layer.cornerRadius = radius
    }

    func toggleZoom(at point: CGPoint, animated: Bool) {
        guard picture.image != nil else { return }
        if reader.zoomScale > 1.001 {
            reader.setZoomScale(1, animated: animated)
        } else {
            if !fullResolution { load(full: true) }
            let size = CGSize(width: bounds.width / 2, height: bounds.height / 2)
            reader.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                   width: size.width, height: size.height), animated: animated)
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        picture.image == nil ? nil : picture
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        if !fullResolution { load(full: true) }
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerPicture()
        updateZoomState()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        onFrameChange?()
    }

    private func updateZoomState() {
        let next = reader.zoomScale > 1.001
        guard next != enlarged else { return }
        enlarged = next
        onZoom?(next)
    }

    private func centerPicture() {
        let size = CGSize(width: naturalSize.width * reader.zoomScale, height: naturalSize.height * reader.zoomScale)
        picture.center = CGPoint(x: max(bounds.width, size.width) / 2, y: max(bounds.height, size.height) / 2)
        // Native pinch updates only the visible edges. Once filled, the clip is fixed.
        guard clip.bounds.width != min(bounds.width, size.width) ||
              clip.bounds.height != min(bounds.height, size.height) else { return }
        let frame = ScreenshotViewerLayout.readingFrame(in: bounds.size, size: size, anchorY: anchorY)
        setClip(frame, radius: ScreenshotViewerLayout.cornerRadius(for: frame.size))
        reader.center = CGPoint(x: frame.width / 2, y: frame.height / 2)
    }
}
