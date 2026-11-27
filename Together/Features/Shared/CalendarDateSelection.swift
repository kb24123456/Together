import Foundation

/// Derive every drag update from the initial selection, including backtracking.
nonisolated struct CalendarDateSelectionRange {
    let anchor: Date
    let baseline: Set<Date>
    let addsDates: Bool

    init(anchor: Date, selected: Set<Date>, calendar: Calendar = .current) {
        self.anchor = calendar.startOfDay(for: anchor)
        baseline = Set(selected.map { calendar.startOfDay(for: $0) })
        addsDates = !baseline.contains(self.anchor)
    }

    func selection(through date: Date, calendar: Calendar = .current) -> Set<Date> {
        let end = calendar.startOfDay(for: date)
        var day = min(anchor, end)
        let last = max(anchor, end)
        var result = baseline
        while day <= last {
            if addsDates { result.insert(day) } else { result.remove(day) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day), next > day else { break }
            day = next
        }
        return result
    }
}

nonisolated struct CalendarDateSelectionSegment: Identifiable, Equatable {
    let row: Int
    let ordinal: Int
    let firstColumn: Int
    let lastColumn: Int
    var id: Int { row * 7 + ordinal }

    static func segments(grid: [Date], selected: Set<Date>, month: Date, calendar: Calendar = .current) -> [Self] {
        let selectedDays = Set(selected.map { calendar.startOfDay(for: $0) })
        var result: [Self] = []
        for row in 0..<6 {
            var column = 0
            var ordinal = 0
            while column < 7 {
                let index = row * 7 + column
                guard grid.indices.contains(index),
                      calendar.isDate(grid[index], equalTo: month, toGranularity: .month),
                      selectedDays.contains(calendar.startOfDay(for: grid[index])) else { column += 1; continue }
                let first = column
                while column + 1 < 7, grid.indices.contains(row * 7 + column + 1),
                      calendar.isDate(grid[row * 7 + column + 1], equalTo: month, toGranularity: .month),
                      selectedDays.contains(calendar.startOfDay(for: grid[row * 7 + column + 1])) { column += 1 }
                result.append(Self(row: row, ordinal: ordinal, firstColumn: first, lastColumn: column))
                ordinal += 1
                column += 1
            }
        }
        return result
    }
}

nonisolated enum CalendarDateSelectionGrid {
    static func date(
        at point: CGPoint, width: CGFloat, cellHeight: CGFloat, rowSpacing: CGFloat,
        grid: [Date], month: Date, calendar: Calendar = .current
    ) -> Date? {
        let rowHeight = cellHeight + rowSpacing
        guard width > 0, rowHeight > 0, point.x >= 0, point.x < width, point.y >= 0 else { return nil }
        let column = Int(point.x / (width / 7))
        let row = Int(point.y / rowHeight)
        guard row < 6, point.y - CGFloat(row) * rowHeight < cellHeight else { return nil }
        let index = row * 7 + column
        guard grid.indices.contains(index), calendar.isDate(grid[index], equalTo: month, toGranularity: .month) else { return nil }
        return calendar.startOfDay(for: grid[index])
    }
}
