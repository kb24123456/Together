import CoreGraphics
import Foundation

/// Compare the perimeter, not the text-heavy center, with both canvas colors once.
nonisolated struct ScreenshotEdge: Equatable, Sendable {
    var light: Double = 0
    var dark: Double = 0

    struct Treatment: Equatable {
        let stroke: Double
        let shadow: Double
    }

    func treatment(isDark: Bool, increasedContrast: Bool) -> Treatment {
        let similarity = isDark ? dark : light
        let stroke = (increasedContrast ? 0.18 : 0.055) + similarity * (isDark ? 0.12 : 0.08)
        return Treatment(stroke: stroke, shadow: isDark ? 0 : 0.055 * similarity)
    }

    @concurrent
    static func measure(_ image: CGImage) async -> Self {
        let side = 64
        let stride = side * 4
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: stride, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                          CGBitmapInfo.byteOrder32Big.rawValue) else { return Self() }
        context.setBlendMode(.copy)
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return Self() }

        var nearWhite = 0, nearDark = 0
        func sample(_ x: Int, _ y: Int) {
            let i = y * stride + x * 4
            let luma = (54 * Int(bytes[i]) + 183 * Int(bytes[i + 1]) + 19 * Int(bytes[i + 2])) / 256
            let alpha = Int(bytes[i + 3])
            // The pixels are premultiplied. Transparent pixels match either background.
            if alpha - luma < 10 { nearWhite += 1 }
            if abs(luma - 28 * alpha / 255) < 10 { nearDark += 1 }
        }
        // Twelve samples per side, excluding the corners. Read while the bitmap is alive.
        withExtendedLifetime(context) {
            for n in 0..<12 {
                let p = 10 + n * 4
                sample(p, 1)
                sample(p, side - 2)
                sample(1, p)
                sample(side - 2, p)
            }
        }
        func strength(_ count: Int) -> Double {
            min(1, max(0, Double(count - 16) / 16))
        }
        return Self(light: strength(nearWhite), dark: strength(nearDark))
    }
}
