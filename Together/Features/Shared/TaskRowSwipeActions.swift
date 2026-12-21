import SwiftUI
import UIKit

/// A plain button can still activate when a drag ends inside its wide hit area.
/// Only a recognized tap (or an accessibility activation) should open a task.
struct TaskRowTapStyle: PrimitiveButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .onTapGesture { if enabled { configuration.trigger() } }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if enabled { configuration.trigger() } }
    }
}

struct TaskSwipeContainer: ViewModifier {
    @State private var presented: TaskSwipePresentation?
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        container(content)
            .environment(\.taskSwipe, $presented)
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { presented = nil }
            }
            .simultaneousGesture(TapGesture().onEnded {
                if presented?.activation == nil { presented = nil }
            }, isEnabled: presented != nil)
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { presented = nil }
            }
            .onDisappear { presented = nil }
    }

    @ViewBuilder private func container(_ content: Content) -> some View {
        if #available(iOS 27, *) { content.swipeActionsContainer() }
        else { content }
    }
}

private extension EnvironmentValues {
    @Entry var taskSwipe: Binding<TaskSwipePresentation?> = .constant(nil)
}

struct TaskRowSwipeActions: ViewModifier {
    struct Attributes {
        let urgent: Bool
        let followed: Bool
        let toggleUrgent: () -> Void
        let toggleFollow: () -> Void
    }

    let id: UUID
    let isEnabled: Bool
    let canDelete: Bool
    let snoozeTitle: String
    let snoozeAccessibilityTitle: String
    let onSnooze: () -> Void
    let onDelete: () -> Void
    var attributes: Attributes?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Environment(\.taskSwipe) private var presented
    @State private var nativeLeading = false
    @State private var drag: CGFloat?
    @State private var landing: CGFloat?

    private var mine: TaskSwipePresentation? {
        let current = presented.wrappedValue
        return current?.id == id ? current : nil
    }

