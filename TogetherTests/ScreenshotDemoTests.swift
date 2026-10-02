#if TOGETHER_DEMO
import Foundation
import SwiftData
import Testing
import TogetherCore
@testable import Together

@Suite("Screenshot demo isolation and data")
@MainActor
struct ScreenshotDemoTests {
    private var now: Date { Date(timeIntervalSince1970: 1_789_710_000) }
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        value.firstWeekday = 2
        return value
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: TogetherSchemaV4.self)
        return try ModelContainer(for: schema, configurations: ModelConfiguration(
            UUID().uuidString, schema: schema, isStoredInMemoryOnly: true,
            groupContainer: .none, cloudKitDatabase: .none
        ))
    }

    @Test func productionAndMissingIdentityAreRejected() throws {
        #expect(throws: PersistenceStartupFailure.self) {
            try ScreenshotDemoData.validateIdentity(bundleIdentifier: "com.pigdog.Together")
        }
        #expect(throws: PersistenceStartupFailure.self) {
            try ScreenshotDemoData.validateIdentity(bundleIdentifier: nil)
        }
        try ScreenshotDemoData.validateIdentity(bundleIdentifier: "com.pigdog.Together.demo")
    }

    @Test func seedHasRealTasksSubtasksRoutinesAndNoScheduledReminders() throws {
        let container = try makeContainer()
        try ScreenshotDemoData.seedIfNeeded(in: container, referenceDate: now, calendar: calendar)
        let context = ModelContext(container)
        let tasks = try context.fetch(FetchDescriptor<PersistentItem>())
        #expect(tasks.count > 40)
        #expect(tasks.filter { $0.statusRawValue == "inProgress" }.count == 8)
        #expect(tasks.allSatisfy { $0.remindAt == nil && $0.spaceID == ScreenshotDemoData.spaceID })
        #expect(try context.fetchCount(FetchDescriptor<PersistentTaskSubtask>()) == 9)
        let routines = try context.fetch(FetchDescriptor<PersistentPeriodicTask>())
        #expect(routines.count == 6)
        #expect(routines.allSatisfy { $0.domainModel().reminderRules.allSatisfy { !$0.hasReminder } })
        let profile = try #require(context.fetch(FetchDescriptor<PersistentUserProfile>()).first)
        #expect(!profile.completedTaskAutoArchiveEnabled)
        #expect(!profile.taskReminderEnabled)
    }

    @Test func reseedingPreservesEditsAndDoesNotDuplicateRecords() throws {
        let container = try makeContainer()
        try ScreenshotDemoData.seedIfNeeded(in: container, referenceDate: now, calendar: calendar)
        let context = ModelContext(container)
        let tasks = try context.fetch(FetchDescriptor<PersistentItem>())
        let first = try #require(tasks.first)
        let id = first.id
        first.title = "我的演示编辑"
        try context.save()
        let count = tasks.count
        try ScreenshotDemoData.seedIfNeeded(in: container, referenceDate: now.addingTimeInterval(86_400))
        let reread = try ModelContext(container).fetch(FetchDescriptor<PersistentItem>())
        #expect(reread.count == count)
        #expect(reread.first { $0.id == id }?.title == "我的演示编辑")
    }

    @Test func nonemptyForeignStoreIsNeverOverwritten() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let foreign = PersistentTaskLifecycleEvent(
            taskID: UUID(), spaceID: UUID(), kindRawValue: "created", occurredAt: now
        )
        context.insert(foreign)
        try context.save()
        #expect(throws: PersistenceStartupFailure.self) {
            try ScreenshotDemoData.seedIfNeeded(in: container, referenceDate: now)
        }
        #expect(try context.fetchCount(FetchDescriptor<PersistentTaskLifecycleEvent>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<PersistentItem>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<PersistentUserProfile>()) == 0)
    }

    @Test func reviewHistoryIsChronologicalAndContainsPlannedCompletions() throws {
        let container = try makeContainer()
        try ScreenshotDemoData.seedIfNeeded(in: container, referenceDate: now, calendar: calendar)
        let context = ModelContext(container)
        let tasks = try context.fetch(FetchDescriptor<PersistentItem>()).filter { $0.completedAt != nil }
        let events = try context.fetch(FetchDescriptor<PersistentTaskLifecycleEvent>())
        let reviews = tasks.map { task in
            TaskLifecycleReview(
                taskID: task.id, title: task.title, createdAt: task.createdAt,
                completedAt: task.completedAt, currentDueAt: task.dueAt,
                currentHasExplicitTime: task.hasExplicitTime, historyCoverage: .complete,
                events: events.filter { $0.taskID == task.id }.sorted { $0.occurredAt < $1.occurredAt }.map {
                    TaskLifecycleEvent(
                        id: $0.id, taskID: $0.taskID, kind: TaskLifecycleEventKind(rawValue: $0.kindRawValue)!,
                        occurredAt: $0.occurredAt, oldDueAt: $0.oldDueAt, newDueAt: $0.newDueAt,
                        oldHasExplicitTime: $0.oldHasExplicitTime, newHasExplicitTime: $0.newHasExplicitTime,
                        incompleteSubtaskCount: $0.incompleteSubtaskCount
                    )
                }
            )
        }
        #expect(reviews.allSatisfy { $0.firstSchedule != nil && $0.completedAt! <= now })
        #expect(reviews.allSatisfy { $0.events.first?.kind == .created && $0.events.last?.kind == .completed })
        let interval = ExecutionReviewRange.month.interval(through: now, calendar: calendar)
        let snapshot = ExecutionReviewMetrics.snapshot(
            range: .month, interval: interval,
            currentReviews: reviews.filter { interval.contains($0.completedAt!) },
            previousReviews: [], calendar: calendar
        )
        #expect(snapshot.completionCount > 10)
        #expect(snapshot.firstPlanSampleCount == snapshot.completionCount)
        #expect(try #require(snapshot.firstPlanOnTimeRate) > 0)
        #expect(try #require(snapshot.firstPlanOnTimeRate) < 1)
    }

    @Test func deepLinksCannotOpenProductionApp() {
        #expect(AppDeepLink(url: URL(string: "together://today")!) == nil)
        #expect(AppDeepLink(url: URL(string: "together-demo://today")!) == .today)
        #expect(AppDeepLink.newTask.url.scheme == "together-demo")
        #expect(TogetherBuildIdentity.appGroupIdentifier != "group.com.pigdog.together.shared")
    }
}
#endif
