import Foundation

nonisolated struct TaskDateArrangementPlannedTask: Equatable, Sendable, Identifiable {
    let id: UUID
    let draft: TaskDraft
}

/// An in-memory copy session. The source task is never modified.
nonisolated struct TaskDateArrangementSession: Equatable, Sendable, Identifiable {
    let id = UUID()
    let source: Item
    var dates: Set<DateComponents> = []
    var isSaving = false
    var errorMessage: String?
    var plannedTasks: [TaskDateArrangementPlannedTask] = []
    var savedTaskIDs: Set<UUID> = []

    static func normalizedDates(_ components: Set<DateComponents>, calendar: Calendar = .current) -> Set<Date> {
        Set(components.compactMap { value in
            guard value.year != nil, value.month != nil, value.day != nil else { return nil }
            // Interpret the picker selection in the same calendar and time zone.
            var day = DateComponents(era: value.era, year: value.year, month: value.month, day: value.day)
            day.isLeapMonth = value.isLeapMonth
            return calendar.date(from: day).map { calendar.startOfDay(for: $0) }
        })
    }

    func makePlan(calendar: Calendar = .current) -> [TaskDateArrangementPlannedTask] {
        Self.normalizedDates(dates, calendar: calendar).sorted().map { day in
            var draft = TaskDraft(item: source)
            draft.status = .inProgress
            draft.isDraft = false
            draft.shouldFollowOnCreation = false
            draft.subtasks = source.subtasks.map {
                TaskSubtaskDraft(title: $0.title, sortOrder: $0.sortOrder)
            }
            if source.hasExplicitTime, let sourceDue = source.dueAt {
                let clock = calendar.dateComponents([.hour, .minute, .second], from: sourceDue)
                draft.dueAt = calendar.nextDate(
                    after: day.addingTimeInterval(-1), matching: clock,
                    matchingPolicy: .nextTimePreservingSmallerComponents,
                    repeatedTimePolicy: .first, direction: .forward
                ) ?? day
                draft.remindAt = source.remindAt.map {
                    (draft.dueAt ?? day).addingTimeInterval(-max(0, sourceDue.timeIntervalSince($0)))
                }
            } else {
                draft.dueAt = day
                draft.hasExplicitTime = false
                draft.remindAt = nil
            }
            return TaskDateArrangementPlannedTask(id: UUID(), draft: draft)
        }
    }
}
