import SwiftUI
import UIKit

/// The 44 pt control stays in the navigation bar. The larger drawing remains
/// non-interactive, including during transfers between navigation surfaces.
struct MascotHomeControl: UIViewRepresentable {
    let session: MascotPlaybackSession
    let invite: () -> Void
    let openTheatre: () -> Void

    func makeUIView(context: Context) -> ContactControl { ContactControl(frame: .zero) }

    func updateUIView(_ control: ContactControl, context: Context) {
        control.session = session
        control.invite = invite
        control.openTheatre = openTheatre
        control.accessibilityHint = session.animationAllowed
            ? "轻点打招呼。更多操作可以叩叩、藏心或打开小球剧场。"
            : "打开小球剧场"
        control.accessibilityCustomActions = session.animationAllowed ? [
            UIAccessibilityCustomAction(name: "打开小球剧场") { [weak control] _ in
                control?.openTheatre?()
                return true
            },
            UIAccessibilityCustomAction(name: "叩叩") { [weak control] _ in
                control?.session?.controller.answerContact(.knock) == true
            },
            UIAccessibilityCustomAction(name: "藏心") { [weak control] _ in
                control?.session?.controller.answerContact(.heart) == true
            }
        ] : []
    }

    static func dismantleUIView(_ control: ContactControl, coordinator: ()) { control.cancel() }

    final class ContactControl: UIControl {
        weak var session: MascotPlaybackSession?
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

        override func accessibilityActivate() -> Bool {
            session?.press(.zero, from: id, began: true)
            session?.release(from: id, cancelled: false)
            reveal()
            return true
        }

        private func location(_ touch: UITouch) -> SIMD2<Float> {
            let p = touch.location(in: self)
            return SIMD2(Float(p.x - bounds.midX), Float(p.y - bounds.midY)) / 20
        }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            session?.press(location(touch), from: id, began: true)
            return true
        }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            session?.press(location(touch), from: id, began: false)
            return true
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            guard let touch, bounds.insetBy(dx: -6, dy: -6).contains(touch.location(in: self)) else {
                cancel()
                return
            }
            session?.release(from: id, cancelled: false)
            reveal()
        }

        override func cancelTracking(with event: UIEvent?) { cancel() }

        func cancel() { session?.release(from: id, cancelled: true) }

        private func reveal() {
            if session?.animationAllowed == true { invite?() } else { openTheatre?() }
        }
    }
}
