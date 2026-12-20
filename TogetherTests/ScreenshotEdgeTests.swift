import CoreGraphics
import Testing
@testable import Together

struct ScreenshotEdgeTests {
    private func image(border: CGFloat, center: CGFloat, alpha: CGFloat = 1) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: 160, height: 80, bitsPerComponent: 8,
                                             bytesPerRow: 160 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: border, green: border, blue: border, alpha: alpha))
        context.fill(CGRect(x: 0, y: 0, width: 160, height: 80))
        context.setFillColor(CGColor(red: center, green: center, blue: center, alpha: 1))
        context.fill(CGRect(x: 6, y: 6, width: 148, height: 68))
        return try #require(context.makeImage())
    }

    @Test func whitePerimeterGetsASubtleShadowOnlyOnLightCanvas() async throws {
        let edge = await ScreenshotEdge.measure(try image(border: 0.99, center: 0))
        #expect(edge.light == 1 && edge.dark == 0)
        let light = edge.treatment(isDark: false, increasedContrast: false)
        let dark = edge.treatment(isDark: true, increasedContrast: false)
        #expect(light.stroke > dark.stroke)
        #expect(light.shadow > 0 && light.shadow < 0.06)
        #expect(dark.shadow == 0)
    }

    @Test func darkOnDarkUsesALighterOutlineWithoutAShadow() async throws {
        let edge = await ScreenshotEdge.measure(try image(border: 0.11, center: 1))
        #expect(edge.light == 0 && edge.dark == 1)
        let standard = edge.treatment(isDark: true, increasedContrast: false)
        let increased = edge.treatment(isDark: true, increasedContrast: true)
        #expect(standard.stroke < increased.stroke)
        #expect(standard.shadow == 0 && increased.shadow == 0)
    }

    @Test func naturalContrastDoesNotGetAnExtraShadow() async throws {
        let edge = await ScreenshotEdge.measure(try image(border: 0.7, center: 1))
        #expect(edge == ScreenshotEdge())
        #expect(edge.treatment(isDark: false, increasedContrast: false).shadow == 0)
    }

    @Test func partiallyWhiteEdgesUseAnIntermediateStrength() async throws {
        let context = try #require(CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8,
                                             bytesPerRow: 64 * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 64))
        let edge = await ScreenshotEdge.measure(try #require(context.makeImage()))
        #expect(edge.light == 0.5 && edge.dark == 0)
        let light = edge.treatment(isDark: false, increasedContrast: false)
        #expect(light.shadow > 0 && light.shadow < 0.055)
    }

    @Test func transparentPerimeterMatchesBothBackgrounds() async throws {
        let edge = await ScreenshotEdge.measure(try image(border: 0, center: 1, alpha: 0))
        #expect(edge.light == 1 && edge.dark == 1)
    }
}
