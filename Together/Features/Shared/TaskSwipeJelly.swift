import SwiftUI

/// During flight the title measures its real badge and the tray draws it.
extension EnvironmentValues {
    @Entry var swipeFlagTarget: Binding<CGFloat?>?
    @Entry var swipeFollowTarget: Binding<CGFloat?>?
}

struct SwipeTitleSlot: ViewModifier {
    nonisolated static let space = "task-swipe-content"
    let target: Binding<CGFloat?>
    let flag: Bool
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        let rtl = direction == .rightToLeft
        return content.hidden()
            .onGeometryChange(for: CGFloat?.self) { proxy in
                guard let row = proxy.bounds(of: .named(Self.space)) else { return nil }
                return TaskSwipeMotion.landingX(
                    row: row, marker: CGRect(origin: .zero, size: proxy.size),
                    rightToLeft: rtl, flag: flag
                )
            } action: { distance in
                if let distance { target.wrappedValue = distance }
            }
            .accessibilityHidden(true)
    }
}

struct TaskSwipeJelly: ViewModifier, Animatable {
    let sign: CGFloat
    var elapsed: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated var animatableData: Double {
        get { elapsed }
        set { elapsed = newValue }
    }

    static func prepareShader() async {
        try? await ShaderLibrary.taskSwipeJelly(.float(0), .float(1)).compile(as: .distortionEffect)
        try? await ShaderLibrary.taskFollowArrival(.float(0.5)).compile(as: .distortionEffect)
        try? await ShaderLibrary.taskFollowDeparture(.float(1), .float(0)).compile(as: .distortionEffect)
    }

    func body(content: Content) -> some View {
        content
            .frame(width: TaskSwipeMotion.hit, height: TaskSwipeMotion.hit)
            .distortionEffect(
                ShaderLibrary.taskSwipeJelly(.float(elapsed), .float(sign)),
                maxSampleOffset: CGSize(width: 5, height: 5),
                isEnabled: !reduceMotion && elapsed > 0 && elapsed < TaskSwipeMotion.totalDuration
            )
    }
}

struct TitleBadgeMotion: ViewModifier {
    let active: Bool
    let expanded: Bool
    @Binding var keepsSlot: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let duration = reduceMotion ? 0.12 : TaskSwipeMotion.departureDuration
        let arriving = expanded && active && !keepsSlot
        content
            .frame(width: TaskSwipeMotion.hit, height: TaskSwipeMotion.hit)
            .modifier(TitleBadgeArrival(progress: arriving ? 0 : 1))
            .animation(.linear(duration: reduceMotion ? 0.12 : 0.48), value: keepsSlot)
            .modifier(TaskBadgeDeparture(progress: active || reduceMotion ? 0 : 1))
            .opacity(reduceMotion && !active ? 0 : 1)
            .animation(active ? .easeOut(duration: 0.12) : .linear(duration: duration), value: active)
            .accessibilityHidden(true)
            .task(id: active) {
                if active {
                    keepsSlot = true
                    return
                }
                // Rollback or reactivation cancels the pending removal.
                do { try await Task.sleep(for: .seconds(duration)) } catch { return }
                keepsSlot = false
            }
    }
}

private struct TitleBadgeArrival: ViewModifier, Animatable {
    var progress: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .distortionEffect(
                ShaderLibrary.taskFollowArrival(.float(progress)),
                maxSampleOffset: CGSize(width: 12, height: 12),
                isEnabled: !reduceMotion && progress > 0 && progress < 1
            )
            .opacity(reduceMotion ? progress : min(1, progress * 4))
    }
}

struct TaskBadgeDeparture: ViewModifier, Animatable {
    var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let pose = TaskSwipeMotion.Departure(progress: progress)
        content
            .distortionEffect(
                ShaderLibrary.taskFollowDeparture(.float(pose.squash), .float(pose.lift)),
                maxSampleOffset: CGSize(width: 6, height: 6),
                isEnabled: pose.squash > 0 || pose.lift > 0
            )
            .scaleEffect(pose.scale)
            .opacity(pose.opacity)
    }
}