    private var canPan: Bool { isEnabled && !nativeLeading && mine?.activation == nil }

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            track(content, customLeading: false)
        } else {
            track(content, customLeading: true)
        }
    }

    // Keep the opening pan inside the native swipe modifier. The touch that
    // starts a drag must stay on this surface all the way through finger-up.
    @ViewBuilder private func swipeSource(_ row: some View, pan: TaskRowPan) -> some View {
        if #available(iOS 27, *) {
            row.contentShape(Rectangle())
                .gesture(pan)
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    if isEnabled && !pan.open && (!nativeLeading || presented.wrappedValue == nil) {
                        leadingButtons
                    }
                } onPresentationChanged: { shown in
                    guard !shown || (mine == nil && drag == nil) else { return }
                    nativeLeading = shown
                    if shown { presented.wrappedValue = nil }
                }
        } else {
            row
        }
    }

    @ViewBuilder private var leadingButtons: some View {
        Button(action: onSnooze) { TaskSwipeImages.nextWorkday }
            .accessibilityLabel(snoozeAccessibilityTitle)
            .accessibilityInputLabels([snoozeTitle, snoozeAccessibilityTitle])
            .accessibilityIdentifier("together.swipe.snooze")
            .tint(AppTheme.colors.sky)
        if canDelete {
            Button(role: .destructive, action: onDelete) { TaskSwipeImages.delete }
                .accessibilityLabel("删除")
                .accessibilityIdentifier("together.swipe.delete")
                .tint(AppTheme.colors.danger)
        }
    }

    private func track(_ content: Content, customLeading: Bool) -> some View {
        let open = mine != nil
        let leading = customLeading && mine?.leading == true
        let sign: CGFloat = direction == .rightToLeft ? -1 : 1
        let revealed = drag ?? (open && !leading ? TaskSwipeMotion.width : 0)
        let feedback = TaskSwipeMotion.Feedback(
            action: mine?.activation, followed: attributes?.followed == true,
            hasTarget: landing != nil, reduced: reduceMotion
        )
        let flying = feedback == .flying
        let returning = flying || feedback == .shrinking
        let reservesSlot = TaskSwipeMotion.reservesTitleSlot(
            action: mine?.activation, followed: attributes?.followed == true, travel: revealed, reduced: reduceMotion
        )
        let shift: CGFloat = leading && open ? (canDelete ? 108 : 56) : -revealed
        func pan(enabled: Bool) -> TaskRowPan {
            TaskRowPan(
                enabled: enabled && canPan && (attributes != nil || customLeading),
                open: open, trailing: attributes != nil, customLeading: customLeading,
                sign: sign, leading: leading, drag: $drag,
                begin: {
                    if !open { presented.wrappedValue = nil }
                },
                settle: { edge in
                    if let edge {
                        presented.wrappedValue = .init(id: id, leading: edge == .leading)
                    } else {
                        dismiss()
                    }
                }, reduceMotion: reduceMotion
            )
        }
        let row = content
            .environment(\.swipeFollowTarget, reservesSlot ? $landing : nil)
            .coordinateSpace(name: SwipeFollowSlot.space)
            // SwiftUI mirrors layout offsets in RTL. The recognizer still reports physical deltas.
            .offset(x: returning ? 0 : shift)
            .animation(returning ? TaskSwipeMotion.returnAnimation(shrinking: feedback == .shrinking) : nil, value: returning)

        return swipeSource(row, pan: pan(enabled: !open))
            .allowsHitTesting(!open)
            .overlay {
                if open {
                    Color.clear.contentShape(Rectangle()).onTapGesture {
                        if mine?.activation == nil { dismiss() }
                    }
                }
            }
            .overlay(alignment: Alignment(horizontal: .trailing, vertical: .taskTitleCenter)) {
                if let attributes {
                    SwipeReveal(
                        revealed: flying ? 0 : revealed, sign: sign, landing: flying ? landing : nil,
                        attributes: attributes, activation: mine?.activation, activate: activate
                    )
                        .allowsHitTesting(open && !leading && drag == nil && canPan)
                        .accessibilityHidden(!open || leading || mine?.activation != nil)
                }
            }
            .overlay(alignment: .leading) {
                if leading && open {
                    HStack(spacing: 4) { leadingButtons }
                        .buttonStyle(SwipeIconStyle())
                        .transition(.opacity.combined(with: .offset(x: -10)))
                }
            }
            .animation(reduceMotion ? nil : (open && !leading ? TaskSwipeMotion.openAnimation : .smooth(duration: 0.21)),
                       value: open)
            .contentShape(Rectangle())
            // The open tray owns the entire reverse drag, even past zero.
            // On iOS 26 this outer recognizer still handles both directions.
            .gesture(pan(enabled: open || customLeading))
            .accessibilityActions {
                if isEnabled && !open {
                    if customLeading { leadingButtons }
                    if let attributes {
                        Button(attributes.followed ? "取消关注" : "关注任务", action: attributes.toggleFollow)
                        Button(attributes.urgent ? "取消紧急" : "设为紧急", action: attributes.toggleUrgent)
                    }
                }
            }
            .task(id: feedback) {
                guard let action = mine?.activation else { return }
                let duration: Double
                switch feedback {
                case .idle: return
                case .reduced: duration = 0.12
                case .tap, .awaitingTarget: duration = 0.38
                case .flying, .shrinking: duration = TaskSwipeMotion.totalDuration
                }
                do { try await Task.sleep(for: .seconds(duration)) } catch { return }
                guard mine?.activation == action else { return }
                if returning {
                    // The ball has landed or shrunk away. Don't reveal it again on dismissal.
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { dismiss() }
                } else {
                    dismiss()
                }
            }
            .onChange(of: attributes?.followed) { old, new in
                if old == true && new == false && mine?.activation == .follow(true) { dismiss() }
            }
            .onChange(of: reservesSlot) { _, reserved in
                if !reserved { landing = nil }
            }
            .onChange(of: isEnabled) { _, enabled in
                if !enabled && mine?.activation == nil { dismiss() }
            }
            .onChange(of: attributes != nil) { _, available in
                if !available && !leading { dismiss() }
            }
            .onDisappear { dismiss() }
    }

    private func dismiss() {
        drag = nil
        landing = nil
        if mine != nil { presented.wrappedValue = nil }
    }

    private func activate(_ action: TaskSwipePresentation.Activation) {
        guard isEnabled, let attributes else { return }
        var current = mine ?? TaskSwipePresentation(id: id)
        guard current.activate(action) else { return }
        presented.wrappedValue = current
        switch action {
        case .follow: attributes.toggleFollow()
        case .urgent: attributes.toggleUrgent()
        }
    }
}

