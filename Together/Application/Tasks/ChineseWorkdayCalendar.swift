import Foundation

/// Mainland China's published nationwide holiday and makeup-workday schedule.
/// 2026: https://www.gov.cn/zhengce/zhengceku/202511/content_7047091.htm
/// Years without a published schedule fall back to Monday through Friday.
nonisolated enum ChineseWorkdayCalendar {
    private static let holidays2026: [ClosedRange<Int>] = [
        20260101...20260103,
        20260215...20260223,
        20260404...20260406,
        20260501...20260505,
        20260619...20260621,
        20260925...20260927,
        20261001...20261007
    ]

    private static let makeupWorkdays2026: Set<Int> = [
        20260104, 20260214, 20260228, 20260509, 20260920, 20261010
    ]

    static func nextWorkday(after date: Date, calendar: Calendar) -> Date {
        var localGregorian = Calendar(identifier: .gregorian)
        localGregorian.timeZone = calendar.timeZone
        var day = localGregorian.startOfDay(for: date)

        // Every published holiday block is finite; this also bounds bad calendar input.
        for _ in 0..<370 {
            guard let followingDay = localGregorian.date(byAdding: .day, value: 1, to: day) else { break }
            day = followingDay
            if isWorkday(day, calendar: localGregorian) { return day }
        }
        return localGregorian.date(byAdding: .day, value: 1, to: date) ?? date
    }

    static let quickActionTitle = "推迟到下个工作日"

    static func quickActionAccessibilityTitle(from date: Date, calendar: Calendar) -> String {
        let target = nextWorkday(after: date, calendar: calendar)
        let localDate = target.formatted(
            .dateTime.year().month().day().weekday(.wide).locale(Locale(identifier: "zh_CN"))
        )
        return "推迟到\(localDate)"
    }

    private static func isWorkday(_ date: Date, calendar: Calendar) -> Bool {
        let components = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let year = components.year, let month = components.month,
              let day = components.day, let weekday = components.weekday else { return false }
        let key = year * 10_000 + month * 100 + day
        if year == 2026 {
            if makeupWorkdays2026.contains(key) { return true }
            if holidays2026.contains(where: { $0.contains(key) }) { return false }
        }
        return weekday != 1 && weekday != 7
    }
}
