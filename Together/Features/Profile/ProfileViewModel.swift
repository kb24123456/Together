import Foundation
import Observation

@MainActor
@Observable
final class ProfileViewModel {
    private let sessionStore: SessionStore
    private let userProfileRepository: UserProfileRepositoryProtocol
    private let notificationService: NotificationServiceProtocol
    private let itemRepository: ItemRepositoryProtocol
    private let taskApplicationService: TaskApplicationServiceProtocol
    private let taskListRepository: TaskListRepositoryProtocol
    private let projectRepository: ProjectRepositoryProtocol
    private let periodicTaskRepository: PeriodicTaskRepositoryProtocol
    private let reminderScheduler: ReminderSchedulerProtocol
    private let taskDataExporter: TaskDataExporter?
    private let personalDataDeletionService: PersonalDataDeletionService
    private let biometricAuthService: BiometricAuthServiceProtocol

    var onTaskMutated: ((_ spaceID: UUID) -> Void)?
    var loadState: LoadableState = .idle
    var notificationAuthorization: NotificationAuthorizationStatus = .notDetermined
    var alarmAuthorization: RoutineAlarmAuthorizationStatus = .notDetermined
    var reminderDelivery: PeriodicReminderDelivery = .alarm
    var iCloudStatus: ICloudStatus = .couldNotDetermine
    var isCheckingICloudStatus = false
    var isAccountDeletionInProgress: Bool = false
    var deletionErrorMessage: String?
    var onPersonalDataDeleted: ((_ user: User, _ space: Space) -> Void)?
    private var reminderDeliveryUpdateRevision = 0
    private(set) var testReminderDate: Date?
    private(set) var isTestingReminder = false
    private(set) var reminderTestMessage: String?

    init(
        sessionStore: SessionStore,
        userProfileRepository: UserProfileRepositoryProtocol,
        notificationService: NotificationServiceProtocol,
        itemRepository: ItemRepositoryProtocol,
        taskApplicationService: TaskApplicationServiceProtocol,
        taskListRepository: TaskListRepositoryProtocol,
        projectRepository: ProjectRepositoryProtocol,
        periodicTaskRepository: PeriodicTaskRepositoryProtocol,
        reminderScheduler: ReminderSchedulerProtocol,
        personalDataDeletionService: PersonalDataDeletionService,
        taskDataExporter: TaskDataExporter?,
        biometricAuthService: BiometricAuthServiceProtocol = BiometricAuthService()
    ) {
        self.sessionStore = sessionStore
        self.userProfileRepository = userProfileRepository
        self.notificationService = notificationService
        self.itemRepository = itemRepository
        self.taskApplicationService = taskApplicationService
        self.taskListRepository = taskListRepository
        self.projectRepository = projectRepository
        self.periodicTaskRepository = periodicTaskRepository
        self.reminderScheduler = reminderScheduler
        self.taskDataExporter = taskDataExporter
        self.personalDataDeletionService = personalDataDeletionService
        self.biometricAuthService = biometricAuthService
    }

    var currentUser: User? { sessionStore.currentUser }
    var currentUserRevision: UUID { sessionStore.userProfileRevision }
    var currentSpace: Space? { sessionStore.currentSpace }

    var taskReminderEnabled: Bool {
        sessionStore.currentUser?.preferences.taskReminderEnabled ?? true
    }

    let completedTaskAutoArchiveOptions: [Int] = NotificationSettings.completedTaskAutoArchiveDayOptions

    var dailySummaryEnabled: Bool {
        sessionStore.currentUser?.preferences.dailySummaryEnabled ?? false
    }

    var completedTaskAutoArchiveEnabled: Bool {
        sessionStore.currentUser?.preferences.completedTaskAutoArchiveEnabled ?? true
    }

    var completedTaskAutoArchiveDays: Int {
        NotificationSettings.normalizedCompletedTaskAutoArchiveDays(
            sessionStore.currentUser?.preferences.completedTaskAutoArchiveDays
            ?? NotificationSettings.defaultCompletedTaskAutoArchiveDays
        )
    }

