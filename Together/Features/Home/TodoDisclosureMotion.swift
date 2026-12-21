import SwiftUI

enum TodoDisclosureMotion {
    static let openDuration = 0.50
    static let closeDuration = 0.40
    static let footerLead = 0.05

    static func animation(opening: Bool) -> Animation {
        let motion = Animation.smooth(duration: opening ? openDuration : closeDuration, extraBounce: 0)
        // Give the footer a head start while the full row is still visible.
        return opening ? motion : motion.delay(footerLead)
    }

    // Taller bodies uncover the footer later. Bound the adjustment so a
    // long checklist never causes an unbounded delay or needs measurement.
    static func focusDuration(subtaskCount: Int) -> Double {
        openDuration + Double(min(6, max(0, subtaskCount)) - 3) * 0.04
    }

    static func footerAnimation(opening: Bool, subtaskCount: Int) -> Animation {
        opening
            ? .timingCurve(0.54, 0, 0.65, 1, duration: focusDuration(subtaskCount: subtaskCount))
            : .easeOut(duration: 0.135)
    }
}

// Give the blur room on all sides without changing the row's layout.
struct TodoDisclosureMask: ViewModifier {
    let expanded: Bool
    private let feather: CGFloat = 14
    private let overlap: CGFloat = 1

    func body(content: Content) -> some View {
        let height = feather + overlap
        let stop = overlap / height
        content
            .padding(feather)
            .mask {
                // Overlap opaque ends so fractional positions cannot open
                // antialiased seams between the ramps and the solid center.
                VStack(spacing: -overlap) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top,
                                   endPoint: UnitPoint(x: 0.5, y: 1 - stop))
                        .frame(height: height)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: UnitPoint(x: 0.5, y: stop),
                                   endPoint: .bottom)
                        .frame(height: height)
                }
                .padding(.top, expanded ? 0 : feather)
                // Use the empty space below the 34pt pills, inside the 44pt target.
                .padding(.bottom, expanded ? 4 : feather)
            }
            .padding(-feather)
    }
}

// Two native blur groups regardless of subtask count.
private struct TodoReveal: ViewModifier {
    let hidden: Bool
    let footer: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let blur = hidden && !reduceTransparency && contrast != .increased
        content
            .blur(radius: blur ? (footer ? 6 : 5) : 0)
            .opacity(hidden ? 0 : 1)
            .offset(y: hidden && !footer ? -8 : 0)
    }
}

extension AnyTransition {
    static func todoDisclosure(footer: Bool = false) -> AnyTransition {
        .modifier(
            active: TodoReveal(hidden: true, footer: footer),
            identity: TodoReveal(hidden: false, footer: footer)
        )
    }

    // Let the summary vacate the first subtask's space before it is revealed.
    static var todoSummary: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: 0.12).delay(0.17 + TodoDisclosureMotion.footerLead)),
            removal: .opacity.animation(.easeOut(duration: 0.09))
        )
    }
}
