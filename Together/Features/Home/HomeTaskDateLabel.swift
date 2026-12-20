import Foundation

enum HomeTaskDateLabel {
    static func text(for item: Item, calendar: Calendar = .current) -> String {
        if let dueAt = item.dueAt {
            guard item.hasExplicitTime else {
                return monthDayText(for: dueAt, calendar: calendar)
            }
            return hourMinuteText(for: dueAt, calendar: calendar)
        }

        return monthDayText(for: item.createdAt, calendar: calendar)
    }

    private static func monthDayText(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.month, .day], from: date)
        let month = components.month ?? 1
        let day = components.day ?? 1
        return "\(month)月\(day)日"
    }

    private static func hourMinuteText(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        return String(format: "%02d:%02d", hour, minute)
    }
}

enum CompletedTaskRange: Hashable, Sendable {
    case today
    case week
    case month
    case all

    func bounds(for date: Date, calendar: Calendar = .current) -> CompletedTaskRangeBounds {
        switch self {
        case .today:
            let start = calendar.startOfDay(for: date)
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            return CompletedTaskRangeBounds(lowerBound: start, upperBound: end)
        case .week, .month:
            let component: Calendar.Component = self == .week ? .weekOfYear : .month
            guard let interval = calendar.dateInterval(of: component, for: date) else {
                return Self.today.bounds(for: date, calendar: calendar)
            }
            return CompletedTaskRangeBounds(lowerBound: interval.start, upperBound: interval.end)
        case .all:
            return CompletedTaskRangeBounds(lowerBound: nil, upperBound: nil)
        }
    }
}

enum HomeCompletionScope: String, Identifiable, CaseIterable {
    case today, week

    var id: Self { self }
    var title: String { self == .today ? "今天已完成" : "本周已完成" }
    var range: CompletedTaskRange { self == .today ? .today : .week }

    func navigationSubtitle(menuCounts: [Self: Int], loadedCount: Int?) -> String {
        guard let count = loadedCount ?? menuCounts[self] else { return "共 – 项" }
        return "共 \(count) 项"
    }
}

struct CompletedTaskRangeBounds: Equatable, Sendable {
    let lowerBound: Date?
    let upperBound: Date?

    var requiredRange: Range<Date> {
        (lowerBound ?? .distantPast)..<(upperBound ?? .distantFuture)
    }
}
