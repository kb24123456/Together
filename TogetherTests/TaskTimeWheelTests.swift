import Foundation
import Testing
@testable import Together

@MainActor
struct TaskTimeWheelTests {
    private func makeWheel(
        _ zone: String = "Asia/Shanghai", month: Int = 9, day: Int = 17,
        hour: Int = 15, minute: Int = 0, existing: Bool = true
    ) -> TaskTimeWheelSelection {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        let date = calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
        let draft = ExistingTaskScheduleDraft(
            dueAt: date, hasExplicitTime: existing, remindAt: date.addingTimeInterval(-900),
            fallbackDate: date, calendar: calendar
        )
        return TaskTimeWheelSelection(draft: draft, seed: date, calendar: calendar)
    }

    @Test func independentColumnsKeepDateAndReminder() {
        var wheel = makeWheel(minute: 35)
        let day = wheel.draft.selectedDate
        #expect(wheel.hours == Array(0...23))
        #expect(wheel.minutes == Array(stride(from: 0, to: 60, by: 5)))
        wheel.select(.hour, value: 0)
        #expect(wheel.minute == 35)
        #expect(wheel.draft.selectedTime == day.addingTimeInterval(35 * 60))
        wheel.select(.minute, value: 5)
        #expect(wheel.hour == 0)
        #expect(wheel.draft.selectedTime == day.addingTimeInterval(300))
        #expect(wheel.draft.reminderOffset == 900)
        wheel.select(.minute, value: 60)
        wheel.select(.hour, value: 24)
        #expect(wheel.draft.selectedTime == day.addingTimeInterval(300))
        #expect(wheel.draft.selectedDate == day)
        #expect(wheel.draft.reminderOffset == 900)
    }

    @Test func reopeningAfterClearingTimeDoesNotRestoreTheReminder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        var draft = makeWheel(minute: 5).draft
        let day = draft.selectedDate
        draft.setTimeEnabled(false, calendar: calendar)
        var wheel = TaskTimeWheelSelection(draft: draft, seed: day.addingTimeInterval(300), calendar: calendar)
        #expect(wheel.draft.selectedTime == nil)
        #expect(wheel.draft.reminderOffset == nil)
        #expect(wheel.draft.selectedDate == day)
        wheel.select(.hour, value: 23)
        #expect(wheel.draft.selectedTime == day.addingTimeInterval(23 * 3600 + 300))
        #expect(wheel.draft.reminderOffset == nil)
    }

    @Test func unsetTimeUsesASeedWithoutWritingUntilTheCenterIsTapped() {
        var wheel = makeWheel(minute: 13, existing: false)
        #expect(wheel.minute == 15)
        #expect(wheel.draft.selectedTime == nil)
        #expect(wheel.draft.reminderOffset == nil)
        wheel.select(.minute, value: 15)
        #expect(wheel.draft.hasExplicitTime)
        let late = makeWheel(hour: 23, minute: 59, existing: false)
        #expect(late.hour == 23)
        #expect(late.minute == 55)
    }

    @Test func openingPreservesOffGridTimeAndDisplaysItsRealMinute() {
        var wheel = makeWheel(minute: 13)
        #expect(wheel.displayedMinute == 13)
        #expect(wheel.draft.selectedTime == wheel.draft.selectedDate.addingTimeInterval(15 * 3600 + 780))
        wheel.select(.hour, value: 16)
        #expect(wheel.displayedMinute == 15)
        #expect(wheel.draft.reminderOffset == 900)
    }

    @Test func springDayOmitsNonexistentWallClockTimes() {
        var wheel = makeWheel("America/Los_Angeles", month: 3, day: 8, hour: 1, minute: 55)
        #expect(wheel.hours.count == 23)
        #expect(!wheel.hours.contains(2))
        wheel.select(.hour, value: 2)
        #expect(wheel.hour == 1)
        wheel.select(.hour, value: 3)
        #expect(wheel.draft.selectedTime == wheel.draft.selectedDate.addingTimeInterval(2 * 3600 + 55 * 60))
    }

    @Test func partialHourGapOnlyRestrictsAffectedMinutes() {
        var wheel = makeWheel("Australia/Lord_Howe", month: 10, day: 4, hour: 1, minute: 10)
        wheel.select(.hour, value: 2)
        #expect(wheel.minutes == [30, 35, 40, 45, 50, 55])
        #expect(wheel.minute == 30)
        wheel.select(.minute, value: 10)
        #expect(wheel.minute == 30)
        wheel.select(.hour, value: 3)
        #expect(wheel.minutes.count == 12)
    }

    @Test func autumnDayUsesTheFirstRepeatedHourOnce() {
        var wheel = makeWheel("America/Los_Angeles", month: 11, day: 1, hour: 0, minute: 30)
        #expect(wheel.hours.count == 24)
        wheel.select(.hour, value: 1)
        #expect(wheel.draft.selectedTime == wheel.draft.selectedDate.addingTimeInterval(5400))
    }
}
