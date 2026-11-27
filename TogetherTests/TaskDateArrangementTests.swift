import Foundation
import Testing
@testable import Together

@MainActor
@Suite("Task date arrangement copies")
struct TaskDateArrangementTests {
    private func calendar(_ zone: String = "Asia/Shanghai") -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone)!
        return value
    }

    @Test func copiedTasksHaveIndependentIDsAndResetCompletion() throws {
        let cal = calendar()
        let due = try #require(cal.date(from: DateComponents(year: 2026, month: 10, day: 9, hour: 9, minute: 30)))
        let next = try #require(cal.date(byAdding: .day, value: 1, to: due))
        var source = MockDataFactory.makeItems()[0]
        source.dueAt = due
        source.hasExplicitTime = true
        source.remindAt = due.addingTimeInterval(-900)
        source.notes = "饭后"
        source.isUrgent = true
        source.isFollowed = true
        source.status = .completed
        source.completedAt = .now
        source.subtasks = [TaskSubtask(itemID: source.id, creatorID: source.creatorID, title: "记录剂量", isCompleted: true, sortOrder: 0)]
        var session = TaskDateArrangementSession(source: source)
        session.dates = Set([due, next].map { cal.dateComponents([.year, .month, .day], from: $0) })
        let plan = session.makePlan(calendar: cal)
        #expect(plan.count == 2)
        #expect(Set(plan.map(\.id)).count == 2)
        #expect(plan.allSatisfy { $0.id != source.id && $0.draft.title == source.title })
        #expect(plan.allSatisfy { $0.draft.notes == "饭后" && $0.draft.isUrgent && $0.draft.status == .inProgress })
        #expect(plan.allSatisfy { !$0.draft.shouldFollowOnCreation && !$0.draft.subtasks[0].isCompleted })
        #expect(plan[0].draft.subtasks[0].id != plan[1].draft.subtasks[0].id)
        #expect(plan.allSatisfy { $0.draft.subtasks[0].id != source.subtasks[0].id && $0.draft.subtasks[0].sourceTaskID == nil })
        #expect(plan.map(\.draft.dueAt) == [due, next])
        #expect(plan.allSatisfy { $0.draft.remindAt == $0.draft.dueAt?.addingTimeInterval(-900) })
        #expect(session.source == source)
    }

    @Test func dateOnlySelectionNormalizesAndDeduplicatesDays() throws {
        let cal = calendar()
        let components: Set<DateComponents> = [
            DateComponents(year: 2026, month: 10, day: 9, hour: 9),
            DateComponents(year: 2026, month: 10, day: 9, hour: 18),
            DateComponents(year: 2026, month: 10, day: 11)
        ]
        let dates = TaskDateArrangementSession.normalizedDates(components, calendar: cal)
        #expect(dates.count == 2)
        var source = MockDataFactory.makeItems()[0]
        source.hasExplicitTime = false
        source.remindAt = .now
        var session = TaskDateArrangementSession(source: source)
        #expect(session.makePlan(calendar: cal).isEmpty)
        session.dates = components
        let plan = session.makePlan(calendar: cal)
        #expect(plan.allSatisfy { !$0.draft.hasExplicitTime && $0.draft.remindAt == nil })
        #expect(Set(plan.compactMap(\.draft.dueAt)) == dates)
    }

    @Test func explicitTimeKeepsLocalClockAcrossDaylightSaving() throws {
        let cal = calendar("America/New_York")
        var source = MockDataFactory.makeItems()[0]
        let due = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 2, minute: 30)))
        source.dueAt = due
        source.hasExplicitTime = true
        var session = TaskDateArrangementSession(source: source)
        session.dates = Set([7, 8, 9].map { DateComponents(year: 2026, month: 3, day: $0) })
        let times = session.makePlan(calendar: cal).compactMap(\.draft.dueAt)
        #expect(times.map { cal.component(.hour, from: $0) } == [2, 3, 2])
        #expect(times.allSatisfy { cal.component(.minute, from: $0) == 30 })
    }
}
