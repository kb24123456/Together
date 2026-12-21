import SwiftUI

/// The surrounding button owns the hit area and accessibility label.
struct TaskCompletionMark: View {
    let isChecked: Bool
    var size: CGFloat = 24
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    static func prepareShader() async {
        // Precompile off the first tap. SwiftUI also compiles on demand if cancelled.
        let glyph = CompletionGlyph(progress: 0, drawsStroke: true, size: 24, displayScale: 1, dark: false)
        try? await glyph.shader.compile(as: .shapeStyle)
    }

    var body: some View {
        CompletionGlyph(
            progress: isChecked ? 1 : 0,
            drawsStroke: isChecked && !reduceMotion,
            size: size,
            displayScale: displayScale,
            dark: scheme == .dark
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.12)
                : isChecked ? .linear(duration: 0.5) : .easeOut(duration: 0.18),
            value: isChecked
        )
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Only the progress uniform changes during drawing. Resting rows have no shader or clock.
private struct CompletionGlyph: View, Animatable {
    var progress: Double
    let drawsStroke: Bool
    let size: CGFloat
    let displayScale: CGFloat
    let dark: Bool

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var scale: CGFloat { size / 24 }
    private var outline: Color { AppTheme.colors.body.opacity(size == 20 ? 0.34 : 0.30) }

    var shader: Shader {
        ShaderLibrary.taskCompletion(
            .float(scale), .float(progress * 0.5), .float(displayScale),
            .color(outline), .color(AppTheme.colors.coral), .float(dark ? 0.43 : 1.0)
        )
    }

    var body: some View {
        if drawsStroke && progress > 0 && progress < 1 {
            Rectangle()
                .fill(shader)
                .frame(width: 44 * scale, height: 44 * scale)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size == 20 ? 6 : 7, style: .continuous)
                    .strokeBorder(outline, lineWidth: size == 20 ? 1.1 : 1.2)
                    .opacity(1 - progress)
                SettledCheckmark()
                    .stroke(AppTheme.colors.coral, style: StrokeStyle(
                        lineWidth: 2.9 * scale, lineCap: .round, lineJoin: .round
                    ))
                    .opacity(progress)
            }
            .frame(width: size, height: size)
        }
    }
}

private struct SettledCheckmark: Shape {
    func path(in rect: CGRect) -> Path {
        // Match the last frame of TaskCompletion.metal, including its optical offset.
        let scale = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - 7.1 * scale, y: rect.midY - 0.38 * scale))
        path.addLine(to: CGPoint(x: rect.midX - 2.43 * scale, y: rect.midY + 5.48 * scale))
        path.addLine(to: CGPoint(x: rect.midX + 7.58 * scale, y: rect.midY - 7.22 * scale))
        return path
    }
}
