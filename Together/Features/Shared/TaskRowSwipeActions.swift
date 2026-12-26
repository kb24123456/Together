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
    @State private var selection = TaskSwipeSelection()
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        container(content)
            .environment(\.taskSwipe, selection)
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { selection.set(nil) }
            }
            .simultaneousGesture(TapGesture().onEnded {
                selection.dismissOnTap()
            }, isEnabled: selection.isPresented)
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { selection.set(nil) }
            }
            .onDisappear { selection.set(nil) }
    }

    @ViewBuilder private func container(_ content: Content) -> some View {
        if #available(iOS 27, *) { content.swipeActionsContainer() }
        else { content }
    }
}

private extension EnvironmentValues {
    @Entry var taskSwipe: TaskSwipeSelection?
}

struct TaskRowSwipeActions: ViewModifier {
    struct Attributes {
        let urgent: Bool
        let followed: Bool
        let holdUrgentPosition: () -> (() -> Void)?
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
    // Fixed for the lifetime of a row, unlike transient attribute availability.
    var leadingOnly = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Environment(\.taskSwipe) private var selection
    @State private var nativeLeading = false
    @State private var drag: CGFloat?
    @State private var landing: CGFloat?
    @State private var flagLanding: CGFloat?
    @State private var releaseUrgency: (() -> Void)?

    private var mine: TaskSwipePresentation? {
        selection?[id]
    }

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            if leadingOnly {
                content.contentShape(Rectangle())
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        if isEnabled { leadingButtons }
                    }
            } else {
                track(content, customLeading: false)
            }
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
                    if isEnabled && !pan.open && (!nativeLeading || selection?.isPresented != true) {
                        leadingButtons
                    }
                } onPresentationChanged: { shown in
                    guard !shown || (mine == nil && drag == nil) else { return }
                    nativeLeading = shown
                    if shown { selection?.set(nil) }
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
        let presentation = mine
        let canPan = isEnabled && !nativeLeading && presentation?.activation == nil
        let open = presentation != nil
        let leading = customLeading && presentation?.leading == true
        let sign: CGFloat = direction == .rightToLeft ? -1 : 1
        let revealed = drag ?? (open && !leading ? TaskSwipeMotion.width : 0)
        let flagActive = presentation?.activation?.isFlag == true
        let destination = flagActive ? flagLanding : landing
        let feedback = TaskSwipeMotion.Feedback(
            action: presentation?.activation, followed: attributes?.followed == true,
            urgent: attributes?.urgent == true, hasTarget: destination != nil, reduced: reduceMotion
        )
        let flying = feedback == .flying
        let returning = flying || feedback == .shrinking
        let reservesSlot = TaskSwipeMotion.reservesTitleSlot(
            action: presentation?.activation, followed: attributes?.followed == true, travel: revealed, reduced: reduceMotion
        )
        let shift: CGFloat = leading && open ? (canDelete ? 108 : 56) : -revealed
        func pan(enabled: Bool) -> TaskRowPan {
            TaskRowPan(
                enabled: enabled && canPan && (attributes != nil || customLeading),
                open: open, trailing: attributes != nil, customLeading: customLeading,
                sign: sign, leading: leading, drag: $drag,
                begin: {
                    if !open { selection?.set(nil) }
                },
                settle: { edge in
                    if let edge {
                        selection?.set(.init(id: id, leading: edge == .leading))
                    } else {
                        dismiss()
                    }
                }, reduceMotion: reduceMotion
            )
        }
        let row = content
            .environment(\.swipeFollowTarget, reservesSlot ? $landing : nil)
            .environment(\.swipeFlagTarget, flagActive ? $flagLanding : nil)
            .coordinateSpace(name: SwipeTitleSlot.space)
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
                        revealed: flying ? 0 : revealed, sign: sign, landing: flying ? destination : nil,
                        attributes: attributes, activation: presentation?.activation, activate: activate
                    )
                        .allowsHitTesting(open && !leading && drag == nil && canPan)
                        .accessibilityHidden(!open || leading || presentation?.activation != nil)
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
                case .awaitingTarget: duration = 0.38
                case .flying, .shrinking: duration = TaskSwipeMotion.totalDuration
                }
                do { try await Task.sleep(for: .seconds(duration)) } catch { return }
                guard mine?.activation == action else { return }
                if returning {
                    // The badge has landed or shrunk away. Don't reveal it again on dismissal.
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
            .onChange(of: attributes?.urgent) { _, urgent in
                if case let .urgent(expected) = mine?.activation, urgent != expected { dismiss() }
            }
            .onChange(of: open) { _, shown in
                if !shown { finishFlag() }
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
            .onDisappear {
                dismiss()
                finishFlag()
            }
    }

    private func finishFlag() {
        flagLanding = nil
        guard let releaseUrgency else { return }
        self.releaseUrgency = nil
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) { releaseUrgency() }
    }

    private func dismiss() {
        drag = nil
        landing = nil
        if mine != nil { selection?.set(nil) }
    }

    private func activate(_ action: TaskSwipePresentation.Activation) {
        guard isEnabled, let attributes else { return }
        var current = mine ?? TaskSwipePresentation(id: id)
        guard current.activate(action) else { return }
        selection?.set(current)
        switch action {
        case .follow: attributes.toggleFollow()
        case .urgent:
            releaseUrgency = attributes.holdUrgentPosition()
            attributes.toggleUrgent()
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
        let flagActive = activation?.isFlag == true
        let ballLanding = flagActive ? nil : landing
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
                    .modifier(TaskBadgeDeparture(progress: shrinking ? 1 : 0))
                    .animation(shrinking ? .linear(duration: TaskSwipeMotion.departureDuration) : nil, value: shrinking)
                    .scaleEffect(ball.scale)
                    .opacity(ball.opacity)
                    .offset(x: ball.offset)
                    .offset(x: sign * (ballLanding ?? 0))
                    .animation(ballLanding == nil ? nil : TaskSwipeMotion.flightAnimation, value: ballLanding != nil)
                    .opacity(flagActive && !reduceMotion ? 0 : 1)
                    .animation(.easeOut(duration: 0.10), value: flagActive)
                    .frame(width: TaskSwipeMotion.hit, height: TaskSwipeMotion.hit)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(followed ? "取消关注" : "关注任务")
            .accessibilityIdentifier("together.swipe.follow")

            Button {
                activate(.urgent(!attributes.urgent))
            } label: {
                SwipeFlag(
                    urgent: urgent, active: flagActive && !reduceMotion, reveal: flag,
                    landing: flagActive ? landing : nil, sign: sign,
                    exiting: !flagActive && (landing != nil || shrinking), unfollowing: shrinking
                )
            }
            .accessibilityLabel(urgent ? "取消紧急" : "设为紧急")
            .accessibilityIdentifier("together.swipe.urgent")
        }
        .buttonStyle(TaskRowTapStyle())
        .frame(width: TaskSwipeMotion.width)
    }
}

