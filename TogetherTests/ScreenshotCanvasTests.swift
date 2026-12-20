import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Together

struct ScreenshotCanvasTests {
    @Test func indexThumbnailHeaderSuppliesLayoutWithoutLoadingTheOriginal() throws {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        let context = try #require(CGContext(data: nil, width: 240, height: 135, bitsPerComponent: 8,
                                             bytesPerRow: 240 * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        try #require(CGImageDestinationFinalize(destination))
        #expect(ScreenshotCanvas.aspect(of: data as Data) == CGFloat(240) / 135)
        #expect(ScreenshotCanvas.aspect(of: Data()) == nil)
    }

    @Test func sameAspectUsesActualPixelsAndDisplayScale() {
        let slot = CGSize(width: 346, height: 100)
        let crop = CGSize(width: 360, height: 90)
        #expect(ScreenshotCanvas.fittedSize(pixels: crop, in: slot, displayScale: 3) == CGSize(width: 120, height: 30))
        #expect(ScreenshotCanvas.fittedSize(pixels: crop, in: slot, displayScale: 2) == CGSize(width: 180, height: 45))
        #expect(ScreenshotCanvas.fittedSize(pixels: CGSize(width: 1600, height: 400), in: slot,
                                           displayScale: 3) == CGSize(width: 346, height: 86.5))
        #expect(ScreenshotCanvas.fittedSize(pixels: .zero, in: slot, displayScale: 3) == .zero)
    }

    @Test func entireCropFitsInEverySlotIncludingExtremeRatios() {
        let images = [CGSize(width: 1200, height: 60), CGSize(width: 750, height: 4096),
                      CGSize(width: 48, height: 48), CGSize(width: 1206, height: 2622)]
        for width: CGFloat in [264, 346, 620] {
            let input = day(images.map { $0.width / $0.height })
            let slots = ScreenshotCanvas.rows(days: [input], width: width, minimum: 140)
                .flatMap { Array(repeating: $0.size, count: $0.secondID == nil ? 1 : 2) }
            #expect(slots.count == images.count)
            for (slot, pixels) in zip(slots, images) {
                let fit = ScreenshotCanvas.fittedSize(pixels: pixels, in: slot, displayScale: 3)
                #expect(fit.width > 0 && fit.width <= slot.width + 0.001)
                #expect(fit.height > 0 && fit.height <= slot.height + 0.001)
                #expect(fit.width * 3 <= pixels.width + 0.001 && fit.height * 3 <= pixels.height + 0.001)
                #expect(abs(fit.width / fit.height - pixels.width / pixels.height) < 0.001)
            }
        }
    }

    private func day(_ ratios: [CGFloat], fits: Bool = true) -> ScreenshotCanvas.Day {
        ScreenshotCanvas.Day(items: ratios.map { (UUID(), $0) }, headerFits: fits)
    }

    @Test func fiveMixedCropsKeepColumnsAndAFullWidthMessageInOrder() {
        let input = day([0.87, 0.86, 4.6, 1.8, 1.65])
        let rows = ScreenshotCanvas.rows(days: [input], width: 346, minimum: 140)
        #expect(rows.map(\.start) == [0, 2, 3])
        #expect(rows.map(\.header) == [0, nil, nil])
        #expect(rows.map(\.size) == [CGSize(width: 165, height: 192), CGSize(width: 346, height: 75),
                                     CGSize(width: 165, height: 100)])
        #expect(rows.flatMap { [$0.id, $0.secondID].compactMap { $0 } } == input.items.map(\.id))
    }

    @Test func adjacentOneImageDatesKeepTheirHeadingsAndPagingOrder() {
        let days = [day([1.65]), day([1.55]), day([0.88, 0.87, 4.6]), day([1]), day([1.1])]
        let rows = ScreenshotCanvas.rows(days: days, width: 346, minimum: 140)
        #expect(rows.map(\.start) == [0, 2, 4, 5])
        #expect(rows.map(\.header) == [0, 2, nil, 3])
        #expect(rows.map(\.pairedDays) == [true, false, false, true])
        #expect(rows.first?.size == CGSize(width: 165, height: 106))
        #expect(rows.flatMap { [$0.id, $0.secondID].compactMap { $0 } } == days.flatMap { $0.items.map(\.id) })
    }

    @Test func unequalHeightsLongDatesAndMessageStripsKeepSeparateHeaders() {
        for pair in [[day([1.6]), day([0.6])], [day([1], fits: false), day([1])],
                     [day([1]), day([1], fits: false)], [day([3]), day([3.5])]] {
            let rows = ScreenshotCanvas.rows(days: pair, width: 346, minimum: 140)
            #expect(rows.map(\.header) == [0, 1])
            #expect(rows.allSatisfy { !$0.pairedDays && $0.secondID == nil })
        }
    }

    @Test func loneItemsRemainInOneColumnAndNeverFillAnotherDatesLastRow() {
        let rows = ScreenshotCanvas.rows(days: [day([1, 1, 1]), day([1]), day([1, 3, 0.5])],
                                         width: 346, minimum: 140)
        #expect(rows.map(\.start) == [0, 2, 3, 4, 5, 6])
        #expect(rows.map(\.header) == [0, nil, 1, 2, nil, nil])
        #expect(rows.map { $0.size.width } == [165, 165, 165, 165, 346, 165])
        #expect(rows.last?.size.height == 198)
    }

    @Test func narrowAndAccessibilityLayoutsUseSingleColumns() {
        let days = [day([1]), day([1]), day([0.45, 1, 1, 12])]
        for (width, minimum) in [(CGFloat(264), CGFloat(140)), (346, 180), (640, 640)] {
            let rows = ScreenshotCanvas.rows(days: days, width: width, minimum: minimum)
            #expect(rows.count == 6)
            #expect(rows.allSatisfy { $0.size.width == width && $0.secondID == nil && !$0.pairedDays })
            #expect(rows.map(\.header) == [0, 1, 2, nil, nil, nil])
        }
    }

    @Test func anchorsSurviveReflowAndMoveToTheNearestRowAfterRemoval() {
        var input = day([1, 1, 1, 1, 1])
        let ids = input.items.map(\.id)
        let before = ScreenshotCanvas.rows(days: [input], width: 346, minimum: 140)
        input = ScreenshotCanvas.Day(items: Array(input.items.dropFirst()))
        let after = ScreenshotCanvas.rows(days: [input], width: 346, minimum: 140)
        #expect(ScreenshotCanvas.anchor(for: ids[2], from: before, in: after) == ids[1])
        #expect(ScreenshotCanvas.anchor(for: ids[0], from: before, in: after) == ids[1])
        #expect(ScreenshotCanvas.anchor(for: ids[4], from: before, in: Array(before.dropLast())) == ids[2])
        #expect(ScreenshotCanvas.anchor(for: ids[0], from: before, in: []) == nil)
        #expect(ScreenshotCanvas.anchor(for: UUID(), from: before, in: after) == nil)
    }

    @Test func pairedDatesFollowSurvivingTasksAfterSeveralRemovalsAndScopeChanges() {
        let days = (0..<8).map { _ in day([1]) }
        let before = ScreenshotCanvas.rows(days: days, width: 346, minimum: 140)
        let kept = [days[3], days[5], days[6], days[7]]
        let after = ScreenshotCanvas.rows(days: kept, width: 346, minimum: 140)
        let removed = days[4].items[0].id
        #expect(ScreenshotCanvas.anchor(for: removed, from: before, in: after) == days[3].items[0].id)
        let otherScope = ScreenshotCanvas.rows(days: [day([1]), day([1])], width: 346, minimum: 140)
        #expect(ScreenshotCanvas.anchor(for: removed, from: before, in: otherScope) == nil)
        let single = ScreenshotCanvas.rows(days: kept, width: 346, minimum: 220)
        let right = kept[1].items[0].id
        #expect(ScreenshotCanvas.anchor(for: right, from: single, in: after) == kept[0].items[0].id)
        #expect(ScreenshotCanvas.anchor(for: right, from: after, in: single) == right)
    }

    @Test func allItemsAppearOnceAcrossWidthsAndExtremeRatios() {
        let days = [day([0, 0.02, 0.6, 1.2, 0.45, 1.9, 1.8, 2.2, .infinity, 0.1, 0.65, 0.7, 1, 3, 16, .nan]),
                    day([1]), day([1]), day([1, 1, 1])]
        let ids = days.flatMap { $0.items.map(\.id) }
        for width in stride(from: CGFloat(240), through: 880, by: 13) {
            let rows = ScreenshotCanvas.rows(days: days, width: width, minimum: 140)
            #expect(rows.flatMap { [$0.id, $0.secondID].compactMap { $0 } } == ids)
            #expect(rows.flatMap(\.indices) == Array(ids.indices))
            for row in rows {
                #expect(row.id == ids[row.start])
                #expect(row.size.height.isFinite && (48...218).contains(row.size.height))
                #expect(row.size.width == width || row.size.width * 2 + ScreenshotCanvas.gap == width)
                if let second = row.secondID {
                    #expect(second == ids[row.start + 1])
                    #expect(row.size.width * 2 + ScreenshotCanvas.gap == width)
                }
            }
        }
    }
}
