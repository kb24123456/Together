import Foundation

nonisolated final class ReminderDeliveryPreferences: @unchecked Sendable {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var delivery: PeriodicReminderDelivery {
        defaults.string(forKey: LocalReminderScheduler.reminderDeliveryDefaultsKey)
            .flatMap(PeriodicReminderDelivery.init(rawValue:))
            ?? .alarm
    }

    func update(_ delivery: PeriodicReminderDelivery) {
        defaults.set(delivery.rawValue, forKey: LocalReminderScheduler.reminderDeliveryDefaultsKey)
    }
}

actor LocalReminderScheduler: ReminderSchedulerProtocol {
    nonisolated static let reminderDeliveryDefaultsKey = "together.reminders.delivery"

    private let notificationService: NotificationServiceProtocol
    private let routineAlarmService: RoutineAlarmServiceProtocol
    private let deliveryPreferences: ReminderDeliveryPreferences
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    private let searchWindowDays = 730
    private var pendingTest: (id: UUID, date: Date, request: ReminderTestRequest)?
    private var taskRemindersEnabled = true
    private var dailySummariesEnabled = false
    private var preferredReminderDelivery: PeriodicReminderDelivery

    init(
        notificationService: NotificationServiceProtocol,
        routineAlarmService: RoutineAlarmServiceProtocol = LocalRoutineAlarmService(),
        deliveryPreferences: ReminderDeliveryPreferences = ReminderDeliveryPreferences(),
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.notificationService = notificationService
        self.routineAlarmService = routineAlarmService
        self.deliveryPreferences = deliveryPreferences
        self.calendar = calendar
        self.now = now
        self.preferredReminderDelivery = deliveryPreferences.delivery
    }

    func syncTaskReminder(for item: Item) async {
        let notificationID = AppNotification.identifier(for: .item, targetID: item.id)

        guard taskRemindersEnabled else {
            await notificationService.cancel([notificationID])
            await routineAlarmService.cancel(id: item.id)
            return
        }

        guard let notification = makeTaskNotification(for: item) else {
            await notificationService.cancel([notificationID])
            await routineAlarmService.cancel(id: item.id)
            return
        }

        if shouldPreferAlarm(for: item) {
            if await scheduleAlarmIfPossible(for: item, at: notification.scheduledAt) {
                await notificationService.cancel([notificationID])
                return
            }
        } else {
            await routineAlarmService.cancel(id: item.id)
        }

        await routineAlarmService.cancel(id: item.id)
        try? await notificationService.schedule([notification])
    }

    func removeTaskReminder(for itemID: UUID) async {
        await notificationService.cancel([AppNotification.identifier(for: .item, targetID: itemID)])
        await routineAlarmService.cancel(id: itemID)
    }

    func snoozeTaskReminder(itemID: UUID, title: String, body: String, delay: TimeInterval) async {
        guard taskRemindersEnabled else {
            await removeTaskReminder(for: itemID)
            return
        }

        let notification = AppNotification(
            id: UUID(),
            spaceID: nil,
            targetID: itemID,
            targetType: .item,
            channel: .localNotification,
            status: .scheduled,
            title: title,
            body: body,
            scheduledAt: .now.addingTimeInterval(delay),
            deliveredAt: nil
        )

        try? await notificationService.schedule([notification])
    }

    func syncProjectReminder(for project: Project) async {
        guard taskRemindersEnabled else {
            await removeProjectReminder(for: project.id)
            return
        }

        if let notification = makeProjectNotification(for: project) {
            try? await notificationService.schedule([notification])
        } else {
            await notificationService.cancel([AppNotification.identifier(for: .project, targetID: project.id)])
        }
    }

    func removeProjectReminder(for projectID: UUID) async {
        await notificationService.cancel([AppNotification.identifier(for: .project, targetID: projectID)])
    }

    func syncDailySummary(for spaceID: UUID, tasks: [Item]) async {
        guard taskRemindersEnabled, dailySummariesEnabled else {
            await notificationService.cancel(dailySummaryIdentifiers(for: spaceID))
            return
        }

        let notifications = makeDailySummaryNotifications(
            spaceID: spaceID,
            tasks: tasks,
            now: now()
        )
        try? await notificationService.schedule(notifications)
        await notificationService.cancel([
            AppNotification.identifier(for: .dailySummary, targetID: spaceID)
        ])
    }

    func resync(
        spaceID: UUID?,
        tasks: [Item],
        projects: [Project],
        includeTaskReminders: Bool,
        includeDailySummary: Bool
    ) async {
        taskRemindersEnabled = includeTaskReminders
        dailySummariesEnabled = includeTaskReminders && includeDailySummary
        if !includeTaskReminders { await cancelTestReminder() }
        let projectNotifications = includeTaskReminders
            ? projects.compactMap(makeProjectNotification(for:))
            : []
        let spaceIDs = Set(
            tasks.compactMap(\.spaceID)
                + projects.compactMap(\.spaceID)
                + [spaceID].compactMap { $0 }
        )
        let dailySummaryNotifications = dailySummariesEnabled
            ? spaceIDs.flatMap { spaceID in
                makeDailySummaryNotifications(spaceID: spaceID, tasks: tasks, now: now())
            }
            : []

        try? await notificationService.schedule(projectNotifications + dailySummaryNotifications)

        for task in tasks {
            if includeTaskReminders {
                await syncTaskReminder(for: task)
            } else {
                await removeTaskReminder(for: task.id)
            }
        }

        let desiredIdentifiers = Set((projectNotifications + dailySummaryNotifications).map(\.identifier))
        let allIdentifiers = Set(
            projects.map { AppNotification.identifier(for: .project, targetID: $0.id) }
            + spaceIDs.flatMap(dailySummaryIdentifiers(for:))
        )
        let staleIdentifiers = Array(allIdentifiers.subtracting(desiredIdentifiers))
        await notificationService.cancel(staleIdentifiers)
    }

    private func makeTaskNotification(for item: Item) -> AppNotification? {
        guard item.isArchived == false else { return nil }
        guard item.repeatRule != nil || item.status != .completed else { return nil }
        guard let scheduledAt = nextReminderDate(for: item, now: .now) else { return nil }

        return AppNotification(
            id: UUID(),
            spaceID: item.spaceID,
            targetID: item.id,
            targetType: .item,
            channel: .localNotification,
            status: .scheduled,
            title: item.title,
            body: taskBody(for: item, scheduledAt: scheduledAt),
            scheduledAt: scheduledAt,
            deliveredAt: nil
        )
    }

    private func shouldPreferAlarm(for item: Item) -> Bool {
        guard preferredReminderDelivery == .alarm else { return false }
        guard item.isArchived == false else { return false }
        guard item.status != .completed, item.completedAt == nil else { return false }
        guard item.hasExplicitTime else { return false }
        guard item.dueAt != nil, item.remindAt != nil else { return false }
        return true
    }

    private func scheduleAlarmIfPossible(for item: Item, at date: Date) async -> Bool {
        let status = await alarmAuthorizationStatusForScheduling()
        guard status == .authorized else { return false }

        do {
            try await routineAlarmService.schedule(id: item.id, title: item.title, at: date)
            return true
        } catch {
            return false
        }
    }

    private func alarmAuthorizationStatusForScheduling() async -> RoutineAlarmAuthorizationStatus {
        switch await routineAlarmService.authorizationStatus() {
        case .authorized:
            return .authorized
        case .notDetermined:
            // Never present an AlarmKit authorization prompt during cold-launch
            // maintenance. Until the user explicitly opts in, preserve delivery
            // by falling back to a standard local notification.
            return .notDetermined
        case .denied:
            return .denied
        case .unavailable:
            return .unavailable
        }
    }

    private func makeProjectNotification(for project: Project) -> AppNotification? {
        guard project.status != .archived, project.status != .completed else { return nil }
        guard
            let remindAt = project.remindAt,
            let scheduledAt = normalizedScheduledDate(remindAt, now: .now)
        else {
            return nil
        }

        return AppNotification(
            id: UUID(),
            spaceID: project.spaceID,
            targetID: project.id,
            targetType: .project,
            channel: .localNotification,
            status: .scheduled,
            title: project.name,
            body: projectBody(for: project),
            scheduledAt: scheduledAt,
            deliveredAt: nil
        )
    }

    private func makeDailySummaryNotifications(
        spaceID: UUID,
        tasks: [Item],
        now: Date
    ) -> [AppNotification] {
        [
            makeDailySummaryNotification(
                kind: .morning,
                spaceID: spaceID,
                tasks: tasks,
                now: now
            ),
            makeDailySummaryNotification(
                kind: .evening,
                spaceID: spaceID,
                tasks: tasks,
                now: now
            )
        ]
    }

    private func makeDailySummaryNotification(
        kind: DailySummaryKind,
        spaceID: UUID,
        tasks: [Item],
        now: Date
    ) -> AppNotification {
        let scheduledAt = nextDailySummaryDate(hour: kind.hour, now: now)
        let summary = dailyTaskSummary(
            spaceID: spaceID,
            tasks: tasks,
            referenceDate: scheduledAt
        )

        return AppNotification(
            id: UUID(),
            spaceID: spaceID,
            targetID: spaceID,
            targetType: kind.targetType,
            channel: .localNotification,
            status: .scheduled,
            title: kind.title(remainingCount: summary.remainingCount),
            body: kind.body(
                remainingCount: summary.remainingCount,
                overdueCount: summary.overdueCount
            ),
            scheduledAt: scheduledAt,
            deliveredAt: nil,
            recurrence: .daily
        )
    }

    private func dailyTaskSummary(
        spaceID: UUID,
        tasks: [Item],
        referenceDate: Date
    ) -> (remainingCount: Int, overdueCount: Int) {
        let remaining = tasks.filter { item in
            item.spaceID == spaceID
                && item.isArchived == false
                && item.status != .completed
                && item.isCompleted(on: referenceDate, calendar: calendar) == false
                && item.appearsOnHome(
                    for: referenceDate,
                    includeOverdue: true,
                    calendar: calendar
                )
        }
        return (
            remaining.count,
            remaining.filter { $0.isOverdue(on: referenceDate, calendar: calendar) }.count
        )
    }

    private func nextReminderDate(for item: Item, now: Date) -> Date? {
        let reminderDate = item.remindAt ?? item.dueAt.map {
            reminderTargetDate(for: $0, hasExplicitTime: item.hasExplicitTime)
        }
        guard let reminderDate else { return nil }

        if item.repeatRule == nil {
            return normalizedScheduledDate(reminderDate, now: now)
        }

        guard let dueAt = item.dueAt, let repeatRule = item.repeatRule else { return nil }
        let reminderTarget = reminderTargetDate(for: dueAt, hasExplicitTime: item.hasExplicitTime)
        let reminderLead = reminderTarget.timeIntervalSince(reminderDate)
        let anchorDate = item.anchorDateForRepeatRule
        let threshold = now.addingTimeInterval(reminderLead)
        let startDay = calendar.startOfDay(for: max(anchorDate, threshold))

        for dayOffset in 0...searchWindowDays {
            guard let candidateDay = calendar.date(byAdding: .day, value: dayOffset, to: startDay) else { continue }
            guard repeatRule.matches(referenceDate: candidateDay, anchorDate: anchorDate, calendar: calendar) else { continue }

            let candidateDueAt = merge(date: candidateDay, timeSource: dueAt)
            let candidateReminderTarget = reminderTargetDate(for: candidateDueAt, hasExplicitTime: item.hasExplicitTime)
            let candidateReminder = candidateReminderTarget.addingTimeInterval(-reminderLead)

            if let normalizedCandidate = normalizedScheduledDate(candidateReminder, now: now) {
                return normalizedCandidate
            }
        }

        return nil
    }

    private func nextDailySummaryDate(hour: Int, now: Date) -> Date {
        let todaySummary = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now)
        if let todaySummary, todaySummary > now {
            return todaySummary
        }

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    private func dailySummaryIdentifiers(for spaceID: UUID) -> [String] {
        [
            AppNotification.identifier(for: .dailySummary, targetID: spaceID),
            AppNotification.identifier(for: .dailyMorningSummary, targetID: spaceID),
            AppNotification.identifier(for: .dailyEveningSummary, targetID: spaceID)
        ]
    }

    private enum DailySummaryKind {
        case morning
        case evening

        var hour: Int {
            switch self {
            case .morning: 9
            case .evening: 18
            }
        }

        var targetType: ReminderTargetType {
            switch self {
            case .morning: .dailyMorningSummary
            case .evening: .dailyEveningSummary
            }
        }

        func title(remainingCount: Int) -> String {
            switch (self, remainingCount) {
            case (.morning, 0): "今天没有待完成任务"
            case (.morning, _): "今天有 \(remainingCount) 项任务需要完成"
            case (.evening, 0): "今天的任务已全部完成"
            case (.evening, _): "今天还有 \(remainingCount) 项任务没有完成"
            }
        }

        func body(remainingCount: Int, overdueCount: Int) -> String {
            if overdueCount > 0 {
                return "其中 \(overdueCount) 项已逾期，打开 Together 查看"
            }
            return switch (self, remainingCount) {
            case (.morning, 0): "轻松开始今天"
            case (.morning, _): "打开 Together，开始今天的安排"
            case (.evening, 0): "辛苦了，明天继续"
            case (.evening, _): "打开 Together，查看今天剩余的待办"
            }
        }
    }

    private func normalizedScheduledDate(_ scheduledAt: Date, now: Date) -> Date? {
        if scheduledAt > now {
            return scheduledAt
        }

        return nil
    }

    private func taskBody(for item: Item, scheduledAt: Date) -> String {
        if let dueAt = item.dueAt {
            if item.hasExplicitTime {
                return "到期时间 \(dueAt.formatted(.dateTime.month().day().hour().minute()))"
            }
            return "截止日期 \(dueAt.formatted(.dateTime.month().day()))"
        }
        if item.repeatRule != nil {
            return "下一次提醒 \(scheduledAt.formatted(.dateTime.month().day().hour().minute()))"
        }
        return "你有一条待办需要处理"
    }

    private func projectBody(for project: Project) -> String {
        if let targetDate = project.targetDate {
            return "截止日期 \(targetDate.formatted(.dateTime.month().day()))"
        }
        return "项目提醒"
    }

    private func merge(date: Date, timeSource: Date) -> Date {
        let dayComponents = calendar.dateComponents([.year, .month, .day], from: date)
        let timeComponents = calendar.dateComponents([.hour, .minute, .second], from: timeSource)
        return calendar.date(from: DateComponents(
            year: dayComponents.year,
            month: dayComponents.month,
            day: dayComponents.day,
            hour: timeComponents.hour,
            minute: timeComponents.minute,
            second: timeComponents.second
        )) ?? date
    }

    private func reminderTargetDate(for dueAt: Date, hasExplicitTime: Bool) -> Date {
        guard hasExplicitTime == false else { return dueAt }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: dueAt) ?? dueAt
    }

    // MARK: - Periodic Task Reminders

    func syncPeriodicTaskReminder(for task: PeriodicTask, referenceDate: Date) async {
        let periodKey = PeriodicCycleCalculator.periodKey(for: task.cycle, date: referenceDate, calendar: calendar)
        let notificationID = AppNotification.identifier(for: .periodicTask, targetID: task.id)

        guard task.isActive, !task.isCompleted(forPeriodKey: periodKey) else {
            await notificationService.cancel([notificationID])
            await routineAlarmService.cancel(id: task.id)
            return
        }

        let schedule: PeriodicReminderSchedule?
        if let deferredUntil = task.deferredUntil, deferredUntil > .now {
            schedule = deferredPeriodicReminderSchedule(for: task)
        } else {
            schedule = nextPeriodicReminderSchedule(for: task, referenceDate: referenceDate)
        }
        guard let schedule else {
            await notificationService.cancel([notificationID])
            await routineAlarmService.cancel(id: task.id)
            return
        }

        let notification = makePeriodicTaskNotification(
            for: task,
            periodKey: periodKey,
            scheduledAt: schedule.date
        )

        if schedule.delivery == .alarm {
            await notificationService.cancel([notificationID])
            do {
                try await routineAlarmService.schedule(id: task.id, title: task.title, at: schedule.date)
                return
            } catch {
                // AlarmKit is unavailable before iOS 26 and can also be denied.
                // Preserve the reminder by falling back to the existing notification.
            }
        } else {
            await routineAlarmService.cancel(id: task.id)
        }

        try? await notificationService.schedule([notification])
    }

    func removePeriodicTaskReminder(for taskID: UUID) async {
        await notificationService.cancel([
            AppNotification.identifier(for: .periodicTask, targetID: taskID)
        ])
        await routineAlarmService.cancel(id: taskID)
    }

    // Tests never enter task storage or fall back to a different delivery channel.
    func scheduleTestReminder(_ request: ReminderTestRequest) async throws -> Date {
        switch request {
        case .confirmedAlarm:
            guard await routineAlarmService.authorizationStatus() == .authorized else {
                throw ReminderTestError.permissionRequired
            }
        case .notification:
            guard await notificationService.authorizationStatus() == .authorized else {
                throw ReminderTestError.permissionRequired
            }
        }
        try Task.checkCancellation()
        guard taskRemindersEnabled, preferredReminderDelivery == request.delivery else {
            throw ReminderTestError.settingsChanged
        }
        let start = now()
        if let pendingTest, pendingTest.date > start { throw ReminderTestError.alreadyPending }
        let id = UUID()
        let date = start.addingTimeInterval(ReminderTestRequest.delay)
        pendingTest = (id, date, request)
        do {
            switch request {
            case .confirmedAlarm:
                try await routineAlarmService.schedule(id: id, title: "一二 · 测试闹钟", at: date)
            case .notification:
                try await notificationService.schedule([AppNotification(
                    id: id, spaceID: nil, targetID: id, targetType: .reminderTest,
                    channel: .localNotification, status: .scheduled,
                    title: "一二 · 测试通知", body: "你已收到这条测试提醒。",
                    scheduledAt: date, deliveredAt: nil
                )])
            }
            guard pendingTest?.id == id else {
                await removeTestReminder(id: id, request: request)
                throw CancellationError()
            }
            return date
        } catch {
            if pendingTest?.id == id { pendingTest = nil }
            throw error
        }
    }

    func cancelTestReminder() async {
        guard let test = pendingTest else { return }
        pendingTest = nil
        await removeTestReminder(id: test.id, request: test.request)
    }

    private func removeTestReminder(id: UUID, request: ReminderTestRequest) async {
        switch request {
        case .notification:
            await notificationService.cancel([AppNotification.identifier(for: .reminderTest, targetID: id)])
        case .confirmedAlarm:
            await routineAlarmService.cancel(id: id)
        }
    }

    func reminderDeliveryPreference() async -> PeriodicReminderDelivery {
        preferredReminderDelivery
    }

    func updateReminderDeliveryPreference(_ delivery: PeriodicReminderDelivery) async {
        let changed = preferredReminderDelivery != delivery
        preferredReminderDelivery = delivery
        deliveryPreferences.update(delivery)
        if changed { await cancelTestReminder() }
    }

    func alarmAuthorizationStatus() async -> RoutineAlarmAuthorizationStatus {
        await routineAlarmService.authorizationStatus()
    }

    func requestAlarmAuthorization() async throws -> RoutineAlarmAuthorizationStatus {
        try await routineAlarmService.requestAuthorization()
    }

    func periodicAlarmAuthorizationStatus() async -> RoutineAlarmAuthorizationStatus {
        await alarmAuthorizationStatus()
    }

    func requestPeriodicAlarmAuthorization() async throws -> RoutineAlarmAuthorizationStatus {
        try await requestAlarmAuthorization()
    }

    private struct PeriodicReminderSchedule {
        let date: Date
        let delivery: PeriodicReminderDelivery
    }

    private func nextPeriodicReminderSchedule(
        for task: PeriodicTask,
        referenceDate: Date
    ) -> PeriodicReminderSchedule? {
        let now = Date.now
        var earliest: PeriodicReminderSchedule?

        for rule in task.reminderRules {
            guard let triggerDate = PeriodicCycleCalculator.periodicReminderDate(
                rule: rule,
                cycle: task.cycle,
                date: referenceDate,
                calendar: calendar
            ) else { continue }

            if triggerDate > now {
                if earliest == nil || triggerDate < earliest!.date {
                    earliest = PeriodicReminderSchedule(
                        date: triggerDate,
                        delivery: preferredReminderDelivery
                    )
                }
            }
        }

        return earliest
    }

    private func deferredPeriodicReminderSchedule(
        for task: PeriodicTask
    ) -> PeriodicReminderSchedule? {
        let now = Date.now
        guard let deferredUntil = task.deferredUntil, deferredUntil > now else { return nil }

        var earliest: PeriodicReminderSchedule?
        for rule in task.reminderRules {
            guard let leadMinutes = rule.reminderLeadMinutes,
                  let hour = rule.hour,
                  let minute = rule.minute,
                  let targetDate = calendar.date(
                    bySettingHour: hour,
                    minute: minute,
                    second: 0,
                    of: deferredUntil
                  ),
                  let reminderDate = calendar.date(
                    byAdding: .minute,
                    value: -leadMinutes,
                    to: targetDate
                  ) else { continue }

            let scheduledDate = max(reminderDate, deferredUntil)
            guard scheduledDate > now else { continue }
            if earliest == nil || scheduledDate < earliest!.date {
                earliest = PeriodicReminderSchedule(
                    date: scheduledDate,
                    delivery: preferredReminderDelivery
                )
            }
        }
        return earliest
    }

    private func makePeriodicTaskNotification(
        for task: PeriodicTask,
        periodKey: String,
        scheduledAt: Date
    ) -> AppNotification {
        return AppNotification(
            id: UUID(),
            spaceID: task.spaceID,
            targetID: task.id,
            targetType: .periodicTask,
            channel: .localNotification,
            status: .scheduled,
            title: task.title,
            body: "\(task.cycle.currentPeriodPrefix)还未完成",
            scheduledAt: scheduledAt,
            deliveredAt: nil
        )
    }

}
