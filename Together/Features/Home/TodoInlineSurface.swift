import SwiftUI

private struct TodoClockMotion: View {
    @State private var windUp = false

    var body: some View {
        KeyframeAnimator(initialValue: 0.0, trigger: windUp) { progress in
            TodoElapsedClock(progress: progress)
        } keyframes: { _ in
            MoveKeyframe(0)
            LinearKeyframe(0, duration: TodoDisclosureMotion.openDuration * 0.5)
            LinearKeyframe(1, duration: 0.78)
        }
        .onAppear { windUp.toggle() }
    }
}

enum TodoInlineLayout {
    static let edgeInset: CGFloat = 16
    static let cornerRadius = edgeInset + TaskAttributeToolbarMetrics.labelHeight / 2
    static let hitSlop = (TaskAttributeToolbarMetrics.rowHeight - TaskAttributeToolbarMetrics.labelHeight) / 2
    static let verticalInset = edgeInset - hitSlop
}

struct TodoInlineSurface: ViewModifier {
    let expanded: Bool
    let route: TaskDetailRoute
    let transition: Namespace.ID

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.displayScale) private var displayScale

    private static let outline = RoundedRectangle(cornerRadius: TodoInlineLayout.cornerRadius, style: .continuous)

    // Punch out the entire interior before fading, even when the fill is transparent.
    static var outerShadow: some View {
        outline.fill(.black)
            .blur(radius: 12)
            .offset(y: 4)
            .overlay { outline.fill(.black).blendMode(.destinationOut) }
            .compositingGroup()
    }

    func body(content: Content) -> some View {
        let strong = reduceTransparency || contrast == .increased
        content
            .background {
                if expanded {
                    Self.outline.fill(AppTheme.colors.surface)
                        .overlay {
                            Self.outline.strokeBorder(AppTheme.colors.title.opacity(strong ? 0.44 : 0.10),
                                                      lineWidth: strong ? 1 : 1 / displayScale)
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            .matchedTransitionSource(id: route, in: transition) {
                $0.clipShape(RoundedRectangle(cornerRadius: expanded ? TodoInlineLayout.cornerRadius : 0,
                                             style: .continuous))
            }
            // The Zoom source clips any shadow inside it.
            .background {
                // The disclosure transaction keeps the outgoing decoration
                // through the fade. Resting compact rows have no blur group.
                if expanded && !strong {
                    Self.outerShadow
                        .opacity(scheme == .dark ? 0.22 : 0.065)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
    }
}

struct TodoElapsedTime: View {
    let createdAt: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var diameter = 18.0

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if reduceMotion {
                    TodoElapsedClock(progress: 1)
                } else {
                    TodoClockMotion()
                }
            }
            .scaleEffect(diameter / 18)
            .frame(width: diameter, height: diameter)
            .accessibilityHidden(true)

            TimelineView(.everyMinute) { context in
                Text(Self.label(since: createdAt, now: context.date))
                    .font(.caption.monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(createdAt.formatted(date: .abbreviated, time: .shortened)))
    }

    static func label(since start: Date, now: Date) -> String {
        guard now.timeIntervalSince(start) >= 60 else { return "刚刚创建" }
        return "创建至今 " + TaskLifecycleFormatting.relativeDuration(since: start, referenceDate: now)
    }
}

/// A little alarm clock winds up, hops once and blinks as it lands.
struct TodoElapsedClock: View {
    let progress: Double

    var body: some View {
        let hop = sin(.pi * min(1, max(0, (progress - 0.20) / 0.50)))
        let blink = max(0, 1 - abs(progress - 0.72) / 0.07)
        let wind = sin(2 * .pi * min(1, max(0, (progress - 0.08) / 0.62)))
        let stroke = StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
        ZStack {
            Circle().stroke(style: stroke).frame(width: 17, height: 17)
            Path { path in
                path.move(to: CGPoint(x: 2, y: 6))
                path.addQuadCurve(to: CGPoint(x: 7, y: 2), control: CGPoint(x: 3, y: 2.5))
                path.move(to: CGPoint(x: 17, y: 2))
                path.addQuadCurve(to: CGPoint(x: 22, y: 6), control: CGPoint(x: 21, y: 2.5))
                for x in [7.0, 17.0] {
                    path.move(to: CGPoint(x: x, y: 19))
                    path.addLine(to: CGPoint(x: x < 12 ? 5 : 19, y: 22))
                }
            }.stroke(style: stroke)
            Path { path in
                path.move(to: CGPoint(x: 9, y: 9.2))
                path.addLine(to: CGPoint(x: 12, y: 11))
                path.addLine(to: CGPoint(x: 14.4, y: 7.1))
            }
            .stroke(style: stroke)
            .rotationEffect(.degrees(-24 * wind), anchor: UnitPoint(x: 0.5, y: 11.0 / 24))
            HStack(spacing: 3.5) {
                Capsule().frame(width: 1.9, height: 3.2)
                Capsule().frame(width: 1.9, height: 3.2)
            }
            .scaleEffect(x: 1, y: 1 - 0.8 * blink)
            .offset(y: 3)
        }
        .frame(width: 24, height: 24)
        .rotationEffect(.degrees(-12 * hop + 5 * sin(6 * .pi * progress) * hop))
        .offset(y: -3.5 * hop)
        .scaleEffect(0.75)
    }
}
