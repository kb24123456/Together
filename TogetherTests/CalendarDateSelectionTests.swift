import Foundation
import Testing
@testable import Together

@MainActor
@Suite("Calendar tap and drag selection")
struct CalendarDateSelectionTests {
    private func calendar(_ zone: String = "Asia/Shanghai") -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone)!
        return value
    }

    private func date(_ day: Int, month: Int = 10, year: Int = 2026, calendar: Calendar) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    @Test func addingRangeAndBacktrackingPreservesOriginalSelection() throws {
        let cal = calendar()
        let days = try (1...12).map { try date($0, calendar: cal) }
        let baseline: Set<Date> = [days[0], days[4], days[11]]
        let drag = CalendarDateSelectionRange(anchor: days[2], selected: baseline, calendar: cal)
        #expect(drag.selection(through: days[7], calendar: cal) == baseline.union(days[2...7]))
        #expect(drag.selection(through: days[3], calendar: cal) == baseline.union(days[2...3]))
        #expect(drag.selection(through: days[1], calendar: cal) == baseline.union(days[1...2]))
        #expect(baseline == [days[0], days[4], days[11]])
    }

    @Test func removingRangeAndBacktrackingRestoresDatesOutsideRange() throws {
        let cal = calendar()
        let days = try (1...10).map { try date($0, calendar: cal) }
        let baseline = Set(days[1...8])
        let drag = CalendarDateSelectionRange(anchor: days[3], selected: baseline, calendar: cal)
        #expect(drag.selection(through: days[7], calendar: cal) == Set([days[1], days[2], days[8]]))
        #expect(drag.selection(through: days[4], calendar: cal) == baseline.subtracting(days[3...4]))
        #expect(drag.selection(through: days[2], calendar: cal) == baseline.subtracting(days[2...3]))
    }

    @Test func rangeUsesNaturalDaysAcrossDaylightSavingAndYearBoundary() throws {
        let cal = calendar("America/New_York")
        let springDays = try (7...10).map { try date($0, month: 3, calendar: cal) }
        let spring = CalendarDateSelectionRange(anchor: springDays[0], selected: [], calendar: cal)
        #expect(spring.selection(through: springDays[3], calendar: cal) == Set(springDays))
        #expect(springDays[2].timeIntervalSince(springDays[1]) == 23 * 3600)

        let dec31 = try date(31, month: 12, calendar: cal)
        let jan2 = try date(2, month: 1, year: 2027, calendar: cal)
        let jan1 = try date(1, month: 1, year: 2027, calendar: cal)
        let year = CalendarDateSelectionRange(anchor: jan2, selected: [], calendar: cal)
        #expect(year.selection(through: dec31, calendar: cal) == [dec31, jan1, jan2])
    }

    @Test func capsulesSplitAtWeeksGapsAndMonthBoundaries() throws {
        let cal = calendar()
        let month = try date(1, calendar: cal)
        let grid = ExistingTaskMonthGrid.dates(for: month, calendar: cal)
        // October starts Thursday: selected Sep 30 must not bridge into October.
        let selected = try Set([date(30, month: 9, calendar: cal)] + [1, 2, 3, 4, 6, 7, 31].map { try date($0, calendar: cal) })
        let segments = CalendarDateSelectionSegment.segments(grid: grid, selected: selected, month: month, calendar: cal)
        #expect(segments == [
            CalendarDateSelectionSegment(row: 0, ordinal: 0, firstColumn: 4, lastColumn: 6),
            CalendarDateSelectionSegment(row: 1, ordinal: 0, firstColumn: 0, lastColumn: 0),
            CalendarDateSelectionSegment(row: 1, ordinal: 1, firstColumn: 2, lastColumn: 3),
            CalendarDateSelectionSegment(row: 4, ordinal: 0, firstColumn: 6, lastColumn: 6)
        ])
        #expect(Set(segments.map(\.id)).count == segments.count)
        #expect(CalendarDateSelectionSegment.segments(grid: grid, selected: [], month: month, calendar: cal).isEmpty)
    }

    @Test func hitTestingRejectsBlanksRowGapsAndOutsideCalendar() throws {
        let cal = calendar()
        let month = try date(1, calendar: cal)
        let grid = ExistingTaskMonthGrid.dates(for: month, calendar: cal)
        let hit: (CGFloat, CGFloat) -> Date? = { x, y in
            CalendarDateSelectionGrid.date(at: CGPoint(x: x, y: y), width: 350, cellHeight: 44,
                rowSpacing: 4, grid: grid, month: month, calendar: cal)
        }
        #expect(hit(225, 22) == month)
        let oct4 = try date(4, calendar: cal)
        #expect(hit(25, 70) == oct4)
        #expect(hit(0, 0) == nil)
        #expect(hit(225, 46) == nil)
        #expect(hit(225, -1) == nil)
        #expect(hit(-1, 22) == nil)
        #expect(hit(350, 22) == nil)
        #expect(hit(25, 240) == nil)
        #expect(hit(225, 288) == nil)
        let oct3 = try date(3, calendar: cal)
        #expect(hit(349, 43) == oct3)
    }
}