    var appLockEnabled: Bool {
        sessionStore.currentUser?.preferences.appLockEnabled ?? false
    }

    var biometricTypeName: String {
        biometricAuthService.biometricTypeName()
    }

    var iCloudStatusSummary: String {
        #if TOGETHER_DEMO
        return "演示数据 · 仅本机"
        #else
        if isCheckingICloudStatus { return "检查中…" }

        switch iCloudStatus {
        case .available: return "已登录"
        case .noAccount: return "未登录"
        case .restricted: return "受限"
        case .couldNotDetermine: return "无法确认"
        case .temporarilyUnavailable: return "暂时不可用"
        }
        #endif
    }

    var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    func updateAppLockEnabled(_ isEnabled: Bool) {
        if isEnabled {
            // 开启前先验证生物识别身份
            Task {
                let success = (try? await biometricAuthService.authenticate(
                    reason: "验证身份以启用应用锁定"
                )) ?? false
                guard success, var user = sessionStore.currentUser else { return }
                user.preferences.appLockEnabled = true
                applyUpdatedPreferences(user.preferences, to: user)
            }
        } else {
            guard var user = sessionStore.currentUser else { return }
            user.preferences.appLockEnabled = false
            applyUpdatedPreferences(user.preferences, to: user)
        }
    }

    func load() async {
        loadState = .loading
        isCheckingICloudStatus = true
        async let notifStatus = notificationService.authorizationStatus()
        async let alarmStatus = reminderScheduler.alarmAuthorizationStatus()
        async let deliveryPreference = reminderScheduler.reminderDeliveryPreference()
        async let cloudStatus = ICloudStatusService.checkStatus()
        notificationAuthorization = await notifStatus
        alarmAuthorization = await alarmStatus
        reminderDelivery = await deliveryPreference
        loadState = .loaded
        iCloudStatus = await cloudStatus
        isCheckingICloudStatus = false
    }

    func executionReview(
        range: ExecutionReviewRange,
        referenceDate: Date = .now
    ) async throws -> ExecutionReviewSnapshot {
        try await itemRepository.fetchExecutionReview(
            spaceID: sessionStore.currentSpace?.id,
            range: range,
            referenceDate: referenceDate
        )
    }

    func taskLifecycleReview(itemID: UUID) async throws -> TaskLifecycleReview {
        try await itemRepository.fetchTaskLifecycleReview(itemID: itemID)
    }

    func checkICloudStatus() async {
        guard isCheckingICloudStatus == false else { return }
        isCheckingICloudStatus = true
        defer { isCheckingICloudStatus = false }
        iCloudStatus = await ICloudStatusService.checkStatus()
    }

    func refreshReminderAuthorization() async {
        notificationAuthorization = await notificationService.authorizationStatus()
        alarmAuthorization = await reminderScheduler.alarmAuthorizationStatus()
    }

    var exportSpaceID: UUID? {
        guard !sessionStore.isAppLocked, currentUser != nil, !isAccountDeletionInProgress else { return nil }
        return currentSpace?.id
    }

    func exportTaskData() async throws -> Data {
        guard let taskDataExporter, let spaceID = exportSpaceID else { throw RepositoryError.notFound }
        let data = try await taskDataExporter.json(spaceID: spaceID)
        try Task.checkCancellation()
        guard spaceID == exportSpaceID else { throw CancellationError() }
        return data
    }

    @discardableResult
    func requestAccountDeletion() async -> Bool {
        isAccountDeletionInProgress = true
        deletionErrorMessage = nil
        defer { isAccountDeletionInProgress = false }

        switch await personalDataDeletionService.deleteAllData() {
        case let .completed(newUser, newSpace):
            sessionStore.applyPersonalIdentity(user: newUser, space: newSpace)
            onPersonalDataDeleted?(newUser, newSpace)
            return true
        case let .failed(message):
            deletionErrorMessage = message
            return false
        }
    }

