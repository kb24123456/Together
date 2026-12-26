import SwiftUI

struct SubtaskPresentation {
    let total: Int
    let completed: Int
    let motion: SubtaskMotion
    let belowTitle: Bool
    let record: (UUID, Bool) -> Void

    var count: Int { motion.count(completed: completed) }

    func tap(for id: UUID) -> SubtaskMotion.Tap? {
        motion.taps.first { $0.subtask == id }
    }

    var impact: UUID? {
        if count == total && !motion.celebrates { return nil }
        return motion.impact
    }
}

extension EnvironmentValues {
    @Entry var subtaskPresentation: SubtaskPresentation?
}

private enum Mark: Hashable {
    case tip(UUID)
    case ring
}

private struct SubtaskAnchors: PreferenceKey {
    static var defaultValue: [Mark: Anchor<CGPoint>] { [:] }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Scoped to a single expanded timeline row. Children share the same local
/// coordinates, so scrolling never needs to publish a new global position.
struct SubtaskFeedback: ViewModifier {
    let subtasks: [TaskSubtaskDraft]
    let availableSize: CGSize
    let isVisible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scene
    @State private var motion = SubtaskMotion()

    static func prepareShaders() async {
        let shaders = [
            SubtaskDial(fraction: 0, hit: 0, finale: 0, dark: false, scale: 3).shader,
            SubtaskFlight(start: .zero, target: .zero, landing: 0, time: 0).shader,
            SubtaskInk(width: 40, phase: 0, scale: 3).shader
        ]
        for shader in shaders {
            try? await shader.compile(as: .shapeStyle)
        }
    }

