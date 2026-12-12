import SwiftUI
import UIKit

// Rasterize the visible list once before the transition. UIKit-backed scroll content
// cannot be sampled reliably by applying a SwiftUI layer effect to the live list.
@MainActor
final class ScreenshotBackdropSource {
    weak var anchor: UIView?

    func capture(excluding thumbnail: CGRect) -> UIImage? {
        guard let anchor, let window = anchor.window, !anchor.bounds.isEmpty else { return nil }
        let origin = anchor.convert(anchor.bounds, to: window).origin
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var captured = false
        let result = UIGraphicsImageRenderer(size: anchor.bounds.size, format: format).image { context in
            let bounds = window.bounds.offsetBy(dx: -origin.x, dy: -origin.y)
            captured = window.drawHierarchy(in: bounds, afterScreenUpdates: false)
            context.cgContext.clear(thumbnail.integral)
        }
        return captured ? result : nil
    }
}

struct ScreenshotBackdropAnchor: UIViewRepresentable {
    let source: ScreenshotBackdropSource

    func makeUIView(context: Context) -> UIView {
        let anchor = UIView()
        anchor.isUserInteractionEnabled = false
        anchor.isAccessibilityElement = false
        source.anchor = anchor
        return anchor
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct ScreenshotPeekBackdrop: View {
    let image: UIImage
    let viewport: CGSize
    let card: CGRect
    let corner: CGFloat
    let strength: CGFloat
    @Environment(\.displayScale) private var displayScale

    // Compile the shared signature when a thumbnail first becomes visible, off the tap path.
    static let preparation = Task(priority: .utility) {
        let shader = blur(horizontal: true, density: 1, viewport: .zero, card: .zero, corner: 0, strength: 0)
        try? await shader.compile(as: .layerEffect)
    }

    var body: some View {
        // Filter at one pixel per point, even on a 3x screen. Outside the blur
        // falloff the shader returns clear so the original list stays sharp.
        let density = max(displayScale, 1)
        let size = CGSize(width: viewport.width / density, height: viewport.height / density)
        let padding = 28 / density
        Image(uiImage: image)
            .resizable()
            .frame(width: size.width, height: size.height)
            .layerEffect(Self.blur(horizontal: true, density: density, viewport: viewport,
                                   card: card, corner: corner, strength: strength),
                         maxSampleOffset: CGSize(width: padding, height: 0))
            .layerEffect(Self.blur(horizontal: false, density: density, viewport: viewport,
                                   card: card, corner: corner, strength: strength),
                         maxSampleOffset: CGSize(width: 0, height: padding))
            .scaleEffect(density)
            .frame(width: viewport.width, height: viewport.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    nonisolated private static func blur(horizontal: Bool, density: CGFloat, viewport: CGSize,
                                         card: CGRect, corner: CGFloat, strength: CGFloat) -> Shader {
        ShaderLibrary.screenshotPeekBlur(
            .float2(viewport), .float4(card.midX, card.midY, card.width / 2, card.height / 2),
            .float(corner), .float(strength), .float(density), .float(horizontal ? 1 : 0)
        )
    }
}