    func requestNotifications() async {
        notificationAuthorization = (try? await notificationService.requestAuthorization()) ?? .denied
        await resyncReminderNotifications()
    }

    func testReminder(_ request: ReminderTestRequest) async {
        guard !isTestingReminder, taskReminderEnabled, request.delivery == reminderDelivery else { return }
        isTestingReminder = true
        defer { isTestingReminder = false }
        reminderTestMessage = nil
        do {
            await refreshReminderAuthorization()
            try Task.checkCancellation()
            switch request {
            case .confirmedAlarm where alarmAuthorization == .notDetermined:
                alarmAuthorization = try await reminderScheduler.requestAlarmAuthorization()
            case .notification where notificationAuthorization == .notDetermined:
                notificationAuthorization = try await notificationService.requestAuthorization()
            default: break
            }
            try Task.checkCancellation()
            guard !sessionStore.isAppLocked, taskReminderEnabled, request.delivery == reminderDelivery else { return }
            let date = try await reminderScheduler.scheduleTestReminder(request)
            guard taskReminderEnabled, request.delivery == reminderDelivery else {
                await reminderScheduler.cancelTestReminder()
                return
            }
            testReminderDate = date
        } catch is CancellationError {
            return
        } catch ReminderTestError.permissionRequired {
            await refreshReminderAuthorization()
            reminderTestMessage = "未获得所选方式的权限，未安排测试。"
        } catch ReminderTestError.alreadyPending {
            reminderTestMessage = "已有测试待发送。"
        } catch {
            reminderTestMessage = "无法安排测试，请检查权限后重试。"
        }
    }

    func cancelReminderTest() async {
        guard !isTestingReminder else { return }
        isTestingReminder = true
        defer { isTestingReminder = false }
        await reminderScheduler.cancelTestReminder()
        testReminderDate = nil
        reminderTestMessage = nil
    }

    func finishReminderTestIfDue() {
        guard let date = testReminderDate, date <= .now else { return }
        testReminderDate = nil
        reminderTestMessage = "测试时间已到，请确认是否收到了提醒。"
    }

    func updateCompletedTaskAutoArchiveEnabled(_ isEnabled: Bool) {
        guard var user = sessionStore.currentUser else { return }
        user.preferences.completedTaskAutoArchiveEnabled = isEnabled
        applyUpdatedPreferences(user.preferences, to: user)
    }

    func updateCompletedTaskAutoArchiveDays(_ days: Int) {
        guard var user = sessionStore.currentUser else { return }
        user.preferences.completedTaskAutoArchiveDays = NotificationSettings.normalizedCompletedTaskAutoArchiveDays(days)
        applyUpdatedPreferences(user.preferences, to: user)
    }

    func updateDailySummaryEnabled(_ isEnabled: Bool) {
        guard var user = sessionStore.currentUser else { return }
        user.preferences.dailySummaryEnabled = isEnabled && user.preferences.taskReminderEnabled
        applyUpdatedPreferences(user.preferences, to: user)
        Task {
            if isEnabled, notificationAuthorization != .authorized {
                await requestNotifications()
            } else {
                await resyncReminderNotifications()
            }
        }
    }

    func updateTaskReminderEnabled(_ isEnabled: Bool) {
        guard var user = sessionStore.currentUser else { return }
        user.preferences.taskReminderEnabled = isEnabled
        if isEnabled == false {
            user.preferences.dailySummaryEnabled = false
            testReminderDate = nil
            reminderTestMessage = nil
            Task { await reminderScheduler.cancelTestReminder() }
        }
        applyUpdatedPreferences(user.preferences, to: user)

        Task {
            if isEnabled, notificationAuthorization != .authorized {
                await requestNotifications()
            } else {
                await resyncReminderNotifications()
            }
        }
    }