private extension TaskSwipeMotion {
    static var openAnimation: Animation {
        .spring(duration: settleDuration, bounce: settleBounce, blendDuration: 0.08)
    }

    static func returnAnimation(shrinking: Bool) -> Animation {
        .timingCurve(0.24, 0.0, 0.16, 1.0, duration: rowDuration)
            .delay(shrinking ? unfollowReturnDelay : launchDelay)
    }

    static var flightAnimation: Animation {
        .timingCurve(0.28, 0.0, 0.20, 1.0, duration: flightDuration).delay(launchDelay)
    }
}

// Interpolate the reveal only while sliding. During flight the button stays
// mounted outside the moving content and is never cut by its trailing edge.
private struct SwipeReveal: View, Animatable {
    var revealed: CGFloat
    let sign: CGFloat
    let landing: CGFloat?
    let attributes: TaskRowSwipeActions.Attributes
    let activation: TaskSwipePresentation.Activation?
    let activate: (TaskSwipePresentation.Activation) -> Void

    nonisolated var animatableData: CGFloat {
        get { revealed }
        set { revealed = newValue }
    }

    var body: some View {
        if revealed > 0 || landing != nil {
            SwipeAttributes(
                attributes: attributes, activation: activation, activate: activate,
                travel: landing == nil ? revealed : TaskSwipeMotion.width,
                sign: sign, landing: landing
            )
            .transition(.identity)
        }
    }
}

private struct SwipeAttributes: View {
    let attributes: TaskRowSwipeActions.Attributes
    let activation: TaskSwipePresentation.Activation?
    let activate: (TaskSwipePresentation.Activation) -> Void
    let travel: CGFloat
    let sign: CGFloat
    let landing: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blink: UInt = 0
    @State private var wave: UInt = 0

    private var followed: Bool {
        if case let .follow(value) = activation { return value }
        return attributes.followed
    }

    private var urgent: Bool {
        if case let .urgent(value) = activation { return value }
        return attributes.urgent
    }

