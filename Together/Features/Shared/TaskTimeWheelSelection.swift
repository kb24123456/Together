import Foundation

/// Both columns describe one local day. Only an explicit choice changes the draft.
struct TaskTimeWheelSelection {
    enum Column { case hour, minute }

    private let calendar: Calendar
    private let minutesByHour: [Int: [Int]]
    let hours: [Int]
    private(set) var hour: Int
    private(set) var minute: Int
    private(set) var draft: ExistingTaskScheduleDraft

    var minutes: [Int] { minutesByHour[hour] ?? [] }

    /// Keep legacy minutes visible in the nearest slot until the user edits the time.
    var displayedMinute: Int {
        draft.selectedTime.map { calendar.component(.minute, from: $0) } ?? minute
    }

    init(draft: ExistingTaskScheduleDraft, seed: Date, calendar: Calendar) {
        self.draft = draft
        self.calendar = calendar
        let day = draft.selectedDate
        let step = ExistingTaskScheduleEditorPolicy.timeMinuteInterval
        let regularMinutes = Array(stride(from: 0, to: 60, by: step))
        let regularDay = calendar.dateInterval(of: .day, for: day)?.duration == 86_400
        var choices: [Int: [Int]] = [:]
        for hour in 0..<24 {
            // Time-zone transitions can skip part of an hour, or a whole hour.
            let minutes = regularDay ? regularMinutes : regularMinutes.filter { minute in
                guard let time = calendar.date(
                    bySettingHour: hour, minute: minute, second: 0, of: day,
                    matchingPolicy: .strict, repeatedTimePolicy: .first
                ) else { return false }
                return calendar.isDate(time, inSameDayAs: day)
            }
            if !minutes.isEmpty { choices[hour] = minutes }
        }
        minutesByHour = choices
        hours = choices.keys.sorted()

        let initial = draft.selectedTime ?? seed
        let h = calendar.component(.hour, from: initial)
        let m = calendar.component(.minute, from: initial)
        // An unset seed can round up to the next hour but never to the next day.
        let candidates = draft.hasExplicitTime ? [h] : hours
        let target = h * 60 + m
        let nearest = candidates.flatMap { hour in
            (choices[hour] ?? []).map { hour * 60 + $0 }
        }.min { abs($0 - target) < abs($1 - target) } ?? 0
        hour = nearest / 60
        minute = nearest % 60
    }

    mutating func select(_ column: Column, value: Int) {
        let newHour = column == .hour ? value : hour
        guard let validMinutes = minutesByHour[newHour] else { return }
        let newMinute: Int
        if column == .minute {
            guard validMinutes.contains(value) else { return }
            newMinute = value
        } else {
            newMinute = validMinutes.min { abs($0 - minute) < abs($1 - minute) } ?? minute
        }
        guard let date = calendar.date(
            bySettingHour: newHour, minute: newMinute, second: 0, of: draft.selectedDate,
            matchingPolicy: .strict, repeatedTimePolicy: .first
        ), calendar.isDate(date, inSameDayAs: draft.selectedDate) else { return }
        hour = newHour
        minute = newMinute
        draft.selectTime(date, calendar: calendar)
    }
}