    func updateReminderDelivery(_ delivery: PeriodicReminderDelivery) {
        reminderDeliveryUpdateRevision &+= 1
        let revision = reminderDeliveryUpdateRevision
        Task {
            if delivery == .alarm {
                guard await authorizeAppleAlarmIfNeeded() else { return }
            }
            guard revision == reminderDeliveryUpdateRevision else { return }
            if reminderDelivery != delivery {
                testReminderDate = nil
                reminderTestMessage = nil
            }
            reminderDelivery = delivery
            await reminderScheduler.updateReminderDeliveryPreference(delivery)
            await resyncReminderNotifications()
        }
    }

    func requestAppleAlarmAuthorization() {
        updateReminderDelivery(.alarm)
    }

    func makeCompletedHistoryViewModel(
        initialFilter: CompletedHistoryFilter = .week
    ) -> CompletedHistoryViewModel {
        let viewModel = CompletedHistoryViewModel(
            sessionStore: sessionStore,
            itemRepository: itemRepository,
            taskApplicationService: taskApplicationService,
            taskListRepository: taskListRepository,
            projectRepository: projectRepository,
            initialFilter: initialFilter
        )
        viewModel.onTaskMutated = onTaskMutated
        return viewModel
    }

    func relativeTimeLabel(minutes: Int) -> String {
        if minutes >= 60, minutes.isMultiple(of: 60) {
            return "\(minutes / 60)小时后"
        }
        return "\(minutes)分钟后"
    }

    func iCloudStatusDescription(for status: ICloudStatus) -> String {
        #if TOGETHER_DEMO
        return "演示版使用独立的本机示例数据，不连接正式版的 iCloud 数据库。"
        #else
        switch status {
        case .available:
            return "已登录 iCloud。一二会通过你的私人 iCloud 数据库同步和恢复数据。此处仅检查账户是否可用。"
        case .noAccount:
            return "当前设备未登录 iCloud。登录 iCloud 后可在 Apple 设备间恢复任务数据。"
        case .restricted:
            return "当前 iCloud 访问受限，请检查系统设置或屏幕使用时间限制。"
        case .couldNotDetermine:
            return "暂时无法确认 iCloud 状态，可以稍后重新检查。"
        case .temporarilyUnavailable:
            return "iCloud 暂时不可用，系统恢复后会继续同步。"
        }
        #endif
    }

    private func resyncReminderNotifications() async {
        let spaceID = sessionStore.currentSpace?.id
        let tasks = (try? await itemRepository.fetchActiveItems(spaceID: spaceID)) ?? []
        let projects = (try? await projectRepository.fetchProjects(spaceID: spaceID)) ?? []
        let periodicTasks = (try? await periodicTaskRepository.fetchActiveTasks(spaceID: spaceID)) ?? []
        await reminderScheduler.resync(
            spaceID: spaceID,
            tasks: tasks,
            projects: projects,
            includeTaskReminders: taskReminderEnabled,
            includeDailySummary: taskReminderEnabled && dailySummaryEnabled
        )
        for task in periodicTasks {
            await reminderScheduler.syncPeriodicTaskReminder(for: task, referenceDate: .now)
        }
    }

    private func authorizeAppleAlarmIfNeeded() async -> Bool {
        let currentStatus = await reminderScheduler.alarmAuthorizationStatus()
        let resolvedStatus: RoutineAlarmAuthorizationStatus
        if currentStatus == .notDetermined {
            resolvedStatus = (try? await reminderScheduler.requestAlarmAuthorization()) ?? .denied
        } else {
            resolvedStatus = currentStatus
        }
        alarmAuthorization = resolvedStatus
        return resolvedStatus == .authorized
    }

    private func applyUpdatedPreferences(_ preferences: NotificationSettings, to user: User) {
        var updatedUser = user
        updatedUser.preferences = preferences
        updatedUser.updatedAt = .now
        sessionStore.currentUser = updatedUser

        Task {
            _ = try? await userProfileRepository.savePreferences(
                for: updatedUser,
                preferences: preferences
            )
        }
    }
}
