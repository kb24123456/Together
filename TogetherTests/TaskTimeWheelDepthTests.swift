import Foundation
import Testing
@testable import Together

struct TaskTimeWheelDepthTests {
    @Test func snappedRowsCenterOnColonEvenWithFractionalVisibleRows() {
        for count in [6, 12, 23, 24] {
            for size: CGFloat in [49, 55, 57.5, 58, 64, 78, 88] {
                let grid = TaskTimeWheelLayout(size: size, count: count)
                for row in 0..<count {
                    // The recording shows a resting error of about 0.35 row.
                    for displacement: CGFloat in [-0.49, -0.35, 0, 0.35, 0.49] {
                        let proposed = (CGFloat(row) + displacement) * grid.pitch
                        let index = grid.row(at: proposed)
                        let center = grid.inset + (CGFloat(row) + 0.5) * grid.pitch
                        #expect(index == row)
                        #expect(center - grid.offset(for: index) == grid.height / 2)
                    }
                }
                #expect(grid.row(at: -150) == 0)
                #expect(grid.row(at: grid.height * 10) == count - 1)
                #expect(grid.offset(for: count - 1) == 2 * grid.inset + CGFloat(count) * grid.pitch - grid.height)
            }
        }
    }

    @Test func defaultDigitsKeepTheExistingWheelFootprint() {
        let size = TaskTimeWheelLayout.defaultDigitSize
        let grid = TaskTimeWheelLayout(size: size, count: 24)
        #expect(size == 58)
        #expect(TaskTimeWheelLayout.dotDiameter(size: size) == 7)
        #expect(TaskTimeWheelLayout.columnWidth(availableWidth: 354, size: size) == 130)
        #expect(grid.height == 246)
        #expect(grid.pitch == 50)
    }

    @Test func columnSpacingReservesRoomForColonWithoutCrowdingNarrowSheets() {
        for (width, size): (CGFloat, CGFloat) in [(210, 64), (300, 88), (318, 58), (318, 64), (740, 49)] {
            let column = TaskTimeWheelLayout.columnWidth(availableWidth: width, size: size)
            let gap = (column - size * 1.38 - TaskTimeWheelLayout.dotDiameter(size: size)) / 2
            #expect(column * 2 <= width)
            #expect(gap >= size * 0.06)
            #expect(column <= size * 130 / 58)
            if width == 318 { #expect(gap > 20) }
            if width == 318 && size == 58 { #expect(column == 130) }
        }
    }

    @Test func readoutCentersInTheSheetIncludingItsBottomSafeArea() {
        for compact in [true, false] {
            let grid = TaskTimeWheelLayout(size: compact ? 55 : 58, count: 24)
            for inset: CGFloat in [0, 21, 34, 39] {
                for hint: CGFloat in [20, 28, 48] {
                    let padding = TaskTimeWheelLayout.verticalPadding(
                        bottomInset: inset, hintHeight: hint, compact: compact
                    )
                    let fullHeight = padding.top + grid.height + padding.bottom + inset
                    #expect(padding.top + grid.height / 2 == fullHeight / 2)
                    #expect(padding.bottom >= hint)
                    #expect(padding.top >= (compact ? 32 : 48))
                }
            }
        }
    }

    private func depth(_ rows: CGFloat) -> TaskTimeWheelDepth {
        TaskTimeWheelDepth(rows: rows, pitch: 50, reduceMotion: false, highContrast: false, reduceTransparency: false)
    }

    @Test func fixedCenterAndSymmetricFalloff() {
        let center = depth(0)
        #expect(center.scale == 1 && center.verticalScale == 1)
        #expect(center.opacity == 1 && center.offset == 0)
        #expect(depth(1).blur == 0)
        #expect(abs(depth(2).blur - 0.6) < 0.001)
        #expect(abs(depth(3).blur - 1.8) < 0.001)
        for (row, width) in [1.0, 0.90, 0.84, 0.80].enumerated() {
            let level = depth(CGFloat(row))
            #expect(abs(level.scale - width) < 0.001)
            #expect(abs(level.verticalScale - width * cos(CGFloat(row) * .pi / 7.5)) < 0.001)
        }
        for i in 1...30 {
            let row = CGFloat(i) / 10
            let top = depth(-row)
            let bottom = depth(row)
            let prior = depth(row - 0.1)
            #expect(top.offset == -bottom.offset)
            #expect(top.blur == bottom.blur && top.scale == bottom.scale)
            #expect(bottom.scale <= prior.scale && bottom.opacity <= prior.opacity)
            #expect(bottom.verticalScale <= prior.verticalScale && bottom.verticalScale > 0)
            #expect(bottom.blur >= prior.blur)
        }
    }

    @Test func sevenRowsFitAndStayTappableAcrossTextSizes() {
        for size: CGFloat in [49, 55, 57.5, 58, 64, 78, 88] {
            let grid = TaskTimeWheelLayout(size: size, count: 12)
            let middle = grid.height / 2
            func y(_ distance: CGFloat) -> CGFloat {
                middle + distance * grid.pitch + TaskTimeWheelLayout.visualOffset(rows: distance, pitch: grid.pitch)
            }
            for i in -3...3 {
                let point = y(CGFloat(i))
                #expect(point > 0 && point < grid.height)
                #expect(grid.tappedRow(at: point, centeredOn: 6) == 6 + i)
            }
            #expect(y(4) > grid.height && y(-4) < 0)
            #expect(y(3) - y(2) < y(2) - y(1))
            #expect(y(2) - y(1) < y(1) - y(0))
            #expect(grid.tappedRow(at: y(-1), centeredOn: 0) == nil)
            #expect(grid.tappedRow(at: y(1), centeredOn: 11) == nil)
            for step in 1...48 {
                #expect(y(CGFloat(step) / 10) > y(CGFloat(step - 1) / 10))
            }
        }
    }

    @Test func projectedRowsStaySeparatedWhileDragging() {
        let grid = TaskTimeWheelLayout(size: 58, count: 24)
        for step in -400...300 {
            let row = CGFloat(step) / 100
            let first = depth(row)
            let second = depth(row + 1)
            let separation = grid.pitch + second.offset - first.offset
            let halfHeights = grid.pitch * (first.verticalScale + second.verticalScale) / 2
            #expect(separation > halfHeights)
        }
    }

    @Test func accessibilityAvoidsBlurAndPerspective() {
        let reduced = TaskTimeWheelDepth(rows: 2, pitch: 50, reduceMotion: true, highContrast: false, reduceTransparency: true)
        #expect(reduced.blur == 0 && reduced.offset == depth(2).offset)
        #expect(reduced.scale == reduced.verticalScale)
        let increased = TaskTimeWheelDepth(rows: 2, pitch: 50, reduceMotion: false, highContrast: true, reduceTransparency: false)
        #expect(increased.blur == 0 && increased.opacity > depth(2).opacity)
    }
}
