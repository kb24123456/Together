import SwiftUI

enum TodoDisclosureMotion {
    static let openDuration = 0.50
    static let closeDuration = 0.40

    static func animation(opening: Bool) -> Animation {
        .smooth(duration: opening ? openDuration : closeDuration, extraBounce: 0)
    }
}

// SwiftUI interpolates the built-in effects together with the row bounds.
// No per-frame environment updates or individual blur passes for subtasks.
private struct TodoReveal: ViewModifier {
    let hidden: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .blur(radius: hidden && !reduceTransparency && contrast != .increased ? 5 : 0)
            .opacity(hidden ? 0 : 1)
            .offset(y: hidden ? -8 : 0)
            .clipShape(Rectangle().scale(x: 1, y: hidden ? 0 : 1, anchor: .top))
    }
}

extension AnyTransition {
    static var todoDisclosure: AnyTransition {
        .modifier(active: TodoReveal(hidden: true), identity: TodoReveal(hidden: false))
    }

    // Let the summary vacate the first subtask's space before it is revealed.
    static var todoSummary: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: 0.12).delay(0.17)),
            removal: .opacity.animation(.easeOut(duration: 0.09))
        )
    }
}
