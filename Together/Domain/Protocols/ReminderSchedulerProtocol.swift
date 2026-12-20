import Foundation

nonisolated enum ReminderTestRequest: Sendable, Equatable {
    case notification
    case confirmedAlarm

    static let delay: TimeInterval = 10
    var delivery: PeriodicReminderDelivery { self == .confirmedAlarm ? .alarm : .notification }
}

nonisolated enum ReminderTestError: Error {
    case unavailable, permissionRequired, settingsChanged, alreadyPending
}

protocol ReminderSchedulerProtocol: Sendable {
    func scheduleTestReminder(_ request: ReminderTestRequest) async throws -> Date
    func cancelTestReminder() async
    func syncTaskReminder(for item: Item) async
    func removeTaskReminder(for itemID: UUID) async
    func snoozeTaskReminder(itemID: UUID, title: String, body: String, delay: TimeInterval) async
    func syncProjectReminder(for project: Project) async
    func removeProjectReminder(for projectID: UUID) async
    func syncDailySummary(for spaceID: UUID, tasks: [Item]) async
    func resync(
        spaceID: UUID?,
        tasks: [Item],
        projects: [Project],
        includeTaskReminders: Bool,
        includeDailySummary: Bool
    ) async
    func syncPeriodicTaskReminder(for task: PeriodicTask, referenceDate: Date) async
    func removePeriodicTaskReminder(for taskID: UUID) async
    func reminderDeliveryPreference() async -> PeriodicReminderDelivery
    func updateReminderDeliveryPreference(_ delivery: PeriodicReminderDelivery) async
    func alarmAuthorizationStatus() async -> RoutineAlarmAuthorizationStatus
    func requestAlarmAuthorization() async throws -> RoutineAlarmAuthorizationStatus
    func periodicAlarmAuthorizationStatus() async -> RoutineAlarmAuthorizationStatus
    func requestPeriodicAlarmAuthorization() async throws -> RoutineAlarmAuthorizationStatus
}

extension ReminderSchedulerProtocol {
    func scheduleTestReminder(_ request: ReminderTestRequest) async throws -> Date {
        throw ReminderTestError.unavailable
    }

    func cancelTestReminder() async {}

    func resync(tasks: [Item], projects: [Project]) async {
        await resync(
            spaceID: tasks.compactMap(\.spaceID).first ?? projects.compactMap(\.spaceID).first,
            tasks: tasks,
            projects: projects,
            includeTaskReminders: true,
            includeDailySummary: true
        )
    }

    func resync(
        tasks: [Item],
        projects: [Project],
        includeTaskReminders: Bool,
        includeDailySummary: Bool
    ) async {
        await resync(
            spaceID: tasks.compactMap(\.spaceID).first ?? projects.compactMap(\.spaceID).first,
            tasks: tasks,
            projects: projects,
            includeTaskReminders: includeTaskReminders,
            includeDailySummary: includeDailySummary
        )
    }
}