    var body: some View {
        let shrinking = activation == .follow(false) && !reduceMotion
        let returning = landing != nil || shrinking
        let ball = TaskSwipeMotion.Reveal(travel: travel, flag: false, reduced: reduceMotion)
        let flag = TaskSwipeMotion.Reveal(travel: travel, flag: true, reduced: reduceMotion)
        HStack(spacing: TaskSwipeMotion.gap) {
            Button {
                if !reduceMotion && !attributes.followed { blink &+= 1 }
                activate(.follow(!attributes.followed))
            } label: {
                HomeTabIcon(surface: .today, active: true, activation: blink,
                            ballDiameter: TaskSwipeMotion.ballDiameter, eyesClosed: shrinking)
                    .animation(.easeInOut(duration: TaskSwipeMotion.eyeCloseDuration), value: shrinking)
                    .opacity(followed || shrinking ? 1 : 0.54)
                    .animation(.easeOut(duration: 0.09), value: followed)
                    .modifier(TaskSwipeJelly(sign: sign, elapsed: blink == 0 || shrinking ? 0 : TaskSwipeMotion.totalDuration))
                    .animation(.linear(duration: TaskSwipeMotion.totalDuration), value: blink)
                    .modifier(TaskFollowDeparture(progress: shrinking ? 1 : 0))
                    .animation(shrinking ? .linear(duration: TaskSwipeMotion.departureDuration) : nil, value: shrinking)
                    .scaleEffect(ball.scale)
                    .opacity(ball.opacity)
                    .offset(x: ball.offset)
                    .offset(x: sign * (landing ?? 0))
                    .animation(landing == nil ? nil : TaskSwipeMotion.flightAnimation, value: landing != nil)
                    .frame(width: TaskSwipeMotion.hit, height: TaskSwipeMotion.hit)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(followed ? "取消关注" : "关注任务")
            .accessibilityIdentifier("together.swipe.follow")

            Button {
                if !reduceMotion { wave &+= 1 }
                activate(.urgent(!attributes.urgent))
            } label: {
                KeyframeAnimator(initialValue: 0.0, trigger: wave) { angle in
                    (urgent && wave == 0 && activation != .urgent(true) ? TaskSwipeImages.clearUrgent : TaskSwipeImages.setUrgent)
                        .resizable()
                        .frame(width: TaskSwipeMotion.flagCanvas, height: TaskSwipeMotion.flagCanvas)
                        .foregroundStyle(urgent ? AppTheme.colors.coral : Color.secondary)
                        .rotationEffect(.degrees(reduceMotion ? 0 : angle), anchor: UnitPoint(x: 0.2, y: 0.88))
                } keyframes: { _ in
                    CubicKeyframe(-12, duration: 0.10)
                    CubicKeyframe(6, duration: 0.12)
                    CubicKeyframe(0, duration: 0.16)
                }
                .animation(.easeOut(duration: 0.12), value: urgent)
                .scaleEffect(flag.scale)
                .opacity(flag.opacity)
                .offset(x: returning ? TaskSwipeMotion.width : 0)
                .animation(returning ? TaskSwipeMotion.returnAnimation(shrinking: shrinking) : nil, value: returning)
                .frame(width: TaskSwipeMotion.hit, height: TaskSwipeMotion.hit)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(urgent ? "取消紧急" : "设为紧急")
            .accessibilityIdentifier("together.swipe.urgent")
        }
        .buttonStyle(TaskRowTapStyle())
        .frame(width: TaskSwipeMotion.width)
    }
}

private struct SwipeIconStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(width: 48, height: 36)
            .background(.tint, in: Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1)
            .frame(width: 48, height: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.65 : 1)
            .animation(reduceMotion ? nil : .smooth(duration: 0.14), value: configuration.isPressed)
    }
}

private struct TaskRowPan: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let open: Bool
    let trailing: Bool
    let customLeading: Bool
    let sign: CGFloat
    let leading: Bool
    @Binding var drag: CGFloat?
    let begin: () -> Void
    let settle: (HorizontalEdge?) -> Void
    let reduceMotion: Bool

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var open = false
        var trailing = false
        var customLeading = false
        var sign: CGFloat = 1
        var tracksLeading = false
        var startedOpen = false

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return TaskSwipeMotion.accepts(x: sign * velocity.x, y: velocity.y, open: open,
                                           trailing: trailing, customLeading: customLeading)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        updateUIGestureRecognizer(pan, context: context)
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.open = open
        context.coordinator.trailing = trailing
        context.coordinator.customLeading = customLeading
        context.coordinator.sign = sign
        pan.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let state = context.coordinator
        let translation = sign * pan.translation(in: pan.view).x
        let velocity = sign * pan.velocity(in: pan.view).x
        if pan.state == .began {
            state.startedOpen = open
            state.tracksLeading = open ? leading : customLeading && velocity > 0
            begin()
        }
        let distance = (state.startedOpen ? TaskSwipeMotion.width : 0) - translation
        switch pan.state {
        case .began, .changed:
            guard !state.tracksLeading else { return }
            // Retarget the same spring, preserving velocity between touch samples.
            // Keep the raw gesture for direction and release decisions.
            let duration = TaskSwipeMotion.dragDuration(velocity: velocity)
            withAnimation(reduceMotion ? nil : .spring(duration: duration, bounce: 0, blendDuration: 0.08)) {
                drag = TaskSwipeMotion.travel(distance)
            }
        case .ended:
            let target: HorizontalEdge?
            if state.tracksLeading {
                target = (state.startedOpen ? translation > -28 : translation >= 28) ? .leading : nil
            } else {
                target = TaskSwipeMotion.settlesOpen(distance: distance, velocity: -velocity) ? .trailing : nil
            }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.21)) {
                drag = nil
                settle(target)
            }
        case .cancelled, .failed:
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.21)) { drag = nil }
        default: break
        }
    }
}
