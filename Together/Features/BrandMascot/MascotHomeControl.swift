import SwiftUI
import UIKit

/// The 44 pt control stays in the navigation bar. The larger drawing remains
/// non-interactive, including during transfers between navigation surfaces.
struct MascotHomeControl: UIViewRepresentable {
    let session: MascotPlaybackSession
    let onContact: () -> Void
    let invite: () -> Void
    let openTheatre: () -> Void

    func makeUIView(context: Context) -> ContactControl { ContactControl(frame: .zero) }

    func updateUIView(_ control: ContactControl, context: Context) {
        control.session = session
        control.onContact = onContact
        control.invite = invite
        control.openTheatre = openTheatre
        control.accessibilityHint = session.animationAllowed
            ? "激活后打招呼。更多操作可以叩叩、藏心或打开小球剧场。"
            : "打开小球剧场"
        control.accessibilityCustomActions = session.animationAllowed ? [
            UIAccessibilityCustomAction(name: "打开小球剧场") { [weak control] _ in
                control?.openTheatre?()
                return true
            },
            UIAccessibilityCustomAction(name: "叩叩") { [weak control] _ in
                control?.activate(.knock) == true
            },
            UIAccessibilityCustomAction(name: "藏心") { [weak control] _ in
                control?.activate(.heart) == true
            }
        ] : []
    }

    static func dismantleUIView(_ control: ContactControl, coordinator: ()) { control.cancel() }

    final class ContactControl: UIControl {
        weak var session: MascotPlaybackSession?
        var onContact: (() -> Void)?
        var invite: (() -> Void)?
        var openTheatre: (() -> Void)?
        private let id = UUID()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = true
            accessibilityTraits = .button
            accessibilityIdentifier = "together.home.mascot"
            accessibilityLabel = "小球"
        }

        required init?(coder: NSCoder) { nil }

        override func accessibilityActivate() -> Bool { activate(nil) }

        fileprivate func activate(_ reply: MascotIdleExpression?) -> Bool {
            guard let session, reply == nil || session.animationAllowed,
                  session.press(.zero, from: id, began: true) else { return false }
            onContact?()
            guard session.release(from: id, cancelled: false, reply: reply) else { return false }
            if reply == nil { reveal() }
            return true
        }

        private func location(_ touch: UITouch) -> SIMD2<Float> {
            let p = touch.location(in: self)
            return SIMD2(Float(p.x - bounds.midX), Float(p.y - bounds.midY)) / 20
        }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            guard session?.press(location(touch), from: id, began: true) == true else { return false }
            onContact?()
            return true
        }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            session?.press(location(touch), from: id, began: false) == true
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            guard let touch, bounds.insetBy(dx: -6, dy: -6).contains(touch.location(in: self)) else {
                cancel()
                return
            }
            if session?.release(from: id, cancelled: false) == true { reveal() }
        }

        override func cancelTracking(with event: UIEvent?) { cancel() }

        func cancel() { session?.release(from: id, cancelled: true) }

        private func reveal() {
            if session?.animationAllowed == true { invite?() } else { openTheatre?() }
        }
    }
}

/// Receives the page's raw touch stream without ever claiming a gesture.
/// Buttons, row pans, scrolling and system navigation keep their own arbitration.
struct MascotPageObservation: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let activity: () -> Void
    let dragging: (Bool) -> Void
    let look: (SIMD2<Float>) -> Void

    func makeUIGestureRecognizer(context: Context) -> Observer {
        let observer = Observer()
        observer.cancelsTouchesInView = false
        observer.delaysTouchesBegan = false
        observer.delaysTouchesEnded = false
        updateUIGestureRecognizer(observer, context: context)
        return observer
    }

    func updateUIGestureRecognizer(_ observer: Observer, context: Context) {
        observer.page = self
        observer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ observer: Observer, context: Context) {}

    final class Observer: UIGestureRecognizer {
        fileprivate var page: MascotPageObservation?
        private var start: CGPoint?
        private var dragging = false

        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard start == nil, touches.count == 1 else { finish(); return }
            start = touches.first?.location(in: nil)
            page?.activity()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let start, let point = touches.first?.location(in: nil) else { return }
            let dx = point.x - start.x, dy = point.y - start.y
            if !dragging {
                guard dx * dx + dy * dy >= 100 else { return }
                dragging = true
                page?.dragging(true)
            }
            let x = Float(max(-1, min(0.18, dx / 160 - 0.52)))
            let y = Float(max(-1, min(0.18, -dy / 175 - 0.54)))
            page?.look(SIMD2(x, y))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish() }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish() }

        private func finish() {
            if dragging { page?.dragging(false) }
            dragging = false
            start = nil
            state = .failed
        }

        override func reset() {
            super.reset()
            start = nil
            dragging = false
        }
    }
}
