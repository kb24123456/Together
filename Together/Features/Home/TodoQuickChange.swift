import Foundation

/// A row can change only the selected property, never the task's text.
enum TodoQuickChange {
    case subtask(UUID, completed: Bool)
    case urgent(Bool)
    case schedule(date: Date, time: Date?, reminderOffset: TimeInterval?)
    case clearTime
    case clearReminder

    func apply(to draft: inout TaskDraft, calendar: Calendar = .current) {
        switch self {
        case let .subtask(id, completed):
            guard let index = draft.subtasks.firstIndex(where: { $0.id == id }) else { return }
            draft.subtasks[index].isCompleted = completed
        case .urgent(let urgent):
            draft.isUrgent = urgent
        case let .schedule(date, time, offset):
            let dueAt: Date
            if let time {
                var parts = calendar.dateComponents([.year, .month, .day], from: date)
                let clock = calendar.dateComponents([.hour, .minute], from: time)
                parts.hour = clock.hour
                parts.minute = clock.minute
                dueAt = calendar.date(from: parts) ?? date
            } else {
                dueAt = calendar.startOfDay(for: date)
            }
            draft.dueAt = dueAt
            draft.hasExplicitTime = time != nil
            draft.remindAt = time == nil ? nil : offset.map { dueAt.addingTimeInterval(-max(0, $0)) }
        case .clearTime:
            draft.dueAt = draft.dueAt.map { calendar.startOfDay(for: $0) }
            draft.hasExplicitTime = false
            draft.remindAt = nil
        case .clearReminder:
            draft.remindAt = nil
        }
    }
}

/// The front of the queue is still visible while the service is writing it.
/// New taps are absolute values, so they can be replayed on success or failure.
struct TodoQuickQueue {
    private(set) var changes: [TodoQuickChange] = []

    mutating func append(_ change: TodoQuickChange) {
        changes.append(change)
    }

    mutating func finish(_ count: Int) {
        changes.removeFirst(count)
    }

    func applying(to base: TaskDraft) -> TaskDraft {
        changes.reduce(into: base) { draft, change in change.apply(to: &draft) }
    }
}
