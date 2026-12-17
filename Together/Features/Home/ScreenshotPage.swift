import SwiftData
import UIKit

// The native scroll views own momentum, paging, pinching and rubber banding.
// Decide the axis once when each recognizer begins, never in scrollViewDidScroll.
final class ScreenshotPager: UIScrollView {
    weak var current: ScreenshotPage?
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

final class ScreenshotPage: UIScrollView, UIScrollViewDelegate {
    let picture = UIImageView()
    var onZoom: ((Bool) -> Void)?
    private var enlarged = false
    private var loading: Task<Void, Never>?
    private let status = UILabel()
    private let id: UUID
    private let container: ModelContainer
    private let pixels: CGSize
    private var naturalSize = CGSize.zero
    private var fullResolution = false

    init(frame: CGRect, scale: CGFloat, id: UUID, preview: UIImage?, container: ModelContainer) {
        pixels = CGSize(width: frame.width * scale, height: frame.height * scale)
        self.id = id
        self.container = container
        super.init(frame: frame)
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        maximumZoomScale = 5
        scrollsToTop = false
        delegate = self
        addSubview(picture)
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
    }

    private func display(_ image: UIImage) {
        status.isHidden = true
        picture.image = image
        // A late decode must not reset a pinch or a long document's reading position.
        if naturalSize == .zero {
            naturalSize = ScreenshotViewerLayout.fittedSize(image.size, in: bounds.size)
            picture.bounds = CGRect(origin: .zero, size: naturalSize)
            contentSize = naturalSize
            centerPicture()
        }
    }

    func reset() {
        setZoomScale(1, animated: false)
        setContentOffset(.zero, animated: false)
        centerPicture()
        updateZoomState()
    }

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

    func toggleZoom(at point: CGPoint, animated: Bool) {
        guard picture.image != nil else { return }
        if zoomScale > 1.001 {
            setZoomScale(1, animated: animated)
        } else {
            if !fullResolution { load(full: true) }
            let size = CGSize(width: bounds.width / 2, height: bounds.height / 2)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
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

    private func updateZoomState() {
        let next = zoomScale > 1.001
        guard next != enlarged else { return }
        enlarged = next
        onZoom?(next)
    }

    private func centerPicture() {
        picture.center = CGPoint(x: max(bounds.width, naturalSize.width * zoomScale) / 2,
                                 y: max(bounds.height, naturalSize.height * zoomScale) / 2)
    }
}
