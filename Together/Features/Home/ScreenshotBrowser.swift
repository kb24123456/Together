import SwiftData
import SwiftUI
import UIKit

// Present above the navigation bar and the overdue sheet without tearing down their scroll views.
struct ScreenshotPresenter: UIViewControllerRepresentable {
    @Binding var selection: ScreenshotPeek?
    let container: ModelContainer

    final class Host: UIViewController {
        weak var browser: ScreenshotBrowser?
    }

    func makeUIViewController(context: Context) -> Host {
        let host = Host()
        host.view.backgroundColor = .clear
        return host
    }

    func updateUIViewController(_ host: Host, context: Context) {
        guard let selection else {
            host.browser?.dismiss(animated: false)
            host.browser = nil
            return
        }
        guard host.browser == nil, host.view.window != nil else { return }
        let browser = ScreenshotBrowser(item: selection, container: container) { [binding = $selection] in
            if binding.wrappedValue?.id == selection.id { binding.wrappedValue = nil }
        }
        browser.modalPresentationStyle = .overFullScreen
        host.browser = browser
        host.present(browser, animated: false)
    }

    static func dismantleUIViewController(_ host: Host, coordinator: ()) {
        host.browser?.dismiss(animated: false)
    }
}

final class ScreenshotBrowser: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    private let item: ScreenshotPeek
    private let container: ModelContainer
    private let finish: () -> Void
    private var index: Int
    private var pages: [Int: ScreenshotPage] = [:]
    private let viewport = ScreenshotBackdropSource()
    private let backdrop = UIView()
    private let stage = UIView()
    private let pager = ScreenshotPager()
    private let closeButton = UIButton(type: .system)
    private let counter = UILabel()
    private let crop = UIView()
    private let flight = UIImageView()
    private var pageWidth: CGFloat { pager.bounds.width - ScreenshotViewerLayout.gap }
    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    private var transition = ScreenshotTransition()

    init(item: ScreenshotPeek, container: ModelContainer, finish: @escaping () -> Void) {
        self.item = item
        self.container = container
        self.finish = finish
        index = item.initialIndex
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        viewport.anchor = view
        view.accessibilityViewIsModal = true
        backdrop.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? .black : .white }
        backdrop.alpha = 0
        view.addSubview(backdrop)
        view.addSubview(stage)
        stage.addSubview(pager)
        stage.addSubview(crop)
        crop.clipsToBounds = true
        crop.layer.cornerCurve = .continuous
        crop.addSubview(flight)
        pager.contentInsetAdjustmentBehavior = .never
        pager.isPagingEnabled = true
        pager.alwaysBounceHorizontal = item.ids.count > 1
        pager.showsHorizontalScrollIndicator = false
        pager.scrollsToTop = false
        pager.delegate = self
        pager.isAccessibilityElement = true
        pager.accessibilityTraits = item.ids.count > 1 ? [.image, .adjustable] : [.image, .button]
        pager.accessibilityLabel = "待办截图"
        pager.accessibilityHint = item.ids.count > 1 ? "上下轻扫切换截图，轻点两下关闭" : "轻点两下关闭"
        pager.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "放大或还原") { [weak self] _ in
                guard let self, let page = pager.current else { return false }
                let point = CGPoint(x: page.bounds.midX, y: page.bounds.midY)
                page.toggleZoom(at: page.picture.convert(point, from: page), animated: !reduceMotion)
                return true
            }
        ]
        pager.onClose = { [weak self] in self?.close() }
        pager.onStep = { [weak self] step in self?.move(by: step) }
        closeButton.configuration = .glass()
        closeButton.configuration?.image = UIImage(systemName: "xmark")
        closeButton.configuration?.cornerStyle = .capsule
        closeButton.tintColor = .label
        closeButton.accessibilityLabel = "关闭截图"
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        closeButton.alpha = 0
        view.addSubview(closeButton)
        counter.font = .preferredFont(forTextStyle: .subheadline)
        counter.adjustsFontForContentSizeCategory = true
        counter.textAlignment = .center
        counter.textColor = .secondaryLabel
        counter.isAccessibilityElement = false
        counter.alpha = 0
        view.addSubview(counter)

        let single = UITapGestureRecognizer(target: self, action: #selector(close))
        let double = UITapGestureRecognizer(target: self, action: #selector(zoom(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        let vertical = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
        vertical.maximumNumberOfTouches = 1
        for gesture in [single, double, vertical] {
            gesture.delegate = self
            view.addGestureRecognizer(gesture)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard transition.phase == .waiting else { return }
        configureViewport()
        open()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        for page in pages.values { page.cancel() }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        if transition.phase != .waiting { finish() }
    }

    private func configureViewport() {
        let safe = view.safeAreaLayoutGuide.layoutFrame
        backdrop.frame = view.bounds
        stage.frame = view.bounds
        closeButton.frame = CGRect(x: safe.minX + 16, y: safe.minY, width: 44, height: 44)
        counter.frame = CGRect(x: safe.minX + 68, y: safe.minY, width: max(0, safe.width - 136), height: 44)
        pager.frame = CGRect(x: safe.minX, y: safe.minY + 48,
                             width: safe.width + ScreenshotViewerLayout.gap, height: max(1, safe.height - 48))
        pager.contentSize = CGSize(width: pager.bounds.width * CGFloat(item.ids.count), height: pager.bounds.height)
        pager.contentOffset.x = CGFloat(index) * pager.bounds.width
        updatePages()
    }

    // Keep at most the current image and one neighbor on either side. No scroll observation.
    private func updatePages() {
        let range = ScreenshotViewerLayout.neighbors(of: index, count: item.ids.count)
        for key in pages.keys where !range.contains(key) {
            let old = pages.removeValue(forKey: key)
            old?.cancel()
            old?.removeFromSuperview()
        }
        for key in [index, index - 1, index + 1] where range.contains(key) && pages[key] == nil {
            let frame = CGRect(x: CGFloat(key) * pager.bounds.width, y: 0,
                               width: pageWidth, height: pager.bounds.height)
            let page = ScreenshotPage(frame: frame, scale: view.traitCollection.displayScale, id: item.ids[key],
                                      preview: key == item.initialIndex ? item.thumbnail : nil, container: container)
            pages[key] = page
            pager.addSubview(page)
        }
        pager.current = pages[index]
        pager.accessibilityValue = "第\(index + 1)张，共\(item.ids.count)张"
        counter.text = "\(index + 1) / \(item.ids.count)"
    }

    private func showCount() {
        guard item.ids.count > 1 else { return }
        counter.layer.removeAllAnimations()
        counter.alpha = 1
        UIView.animate(withDuration: 0.18, delay: 1.25, options: [.allowUserInteraction]) {
            self.counter.alpha = 0
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { settle() }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }

    private func settle() {
        guard transition.phase == .reading else { return }
        let next = Int((pager.contentOffset.x / pager.bounds.width).rounded())
        guard item.ids.indices.contains(next), next != index else { return }
        pager.current?.reset()
        index = next
        updatePages()
        showCount()
        item.currentID = item.ids[index]
        if sourceFrame == nil { item.gallery?.reveal(item.currentID) }
    }

    private func move(by step: Int) {
        guard transition.phase == .reading, item.ids.indices.contains(index + step) else { return }
        pager.setContentOffset(CGPoint(x: CGFloat(index + step) * pager.bounds.width, y: 0), animated: !reduceMotion)
        if reduceMotion { settle() }
    }

    private var sourceFrame: CGRect? {
        guard let tile = item.currentSource, let frame = viewport.frame(of: tile),
              frame.intersects(view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 0, dy: 62)) else { return nil }
        return frame
    }

    // A single image layer travels between two clips. UIKit submits bounds, position,
    // cornerRadius and opacity endpoints to Core Animation; no frame callback or list snapshot.
    private func place(in rect: CGRect, image: CGRect, radius: CGFloat) {
        crop.bounds = CGRect(origin: .zero, size: rect.size)
        crop.center = CGPoint(x: rect.midX, y: rect.midY)
        crop.layer.cornerRadius = radius
        flight.frame = image.offsetBy(dx: -rect.minX, dy: -rect.minY)
    }

    private func placeAtSource(_ rect: CGRect) {
        guard let image = flight.image else { return }
        place(in: rect, image: ScreenshotViewerLayout.aspectFill(image.size, in: rect), radius: item.sourceRadius)
    }

    private func placeAtPage(_ page: ScreenshotPage) {
        let image = page.picture.convert(page.picture.bounds, to: stage)
        let visible = image.intersection(page.convert(page.bounds, to: stage))
        place(in: visible.isEmpty ? image : visible, image: image, radius: 0)
    }

    private func open() {
        guard let page = pager.current else { finish(); return }
        guard transition.open() else { return }
        flight.image = item.thumbnail
        pager.isHidden = true
        let source = reduceMotion ? nil : sourceFrame
        if let frame = source {
            placeAtSource(frame)
        } else {
            placeAtPage(page)
            crop.alpha = 0
        }
        let duration = ScreenshotTransition.duration(opening: true, fadeOnly: source == nil)
        // A non-animated modal presentation can temporarily disable UIKit animations.
        if UIView.areAnimationsEnabled {
            animateOpening(page, duration: duration)
        } else {
            DispatchQueue.main.async { [weak self] in self?.animateOpening(page, duration: duration) }
        }
    }

    private func animateOpening(_ page: ScreenshotPage, duration: TimeInterval) {
        guard transition.phase == .opening, view.window != nil else { return }
        UIView.animate(withDuration: min(0.20, duration), delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
            self.backdrop.alpha = 1
        }
        UIView.animate(withDuration: 0.12, delay: max(0, duration - 0.12), options: [.allowUserInteraction]) {
            self.closeButton.alpha = 1
        }
        UIView.animate(withDuration: duration, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
            self.placeAtPage(page)
            self.crop.alpha = 1
        } completion: { [weak self] _ in
            guard let self, transition.didOpen() else { return }
            pager.isHidden = false
            crop.isHidden = true
            flight.image = nil
            showCount()
            UIAccessibility.post(notification: .screenChanged, argument: closeButton)
        }
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    @objc private func close() { dismissImage() }

    private func dismissImage(velocity: CGFloat = 0) {
        guard transition.acceptsInput else { return }
        if pager.isDecelerating || pager.isDragging {
            pager.setContentOffset(pager.contentOffset, animated: false)
            settle()
        }
        let destination = sourceFrame
        let fly = !reduceMotion && destination != nil && pager.current?.picture.image != nil
        if transition.phase == .reading, fly, let page = pager.current {
            flight.image = page.picture.image
            placeAtPage(page)
            crop.isHidden = false
            pager.isHidden = true
        }
        guard transition.close() else { return }
        HomeInteractionFeedback.selection()
        counter.layer.removeAllAnimations()
        counter.alpha = 0
        let duration = ScreenshotTransition.duration(opening: false, fadeOnly: !fly)
        let distance = (destination?.midY ?? 0) - crop.center.y - stage.transform.ty
        let speed = fly && abs(distance) > 20 ? min(6, max(-3, velocity / distance)) : 0
        UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: 1,
                       initialSpringVelocity: speed, options: [.beginFromCurrentState]) {
            self.backdrop.alpha = 0
            self.closeButton.alpha = 0
            if fly, let destination {
                self.stage.transform = .identity
                self.placeAtSource(destination)
            } else {
                self.stage.alpha = 0
            }
        } completion: { [weak self] _ in self?.finish() }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view?.isDescendant(of: closeButton) != true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard transition.acceptsInput else { return false }
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        return !pager.isDecelerating && pager.current?.drag(pan.velocity(in: view)) == .dismiss
    }

    @objc private func zoom(_ tap: UITapGestureRecognizer) {
        guard transition.phase == .reading, !pager.isDecelerating, let page = pager.current else { return }
        page.toggleZoom(at: tap.location(in: page.picture), animated: !reduceMotion)
    }

    @objc private func drag(_ pan: UIPanGestureRecognizer) {
        guard transition.acceptsInput else { return }
        let delta = pan.translation(in: view)
        switch pan.state {
        case .began, .changed:
            guard !reduceMotion else { return }
            let progress = min(1, abs(delta.y) / 240)
            let scale = 1 - 0.22 * progress
            stage.transform = CGAffineTransform(translationX: delta.x, y: delta.y).scaledBy(x: scale, y: scale)
            backdrop.alpha = 1 - progress
            closeButton.alpha = 1 - progress
        case .ended where ScreenshotViewerLayout.shouldDismiss(distance: delta.y, speed: pan.velocity(in: view).y):
            dismissImage(velocity: pan.velocity(in: view).y)
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.22, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.stage.transform = .identity
                self.backdrop.alpha = 1
                self.closeButton.alpha = 1
            }
        default: break
        }
    }
}
