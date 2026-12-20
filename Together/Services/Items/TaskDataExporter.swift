import Foundation
import SwiftData
import TogetherCore

// Keep an explicit allowlist. New persistence fields, user IDs and image payloads
// must not silently become part of a file that can leave the app.
private nonisolated struct TaskExport: Encodable {
    let formatVersion = 1
    let exportedAt: Date
    let timeZone: String
    let tasks: [Todo]
    let periodicTasks: [Routine]

    struct Todo: Encodable {
        let id: UUID
        let title: String
        let notes: String?
        let status: String
        let createdAt, updatedAt: Date
        let dueAt, remindAt, completedAt, archivedAt: Date?
        let hasExplicitTime, isUrgent, isArchived: Bool
        let repeatRule: ItemRepeatRule?
        let subtasks: [Subtask]
        let occurrenceCompletions: [Occurrence]
        let lifecycleEvents: [Event]
    }

    struct Subtask: Encodable {
        let id: UUID
        let title: String
        let isCompleted: Bool
        let sortOrder: Int
        let updatedAt: Date
        let sourceNotes: String?
        let sourceDueAt, sourceRemindAt, sourceCreatedAt, sourceCompletedAt: Date?
        let sourceHasExplicitTime: Bool
    }

    struct Occurrence: Encodable {
        let occurrenceDate, completedAt: Date
    }

    struct Event: Encodable {
        let id: UUID
        let kind: String
        let occurredAt: Date
        let oldDueAt, newDueAt: Date?
        let oldHasExplicitTime, newHasExplicitTime: Bool?
        let incompleteSubtaskCount: Int?
        let schemaVersion: Int
    }

    struct Routine: Encodable {
        let id: UUID
        let title: String
        let notes: String?
        let cycle: String
        let reminderRules: [PeriodicReminderRule]
        let completions: [PeriodicCompletion]
        let deferredUntil: Date?
        let createdAt, updatedAt: Date
    }
}

actor TaskDataExporter {
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    func json(spaceID: UUID) throws -> Data {
        try Task.checkCancellation()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let decoder = JSONDecoder()
        let items = try context.fetch(FetchDescriptor<PersistentItem>(
            predicate: #Predicate { $0.spaceID == spaceID && !$0.isLocallyDeleted && !$0.isDraft },
            sortBy: [SortDescriptor(\PersistentItem.createdAt), SortDescriptor(\PersistentItem.id)]
        ))
        var tasks: [TaskExport.Todo] = []
        // Bound the number of IDs in each predicate, including for large archives.
        for start in stride(from: 0, to: items.count, by: 400) {
            try Task.checkCancellation()
            let batch = items[start..<min(start + 400, items.count)]
            let ids = batch.map(\.id)
            let subtasks = try context.fetch(FetchDescriptor<PersistentTaskSubtask>(
                predicate: #Predicate { ids.contains($0.itemID) && !$0.isLocallyDeleted },
                sortBy: [SortDescriptor(\PersistentTaskSubtask.sortOrder), SortDescriptor(\PersistentTaskSubtask.id)]
            ))
            let occurrences = try context.fetch(FetchDescriptor<PersistentItemOccurrenceCompletion>(
                predicate: #Predicate { ids.contains($0.itemID) },
                sortBy: [SortDescriptor(\PersistentItemOccurrenceCompletion.occurrenceDate)]
            ))
            let events = try context.fetch(FetchDescriptor<PersistentTaskLifecycleEvent>(
                predicate: #Predicate { ids.contains($0.taskID) },
                sortBy: [SortDescriptor(\PersistentTaskLifecycleEvent.occurredAt), SortDescriptor(\PersistentTaskLifecycleEvent.id)]
            )).filter { $0.spaceID == nil || $0.spaceID == spaceID }
            let children = Dictionary(grouping: subtasks, by: \.itemID)
            let completions = Dictionary(grouping: occurrences, by: \.itemID)
            let history = Dictionary(grouping: events, by: \.taskID)
            for item in batch {
                tasks.append(TaskExport.Todo(
                    id: item.id, title: item.title, notes: item.notes, status: item.statusRawValue,
                    createdAt: item.createdAt, updatedAt: item.updatedAt, dueAt: item.dueAt,
                    remindAt: item.remindAt, completedAt: item.completedAt, archivedAt: item.archivedAt,
                    hasExplicitTime: item.hasExplicitTime, isUrgent: item.isPinned, isArchived: item.isArchived,
                    repeatRule: try item.repeatRuleData.map { try decoder.decode(ItemRepeatRule.self, from: $0) },
                    subtasks: children[item.id, default: []].map {
                        TaskExport.Subtask(
                            id: $0.id, title: $0.title, isCompleted: $0.isCompleted, sortOrder: $0.sortOrder,
                            updatedAt: $0.updatedAt, sourceNotes: $0.sourceNotes, sourceDueAt: $0.sourceDueAt,
                            sourceRemindAt: $0.sourceRemindAt, sourceCreatedAt: $0.sourceCreatedAt,
                            sourceCompletedAt: $0.sourceCompletedAt, sourceHasExplicitTime: $0.sourceHasExplicitTime
                        )
                    },
                    occurrenceCompletions: completions[item.id, default: []].map {
                        TaskExport.Occurrence(occurrenceDate: $0.occurrenceDate, completedAt: $0.completedAt)
                    },
                    lifecycleEvents: history[item.id, default: []].map {
                        TaskExport.Event(
                            id: $0.id, kind: $0.kindRawValue, occurredAt: $0.occurredAt,
                            oldDueAt: $0.oldDueAt, newDueAt: $0.newDueAt,
                            oldHasExplicitTime: $0.oldHasExplicitTime, newHasExplicitTime: $0.newHasExplicitTime,
                            incompleteSubtaskCount: $0.incompleteSubtaskCount, schemaVersion: $0.schemaVersion
                        )
                    }
                ))
            }
        }

        try Task.checkCancellation()
        let routines = try context.fetch(FetchDescriptor<PersistentPeriodicTask>(
            predicate: #Predicate { $0.spaceID == spaceID && $0.isActive && !$0.isLocallyDeleted },
            sortBy: [SortDescriptor(\PersistentPeriodicTask.sortOrder), SortDescriptor(\PersistentPeriodicTask.id)]
        )).map { record in
            let rules = try record.reminderRulesData.map { try decoder.decode([PeriodicReminderRule].self, from: $0) }
            let completions = try decoder.decode([PeriodicCompletion].self, from: record.completionsData)
            return TaskExport.Routine(
                id: record.id, title: record.title, notes: record.notes, cycle: record.cycleRawValue,
                reminderRules: rules ?? [], completions: completions, deferredUntil: record.deferredUntil,
                createdAt: record.createdAt, updatedAt: record.updatedAt
            )
        }
        let export = TaskExport(exportedAt: .now, timeZone: TimeZone.current.identifier,
                                tasks: tasks, periodicTasks: routines)
        try Task.checkCancellation()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var value = encoder.singleValueContainer()
            try value.encode(date.ISO8601Format(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return try encoder.encode(export)
    }
}
