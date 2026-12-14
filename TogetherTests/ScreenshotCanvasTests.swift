import Foundation
import Testing
@testable import Together

struct ScreenshotCanvasTests {
    @Test func portraitAndTwoWideShotsBalanceIncludingCaptions() throws {
        let block = try #require(ScreenshotCanvas.blocks(aspects: [0.56, 1.4, 1.6], width: 350, minimum: 104, caption: 54).first)
        #expect(block.stacked)
        let sizes = block.sizes
        #expect(sizes.count == 3)
        #expect(abs(sizes[0].height - sizes[1].height - sizes[2].height - 54 - ScreenshotCanvas.gap) < 0.01)
        #expect(sizes[0].width + sizes[1].width + ScreenshotCanvas.gap == 350)
        #expect(sizes[1].width == sizes[2].width)
    }

    @Test func contentChoosesSinglePairAndTripleWithoutChangingOrder() {
        let blocks = ScreenshotCanvas.blocks(aspects: [3.5, 1, 1, 1, 0.8, 1.2], width: 350, minimum: 104, caption: 54)
        #expect(blocks.map(\.id) == [0, 1, 4])
        #expect(blocks.map(\.sizes.count) == [1, 3, 2])
        #expect(blocks.last!.sizes[0].width < blocks.last!.sizes[1].width)
    }

    @Test func narrowWidthsAndLargerTextReduceDensity() {
        let aspects: [CGFloat] = [1, 1, 1, 0.5, 1.3, 1.4]
        for (width, minCell) in [(CGFloat(200), CGFloat(104)), (350, 350), (680, 680)] {
            let blocks = ScreenshotCanvas.blocks(aspects: aspects, width: width, minimum: minCell, caption: 70)
            #expect(blocks.allSatisfy { $0.sizes.count == 1 })
        }
    }

    @Test func manySizesRemainFiniteAndWithinBounds() {
        let aspects: [CGFloat] = [0, 0.02, 0.6, 1.2, 0.45, 1.9, 1.8, 2.2, .infinity, 0.1, 0.65, 0.7, 1, 3, 16, .nan]
        for width in stride(from: CGFloat(240), through: 880, by: 13) {
            let blocks = ScreenshotCanvas.blocks(aspects: aspects, width: width, minimum: 104, caption: 54)
            var consumed = 0
            for block in blocks {
                #expect(block.id == consumed)
                consumed += block.sizes.count
                let row = block.sizes.prefix(block.stacked ? 2 : block.sizes.count)
                let total = row.map(\.width).reduce(0, +) + CGFloat(row.count - 1) * ScreenshotCanvas.gap
                if block.sideCaption {
                    #expect(total + 104 + ScreenshotCanvas.gap <= width)
                } else {
                    #expect(abs(total - width) < 0.01)
                }
                #expect(block.sizes.allSatisfy { $0.width >= 104 && $0.height.isFinite && $0.height >= 44 })
            }
            #expect(consumed == aspects.count)
        }
    }

    @Test func lonePortraitUsesSideCaptionWithoutStretching() throws {
        let portrait = try #require(ScreenshotCanvas.blocks(aspects: [0.5], width: 350, minimum: 104, caption: 54).first)
        #expect(portrait.sideCaption)
        #expect(portrait.sizes.first?.height == 390)
        #expect(portrait.sizes.first?.width == 195)
    }

    @Test func filterPartitionsImagesAndRetainsBothInAll() {
        #expect(ScreenshotFilter.all.includes(completed: true))
        #expect(ScreenshotFilter.all.includes(completed: false))
        #expect(!ScreenshotFilter.pending.includes(completed: true))
        #expect(ScreenshotFilter.pending.includes(completed: false))
        #expect(ScreenshotFilter.completed.includes(completed: true))
        #expect(!ScreenshotFilter.completed.includes(completed: false))
    }
}