private struct SwipeFlag: View {
    let urgent: Bool
    let active: Bool
    let reveal: TaskSwipeMotion.Reveal
    let landing: CGFloat?
    let sign: CGFloat
    let exiting: Bool
    let unfollowing: Bool

    var body: some View {
        let shrinking = active && !urgent
        let flying = landing != nil
        let canvas = TaskSwipeMotion.flagCanvas
        // Blend the line drawing into the exact title glyph before landing.
        ZStack {
            (urgent && !active ? TaskSwipeImages.clearUrgent : TaskSwipeImages.setUrgent)
                .resizable()
                .frame(width: canvas, height: canvas)
                .opacity(flying ? 0 : 1)
            Image(systemName: "flag.fill")
                .font(AppTheme.typography.sized(15, weight: .semibold))
                .scaleEffect(flying ? 1 : 1.45)
                .opacity(flying ? 1 : 0)
        }
        .foregroundStyle(urgent || shrinking ? AppTheme.colors.coral : Color.secondary)
        .animation(.easeOut(duration: 0.10), value: urgent)
        .animation(flying ? .easeInOut(duration: 0.24).delay(0.16) : nil, value: flying)
        .modifier(TaskSwipeJelly(sign: sign, elapsed: flying ? TaskSwipeMotion.totalDuration : 0))
        .animation(flying ? .linear(duration: TaskSwipeMotion.totalDuration) : nil, value: flying)
        .modifier(TaskBadgeDeparture(progress: shrinking ? 1 : 0))
        .animation(shrinking ? .linear(duration: TaskSwipeMotion.departureDuration) : nil, value: shrinking)
        .scaleEffect(reveal.scale)
        .opacity(reveal.opacity)
        .offset(x: sign * (landing ?? 0))
        .animation(flying ? TaskSwipeMotion.flightAnimation : nil, value: flying)
        .offset(x: exiting ? TaskSwipeMotion.width : 0)
        .animation(exiting ? TaskSwipeMotion.returnAnimation(shrinking: unfollowing) : nil, value: exiting)
        .frame(width: TaskSwipeMotion.hit, height: TaskSwipeMotion.hit)
        .contentShape(Rectangle())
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