    func body(content: Content) -> some View {
        let enabled = !subtasks.isEmpty && !reduceMotion && isVisible && scene == .active
        let completed = Set(subtasks.lazy.filter(\.isCompleted).map(\.id))
        let active = enabled ? motion.valid(for: completed) : SubtaskMotion()
        let progress = SubtaskPresentation(
            total: subtasks.count, completed: completed.count, motion: active,
            belowTitle: typeSize >= .xxLarge || availableSize.width < (subtasks.count >= 10 ? 340 : 300)
        ) { id, checked in
            if enabled {
                motion.record(id, completed: checked, isLast: completed.count + 1 == subtasks.count)
            }
        }
        content
            .environment(\.subtaskPresentation, subtasks.isEmpty ? nil : progress)
            .overlayPreferenceValue(SubtaskAnchors.self) { anchors in
                if !active.taps.isEmpty {
                    GeometryReader { proxy in
                        ForEach(active.taps) { tap in
                            Color.clear
                                .task {
                                    do {
                                        let arrival = tap.started + .seconds(SubtaskMotion.impact)
                                        try await Task.sleep(until: arrival, clock: .continuous)
                                        motion.land(tap.id)
                                        let end = tap.started + .seconds(tap.isLast ? 1.91 : 1.04)
                                        try await Task.sleep(until: end, clock: .continuous)
                                        motion.finish(tap.id)
                                    } catch { return }
                                }
                            if let source = anchors[.tip(tap.subtask)], let ring = anchors[.ring],
                               proxy[source].y - proxy[ring].y < availableSize.height {
                                SubtaskTrail(
                                    start: proxy[source], target: proxy[ring],
                                    landing: active.landing(for: tap, completed: completed.count, total: subtasks.count)
                                )
                            }
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onChange(of: completed) { _, ids in
                if !motion.taps.isEmpty { motion = motion.valid(for: ids) }
            }
            .onChange(of: enabled) { _, enabled in
                if !enabled { motion = SubtaskMotion() }
            }
            .onDisappear { motion = SubtaskMotion() }
    }
}

struct SubtaskProgressView: View {
    let progress: SubtaskPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @ScaledMetric(relativeTo: .caption) private var numberSize = 13.0

    private var outside: Bool { progress.total >= 10 || typeSize > .large }
    private var complete: Bool { progress.count == progress.total }
    private var fractionMotion: Animation? {
        guard !reduceMotion else { return nil }
        if !complete { return .easeOut(duration: 0.18) }
        return progress.impact == nil ? nil : .easeInOut(duration: 0.245).delay(0.295)
    }

    var body: some View {
        // Reserve the full numerator and the final resting place from the
        // outset. Neither 9 → 10 nor the final catch changes the title width.
        HStack(spacing: 8) {
            Text(verbatim: "\(progress.total)/\(progress.total)")
                .font(.system(size: outside ? numberSize : 11.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .hidden()
                .overlay(alignment: .trailing) { fraction }
                .zIndex(1)
            dial
                .frame(width: 34, height: 34)
                .anchorPreference(key: SubtaskAnchors.self, value: .center) { [.ring: $0] }
        }
        .fixedSize()
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("子任务")
        .accessibilityValue("已完成 \(progress.completed) 项，共 \(progress.total) 项")
        .accessibilityIdentifier("together.todo.subtaskProgress")
    }

    private var fraction: some View {
        HStack(spacing: 0) {
            Text(verbatim: "\(progress.count)")
                .contentTransition(.numericText(value: Double(progress.count)))
                .animation(reduceMotion ? nil : .easeInOut(duration: SubtaskMotion.sweep), value: progress.count)
            Text(verbatim: "/").opacity(0.55)
            Text(verbatim: "\(progress.total)").opacity(0.8)
        }
        .font(.system(size: outside ? numberSize : 11.5, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(AppTheme.colors.body)
        .fixedSize()
        .background {
            if !outside {
                Capsule().fill(AppTheme.colors.surface)
            }
        }
        .offset(x: outside || complete ? 0 : 36)
        .animation(fractionMotion, value: complete)
    }

    private var dial: some View {
        let impact = progress.impact
        let isDone = complete
        let end = isDone ? 1.86 : 1.01
        let value = Double(progress.count) / Double(progress.total)
        return KeyframeAnimator(initialValue: 2.0, trigger: impact) { time in
            let active = impact != nil && time < end
            SubtaskDial(
                fraction: value,
                hit: active ? time : 2, finale: isDone ? (active ? time - 0.131 : 2) : 0,
                dark: scheme == .dark, scale: scale
            )
            .animation(reduceMotion ? nil : .timingCurve(1/3, 0, 2/3, 1, duration: SubtaskMotion.sweep),
                       value: value)
        } keyframes: { _ in
            MoveKeyframe(impact == nil ? 2 : SubtaskMotion.impact)
            LinearKeyframe(impact == nil ? 2 : end, duration: impact == nil ? 0 : end - SubtaskMotion.impact)
        }
    }
}

private struct SubtaskDial: View, Animatable {
    var fraction: Double
    let hit: Double
    let finale: Double
    let dark: Bool
    let scale: CGFloat

    nonisolated var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    var shader: Shader {
        ShaderLibrary.subtaskDial(.float(fraction), .float(hit), .float(finale),
            .color(AppTheme.colors.coral), .float(dark ? 1 : 0), .float(scale))
    }

    var body: some View {
        if hit < 2 {
            Rectangle().fill(shader).frame(width: 66, height: 66)
        } else if finale >= 2 {
            // Match the 39.9pt export canvas and optical center of the last Metal frame.
            Image("StarCatch").resizable()
                .frame(width: 39.9, height: 39.9)
                .offset(x: -1, y: 0.65)
        } else {
            ZStack {
                Circle().stroke(AppTheme.colors.body.opacity(dark ? 0.20 : 0.12), lineWidth: 2.86)
                if fraction > 0 {
                    Circle().trim(from: 0, to: SubtaskMotion.visibleArc(fraction))
                        .stroke(AppTheme.colors.coral, style: StrokeStyle(lineWidth: 2.86, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: 31.3, height: 31.3)
        }
    }
}

/// Resolve the native text layout only for the tapped title. Use each
/// rendered line once, including its actual trailing edge on the final line.
struct SubtaskTitle: View {
    let subtask: TaskSubtaskDraft
    @Environment(\.subtaskPresentation) private var progress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tap = progress?.tap(for: subtask.id)
        Text(subtask.title)
            .font(AppTheme.typography.scaled(15, weight: .medium, relativeTo: .body))
            .foregroundStyle(subtask.isCompleted ? AppTheme.colors.bodySecondary : AppTheme.colors.body)
            .strikethrough(subtask.isCompleted && tap == nil)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                if let tap, let text = layouts.first {
                    GeometryReader { proxy in
                        let origin = proxy[text.origin]
                        let lines = text.layout.map { $0.typographicBounds.rect }.filter { $0.width > 0 }
                        SubtaskLines(id: subtask.id, origin: origin, lines: lines)
                            .id(tap.id)
                    }
                    .allowsHitTesting(false)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: subtask.isCompleted)
    }
}

private struct SubtaskLines: View {
    let id: UUID
    let origin: CGPoint
    let lines: [CGRect]
    @Environment(\.displayScale) private var scale
    @State private var drawn = false

    var body: some View {
        let duration = 0.245 / Double(max(1, lines.count))
        ForEach(lines.indices, id: \.self) { index in
            let line = lines[index]
            SubtaskInk(width: line.width, phase: drawn ? 1 : 0, scale: scale)
                .animation(.linear(duration: duration).delay(0.115 + Double(index) * duration), value: drawn)
                .frame(width: line.width + 4, height: 4)
                .anchorPreference(key: SubtaskAnchors.self, value: .point(CGPoint(x: line.width + 2, y: 2))) {
                    index == lines.count - 1 ? [.tip(id): $0] : [:]
                }
                .position(x: origin.x + line.midX, y: origin.y + line.midY)
        }
        .onAppear { drawn = true }
    }
}

private struct SubtaskInk: View, Animatable {
    let width: CGFloat
    var phase: Double
    let scale: CGFloat

    nonisolated var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    var shader: Shader {
        ShaderLibrary.subtaskInk(.float(width), .float(phase), .float(scale),
            .color(AppTheme.colors.bodySecondary), .color(AppTheme.colors.coral))
    }

    var body: some View {
        Rectangle().fill(shader)
    }
}

private struct SubtaskTrail: View {
    let start: CGPoint
    let target: CGPoint
    let landing: Double
    @State private var time = 0.0

    var body: some View {
        // The landing point can extend 16pt to either side of the center.
        let area = CGRect(x: min(start.x, target.x) - 32, y: target.y - 28,
                          width: abs(target.x - start.x) + 82, height: start.y - target.y + 44)
        if start.y - target.y >= 28 {
            // The shader is empty before launch. Keep its animation host mounted.
            Color.clear
                .overlay {
                    SubtaskFlight(
                        start: CGPoint(x: start.x - area.minX, y: start.y - area.minY),
                        target: CGPoint(x: target.x - area.minX, y: target.y - area.minY),
                        landing: landing, time: time
                    )
                    .animation(.linear(duration: 0.42).delay(0.32), value: time)
                }
                .frame(width: area.width, height: area.height)
                .position(x: area.midX, y: area.midY)
                .onAppear { time = 0.42 }
        }
    }
}

private struct SubtaskFlight: View, Animatable {
    let start: CGPoint
    let target: CGPoint
    let landing: Double
    var time: Double

    nonisolated var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    var shader: Shader {
        ShaderLibrary.subtaskFlight(.float2(start), .float2(target), .float(landing),
            .float(time + 0.32), .color(AppTheme.colors.coral))
    }

    var body: some View {
        if time > 0 && time < 0.42 {
            Rectangle().fill(shader)
        }
    }
}
