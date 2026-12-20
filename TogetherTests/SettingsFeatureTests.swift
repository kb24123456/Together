import Foundation
import SwiftData
import Testing
import TogetherCore
@testable import Together

@MainActor
struct SettingsFeatureTests {
    private func makeStore() throws -> ModelContainer {
        let schema = Schema([
            PersistentItem.self, PersistentTaskSubtask.self, PersistentItemOccurrenceCompletion.self,
            PersistentTaskLifecycleEvent.self, PersistentPeriodicTask.self, PersistentTaskScreenshot.self
        ])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
        ))
    }

    @Test func exportContainsOnlySavedTasksAndTheirHistoryInTheSelectedSpace() async throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let space = UUID(), creator = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000.125)
        func add(_ title: String, in spaceID: UUID) -> PersistentItem {
            let record = PersistentItem(item: Item(
                id: UUID(), spaceID: spaceID, creatorID: creator, title: title, notes: "多行\n备注",
                status: .completed, createdAt: date, updatedAt: date, completedAt: date,
                isDraft: false, isArchived: true, archivedAt: date
            ))
            context.insert(record)
            return record
        }
        let task = add("已归档", in: space)
        add("排除草稿", in: space).isDraft = true
        add("排除已删", in: space).isLocallyDeleted = true
        let foreign = add("排除其他空间", in: UUID())
        for parent in [task, foreign] {
            let child = PersistentTaskSubtask(id: UUID(), itemID: parent.id, creatorID: creator,
                                              title: "步骤", isCompleted: true, sortOrder: 0)
            context.insert(child)
            context.insert(PersistentItemOccurrenceCompletion(itemID: parent.id, occurrenceDate: date,
                                                               completedAt: date, createdAt: date, updatedAt: date))
            context.insert(PersistentTaskLifecycleEvent(taskID: parent.id, spaceID: parent.spaceID,
                                                        kindRawValue: "completed", occurredAt: date))
        }
        let removed = PersistentTaskSubtask(id: UUID(), itemID: task.id, creatorID: creator,
                                            title: "排除已删子任务", isCompleted: false, sortOrder: 1)
        removed.isLocallyDeleted = true
        context.insert(removed)
        context.insert(PersistentTaskLifecycleEvent(taskID: task.id, spaceID: UUID(),
                                                    kindRawValue: "排除错配履历", occurredAt: date))
        let image = Data("image must stay private".utf8)
        context.insert(PersistentTaskScreenshot(taskID: task.id, attachment: ScreenshotImage(image: image, thumbnail: image)))
        for id in [space, UUID()] {
            let routine = PeriodicTask(spaceID: id, creatorID: creator, title: "周报", notes: "每周",
                                       cycle: .weekly, completions: [.init(periodKey: "2026-W01", completedAt: date)])
            context.insert(PersistentPeriodicTask(task: routine))
        }
        try context.save()
        let data = try await TaskDataExporter(container: store).json(spaceID: space)
        let text = String(decoding: data, as: UTF8.self)
        for forbidden in ["排除", creator.uuidString, space.uuidString, image.base64EncodedString(), "creatorID", "thumbnail"] {
            #expect(!text.contains(forbidden))
        }
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let tasks = try #require(root["tasks"] as? [[String: Any]])
        #expect(tasks.count == 1)
        let todo = try #require(tasks.first)
        #expect(todo["notes"] as? String == "多行\n备注")
        #expect(todo["isArchived"] as? Bool == true)
        #expect(todo["completedAt"] as? String == date.ISO8601Format(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        for key in ["lifecycleEvents", "subtasks", "occurrenceCompletions"] {
            #expect((todo[key] as? [[String: Any]])?.count == 1)
        }
        let routines = try #require(root["periodicTasks"] as? [[String: Any]])
        #expect(routines.count == 1)
        #expect((routines.first?["completions"] as? [[String: Any]])?.first?["periodKey"] as? String == "2026-W01")
        #expect(try context.fetchCount(FetchDescriptor<PersistentItem>()) == 4)
    }

    @Test func exportIncludesLargeArchivesAndEmptySpacesWithoutTruncation() async throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let space = UUID()
        let exporter = TaskDataExporter(container: store)
        for n in 0..<405 {
            let task = PersistentItem(item: Item(id: UUID(), spaceID: space, creatorID: UUID(), title: "待办 \(n)",
                                                 status: .inProgress, createdAt: .now, updatedAt: .now, isDraft: false))
            context.insert(task)
            context.insert(PersistentTaskLifecycleEvent(taskID: task.id, spaceID: space, kindRawValue: "created", occurredAt: .now))
        }
        try context.save()
        for id in [space, UUID()] {
            let data = try await exporter.json(spaceID: id)
            let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let tasks = try #require(root["tasks"] as? [[String: Any]])
            #expect(tasks.count == (id == space ? 405 : 0))
            #expect(tasks.allSatisfy { ($0["lifecycleEvents"] as? [[String: Any]])?.count == 1 })
        }
    }

    @Test func damagedCompletionPayloadFailsTheEntireExport() async throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let space = UUID()
        let routine = PersistentPeriodicTask(task: PeriodicTask(spaceID: space, creatorID: UUID(),
                                                                title: "损坏记录", cycle: .weekly))
        routine.completionsData = Data([0xff])
        context.insert(routine)
        try context.save()
        await #expect(throws: DecodingError.self) {
            _ = try await TaskDataExporter(container: store).json(spaceID: space)
        }
    }

    @Test func testsStayOnSelectedChannelAndNeverCreateTaskNotifications() async throws {
        let notifications = TestNotificationRecorder()
        let alarms = MockRoutineAlarmService()
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date.now
        let scheduler = LocalReminderScheduler(notificationService: notifications, routineAlarmService: alarms,
                                                deliveryPreferences: ReminderDeliveryPreferences(defaults: defaults),
                                                now: { now })
        await #expect(throws: ReminderTestError.self) {
            _ = try await scheduler.scheduleTestReminder(.notification)
        }
        let testDate = try await scheduler.scheduleTestReminder(.confirmedAlarm)
        #expect(testDate == now.addingTimeInterval(10))
        #expect(await alarms.scheduled.count == 1)
        #expect(notifications.requests.isEmpty)
        await #expect(throws: ReminderTestError.self) {
            _ = try await scheduler.scheduleTestReminder(.confirmedAlarm)
        }
        await scheduler.updateReminderDeliveryPreference(.notification)
        #expect(await alarms.scheduled.isEmpty)
        _ = try await scheduler.scheduleTestReminder(.notification)
        let notification = try #require(notifications.requests.first)
        #expect(notification.targetType == .reminderTest)
        #expect(notification.spaceID == nil)
        #expect(notification.recurrence == .none)
        #expect(notification.scheduledAt == testDate)
        #expect(await alarms.scheduled.isEmpty)
        await scheduler.resync(spaceID: nil, tasks: [], projects: [], includeTaskReminders: false, includeDailySummary: false)
        #expect(notifications.requests.isEmpty)
    }

    @Test func deniedNotificationNeverSubstitutesAnAlarmAndCancellationIsIsolated() async throws {
        let notifications = TestNotificationRecorder()
        notifications.status = .denied
        let alarms = MockRoutineAlarmService()
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scheduler = LocalReminderScheduler(notificationService: notifications, routineAlarmService: alarms,
                                                deliveryPreferences: ReminderDeliveryPreferences(defaults: defaults))
        await scheduler.updateReminderDeliveryPreference(.notification)
        await #expect(throws: ReminderTestError.self) {
            _ = try await scheduler.scheduleTestReminder(.notification)
        }
        #expect(notifications.requests.isEmpty)
        #expect(await alarms.scheduled.isEmpty)
        notifications.status = .authorized
        let real = AppNotification(id: UUID(), targetID: UUID(), targetType: .item, channel: .localNotification,
                                   status: .scheduled, title: "任务", body: "", scheduledAt: .distantFuture)
        try await notifications.schedule([real])
        _ = try await scheduler.scheduleTestReminder(.notification)
        await scheduler.cancelTestReminder()
        #expect(notifications.requests == [real])
    }

    @Test func deniedAlarmDoesNotScheduleOrFallBack() async throws {
        let notifications = TestNotificationRecorder()
        let alarms = MockRoutineAlarmService(status: .denied)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scheduler = LocalReminderScheduler(notificationService: notifications, routineAlarmService: alarms,
                                                deliveryPreferences: ReminderDeliveryPreferences(defaults: defaults))
        await #expect(throws: ReminderTestError.self) {
            _ = try await scheduler.scheduleTestReminder(.confirmedAlarm)
        }
        #expect(await alarms.scheduled.isEmpty)
        #expect(await alarms.authorizationRequestCount == 0)
        #expect(notifications.requests.isEmpty)
    }
}

@MainActor
private final class TestNotificationRecorder: NotificationServiceProtocol {
    private(set) var requests: [AppNotification] = []
    var status: NotificationAuthorizationStatus = .authorized
    func authorizationStatus() async -> NotificationAuthorizationStatus { status }
    func requestAuthorization() async throws -> NotificationAuthorizationStatus { .authorized }
    func schedule(_ notifications: [AppNotification]) async throws { requests += notifications }
    func cancel(_ identifiers: [String]) async { requests.removeAll { identifiers.contains($0.identifier) } }
}
