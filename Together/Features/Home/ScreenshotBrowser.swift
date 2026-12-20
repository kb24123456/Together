import SwiftData
import SwiftUI
import UIKit

// A transparent presentation keeps the original tab or overdue sheet in place.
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
            if let browser = host.browser {
                browser.stopViewing()
                browser.dismiss(animated: false)
            }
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
        host.browser?.stopViewing()
        host.browser?.dismiss(animated: false)
    }
}

final class ScreenshotBrowser: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    private let item: ScreenshotPeek
    private let container: ModelContainer
    private let finish: () -> Void
    private var index: Int { item.currentIndex }
    private var pages: [Int: ScreenshotPage] = [:]
    private let viewport = ScreenshotBackdropSource()
    private let backdrop = ScreenshotPeekBackdrop()
    private var backdropAnimator: UIViewPropertyAnimator?
    private var dragStartBlur: CGFloat = 1
    private var anchorY: CGFloat?
    private let stage = UIView()
    private let pagerClip = UIView()
    private let pager = ScreenshotPager()
    private var pageWidth: CGFloat { pager.bounds.width - ScreenshotViewerLayout.gap }
    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    private var transition = ScreenshotTransition()

    init(item: ScreenshotPeek, container: ModelContainer, finish: @escaping () -> Void) {
        self.item = item
        self.container = container
        self.finish = finish
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        viewport.anchor = view
        view.accessibilityViewIsModal = true
        view.addSubview(stage)
        // Clip neighbors at the screen edge during a drag, leaving the
        // reading margins available for the current picture's shadow.
        stage.addSubview(pagerClip)
        pagerClip.clipsToBounds = true
        pagerClip.addSubview(pager)
        pager.clipsToBounds = false
        pager.isUserInteractionEnabled = false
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
                let point = CGPoint(x: page.visibleFrame.midX, y: page.visibleFrame.midY)
                page.toggleZoom(at: page.picture.convert(point, from: page), animated: !reduceMotion)
                return true
            }
        ]
        pager.onClose = { [weak self] in self?.close() }
        pager.onStep = { [weak self] step in self?.move(by: step) }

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
        let source = sourceFrame
        configureViewport(source: source)
        open(from: reduceMotion ? nil : source)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil { stopViewing() }
    }

    func stopViewing() {
        _ = transition.close()
        if let animator = backdropAnimator, animator.state == .active { animator.stopAnimation(true) }
        backdropAnimator = nil
        backdrop.stop()
        for page in pages.values { page.cancel() }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        if transition.phase != .waiting { finish() }
    }

    private func configureViewport(source: CGRect?) {
        let rect = ScreenshotViewerLayout.viewport(in: view.safeAreaLayoutGuide.layoutFrame,
                                                   showsHeading: item.gallery != nil)
        anchorY = source.map { $0.midY - rect.minY }
        let opaque = UIAccessibility.isReduceTransparencyEnabled
        stage.frame = view.bounds
        pagerClip.frame = stage.bounds
        if opaque { view.insertSubview(backdrop, belowSubview: stage) }
        else { stage.insertSubview(backdrop, belowSubview: pagerClip) }
        pager.frame = CGRect(x: rect.minX, y: rect.minY, width: rect.width + ScreenshotViewerLayout.gap,
                             height: max(1, rect.height))
        pager.contentSize = CGSize(width: pager.bounds.width * CGFloat(item.ids.count), height: pager.bounds.height)
        pager.contentOffset.x = CGFloat(index) * pager.bounds.width
        updatePages(includeNeighbors: false)
        backdrop.prepare(in: view.bounds, picture: pictureFrame ?? rect, reduceTransparency: opaque,
                         clearAbove: item.gallery == nil ? nil : rect.minY)
    }

    // Keep at most the current image and one neighbor on either side. No scroll observation.
    private func updatePages(includeNeighbors: Bool = true) {
        let range = ScreenshotViewerLayout.neighbors(of: index, count: item.ids.count)
        for key in pages.keys where !range.contains(key) {
            let old = pages.removeValue(forKey: key)
            old?.cancel()
            old?.removeFromSuperview()
        }
        let candidates = includeNeighbors ? [index, index - 1, index + 1] : [index]
        for key in candidates where range.contains(key) && pages[key] == nil {
            let frame = CGRect(x: CGFloat(key) * pager.bounds.width, y: 0,
                               width: pageWidth, height: pager.bounds.height)
            let id = item.ids[key]
            let preview = key == item.initialIndex ? item.thumbnail : item.gallery?.registry.visibleTiles[id]?.image
            let page = ScreenshotPage(frame: frame, scale: view.traitCollection.displayScale, anchorY: anchorY, id: id,
                                      preview: preview, container: container)
            page.onFrameChange = { [weak self] in
                guard let self, key == index, transition.phase == .reading else { return }
                refocusBackground()
            }
            page.onZoom = { [weak self] active in
                guard let self, key == index, transition.phase == .reading else { return }
                withAnimation(.easeInOut(duration: reduceMotion ? 0.1 : 0.18)) {
                    self.item.zoomed = active
                }
            }
            pages[key] = page
            pager.addSubview(page)
        }
        pager.current = pages[index]
        if let heading = item.heading {
            let position = item.ids.count > 1 ? "，第\(index + 1)张，共\(item.ids.count)张" : ""
            pager.accessibilityValue = "\(heading.title)，\(heading.subtitle)\(position)"
        } else {
            pager.accessibilityValue = nil
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        item.paging = true
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { settle() }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }

    private func settle() {
        defer { item.paging = false }
        guard transition.phase == .reading, pager.bounds.width > 0 else { return }
        let next = Int((pager.contentOffset.x / pager.bounds.width).rounded())
        guard item.ids.indices.contains(next), next != index else { return }
        pager.current?.reset()
        item.settle(at: next)
        updatePages()
        refocusBackground()
    }

    private func refocusBackground() {
        guard let pictureFrame else { return }
        backdrop.fitMasks(to: pictureFrame)
        UIView.animate(withDuration: reduceMotion ? 0 : 0.18, delay: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
            self.backdrop.focus(on: pictureFrame)
        }
    }

    private func move(by step: Int) {
        guard transition.phase == .reading, !item.paging, !item.zoomed, item.ids.indices.contains(index + step) else { return }
        item.paging = true
        pager.setContentOffset(CGPoint(x: CGFloat(index + step) * pager.bounds.width, y: 0), animated: !reduceMotion)
        if reduceMotion { settle() }
    }

    private var sourceFrame: CGRect? {
        guard let source = item.currentSource, let frame = viewport.frame(of: source),
              frame.intersects(view.safeAreaLayoutGuide.layoutFrame) else { return nil }
        return frame
    }

    private var pictureFrame: CGRect? {
        guard let page = pager.current else { return nil }
        let frame = page.visibleFrame.isEmpty ? page.bounds : page.visibleFrame
        return page.convert(frame, to: stage)
    }

    private func focusBackground() {
        if let pictureFrame { backdrop.focus(on: pictureFrame) }
    }

    private func place(_ page: ScreenshotPage, at source: CGRect) {
        // The stage returns to the identity transform when a drag commits.
        page.place(at: page.convert(source, from: stage), radius: item.radius(for: source.size))
        backdrop.focus(on: source)
    }

    private func open(from source: CGRect?) {
        guard let page = pager.current else { finish(); return }
        guard transition.open() else { return }
        if let source {
            place(page, at: source)
        } else {
            page.alpha = 0
            focusBackground()
        }
        let expanding = source != nil
        // UIKit can still have animations disabled inside an unanimated presentation.
        if UIView.areAnimationsEnabled {
            animateOpening(page, expanding: expanding)
        } else {
            Task { @MainActor [weak self] in self?.animateOpening(page, expanding: expanding) }
        }
    }

    private func animateOpening(_ page: ScreenshotPage, expanding: Bool) {
        guard transition.phase == .opening, view.window != nil else { return }
        let duration = ScreenshotTransition.duration(opening: true, fadeOnly: !expanding)
        // The field expands with the photo. Dismissal scrubs just this one transform.
        backdrop.activate(expanding: expanding)
        let animator = UIViewPropertyAnimator(duration: duration, dampingRatio: 1) { [backdrop] in
            backdrop.reveal()
        }
        animator.pausesOnCompletion = true
        backdropAnimator = animator
        animator.startAnimation()
        UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: 1,
                       initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            page.place()
            self.focusBackground()
            page.alpha = 1
        } completion: { [weak self] _ in
            guard let self, transition.didOpen(), view.window != nil else { return }
            pager.isUserInteractionEnabled = true
            updatePages()
            UIAccessibility.post(notification: .screenChanged, argument: pager)
        }
    }

    private func resumeBackdrop(closing: Bool, duration: TimeInterval) {
        guard let animator = backdropAnimator, animator.state == .active else { return }
        if animator.isRunning { animator.pauseAnimation() }
        animator.isReversed = closing
        animator.continueAnimation(withTimingParameters: UICubicTimingParameters(animationCurve: .easeOut),
                                   durationFactor: duration / animator.duration)
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    @objc private func close() { dismissImage() }

    private func dismissImage(velocity: CGFloat = 0) {
        guard transition.acceptsInput else { return }
        if item.paging || pager.isDecelerating || pager.isDragging {
            // Freeze a partial swipe where it is instead of snapping to a page boundary.
            pager.isPagingEnabled = false
            pager.stopScrollingAndZooming()
            settle()
        }
        guard transition.close(), let page = pager.current else { return }
        HomeInteractionFeedback.selection()
        pager.isUserInteractionEnabled = false
        for candidate in pages.values {
            candidate.cancel()
            if candidate !== page, !pager.bounds.intersects(candidate.frame) { candidate.isHidden = true }
        }
        let destination = reduceMotion || page.picture.image == nil ? nil : sourceFrame
        let duration = ScreenshotTransition.duration(opening: false, fadeOnly: destination == nil)
        let distance = (destination?.midY ?? 0) - page.convert(page.visibleFrame, to: view).midY
        let speed = abs(distance) > 20 ? min(6, max(-3, velocity / distance)) : 0
        if destination == nil && backdrop.usesMaterial {
            if let animator = backdropAnimator, animator.isRunning { animator.pauseAnimation() }
            backdrop.fadeOut(duration: duration)
        } else {
            resumeBackdrop(closing: true, duration: duration)
        }
        UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: 1,
                       initialSpringVelocity: speed, options: [.beginFromCurrentState]) {
            for other in self.pages.values where other !== page { other.alpha = 0 }
            if let destination {
                self.stage.transform = .identity
                self.place(page, at: destination)
            } else {
                self.pager.alpha = 0
            }
        } completion: { [weak self] _ in
            guard let self, view.window != nil else { return }
            finish()
        }
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let tap = gesture as? UITapGestureRecognizer, tap.numberOfTapsRequired == 2 else { return true }
        guard transition.phase == .reading, let page = pager.current else { return false }
        return page.visibleFrame.contains(touch.location(in: page))
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard transition.acceptsInput else { return false }
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: view)
        return !pager.isDecelerating && pager.current?.drag(velocity) == .dismiss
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
            if let animator = backdropAnimator {
                if pan.state == .began {
                    if animator.isRunning { animator.pauseAnimation() }
                    dragStartBlur = animator.fractionComplete
                }
                animator.fractionComplete = dragStartBlur * (1 - progress)
            }
        case .ended where ScreenshotViewerLayout.shouldDismiss(distance: delta.y, speed: pan.velocity(in: view).y):
            dismissImage(velocity: pan.velocity(in: view).y)
        case .ended, .cancelled, .failed:
            guard !reduceMotion else { return }
            resumeBackdrop(closing: false, duration: 0.22)
            UIView.animate(withDuration: 0.22, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.stage.transform = .identity
            }
        default: break
        }
    }
}
