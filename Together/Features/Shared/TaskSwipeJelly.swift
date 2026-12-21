import SwiftUI

/// The title reserves its real slot while the swipe button draws the only ball.
extension EnvironmentValues {
    @Entry var swipeFollowTarget: Binding<CGFloat?>?
}

struct SwipeFollowSlot: View {
    static let space = "task-swipe-content"
    let target: Binding<CGFloat?>
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        Color.clear
            .frame(width: TaskSwipeMotion.ballDiameter, height: TaskSwipeMotion.ballDiameter)
            .onGeometryChange(for: CGFloat?.self) { proxy in
                guard let row = proxy.bounds(of: .named(Self.space)) else { return nil }
                return TaskSwipeMotion.landingX(
                    row: row, marker: CGRect(origin: .zero, size: proxy.size),
                    rightToLeft: direction == .rightToLeft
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

struct TitleFollowArrival: ViewModifier, Animatable {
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

struct TaskFollowDeparture: ViewModifier, Animatable {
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
