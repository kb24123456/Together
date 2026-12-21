import SwiftUI

/// A burst starts with the count the user saw. A sync can change the total,
/// but cannot contribute extra units to the local feedback.
nonisolated struct HomeCompletionBatch {
    let baseline: Int
    let day: Date
    let revision: UInt64
    let units: Int

    init(previous: Self?, baseline: Int, day: Date, from old: UInt64, to new: UInt64) {
        let current = previous?.day == day ? previous : nil
        self.baseline = current?.baseline ?? baseline
        self.day = day
        revision = new
        units = (current?.units ?? 0) + Int(clamping: new &- old)
    }

    func increment(total: Int?, today: Date) -> Int {
        guard today == day, let total, total > baseline else { return 0 }
        return min(units, total - baseline)
    }
}

@Observable
final class HomeCompletionFeedback {
    struct Pulse: Identifiable {
        let id: UInt64
        let amount: Int
    }

    var numberFrame = CGRect.zero
    var pending: HomeCompletionBatch?
    var pulse: Pulse?

    func reset() {
        pending = nil
        pulse = nil
    }
}

/// The float crosses the date bar's top edge. Keep it above the navigation
/// stack and measure the visible numeral only while the menu is closed.
struct HomeCompletionLiftOverlay: View {
    let viewModel: HomeViewModel
    let feedback: HomeCompletionFeedback
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    static func prepareShader() async {
        try? await CompletionLiftGlyph(amount: 1, elapsed: 0).shader.compile(as: .layerEffect)
    }

    var body: some View {
        GeometryReader { proxy in
            if let pulse = feedback.pulse, !dynamicTypeSize.isAccessibilitySize {
                let frame = HomeCompletionMenuLayout.localAnchor(
                    slot: feedback.numberFrame, overlay: proxy.frame(in: .global)
                )
                CompletionLift(amount: pulse.amount)
                    .id(pulse.id)
                    .position(x: frame.midX, y: frame.midY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: viewModel.inlineCompletionRevision) { old, new in
            guard let baseline = feedback.pending?.baseline ?? viewModel.completionCounts[.today],
                  !feedback.numberFrame.isEmpty else { return }
            feedback.pending = HomeCompletionBatch(
                previous: feedback.pending, baseline: baseline,
                day: Calendar.current.startOfDay(for: .now), from: old, to: new
            )
        }
        .onChange(of: viewModel.settledInlineCompletionRevision) { _, revision in
            guard let batch = feedback.pending, batch.revision == revision,
                  revision == viewModel.inlineCompletionRevision else { return }
            let amount = batch.increment(
                total: viewModel.completionCounts[.today], today: Calendar.current.startOfDay(for: .now)
            )
            feedback.pending = nil
            if amount > 0 { feedback.pulse = .init(id: batch.revision, amount: amount) }
        }
        .task(id: feedback.pulse?.id) {
            guard let pulse = feedback.pulse else { return }
            do { try await Task.sleep(for: .seconds(CompletionLift.duration)) } catch { return }
            if feedback.pulse?.id == pulse.id { feedback.pulse = nil }
        }
        .onDisappear { feedback.reset() }
    }
}

private struct CompletionLift: View {
    static let duration = 0.96
    let amount: Int
    @State private var elapsed = 0.0

    var body: some View {
        CompletionLiftGlyph(amount: amount, elapsed: elapsed)
            .onAppear {
                withAnimation(.linear(duration: Self.duration)) { elapsed = Self.duration }
            }
    }
}

private struct CompletionLiftGlyph: View, Animatable {
    let amount: Int
    var elapsed: Double

    nonisolated var animatableData: Double {
        get { elapsed }
        set { elapsed = newValue }
    }

    var shader: Shader {
        ShaderLibrary.completionLift(.float2(40, 52), .float(elapsed), .color(AppTheme.colors.coral))
    }

    var body: some View {
        Text(verbatim: "+\(amount)")
            .font(.system(size: 18, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 80, height: 104)
            .drawingGroup()
            .layerEffect(shader, maxSampleOffset: CGSize(width: 32, height: 52))
    }
}
