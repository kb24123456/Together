import Foundation
import Observation
import SwiftUI

struct HomeAvatar: Identifiable, Hashable {
    let id: UUID
    let displayName: String
    let avatarAsset: UserAvatarAsset
    let overrideImage: UIImage?

    static func == (lhs: HomeAvatar, rhs: HomeAvatar) -> Bool {
        lhs.id == rhs.id
            && lhs.displayName == rhs.displayName
            && lhs.avatarAsset == rhs.avatarAsset
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(displayName)
        hasher.combine(avatarAsset)
    }
}

struct HomeTimelineEntry: Identifiable, Hashable {
    let id: UUID
    let presentationID: String
    let title: String
    let notes: String?
    let timeText: String
    let reminderText: String
    let statusText: String
    let isUrgent: Bool
    let isMuted: Bool
    let isCompleted: Bool
    let timingUrgency: HomeTimelineTimingUrgency
    let relationText: String?
    let primaryAvatar: HomeAvatar?
    let secondaryAvatar: HomeAvatar?
    let lastActionAt: Date?
    let createdAt: Date
    let subtasks: [TaskSubtask]
    let subtaskCompletedCount: Int

    var itemID: UUID { id }
}

struct HomeTimelineSection: Identifiable, Hashable {
    let id: String
    let dayStart: Date
    let title: String
    let context: String
    let count: Int
    let isUnscheduled: Bool
    let entries: [HomeTimelineEntry]

    var subtitle: String {
        "\(context)·\(count)项"
    }
}

struct HomeModeTimelineWaveSequence: Equatable {
    let activeTaskIDs: [UUID]
    private let indices: [UUID: Int]

    init(activeTaskIDs: [UUID]) {
        self.activeTaskIDs = activeTaskIDs
        indices = Dictionary(activeTaskIDs.enumerated().map { ($0.element, $0.offset + 1) },
                             uniquingKeysWith: { first, _ in first })
    }

    var dateHeaderIndex: Int? { activeTaskIDs.isEmpty ? nil : 0 }
    var elementCount: Int { activeTaskIDs.isEmpty ? 0 : activeTaskIDs.count + 1 }

    func taskIndex(for taskID: UUID) -> Int? {
        indices[taskID]
    }
}

/// One immutable presentation for the list, its sticky header and the mascot.
final class HomeTimelineContent {
    let sections: [HomeTimelineSection]
    let sectionIDs: [String]
    let overdueCount: Int
    let wave: HomeModeTimelineWaveSequence
    let builtAt: Date
    let expiresAt: Date
    let urgencyMinutes: Int?
    private let sectionIndices: [String: Int]

    init(sections: [HomeTimelineSection], overdueCount: Int, builtAt: Date, expiresAt: Date, urgencyMinutes: Int?) {
        self.sections = sections
        self.overdueCount = overdueCount
        self.builtAt = builtAt
        self.expiresAt = expiresAt
        self.urgencyMinutes = urgencyMinutes
        sectionIDs = sections.map(\.id)
        sectionIndices = Dictionary(sectionIDs.enumerated().map { ($0.element, $0.offset) },
                                    uniquingKeysWith: { first, _ in first })
        wave = HomeModeTimelineWaveSequence(activeTaskIDs: sections.flatMap { $0.entries.map(\.itemID) })
    }

    var isEmpty: Bool { sections.isEmpty && overdueCount == 0 }

    func dateBarSection(for id: String?) -> HomeTimelineSection? {
        guard let id, let index = sectionIndices[id] else { return sections.first }
        return sections[index]
    }
}

struct HomeOverdueEntry: Identifiable, Hashable {
    let id: UUID
    let title: String
    let detailText: String
    let timeText: String
    let createdAt: Date
}

struct HomeOverdueBatchRescheduleResult: Equatable, Sendable {
    let succeededIDs: [UUID]
    let failedIDs: [UUID]

    var isCompleteSuccess: Bool {
        failedIDs.isEmpty
    }
}

struct HomeBatchDeleteResult: Equatable, Sendable {
    let succeededIDs: Set<UUID>
    let failedIDs: Set<UUID>
}

struct HomeBatchSnoozeResult: Equatable, Sendable {
    let succeededCount: Int
    let failedCount: Int
}

enum HomeTimelineTimingUrgency: Hashable {
    case normal
    case imminent
    case overdue
}

enum HomeReloadReason {
    case userInitiated
    case dateChange
    case modeSwitch
    case sync
    case startupRestore
    case userInserted

    var animatesItemChanges: Bool {
        switch self {
        case .userInitiated, .dateChange, .userInserted:
            true
        case .modeSwitch, .sync, .startupRestore:
            false
        }
    }
}

enum HomeTaskCreationPhase: Equatable, Sendable {
    case editing
    case committing
    case committed
}

struct HomeTaskCreationSession: Equatable, Sendable, Identifiable {
    let id: UUID
    var draft: TaskDraft
    var phase: HomeTaskCreationPhase
    var errorMessage: String?
}

private struct HomeItemOccurrenceKey: Hashable {
    let itemID: UUID
    let dayStart: Date
}

@MainActor
@Observable
final class HomeViewModel {
    private let calendar = Calendar.current
    private let sessionStore: SessionStore
    private let taskApplicationService: TaskApplicationServiceProtocol
    private let itemRepository: ItemRepositoryProtocol

    /// 任务操作完成后的回调，参数为 spaceID，用于刷新外部依赖。
    var onTaskMutated: ((UUID) -> Void)?
    var onTaskFollowChanged: ((UUID) -> Void)?
    var onTodayDataChanged: (@MainActor @Sendable () -> Void)?
    /// 将当前任务转为定期任务时的回调（传递任务标题）
    var onConvertToPeriodicTask: ((String) -> Void)?
    /// 将当前任务转为项目时的回调（传递任务标题）
    var onConvertToProject: ((String) -> Void)?

    private var detailSaveTask: Task<Void, Never>?
    private var savedDetailDraft: TaskDraft?
    private var hasCompletedDeferredMaintenance = false
    private var insertedItemIDs: Set<UUID> = []
    @ObservationIgnored private var cachedTimeline: HomeTimelineContent?
    @ObservationIgnored private var itemIndices: [UUID: Int]?
    var selectedDate: Date = Date() {
        didSet { cachedTimeline = nil }
    }
    var items: [Item] = [] {
        didSet {
            cachedTimeline = nil
            itemIndices = nil
        }
    }
    var loadState: LoadableState = .idle
    var operationErrorMessage: String?
    var externalRouteErrorMessage: String?
    /// Transient UI feedback for a successful local completion, independent of reloads and sync.
    private(set) var completionFeedbackRevision: UInt64 = 0
    /// The gallery and the timeline share a model. A save from a different
    /// surface must not become a wink if the user switches tabs mid-save.
    private(set) var galleryCompletionRevision: UInt64 = 0
    /// Only a saved check in the todo list can start a count lift.
    private(set) var inlineCompletionRevision: UInt64 = 0
    private(set) var settledInlineCompletionRevision: UInt64 = 0
    @ObservationIgnored private var finalInlineCompletion: (revision: UInt64, completedAt: Date, itemID: UUID, spaceID: UUID)?
    /// Emitted by confirmed detail edits and quick actions; the presenter consumes it once.
    private(set) var updateFeedback: TaskUpdateFeedback?
    @ObservationIgnored private var updateFeedbackGeneration: UInt64 = 0
    // Consumed at the native sheet's dismissal, never from a filtered or synced count alone.
    @ObservationIgnored private var pendingOverdueRelief = false
    var failedExternalRouteTaskID: UUID?
    var onRetryExternalTaskRoute: ((UUID) -> Void)?
    private(set) var reloadRevision = 0
    var selectedItemID: UUID?
    var detailDraft: TaskDraft?
    var taskCreationSession: HomeTaskCreationSession?
    private(set) var dateArrangementSession: TaskDateArrangementSession?
    var detailDetent: PresentationDetent = .height(316)
    private var completingOccurrenceKeys: Set<HomeItemOccurrenceKey> = []
    private var animatingCompletionOccurrenceKeys: Set<HomeItemOccurrenceKey> = []
    private var animatingReopeningOccurrenceKeys: Set<HomeItemOccurrenceKey> = []
    private var taskFollowMutationIDs: Set<UUID> = []
    private var timelineHolds: [UUID: TodoTimelineHold] = [:] {
        didSet { cachedTimeline = nil }
    }
    private var quickQueues: [UUID: TodoQuickQueue] = [:] {
        didSet { cachedTimeline = nil }
    }
    @ObservationIgnored private var quickWrites: [UUID: Task<Void, Never>] = [:]
    private(set) var completionCounts: [HomeCompletionScope: Int] = [:]
    @ObservationIgnored private var completionCountRevision = 0
    var isPerformingSnooze = false
    private(set) var batchSelectionAnchorDay: Date?
    private(set) var batchSelectedItemIDs: Set<UUID> = []
    private(set) var isBatchSnoozing = false
    private(set) var isBatchDeleting = false
    private(set) var isOverdueBatchSelecting = false
    private(set) var batchSnoozeCompletedCount = 0
    private(set) var batchSnoozeTotalCount = 0
    var isOverdueSheetPresented = false

    init(
        sessionStore: SessionStore,
        taskApplicationService: TaskApplicationServiceProtocol,
        itemRepository: ItemRepositoryProtocol
    ) {
        self.sessionStore = sessionStore
        self.taskApplicationService = taskApplicationService
        self.itemRepository = itemRepository
    }

    var currentUserID: UUID? {
        sessionStore.currentUser?.id
    }

    func beginTaskCreation() {
        guard taskCreationSession == nil, selectedItemID == nil else { return }
        let day = calendar.startOfDay(for: .now)
        selectedDate = day
        let draft = TaskDraft(title: "", dueAt: day)
        taskCreationSession = HomeTaskCreationSession(
            id: UUID(),
            draft: draft,
            phase: .editing,
            errorMessage: nil
        )
    }

    func updateTaskCreationDraft(_ update: (inout TaskDraft) -> Void) {
        guard var session = taskCreationSession, session.phase == .editing else { return }
        update(&session.draft)
        session.errorMessage = nil
        taskCreationSession = session
    }

    func updateTaskCreationSchedule(
        date: Date,
        time: Date?,
        reminderOffset: TimeInterval?
    ) {
        updateTaskCreationDraft { draft in
            applySchedule(
                date: date,
                time: time,
                reminderOffset: reminderOffset,
                to: &draft
            )
        }
    }

    func discardTaskCreation() {
        guard taskCreationSession?.phase == .editing else { return }
        taskCreationSession = nil
    }

    func commitTaskCreation() async -> TaskCreationPersistenceResult {
        guard
            var session = taskCreationSession,
            session.phase == .editing,
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id
        else { return .failed(message: "当前无法创建任务。") }

        let title = session.draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard title.isEmpty == false else { return .failed(message: "请输入任务标题。") }
        session.draft.title = title
        session.phase = .committing
        session.errorMessage = nil
        taskCreationSession = session

        do {
            let created = try await taskApplicationService.createTask(
                id: session.id,
                in: spaceID,
                actorID: actorID,
                draft: session.draft
            )
            replaceItem(created)
            emitTaskMutation(spaceID: spaceID)
            if created.isFollowed {
                onTaskFollowChanged?(spaceID)
            }
            session.phase = .committed
            taskCreationSession = session
            return .saved(created.id)
        } catch {
            session.phase = .editing
            session.errorMessage = "保存失败，请重试。"
            taskCreationSession = session
            return .failed(message: session.errorMessage ?? "保存失败，请重试。")
        }
    }

    func finalizeCommittedTaskCreation() {
        guard taskCreationSession?.phase == .committed else { return }
        taskCreationSession = nil
    }

    func canBeginDateArrangement(_ itemID: UUID) -> Bool {
        guard dateArrangementSession == nil, taskCreationSession == nil, selectedItemID == nil,
              !isBatchSelecting, !isBatchProcessing, !isPerformingSnooze,
              let source = item(for: itemID), let actorID = currentUserID,
              source.repeatRule == nil,
              !source.isDraft, source.spaceID == sessionStore.currentSpace?.id
        else { return false }
        return SoloPermissionService.canEditTask(source, actorID: actorID)
    }

    func beginDateArrangement(from itemID: UUID) {
        guard canBeginDateArrangement(itemID), let source = item(for: itemID) else { return }
        dateArrangementSession = TaskDateArrangementSession(source: source)
    }

    var dateArrangementSelection: Set<DateComponents> {
        dateArrangementSession?.dates ?? []
    }

    func updateDateArrangementSelection(_ components: Set<DateComponents>) {
        guard var session = dateArrangementSession, !session.isSaving, session.savedTaskIDs.isEmpty else { return }
        guard components != session.dates else { return }
        let dates = TaskDateArrangementSession.normalizedDates(components, calendar: calendar)
        let previousDates = TaskDateArrangementSession.normalizedDates(session.dates, calendar: calendar)
        session.dates = components
        if dates != previousDates { session.plannedTasks = [] }
        session.errorMessage = nil
        dateArrangementSession = session
    }

    func discardDateArrangement() {
        guard dateArrangementSession?.isSaving != true else { return }
        dateArrangementSession = nil
    }

    func commitDateArrangement() async -> Bool {
        guard var session = dateArrangementSession, !session.isSaving,
              let spaceID = sessionStore.currentSpace?.id, let actorID = currentUserID else { return false }
        guard !TaskDateArrangementSession.normalizedDates(session.dates, calendar: calendar).isEmpty else {
            session.errorMessage = "请选择至少一个日期。"
            dateArrangementSession = session
            return false
        }
        if session.plannedTasks.isEmpty { session.plannedTasks = session.makePlan(calendar: calendar) }
        session.isSaving = true
        session.errorMessage = nil
        dateArrangementSession = session
        do {
            for task in session.plannedTasks where !session.savedTaskIDs.contains(task.id) {
                let created = try await taskApplicationService.createTask(
                    id: task.id, in: spaceID, actorID: actorID, draft: task.draft
                )
                replaceItem(created)
                session.savedTaskIDs.insert(created.id)
                dateArrangementSession = session
            }
            dateArrangementSession = nil
            emitTaskMutation(spaceID: spaceID)
            return true
        } catch {
            session.isSaving = false
            session.errorMessage = session.savedTaskIDs.isEmpty
                ? "安排失败，请重试。"
                : "已安排\(session.savedTaskIDs.count)个日期，其余日期未保存。重试只会添加剩余任务。"
            dateArrangementSession = session
            if !session.savedTaskIDs.isEmpty { emitTaskMutation(spaceID: spaceID) }
            return false
        }
    }

    func saveDetailForMorph() async -> TaskMorphPersistenceResult {
        detailSaveTask?.cancel()
        if hasUnsavedDetailChanges, await persistDetailDraft() == false {
            return .failed(message: operationErrorMessage ?? "任务保存失败，请重试。")
        }
        guard let selectedItemID,
              let descriptor = morphPlacement(for: selectedItemID)
        else { return .failed(message: "暂时无法定位任务。") }
        return .saved(descriptor)
    }

    func completeDetailForMorph() async -> TaskMorphPersistenceResult {
        guard let selectedItemID else { return .failed(message: "暂时无法定位任务。") }
        if hasUnsavedDetailChanges, await persistDetailDraft() == false {
            return .failed(message: operationErrorMessage ?? "任务保存失败，请重试。")
        }
        await completeItem(selectedItemID, trigger: .taskExpansion)
        guard let descriptor = morphPlacement(for: selectedItemID) else {
            return .failed(message: operationErrorMessage ?? "任务状态更新失败，请重试。")
        }
        return .saved(descriptor)
    }

    var selectedDateKey: String {
        String(Int(calendar.startOfDay(for: selectedDate).timeIntervalSince1970))
    }

    var selectedItem: Item? {
        guard let selectedItemID else { return nil }
        return items.first(where: { $0.id == selectedItemID })
    }

    var expandedDetailItemID: UUID? {
        selectedItemID
    }

    var inlineDetailDraft: TaskDraft? {
        taskCreationSession?.draft ?? detailDraft
    }

    var canEditSelectedItem: Bool {
        guard let item = selectedItem, let userID = sessionStore.currentUser?.id else { return true }
        return SoloPermissionService.canEditTask(item, actorID: userID)
    }

    var canDeleteSelectedItem: Bool {
        guard let item = selectedItem, let userID = sessionStore.currentUser?.id else { return true }
        return SoloPermissionService.canDeleteTask(item, actorID: userID)
    }

    func canDeleteItem(_ itemID: UUID) -> Bool {
        guard let item = item(for: itemID),
              let userID = sessionStore.currentUser?.id else { return true }
        return SoloPermissionService.canDeleteTask(item, actorID: userID)
    }

    func isAnimatingInsertion(for itemID: UUID) -> Bool {
        insertedItemIDs.contains(itemID)
    }

    func completeInsertionAnimation(for itemID: UUID) {
        insertedItemIDs.remove(itemID)
    }

    func revealCommittedTaskCreation(_ itemID: UUID) {
        guard taskCreationSession == nil, item(for: itemID) != nil else { return }
        relocateMorphItem(itemID)
        insertedItemIDs.insert(itemID)
    }

    var hasUnsavedDetailChanges: Bool {
        guard let detailDraft else { return false }
        return detailDraft != savedDetailDraft
    }

    var quickTimePresetMinutes: [Int] {
        NotificationSettings.normalizedQuickTimePresetMinutes(
            sessionStore.currentUser?.preferences.quickTimePresetMinutes
            ?? NotificationSettings.defaultQuickTimePresetMinutes
        )
    }

    var isViewingToday: Bool {
        calendar.isDate(selectedDate, inSameDayAs: .now)
    }

    var currentUserAvatar: HomeAvatar {
        let currentUser = sessionStore.currentUser ?? MockDataFactory.makeCurrentUser()
        return HomeAvatar(
            id: currentUser.id,
            displayName: currentUser.displayName,
            avatarAsset: currentUser.avatarAsset,
            overrideImage: nil
        )
    }

    func selectDate(_ date: Date) {
        cancelBatchSelection()
        selectedDate = date
        isOverdueSheetPresented = false
    }

    var isBatchSelecting: Bool { batchSelectionAnchorDay != nil }
    var batchSelectedCount: Int { batchSelectedItemIDs.count }
    var isBatchProcessing: Bool { isBatchSnoozing || isBatchDeleting }

    func canBeginBatchSelection(_ itemID: UUID) -> Bool {
        guard isBatchSelecting == false,
              isPerformingSnooze == false,
              isBatchProcessing == false,
              let item = item(for: itemID), isPrimaryIncomplete(item)
        else { return false }
        let targetDay = ChineseWorkdayCalendar.nextWorkday(after: .now, calendar: .current)
        return plannedDay(for: item) < targetDay
    }

    func beginBatchSelection(from itemID: UUID) {
        guard canBeginBatchSelection(itemID), let item = item(for: itemID) else { return }
        batchSelectionAnchorDay = plannedDay(for: item)
        batchSelectedItemIDs = [itemID]
        operationErrorMessage = nil
    }

    func beginOverdueBatchSelection(from itemID: UUID) {
        guard !isBatchSelecting, !isBatchProcessing, !isPerformingSnooze,
              overdueSummaryEntries.contains(where: { $0.id == itemID }), canDeleteItem(itemID),
              let item = item(for: itemID) else { return }
        isOverdueBatchSelecting = true
        batchSelectionAnchorDay = plannedDay(for: item)
        batchSelectedItemIDs = [itemID]
        operationErrorMessage = nil
    }

    func canBatchSelect(_ itemID: UUID) -> Bool {
        if isOverdueBatchSelecting {
            return overdueSummaryEntries.contains(where: { $0.id == itemID }) && canDeleteItem(itemID)
        }
        guard let anchorDay = batchSelectionAnchorDay,
              let item = item(for: itemID), isPrimaryIncomplete(item)
        else { return false }
        let targetDay = ChineseWorkdayCalendar.nextWorkday(after: .now, calendar: .current)
        return plannedDay(for: item) == anchorDay && plannedDay(for: item) < targetDay
    }

    func toggleBatchSelection(_ itemID: UUID) {
        guard isBatchProcessing == false, canBatchSelect(itemID) else { return }
        if batchSelectedItemIDs.contains(itemID) {
            batchSelectedItemIDs.remove(itemID)
        } else {
            batchSelectedItemIDs.insert(itemID)
        }
    }

    func cancelBatchSelection() {
        batchSelectionAnchorDay = nil
        isOverdueBatchSelecting = false
        batchSelectedItemIDs.removeAll()
    }

    func snoozeSelectedItemsToNextWorkday() async -> HomeBatchSnoozeResult {
        guard isBatchProcessing == false,
              isOverdueBatchSelecting == false,
              isPerformingSnooze == false,
              let anchorDay = batchSelectionAnchorDay,
              let spaceID = sessionStore.currentSpace?.id,
              let actorID = sessionStore.currentUser?.id
        else { return HomeBatchSnoozeResult(succeededCount: 0, failedCount: 0) }

        let referenceDate = Date.now
        let localCalendar = Calendar.current
        let targetDay = ChineseWorkdayCalendar.nextWorkday(after: referenceDate, calendar: localCalendar)
        let candidates = primaryIncompleteTimelineItems.filter {
            batchSelectedItemIDs.contains($0.id)
                && plannedDay(for: $0) == anchorDay
                && plannedDay(for: $0) < targetDay
        }
        guard candidates.isEmpty == false else {
            cancelBatchSelection()
            return HomeBatchSnoozeResult(succeededCount: 0, failedCount: 0)
        }

        operationErrorMessage = nil
        isBatchSnoozing = true
        batchSnoozeCompletedCount = 0
        batchSnoozeTotalCount = candidates.count
        defer {
            isBatchSnoozing = false
            batchSnoozeCompletedCount = 0
            batchSnoozeTotalCount = 0
        }

        var savedItems: [Item] = []
        var failedIDs: Set<UUID> = []
        for item in candidates {
            let dueAt = TaskSnoozeDateCalculator.dueDate(
                currentDueAt: item.dueAt,
                hasExplicitTime: item.hasExplicitTime,
                option: .nextWorkday,
                now: referenceDate,
                calendar: localCalendar
            )
            do {
                let saved = try await taskApplicationService.snoozeTask(
                    in: spaceID,
                    taskID: item.id,
                    actorID: actorID,
                    option: .custom(date: dueAt, hasExplicitTime: item.hasExplicitTime)
                )
                savedItems.append(saved)
            } catch {
                failedIDs.insert(item.id)
            }
            batchSnoozeCompletedCount += 1
        }

        if savedItems.isEmpty == false {
            withAnimation(.smooth(duration: 0.28)) {
                for saved in savedItems { replaceItemPreservingOrder(saved) }
            }
            emitTaskMutation(spaceID: spaceID)
        }
        if batchSelectionAnchorDay == anchorDay {
            if failedIDs.isEmpty {
                cancelBatchSelection()
            } else {
                batchSelectedItemIDs = failedIDs
                operationErrorMessage = savedItems.isEmpty
                    ? "\(failedIDs.count) 项推迟失败，可重试。"
                    : "已推迟 \(savedItems.count) 项，\(failedIDs.count) 项失败，可重试。"
            }
        }
        return HomeBatchSnoozeResult(succeededCount: savedItems.count, failedCount: failedIDs.count)
    }

    func deleteBatchSelectedItems(removalAnimation: Animation? = nil) async -> HomeBatchDeleteResult {
        guard !isBatchProcessing, !isPerformingSnooze, isBatchSelecting,
              let spaceID = sessionStore.currentSpace?.id,
              let actorID = sessionStore.currentUser?.id else {
            return HomeBatchDeleteResult(succeededIDs: [], failedIDs: [])
        }
        let selectedIDs = batchSelectedItemIDs
        let candidates = items.filter { selectedIDs.contains($0.id) && canBatchSelect($0.id) && canDeleteItem($0.id) }
        guard !candidates.isEmpty else { return HomeBatchDeleteResult(succeededIDs: [], failedIDs: []) }
        isBatchDeleting = true
        operationErrorMessage = nil
        defer { isBatchDeleting = false }
        var succeededIDs: Set<UUID> = []
        var failedIDs: Set<UUID> = []
        for item in candidates {
            do {
                try await taskApplicationService.deleteTask(in: spaceID, taskID: item.id, actorID: actorID)
                succeededIDs.insert(item.id)
            } catch {
                failedIDs.insert(item.id)
            }
        }
        let updatePresentation = {
            self.items.removeAll { succeededIDs.contains($0.id) }
            if let selectedID = self.selectedItemID, succeededIDs.contains(selectedID) { self.dismissItemDetail() }
            if self.isBatchSelecting {
                self.batchSelectedItemIDs = failedIDs
                if failedIDs.isEmpty { self.cancelBatchSelection() }
            }
            if self.overdueEntryCount == 0 { self.isOverdueSheetPresented = false }
        }
        if let removalAnimation { withAnimation(removalAnimation, updatePresentation) }
        else { updatePresentation() }
        if !succeededIDs.isEmpty { emitTaskMutation(spaceID: spaceID) }
        if !failedIDs.isEmpty {
            operationErrorMessage = "已删除 \(succeededIDs.count) 项，\(failedIDs.count) 项失败，可重试。"
        }
        return HomeBatchDeleteResult(succeededIDs: succeededIDs, failedIDs: failedIDs)
    }

    private func plannedDay(for item: Item) -> Date {
        Calendar.current.startOfDay(for: item.dueAt ?? selectedDate)
    }

    func presentOverdueSheet() {
        guard showsOverdueCapsule else { return }
        pendingOverdueRelief = false
        isOverdueSheetPresented = true
    }

    func consumeOverdueRelief() -> Bool {
        defer { pendingOverdueRelief = false }
        return pendingOverdueRelief && isViewingToday && !isOverdueSheetPresented
            && overdueEntryCount == 0 && updateFeedback == nil
    }

    private func recordOverdueResolution(generation: UInt64) {
        guard generation == updateFeedbackGeneration, isOverdueSheetPresented, isViewingToday,
              overdueEntryCount == 0 else { return }
        pendingOverdueRelief = true
    }

    func dismissOverdueSheet() {
        isOverdueSheetPresented = false
    }

    func loadIfNeeded() async {
        guard loadState == .idle else { return }
        StartupTrace.mark("HomeViewModel.loadIfNeeded.reload.begin")
        await reload()
        StartupTrace.mark("HomeViewModel.loadIfNeeded.reload.end")
    }

    func performDeferredMaintenanceIfNeeded() async {
        guard hasCompletedDeferredMaintenance == false else { return }
        hasCompletedDeferredMaintenance = true

        await Task.yield()

        guard let spaceID = sessionStore.currentSpace?.id else { return }

        do {
            let didArchiveItems = try await archiveCompletedItemsIfNeeded(in: spaceID)
            if didArchiveItems {
                await reload()
            }
        } catch {
            return
        }
    }

    func reload(
        insertedItemIDs expectedInsertedItemIDs: Set<UUID> = [],
        reason: HomeReloadReason = .userInitiated
    ) async {
        guard let spaceID = sessionStore.currentSpace?.id else {
            cancelBatchSelection()
            items = []
            completionCounts = [:]
            completionCountRevision &+= 1
            insertedItemIDs = []
            loadState = .loaded
            reloadRevision += 1
            return
        }

        let hasBaseline = loadState == .loaded
        loadState = .loading
        StartupTrace.mark("HomeViewModel.reload.fetch.begin reason=\(reason)")
        do {
            // 记录刷新前的 ID 集合，用于检测同步到达的新任务
            let previousIDs = Set(items.map(\.id))

            let completedRange = CompletedTaskRange.today.bounds(for: .now, calendar: calendar)
            let fetchedItems = try await itemRepository.fetchHomeItems(
                spaceID: spaceID,
                completedFrom: completedRange.lowerBound ?? .distantPast,
                completedBefore: completedRange.upperBound ?? .distantFuture
            )
            StartupTrace.mark("HomeViewModel.reload.fetch.end reason=\(reason) count=\(fetchedItems.count)")
            await refreshCompletionCounts()
            StartupTrace.mark("HomeViewModel.reload.weeklyCount.end reason=\(reason)")
            let visibleItemIDs = Set(fetchedItems.map(\.id))
            let persistedInsertedIDs = insertedItemIDs.intersection(visibleItemIDs)
            let nextInsertedIDs = expectedInsertedItemIDs.intersection(visibleItemIDs)

            // 首次读取的本地任务直接显示，只有已加载列表中的增量才需要入场。
            let arrivedIDs = hasBaseline ? visibleItemIDs.subtracting(previousIDs) : []

            if reason.animatesItemChanges && (hasBaseline || !nextInsertedIDs.isEmpty) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    items = preservingCompletionFeedback(in: fetchedItems)
                }
            } else {
                items = preservingCompletionFeedback(in: fetchedItems)
            }
            insertedItemIDs = persistedInsertedIDs.union(nextInsertedIDs).union(arrivedIDs)
            if isBatchSelecting, isBatchProcessing == false {
                batchSelectedItemIDs = Set(batchSelectedItemIDs.filter { canBatchSelect($0) })
                if batchSelectedItemIDs.isEmpty { cancelBatchSelection() }
            }
            loadState = .loaded
            reloadRevision += 1
            if overdueEntryCount == 0 {
                isOverdueSheetPresented = false
            }
            StartupTrace.mark("HomeViewModel.reload.end reason=\(reason)")
        } catch {
            StartupTrace.mark("HomeViewModel.reload.failed reason=\(reason) error=\(error.localizedDescription)")
            loadState = .failed("任务加载失败，请重试。")
            reloadRevision += 1
        }
    }

    func dismissOperationError() {
        operationErrorMessage = nil
    }

    func presentOperationStatus(_ message: String) {
        operationErrorMessage = message
    }

    func presentExternalRouteFailure(taskID: UUID) {
        failedExternalRouteTaskID = taskID
        externalRouteErrorMessage = "未找到该任务，可能已删除或已归档。你可以重试刷新。"
    }

    func clearExternalRouteFailure() {
        failedExternalRouteTaskID = nil
        externalRouteErrorMessage = nil
    }

    func retryExternalTaskRoute() {
        guard let failedExternalRouteTaskID else { return }
        onRetryExternalTaskRoute?(failedExternalRouteTaskID)
    }

    private func presentOperationError(_ message: String) {
        operationErrorMessage = message
    }

    func item(for itemID: UUID) -> Item? {
        let source = items
        if itemIndices == nil {
            itemIndices = Dictionary(source.enumerated().map { ($0.element.id, $0.offset) },
                                     uniquingKeysWith: { first, _ in first })
        }
        guard let index = itemIndices?[itemID] else { return nil }
        return source[index]
    }

    func presentItemDetail(_ itemID: UUID) {
        guard let item = items.first(where: { $0.id == itemID }),
              isTimelineCompleted(item) == false
        else { return }
        selectedItemID = itemID
        let draft = TaskDraft(item: item)
        detailDraft = draft
        savedDetailDraft = draft
        detailDetent = .height(316)
    }

    func toggleInlineDetail(_ itemID: UUID) async {
        if selectedItemID == itemID {
            _ = await collapseInlineDetail()
            return
        }

        if selectedItemID != nil {
            _ = await collapseInlineDetail()
            return
        }

        presentItemDetail(itemID)
        markDetailForExpandedEditing()
    }

    @discardableResult
    func collapseInlineDetail() async -> Bool {
        await saveDetailDraftAndDismiss()
    }

    func dismissItemDetail() {
        detailSaveTask?.cancel()
        detailSaveTask = nil
        selectedItemID = nil
        detailDraft = nil
        savedDetailDraft = nil
        detailDetent = .height(316)
    }

    func markDetailForExpandedEditing() {
        detailDetent = .large
    }

    func updateDraftTitle(_ title: String) {
        mutateInlineDraft { $0.title = title }
    }

    func updateDraftNotes(_ notes: String) {
        mutateInlineDraft { $0.notes = notes.isEmpty ? nil : notes }
    }

    func updateDraftDueDate(_ dueDate: Date) {
        guard var draft = inlineDetailDraft else { return }
        if draft.hasExplicitTime {
            let existing = draft.dueAt ?? defaultDueDate()
            draft.dueAt = merge(date: dueDate, timeSource: existing)
        } else {
            draft.dueAt = dateOnlyDueDate(for: dueDate)
        }
        replaceInlineDraft(draft)
    }

    func updateDraftDueTime(_ dueTime: Date) {
        guard var draft = inlineDetailDraft else { return }
        let existing = draft.dueAt ?? defaultDueDate()
        draft.dueAt = merge(date: existing, timeSource: dueTime)
        draft.hasExplicitTime = true
        replaceInlineDraft(draft)
    }

    func updateDraftSchedule(date: Date, time: Date?) {
        guard var draft = inlineDetailDraft else { return }

        let reminderLeadTime: TimeInterval? = {
            guard
                draft.hasExplicitTime,
                let currentDueAt = draft.dueAt,
                let remindAt = draft.remindAt
            else {
                return nil
            }
            return currentDueAt.timeIntervalSince(remindAt)
        }()

        let updatedDueAt: Date
        if let time {
            updatedDueAt = merge(date: date, timeSource: time)
            draft.hasExplicitTime = true
        } else {
            updatedDueAt = dateOnlyDueDate(for: date)
            draft.hasExplicitTime = false
        }

        draft.dueAt = updatedDueAt
        if let reminderLeadTime, time != nil {
            draft.remindAt = updatedDueAt.addingTimeInterval(-reminderLeadTime)
        } else if time == nil {
            draft.remindAt = nil
        }
        replaceInlineDraft(draft)
    }

    func updateDraftSchedule(
        date: Date,
        time: Date?,
        reminderOffset: TimeInterval?
    ) {
        guard var draft = inlineDetailDraft else { return }
        applySchedule(
            date: date,
            time: time,
            reminderOffset: reminderOffset,
            to: &draft
        )
        replaceInlineDraft(draft)
    }

    func clearDraftDueTime() {
        guard var draft = inlineDetailDraft, let dueAt = draft.dueAt else { return }
        draft.dueAt = dateOnlyDueDate(for: dueAt)
        draft.hasExplicitTime = false
        draft.remindAt = nil
        replaceInlineDraft(draft)
    }

    func updateDraftReminder(_ remindAt: Date?) {
        mutateInlineDraft { $0.remindAt = remindAt }
    }

    func updateDraftUrgent(_ isUrgent: Bool) {
        mutateInlineDraft { $0.isUrgent = isUrgent }
    }

    func isUpdatingTimelineItem(_ id: UUID) -> Bool {
        quickQueues[id] != nil || isUpdatingTaskFollow(id)
            || completingOccurrenceKeys.contains { $0.itemID == id }
    }

    func timelineDraft(for id: UUID) -> TaskDraft? {
        guard let item = item(for: id) else { return nil }
        let base = TaskDraft(item: item)
        var draft = quickQueues[id]?.applying(to: base) ?? base
        draft.subtasks.sort { $0.sortOrder < $1.sortOrder }
        return draft
    }

    // The expanded card (including its close animation) owns any existing hold.
    // A direct title tap only needs a short-lived hold on a compact row.
    func clearTitleUrgency(_ id: UUID) -> TodoTimelineHold.Token? {
        guard let item = item(for: id), quickQueues[id]?.pendingUrgency ?? item.isUrgent,
              !isBatchSelecting, !isUpdatingTaskFollow(id) else { return nil }
        let token = timelineHolds[id] == nil ? holdTimelinePosition(for: id) : nil
        submitQuickChange(.urgent(false), for: id)
        return token
    }

    func holdTimelinePosition(for id: UUID) -> TodoTimelineHold.Token? {
        guard let item = item(for: id) else { return nil }
        let token = TodoTimelineHold.Token(id)
        if var existing = timelineHolds[id] {
            // Reopening during a close inherits the position and unreported edits.
            existing.token = token
            existing.finished = false
            timelineHolds[id] = existing
        } else {
            timelineHolds[id] = TodoTimelineHold(token: token, placement: item)
        }
        return token
    }

    func finishTimelineInteraction(_ token: TodoTimelineHold.Token) {
        guard timelineHolds[token.taskID]?.token == token else { return }
        timelineHolds[token.taskID]?.finished = true
        releaseTimelinePositionIfReady(token.taskID)
    }

    func discardTimelineInteraction(_ token: TodoTimelineHold.Token) {
        guard timelineHolds[token.taskID]?.token == token else { return }
        timelineHolds[token.taskID] = nil
    }

    private func releaseTimelinePositionIfReady(_ id: UUID) {
        guard let hold = timelineHolds[id], hold.finished, !isUpdatingTimelineItem(id) else { return }
        timelineHolds[id] = nil
        guard let item = item(for: id), !isTimelineCompleted(item),
              let feedback = hold.edits?.feedback(calendar: calendar) else { return }
        updateFeedback = feedback
    }

    // This work belongs to the task, not the lifetime of its expanded row.
    func submitQuickChange(_ change: TodoQuickChange, for id: UUID) {
        guard selectedItemID != id, !isUpdatingTaskFollow(id),
              let spaceID = sessionStore.currentSpace?.id,
              let actorID = sessionStore.currentUser?.id,
              let original = item(for: id), original.spaceID == spaceID,
              !original.isArchived, !original.isDraft, original.repeatRule == nil,
              original.status != .completed, original.completedAt == nil else { return }

        quickQueues[id, default: TodoQuickQueue()].append(change)
        guard quickWrites[id] == nil else { return }
        quickWrites[id] = Task { @MainActor in
            defer {
                quickQueues[id] = nil
                quickWrites[id] = nil
                releaseTimelinePositionIfReady(id)
            }
            while let batch = quickQueues[id], !batch.changes.isEmpty {
                guard let current = item(for: id), current.spaceID == spaceID,
                      sessionStore.currentSpace?.id == spaceID, sessionStore.currentUser?.id == actorID,
                      !current.isArchived, current.status != .completed, current.completedAt == nil else { return }
                let before = TaskDraft(item: current)
                let draft = batch.applying(to: before)
                if draft != before {
                    let generation = updateFeedbackGeneration
                    do {
                        let saved = try await taskApplicationService.updateTask(
                            in: spaceID, taskID: id, actorID: actorID, draft: draft
                        )
                        guard sessionStore.currentSpace?.id == spaceID, item(for: id) != nil else { return }
                        replaceItemPreservingOrder(saved)
                        emitTaskMutation(spaceID: spaceID)
                        recordUpdateFeedback(before: current, after: saved, generation: generation)
                    } catch {
                        presentOperationError("任务更新失败，请重试。")
                    }
                }
                quickQueues[id]?.finish(batch.changes.count)
            }
        }
    }

    func waitForQuickChanges(for id: UUID) async {
        while let write = quickWrites[id] { await write.value }
    }

    func isUpdatingTaskFollow(_ itemID: UUID) -> Bool {
        taskFollowMutationIDs.contains(itemID)
    }

    func setTaskFollowed(_ itemID: UUID, isFollowed nextIsFollowed: Bool) async {
        await waitForQuickChanges(for: itemID)
        guard
            !isUpdatingTaskFollow(itemID),
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id,
            let original = item(for: itemID),
            original.isFollowed != nextIsFollowed,
            original.repeatRule == nil,
            original.status != .completed,
            original.completedAt == nil
        else { return }

        var optimistic = original
        optimistic.isFollowed = nextIsFollowed
        optimistic.followedAt = nextIsFollowed ? .now : nil
        taskFollowMutationIDs.insert(itemID)
        replaceItemPreservingOrder(optimistic)

        defer {
            taskFollowMutationIDs.remove(itemID)
            releaseTimelinePositionIfReady(itemID)
        }
        let feedbackGeneration = updateFeedbackGeneration
        do {
            let saved = try await taskApplicationService.setTaskFollowed(
                in: spaceID,
                taskID: itemID,
                actorID: actorID,
                isFollowed: nextIsFollowed
            )
            replaceItemPreservingOrder(saved)
            emitTaskMutation(spaceID: spaceID)
            recordUpdateFeedback(before: original, after: saved, generation: feedbackGeneration)
            onTaskFollowChanged?(spaceID)
        } catch {
            replaceItemPreservingOrder(original)
            presentOperationError("关注状态保存失败，请重试。")
        }
    }

    func addDetailDraftSubtask(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false, var draft = inlineDetailDraft else { return }
        draft.subtasks.append(TaskSubtaskDraft(title: trimmed, sortOrder: draft.subtasks.count))
        replaceInlineDraft(draft)
    }

    func toggleDetailDraftSubtask(_ subtaskID: UUID) {
        guard var draft = inlineDetailDraft,
              let index = draft.subtasks.firstIndex(where: { $0.id == subtaskID })
        else { return }
        draft.subtasks[index].isCompleted.toggle()
        replaceInlineDraft(draft)
    }

    func updateDetailDraftSubtask(_ subtaskID: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false, var draft = inlineDetailDraft,
              let index = draft.subtasks.firstIndex(where: { $0.id == subtaskID })
        else { return }
        draft.subtasks[index].title = trimmed
        replaceInlineDraft(draft)
    }

    func deleteDetailDraftSubtask(_ subtaskID: UUID) {
        guard var draft = inlineDetailDraft else { return }
        draft.subtasks.removeAll { $0.id == subtaskID }
        for index in draft.subtasks.indices {
            draft.subtasks[index].sortOrder = index
        }
        replaceInlineDraft(draft)
    }

    private func mutateInlineDraft(_ mutation: (inout TaskDraft) -> Void) {
        guard var draft = inlineDetailDraft else { return }
        mutation(&draft)
        replaceInlineDraft(draft)
    }

    private func replaceInlineDraft(_ draft: TaskDraft) {
        if taskCreationSession != nil {
            updateTaskCreationDraft { $0 = draft }
        } else {
            detailDraft = draft
        }
    }

    func saveDetailDraft() async {
        detailSaveTask?.cancel()
        _ = await persistDetailDraft()
    }

    func saveInlineDetailDraft(allowsUpdateFeedback: Bool = false) async -> Bool {
        detailSaveTask?.cancel()
        guard hasUnsavedDetailChanges else { return true }
        return await persistDetailDraft(allowsUpdateFeedback: allowsUpdateFeedback)
    }

    func consumeUpdateFeedback() -> TaskUpdateFeedback? {
        defer { updateFeedback = nil }
        return updateFeedback
    }

    func invalidateUpdateFeedback(preservingEditsFor editorID: UUID? = nil) {
        for id in timelineHolds.keys where id != editorID {
            timelineHolds[id]?.edits = nil
        }
        updateFeedbackGeneration &+= 1
        pendingOverdueRelief = false
        finalInlineCompletion = nil
        updateFeedback = nil
    }

    private func recordUpdateFeedback(before: Item, after: Item, generation: UInt64, isSnooze: Bool = false) {
        guard generation == updateFeedbackGeneration,
              let feedback = TaskUpdateFeedback(before: before, after: after, isSnooze: isSnooze, calendar: calendar)
        else { return }
        if timelineHolds[after.id] != nil {
            timelineHolds[after.id]?.record(before: before, after: after, feedback: feedback)
        } else {
            updateFeedback = feedback
        }
    }

    @discardableResult
    func saveDetailDraftAndDismiss() async -> Bool {
        detailSaveTask?.cancel()

        if hasUnsavedDetailChanges {
            let didPersist = await persistDetailDraft()
            guard didPersist else { return false }
        }

        dismissItemDetail()
        return true
    }

    func setItemUrgent(_ itemID: UUID, isUrgent: Bool) async {
        guard
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id,
            let item = item(for: itemID)
        else { return }

        var draft = TaskDraft(item: item)
        draft.isUrgent = isUrgent

        let feedbackGeneration = updateFeedbackGeneration
        do {
            let saved = try await taskApplicationService.updateTask(
                in: spaceID,
                taskID: itemID,
                actorID: actorID,
                draft: draft
            )
            withAnimation(.smooth(duration: 0.2)) {
                replaceItemPreservingOrder(saved)
            }
            emitTaskMutation(spaceID: spaceID)
            recordUpdateFeedback(before: item, after: saved, generation: feedbackGeneration)
        } catch {
            presentOperationError("任务更新失败，请重试。")
        }
    }

    @discardableResult
    func completeItem(_ itemID: UUID, trigger: CompletionTrigger = .inlineControl) async -> Bool {
        guard let spaceID = sessionStore.currentSpace?.id, let actorID = sessionStore.currentUser?.id else { return false }
        let referenceDate = selectedDate
        let occurrenceKey = occurrenceKey(for: itemID, on: referenceDate)
        guard completingOccurrenceKeys.contains(occurrenceKey) == false else { return false }
        completingOccurrenceKeys.insert(occurrenceKey)
        defer {
            completingOccurrenceKeys.remove(occurrenceKey)
            releaseTimelinePositionIfReady(itemID)
            animatingCompletionOccurrenceKeys.remove(occurrenceKey)
            animatingReopeningOccurrenceKeys.remove(occurrenceKey)
        }
        let original = items.first { $0.id == itemID }
        let wasCompleted = original.map { isTimelineCompleted($0, on: referenceDate) }
        let fromOverdue = isOverdueSheetPresented && original.map(isOverdueTimelineItem) == true
        let wasOverdue = original?.isOverdue(on: referenceDate, calendar: calendar) == true
        let feedbackGeneration = updateFeedbackGeneration

        do {
            let saved = try await taskApplicationService.toggleTaskCompletion(
                in: spaceID,
                taskID: itemID,
                actorID: actorID,
                referenceDate: referenceDate
            )
            let didCompleteTimelineItem = isTimelineCompleted(saved, on: referenceDate)
            var inlineRevision: UInt64?
            if wasCompleted == false, didCompleteTimelineItem, saved.id == itemID {
                completionFeedbackRevision &+= 1
                if case .galleryControl = trigger, feedbackGeneration == updateFeedbackGeneration,
                   spaceID == sessionStore.currentSpace?.id {
                    galleryCompletionRevision = completionFeedbackRevision
                }
                if case .inlineControl = trigger, spaceID == sessionStore.currentSpace?.id,
                   let completedAt = saved.completedAt, calendar.isDateInToday(completedAt) {
                    inlineCompletionRevision &+= 1
                    inlineRevision = inlineCompletionRevision
                    finalInlineCompletion = nil
                    if feedbackGeneration == updateFeedbackGeneration, isViewingToday, !wasOverdue,
                       calendar.isDateInToday(referenceDate), let original,
                       !original.isDraft, !original.isArchived, original.archivedAt == nil,
                       saved.spaceID == spaceID, saved.completedByUserID == actorID,
                       !saved.isDraft, !saved.isArchived, saved.archivedAt == nil,
                       calendar.isDateInToday(activeTimelineSectionKey(for: original).dayStart),
                       calendar.isDateInToday(activeTimelineSectionKey(for: saved).dayStart),
                       !hasWorkThroughToday(excluding: itemID) {
                        finalInlineCompletion = (inlineCompletionRevision, completedAt, itemID, spaceID)
                    }
                }
            }
            switch trigger {
            case .inlineControl:
                if didCompleteTimelineItem {
                    animatingCompletionOccurrenceKeys.insert(occurrenceKey)
                    let moveRowAt = ContinuousClock.now + .milliseconds(680)
                    if let inlineRevision {
                        try? await Task.sleep(for: .milliseconds(500))
                        // Only the last stroke in a burst needs to read the new totals.
                        if inlineRevision == inlineCompletionRevision {
                            await refreshCompletionCounts()
                            settledInlineCompletionRevision = inlineRevision
                        }
                    }
                    try? await Task.sleep(until: moveRowAt, clock: .continuous)
                    withAnimation(.smooth(duration: 0.28, extraBounce: 0)) {
                        replaceItemPreservingOrder(saved)
                    }
                    try? await Task.sleep(for: .milliseconds(140))
                } else {
                    animatingReopeningOccurrenceKeys.insert(occurrenceKey)
                    try? await Task.sleep(for: .milliseconds(220))
                    var transaction = Transaction()
                    transaction.animation = nil
                    withTransaction(transaction) {
                        replaceItemPreservingOrder(saved)
                    }
                    try? await Task.sleep(for: .milliseconds(90))
                }
            case .expandedControl, .galleryControl:
                if didCompleteTimelineItem {
                    animatingCompletionOccurrenceKeys.insert(occurrenceKey)
                    try? await Task.sleep(for: .milliseconds(680))
                    withAnimation(.smooth(duration: 0.28, extraBounce: 0)) {
                        replaceItemPreservingOrder(saved)
                    }
                } else {
                    animatingReopeningOccurrenceKeys.insert(occurrenceKey)
                    try? await Task.sleep(for: .milliseconds(580))
                    var transaction = Transaction()
                    transaction.animation = nil
                    withTransaction(transaction) {
                        replaceItemPreservingOrder(saved)
                    }
                }
            case .swipeAction:
                if didCompleteTimelineItem {
                    try? await Task.sleep(for: .milliseconds(220))
                    withAnimation(.smooth(duration: 0.26, extraBounce: 0)) {
                        replaceItemPreservingOrder(saved)
                    }
                } else {
                    try? await Task.sleep(for: .milliseconds(220))
                    withAnimation(.smooth(duration: 0.26, extraBounce: 0)) {
                        replaceItemPreservingOrder(saved)
                    }
                }
            case .taskExpansion:
                var transaction = Transaction()
                transaction.animation = nil
                withTransaction(transaction) {
                    replaceItemPreservingOrder(saved)
                }
            }
            if fromOverdue, wasCompleted == false, didCompleteTimelineItem, saved.id == itemID {
                recordOverdueResolution(generation: feedbackGeneration)
            }
            emitTaskMutation(spaceID: spaceID)
            await reconcileHomeItems(spaceID: spaceID, refreshCounts: inlineRevision == nil)
            return true
        } catch {
            presentOperationError("任务状态更新失败，请重试。")
            return false
        }
    }

    /// Include overdue work. Other successful checks in this burst can still
    /// be visually crossing out their titles when the last save succeeds.
    private func hasWorkThroughToday(excluding savedID: UUID? = nil) -> Bool {
        let today = calendar.startOfDay(for: selectedDate)
        return items.contains { item in
            guard item.id != savedID, !item.isDraft, !item.isArchived, item.archivedAt == nil,
                  shouldDisplayInCurrentTimeline(item), !isCompleted(item, on: selectedDate),
                  !isAnimatingCompletion(for: item.id, on: selectedDate) else { return false }
            return activeTimelineSectionKey(for: item).dayStart <= today
        }
    }

    /// A touch can arrive after the save but before the count lift is emitted.
    /// Discard only the gift candidate, leaving the count and edit feedback intact.
    func discardFinalCheck() {
        finalInlineCompletion = nil
    }

    /// A reload, an empty list or a future-dated check cannot create this event.
    /// Revalidate after the count lift in case another item arrived or reopened.
    func isFinalCheckToday(_ revision: UInt64) -> Bool {
        guard let finalInlineCompletion, finalInlineCompletion.revision == revision,
              revision == inlineCompletionRevision, revision == settledInlineCompletionRevision,
              calendar.isDateInToday(finalInlineCompletion.completedAt), isViewingToday,
              sessionStore.currentSpace?.id == finalInlineCompletion.spaceID,
              let item = item(for: finalInlineCompletion.itemID),
              item.spaceID == finalInlineCompletion.spaceID, !item.isDraft, !item.isArchived, item.archivedAt == nil,
              calendar.isDateInToday(activeTimelineSectionKey(for: item).dayStart),
              isAnimatingCompletion(for: item.id, on: selectedDate)
                || (item.completedAt == finalInlineCompletion.completedAt && item.completedByUserID == sessionStore.currentUser?.id),
              animatingReopeningOccurrenceKeys.isEmpty else { return false }
        return !hasWorkThroughToday()
    }

    func isAnimatingCompletion(for itemID: UUID, on referenceDate: Date) -> Bool {
        animatingCompletionOccurrenceKeys.contains(occurrenceKey(for: itemID, on: referenceDate))
    }

    func isAnimatingReopening(for itemID: UUID, on referenceDate: Date) -> Bool {
        animatingReopeningOccurrenceKeys.contains(occurrenceKey(for: itemID, on: referenceDate))
    }

    func deleteSelectedItem() async {
        guard
            let itemID = selectedItemID,
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id
        else { return }

        do {
            try await taskApplicationService.deleteTask(
                in: spaceID,
                taskID: itemID,
                actorID: actorID
            )
            items.removeAll { $0.id == itemID }
            dismissItemDetail()
            emitTaskMutation(spaceID: spaceID)
        } catch {
            presentOperationError("任务删除失败，请重试。")
            return
        }
    }

    func convertCurrentTaskToPeriodicTask() async {
        guard let draft = detailDraft else { return }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        await deleteSelectedItem()
        onConvertToPeriodicTask?(title)
    }

    func convertItemToPeriodicTask(_ itemID: UUID) async {
        let fallbackTitle = item(for: itemID)?.title.trimmingCharacters(in: .whitespacesAndNewlines)

        if selectedItemID == itemID {
            await saveDetailDraft()
        }

        let draftTitle = selectedItemID == itemID
            ? detailDraft?.title.trimmingCharacters(in: .whitespacesAndNewlines)
            : nil
        let title = [draftTitle, fallbackTitle].compactMap { $0 }.first { $0.isEmpty == false } ?? ""

        await deleteItem(itemID)
        guard title.isEmpty == false else { return }
        onConvertToPeriodicTask?(title)
    }

    func convertCurrentTaskToProject() async {
        guard let draft = detailDraft else { return }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        await deleteSelectedItem()
        onConvertToProject?(title)
    }

    func deleteItem(
        _ itemID: UUID,
        removalAnimation: Animation? = nil
    ) async {
        guard
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id
        else { return }

        do {
            try await taskApplicationService.deleteTask(
                in: spaceID,
                taskID: itemID,
                actorID: actorID
            )
            let removeFromPresentation = {
                self.items.removeAll { $0.id == itemID }
                if self.selectedItemID == itemID {
                    self.dismissItemDetail()
                }
                if self.overdueEntryCount == 0 {
                    self.isOverdueSheetPresented = false
                }
            }
            if let removalAnimation {
                withAnimation(removalAnimation, removeFromPresentation)
            } else {
                removeFromPresentation()
            }
            emitTaskMutation(spaceID: spaceID)
        } catch {
            presentOperationError("任务删除失败，请重试。")
            return
        }
    }

    func restoreCompletedItem(_ item: Item) async throws {
        guard let spaceID = sessionStore.currentSpace?.id, item.spaceID == spaceID,
              let actorID = sessionStore.currentUser?.id else { throw RepositoryError.notFound }
        let restored = try await taskApplicationService.reopenTask(
            in: spaceID, taskID: item.id, actorID: actorID, referenceDate: item.completedAt ?? .now
        )
        guard sessionStore.currentSpace?.id == spaceID else { return }
        replaceItemPreservingOrder(restored)
        emitTaskMutation(spaceID: spaceID)
        await refreshCompletionCounts()
        reloadRevision += 1
    }

    func loadCompletedItems(_ scope: HomeCompletionScope) async throws -> [Item] {
        guard let spaceID = sessionStore.currentSpace?.id else { return [] }
        let bounds = scope.range.bounds(for: .now, calendar: calendar)
        let items = try await itemRepository.fetchCompletedItems(
            spaceID: spaceID,
            searchText: nil,
            completedFrom: bounds.lowerBound,
            completedBefore: bounds.upperBound,
            before: nil,
            limit: .max
        )
        try Task.checkCancellation()
        guard spaceID == sessionStore.currentSpace?.id else { throw CancellationError() }
        completionCounts[scope] = items.count
        return items.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    func refreshCompletionCounts() async {
        guard let spaceID = sessionStore.currentSpace?.id else { return }
        completionCountRevision &+= 1
        let revision = completionCountRevision
        let reference = Date.now
        var counts: [HomeCompletionScope: Int] = [:]
        for scope in HomeCompletionScope.allCases {
            let range = scope.range.bounds(for: reference, calendar: calendar)
            do {
                counts[scope] = try await itemRepository.completedItemCount(
                    spaceID: spaceID, completedFrom: range.lowerBound, completedBefore: range.upperBound
                )
            } catch {
                // Keep count failures independent of the task list. Never present a truncated total.
                counts[scope] = try? await itemRepository.fetchCompletedItems(
                    spaceID: spaceID, searchText: nil, completedFrom: range.lowerBound,
                    completedBefore: range.upperBound, before: nil, limit: .max
                ).count
            }
        }
        guard revision == completionCountRevision, spaceID == sessionStore.currentSpace?.id else { return }
        completionCounts = counts
    }

    func snoozeItem(_ itemID: UUID) async {
        await snoozeItem(itemID, using: primarySnoozeOption)
    }

    func snoozeItemToTomorrow(_ itemID: UUID) async {
        await snoozeItem(itemID, using: .tomorrow)
    }

    func snoozeItemToNextMonday(_ itemID: UUID) async {
        await snoozeItem(itemID, using: .nextMonday)
    }

    var primarySnoozeTitle: String {
        ChineseWorkdayCalendar.quickActionTitle
    }

    var primarySnoozeAccessibilityTitle: String {
        ChineseWorkdayCalendar.quickActionAccessibilityTitle(from: .now, calendar: .current)
    }

    var isFriday: Bool {
        Calendar.current.component(.weekday, from: .now) == 6
    }

    private var primarySnoozeOption: TaskSnoozeOption {
        .nextWorkday
    }

    @discardableResult
    func rescheduleOverdueItemToToday(_ itemID: UUID) async -> Bool {
        guard
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id,
            let item = item(for: itemID)
        else { return false }

        let feedbackGeneration = updateFeedbackGeneration
        do {
            let schedule = returnToTodaySchedule(for: item)
            let saved = try await taskApplicationService.rescheduleTask(
                in: spaceID,
                taskID: itemID,
                actorID: actorID,
                dueAt: schedule.dueAt,
                remindAt: schedule.remindAt
            )
            withAnimation(.smooth(duration: 0.28)) {
                replaceItemPreservingOrder(saved)
            }
            emitTaskMutation(spaceID: spaceID)
            recordUpdateFeedback(before: item, after: saved, generation: feedbackGeneration)
            return true
        } catch {
            presentOperationError("任务时间调整失败，请重试。")
            return false
        }
    }

    func rescheduleAllOverdueItemsToToday(
        onProgress: (_ completedCount: Int, _ totalCount: Int) -> Void = { _, _ in }
    ) async -> HomeOverdueBatchRescheduleResult {
        guard
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id
        else {
            return HomeOverdueBatchRescheduleResult(succeededIDs: [], failedIDs: [])
        }

        let candidates = overdueTimelineItems
        let feedbackGeneration = updateFeedbackGeneration
        let totalCount = candidates.count
        var savedItems: [Item] = []
        var failedIDs: [UUID] = []

        for (index, item) in candidates.enumerated() {
            do {
                let schedule = returnToTodaySchedule(for: item)
                let saved = try await taskApplicationService.rescheduleTask(
                    in: spaceID,
                    taskID: item.id,
                    actorID: actorID,
                    dueAt: schedule.dueAt,
                    remindAt: schedule.remindAt
                )
                savedItems.append(saved)
            } catch {
                failedIDs.append(item.id)
            }
            onProgress(index + 1, totalCount)
        }

        if savedItems.isEmpty == false {
            withAnimation(.smooth(duration: 0.28)) {
                for saved in savedItems {
                    replaceItemPreservingOrder(saved)
                }
            }
            if failedIDs.isEmpty { recordOverdueResolution(generation: feedbackGeneration) }
            emitTaskMutation(spaceID: spaceID)
        }

        return HomeOverdueBatchRescheduleResult(
            succeededIDs: savedItems.map(\.id),
            failedIDs: failedIDs
        )
    }

    func weekdayLabel(for date: Date) -> String {
        switch calendar.component(.weekday, from: date) {
        case 1: return "周日"
        case 2: return "周一"
        case 3: return "周二"
        case 4: return "周三"
        case 5: return "周四"
        case 6: return "周五"
        case 7: return "周六"
        default: return ""
        }
    }

    var completedEntryCount: Int {
        items.count(where: isTimelineCompleted)
    }

    var todayCompletedEntryCount: Int {
        completedEntryCount
    }

    var overdueEntryCount: Int {
        items.count(where: isOverdueTimelineItem)
    }

    var showsOverdueCapsule: Bool {
        isViewingToday && timelineContent.overdueCount > 0
    }

    var overdueCapsuleTitle: String {
        return "有 \(overdueEntryCount) 件任务已逾期"
    }

    var overdueSummaryEntries: [HomeOverdueEntry] {
        guard isViewingToday else { return [] }
        return overdueTimelineItems.map(makeOverdueEntry)
    }

    var hasCompletedEntries: Bool {
        completedEntryCount > 0
    }

    var activeTimelineEntries: [HomeTimelineEntry] {
        primaryIncompleteTimelineItems.map(makeTimelineEntry)
    }

    var activeTimelineSections: [HomeTimelineSection] { timelineContent.sections }

    var timelineContent: HomeTimelineContent {
        // A cache hit must observe the same data sources as a miss, including
        // in-place edits to a held item or the optimistic urgency queue.
        let source = items
        let date = selectedDate
        _ = timelineHolds
        _ = quickQueues
        let preferences = sessionStore.currentUser?.preferences
        let minutes = (preferences?.taskReminderEnabled ?? true) ? (preferences?.taskUrgencyWindowMinutes ?? 30) : nil
        let now = Date.now
        if let cachedTimeline, cachedTimeline.urgencyMinutes == minutes,
           now >= cachedTimeline.builtAt, now < cachedTimeline.expiresAt {
            return cachedTimeline
        }

        let today = calendar.isDate(date, inSameDayAs: now)
        var expiry = calendar.dateInterval(of: .day, for: now)?.end ?? now
        var active: [Item] = []
        var overdue = 0
        for item in source where shouldDisplayInCurrentTimeline(item) {
            if today && isOverdueTimelineItem(item) {
                overdue += 1
                continue
            }
            guard !isCompleted(item, on: date) else { continue }
            active.append(item)
            if today, item.hasExplicitTime,
               let due = item.occurrenceDueDate(on: date, calendar: calendar) ?? item.dueAt, due >= now {
                expiry = min(expiry, due)
                if let minutes {
                    let imminent = due.addingTimeInterval(-Double(minutes) * 60)
                    if imminent > now { expiry = min(expiry, imminent) }
                }
            }
        }
        let result = HomeTimelineContent(
            sections: makeActiveTimelineSections(from: active), overdueCount: overdue,
            builtAt: now, expiresAt: expiry, urgencyMinutes: minutes
        )
        cachedTimeline = result
        return result
    }

    var completedTimelineEntries: [HomeTimelineEntry] {
        return completedTimelineItems.map(makeTimelineEntry)
    }

    var timelineEntries: [HomeTimelineEntry] {
        activeTimelineEntries + completedTimelineEntries
    }

    // A screenshot can open a task that the timeline currently groups into the overdue sheet.
    func detailEntry(for itemID: UUID) -> HomeTimelineEntry? {
        item(for: itemID).map(makeTimelineEntry)
    }

    func timelineEntry(for itemID: UUID) -> HomeTimelineEntry? {
        timelineEntries.first { $0.itemID == itemID }
    }

    var hasAnyTimelineEntriesForSelectedDate: Bool {
        !items.isEmpty
    }

    var timelineEntryIDs: [UUID] {
        timelineEntries.map(\.id)
    }

    func morphPlacement(for itemID: UUID) -> TaskMorphPlacement? {
        for section in activeTimelineSections {
            if let index = section.entries.firstIndex(where: { $0.itemID == itemID }) {
                let entry = section.entries[index]
                let section = TaskMorphSection.todo(
                        dayStart: section.isUnscheduled ? nil : section.dayStart,
                        isUnscheduled: section.isUnscheduled
                    )
                return TaskMorphPlacement(
                    provisionalSection: section,
                    index: index,
                    presentationID: entry.presentationID
                )
            }
        }
        if let index = completedTimelineEntries.firstIndex(where: { $0.itemID == itemID }) {
            let entry = completedTimelineEntries[index]
            let section = TaskMorphSection.todoCompleted(dayStart: calendar.startOfDay(for: selectedDate))
            return TaskMorphPlacement(
                provisionalSection: section,
                index: index,
                presentationID: entry.presentationID
            )
        }
        return nil
    }

    private func selectLandingDate(for item: Item) {
        guard let dueAt = item.dueAt else { return }
        selectedDate = calendar.startOfDay(for: dueAt)
    }

    func relocateMorphItem(_ itemID: UUID) {
        guard let item = item(for: itemID) else { return }
        selectLandingDate(for: item)
    }

    func reorderTimelineEntries(_ entries: [HomeTimelineEntry], fromOffsets: IndexSet, toOffset: Int) async {
        var reorderedIDs = entries.map(\.itemID)
        reorderedIDs.move(fromOffsets: fromOffsets, toOffset: toOffset)

        do {
            let updatedItems = try await itemRepository.reorderItems(itemIDs: reorderedIDs)
            for item in updatedItems {
                replaceItemPreservingOrder(item)
            }
            onTodayDataChanged?()
        } catch {
            presentOperationError("任务排序保存失败，请重试。")
            await reload()
        }
    }

    @discardableResult
    private func persistDetailDraft(allowsUpdateFeedback: Bool = false) async -> Bool {
        guard
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id,
            let selectedItemID,
            let detailDraft
        else { return false }

        let previousItem = item(for: selectedItemID)
        let feedbackGeneration = updateFeedbackGeneration

        do {
            let saved = try await taskApplicationService.updateTask(
                in: spaceID,
                taskID: selectedItemID,
                actorID: actorID,
                draft: detailDraft
            )
            let refreshedDraft = TaskDraft(item: saved)
            self.detailDraft = refreshedDraft
            self.savedDetailDraft = refreshedDraft
            replaceItem(saved)
            emitTaskMutation(spaceID: spaceID)

            if allowsUpdateFeedback, let previousItem {
                recordUpdateFeedback(before: previousItem, after: saved, generation: feedbackGeneration)
            }

            return true
        } catch {
            presentOperationError("任务保存失败，请重试。")
            return false
        }
    }

    private func replaceItem(_ item: Item) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
        } else {
            items.append(item)
        }
    }

    private func replaceItemPreservingOrder(_ item: Item) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
        } else {
            items.append(item)
        }
    }

    // Another task can finish and reload the repository during this row's feedback window.
    // Only defer the visible change for rows still present in the same space.
    private func preservingCompletionFeedback(in fetched: [Item]) -> [Item] {
        guard !animatingCompletionOccurrenceKeys.isEmpty else { return fetched }
        let ids = Set(animatingCompletionOccurrenceKeys.map(\.itemID))
        return fetched.map { updated in
            guard ids.contains(updated.id),
                  let current = items.first(where: { $0.id == updated.id && $0.spaceID == updated.spaceID }),
                  !isTimelineCompleted(current), isTimelineCompleted(updated) else { return updated }
            return current
        }
    }

    private func reconcileHomeItems(spaceID: UUID, refreshCounts: Bool) async {
        let completedRange = CompletedTaskRange.today.bounds(for: .now, calendar: calendar)
        guard let fetchedItems = try? await itemRepository.fetchHomeItems(
            spaceID: spaceID,
            completedFrom: completedRange.lowerBound ?? .distantPast,
            completedBefore: completedRange.upperBound ?? .distantFuture
        ) else { return }

        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) {
            items = preservingCompletionFeedback(in: fetchedItems)
        }
        if refreshCounts { await refreshCompletionCounts() }
        reloadRevision += 1
    }

    private func scope(for date: Date) -> TaskScope {
        .all
    }

    private func defaultDueDate() -> Date {
        calendar.date(bySettingHour: 18, minute: 0, second: 0, of: selectedDate) ?? selectedDate
    }

    private func returnToTodaySchedule(
        for item: Item,
        now: Date = .now
    ) -> (dueAt: Date, remindAt: Date?) {
        let dueAt = returnToTodayDueDate(for: item, now: now)
        guard item.hasExplicitTime,
              let previousDueAt = item.dueAt,
              let previousRemindAt = item.remindAt
        else { return (dueAt, nil) }

        let recalculatedReminder = dueAt.addingTimeInterval(
            previousRemindAt.timeIntervalSince(previousDueAt)
        )
        return (dueAt, recalculatedReminder > now ? recalculatedReminder : nil)
    }

    private func returnToTodayDueDate(for item: Item, now: Date = .now) -> Date {
        guard item.hasExplicitTime, let dueAt = item.dueAt else {
            return dateOnlyDueDate(for: selectedDate)
        }

        let candidate = merge(date: selectedDate, timeSource: dueAt)
        guard candidate <= now else { return candidate }

        let selectedDayStart = calendar.startOfDay(for: selectedDate)
        let nextHour = calendar.dateInterval(of: .hour, for: now)?.end
            ?? now.addingTimeInterval(3_600)
        if calendar.isDate(nextHour, inSameDayAs: selectedDate) {
            return nextHour
        }

        let selectedDayEnd = calendar
            .date(byAdding: .day, value: 1, to: selectedDayStart)
            .flatMap { calendar.date(byAdding: .second, value: -1, to: $0) }
        if let selectedDayEnd, selectedDayEnd > now {
            return selectedDayEnd
        }

        return calendar.date(byAdding: .day, value: 1, to: selectedDayStart) ?? defaultDueDate()
    }

    private func dateOnlyDueDate(for date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    private func applySchedule(
        date: Date,
        time: Date?,
        reminderOffset: TimeInterval?,
        to draft: inout TaskDraft
    ) {
        let updatedDueAt: Date
        if let time {
            updatedDueAt = merge(date: date, timeSource: time)
            draft.hasExplicitTime = true
        } else {
            updatedDueAt = dateOnlyDueDate(for: date)
            draft.hasExplicitTime = false
        }

        draft.dueAt = updatedDueAt
        if time != nil, let reminderOffset {
            draft.remindAt = updatedDueAt.addingTimeInterval(-max(0, reminderOffset))
        } else {
            draft.remindAt = nil
        }
    }

    private func merge(date: Date, timeSource: Date) -> Date {
        let dayComponents = calendar.dateComponents([.year, .month, .day], from: date)
        let timeComponents = calendar.dateComponents([.hour, .minute], from: timeSource)
        return calendar.date(from: DateComponents(
            year: dayComponents.year,
            month: dayComponents.month,
            day: dayComponents.day,
            hour: timeComponents.hour,
            minute: timeComponents.minute
        )) ?? date
    }

    private func timeText(for item: Item) -> String {
        HomeTaskDateLabel.text(for: item, calendar: calendar)
    }

    private func timelineTimeText(for item: Item, isCompleted: Bool) -> String {
        guard isCompleted == false,
              item.hasExplicitTime,
              let dueAt = item.occurrenceDueDate(on: selectedDate, calendar: calendar) ?? item.dueAt
        else { return "" }
        return hourMinuteText(for: dueAt)
    }

    private func timelineReminderText(for item: Item, isCompleted: Bool) -> String {
        guard isCompleted == false,
              let remindAt = item.remindAt
        else { return "" }
        let dueAt = item.occurrenceDueDate(on: selectedDate, calendar: calendar) ?? item.dueAt
        return TaskSharedAttributeText.reminderLead(
            dueAt: dueAt,
            hasExplicitTime: item.hasExplicitTime,
            remindAt: remindAt,
            calendar: calendar
        )
    }

    private func completionTimestamp(for item: Item) -> Date? {
        item.completionDate(on: selectedDate, calendar: calendar) ?? item.completedAt
    }

    private func isOverdueTimelineItem(_ item: Item) -> Bool {
        timelineHolds[item.id] == nil && shouldDisplayInCurrentTimeline(item)
            && item.isOverdue(on: selectedDate, calendar: calendar)
    }

    private func isPrimaryIncomplete(_ item: Item) -> Bool {
        shouldDisplayInCurrentTimeline(item) && !isCompleted(item, on: selectedDate)
            && !(isViewingToday && isOverdueTimelineItem(item))
    }

    private var overdueTimelineItems: [Item] {
        guard isViewingToday else { return [] }
        return sortedItemsForTimeline.filter(isOverdueTimelineItem)
    }

    private var primaryIncompleteTimelineItems: [Item] {
        sortedItemsForTimeline.filter(isPrimaryIncomplete)
    }

    private var completedTimelineItems: [Item] {
        return Array(items
            .filter { shouldDisplayInCurrentTimeline($0) && isTimelineCompleted($0) }
            .sorted { lhs, rhs in
                let lhsCompletedAt = completionTimestamp(for: lhs) ?? .distantPast
                let rhsCompletedAt = completionTimestamp(for: rhs) ?? .distantPast
                if lhsCompletedAt != rhsCompletedAt {
                    return lhsCompletedAt > rhsCompletedAt
                }
                if lhs.updatedAt != rhs.updatedAt {
                    return lhs.updatedAt > rhs.updatedAt
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            .prefix(6))
    }

    private struct ActiveTimelineSectionKey: Hashable {
        let dayStart: Date
        let isUnscheduled: Bool
    }

    private func makeActiveTimelineSections(from items: [Item]) -> [HomeTimelineSection] {
        let holds = timelineHolds
        let grouped = Dictionary(grouping: items) { item in
            activeTimelineSectionKey(for: holds[item.id]?.placement ?? item)
        }

        let keys = grouped.keys.sorted { lhs, rhs in
            if lhs.isUnscheduled != rhs.isUnscheduled {
                return lhs.isUnscheduled == false
            }
            if lhs.dayStart != rhs.dayStart {
                return lhs.dayStart < rhs.dayStart
            }
            return lhs.isUnscheduled.description < rhs.isUnscheduled.description
        }

        return keys.compactMap { key in
            guard let sectionItems = grouped[key], sectionItems.isEmpty == false else { return nil }
            let entries = sectionItems
                .sorted { lhs, rhs in
                    timelineItemSortPrecedes(holds[lhs.id]?.placement ?? lhs, holds[rhs.id]?.placement ?? rhs)
                }
                .map(makeTimelineEntry)

            return HomeTimelineSection(
                id: "\(key.isUnscheduled ? "created" : "scheduled")-\(Int(key.dayStart.timeIntervalSince1970))",
                dayStart: key.dayStart,
                title: timelineSectionTitle(for: key.dayStart),
                context: timelineSectionContext(
                    for: key.dayStart,
                    isUnscheduled: key.isUnscheduled
                ),
                count: entries.count,
                isUnscheduled: key.isUnscheduled,
                entries: entries
            )
        }
    }

    private func activeTimelineSectionKey(for item: Item) -> ActiveTimelineSectionKey {
        if let scheduledDate = item.occurrenceDueDate(on: selectedDate, calendar: calendar) ?? item.dueAt {
            return ActiveTimelineSectionKey(
                dayStart: calendar.startOfDay(for: scheduledDate),
                isUnscheduled: false
            )
        }

        // `dueAt == nil` 仅作为旧数据/同步窗口的防御性兼容；产品语义中
        // 普通任务始终属于今天，不再生成“未排期”分组。
        return ActiveTimelineSectionKey(
            dayStart: calendar.startOfDay(for: selectedDate),
            isUnscheduled: false
        )
    }

    private func timelineSectionTitle(for dayStart: Date) -> String {
        if calendar.isDateInToday(dayStart) {
            return "今天"
        }
        if calendar.isDateInTomorrow(dayStart) {
            return "明天"
        }
        if calendar.isDateInYesterday(dayStart) {
            return "昨天"
        }

        let currentYear = calendar.component(.year, from: .now)
        let sectionYear = calendar.component(.year, from: dayStart)
        if currentYear != sectionYear {
            return dayStart.formatted(.dateTime.locale(Locale(identifier: "zh_CN")).year().month().day())
        }
        return dayStart.formatted(.dateTime.locale(Locale(identifier: "zh_CN")).month().day())
    }

    private func timelineSectionContext(for dayStart: Date, isUnscheduled: Bool) -> String {
        let weekday = weekdayLabel(for: dayStart)
        return isUnscheduled ? "创建·\(weekday)" : weekday
    }

    private func timelineItemSortPrecedes(_ lhs: Item, _ rhs: Item) -> Bool {
        if lhs.isUrgent != rhs.isUrgent {
            return lhs.isUrgent && rhs.isUrgent == false
        }

        if lhs.isUrgent, rhs.isUrgent {
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }

        let lhsDueAt = timelineSortDate(for: lhs)
        let rhsDueAt = timelineSortDate(for: rhs)
        if lhsDueAt != rhsDueAt {
            return lhsDueAt < rhsDueAt
        }

        if lhs.sortOrder != rhs.sortOrder {
            return lhs.sortOrder < rhs.sortOrder
        }

        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }

        return lhs.id.uuidString < rhs.id.uuidString
    }

    private var sortedItemsForTimeline: [Item] {
        items.sorted { lhs, rhs in
            let lhsCompleted = isCompleted(lhs, on: selectedDate)
            let rhsCompleted = isCompleted(rhs, on: selectedDate)

            if lhsCompleted != rhsCompleted {
                return lhsCompleted == false
            }

            if lhsCompleted {
                let lhsCompletedAt = lhs.completionDate(on: selectedDate, calendar: calendar) ?? .distantPast
                let rhsCompletedAt = rhs.completionDate(on: selectedDate, calendar: calendar) ?? .distantPast
                if lhsCompletedAt != rhsCompletedAt {
                    return lhsCompletedAt < rhsCompletedAt
                }
            } else {
                let lhsDueAt = timelineSortDate(for: lhs)
                let rhsDueAt = timelineSortDate(for: rhs)
                if lhsDueAt != rhsDueAt {
                    return lhsDueAt < rhsDueAt
                }
            }

            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }

            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }

            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private func shouldDisplayInCurrentTimeline(_ item: Item) -> Bool {
        return true
    }

    private func timingUrgency(for item: Item, isCompleted: Bool) -> HomeTimelineTimingUrgency {
        guard isCompleted == false else { return .normal }
        guard sessionStore.currentUser?.preferences.taskReminderEnabled ?? true else {
            return .normal
        }
        let dueAt = item.occurrenceDueDate(on: selectedDate, calendar: calendar) ?? item.dueAt
        guard let dueAt else { return .normal }
        guard item.hasExplicitTime else { return .normal }
        let selectedDayStart = calendar.startOfDay(for: selectedDate)
        let todayStart = calendar.startOfDay(for: .now)
        let referenceMoment: Date
        if selectedDayStart < todayStart {
            referenceMoment = calendar.date(byAdding: .day, value: 1, to: selectedDayStart) ?? selectedDate
        } else if calendar.isDate(selectedDate, inSameDayAs: .now) {
            referenceMoment = Date.now
        } else {
            referenceMoment = selectedDayStart
        }
        if dueAt <= referenceMoment {
            return .overdue
        }

        let imminentThreshold = TimeInterval(
            (sessionStore.currentUser?.preferences.taskUrgencyWindowMinutes ?? 30) * 60
        )
        if dueAt.timeIntervalSince(referenceMoment) <= imminentThreshold {
            return .imminent
        }

        return .normal
    }

    private func statusText(for item: Item, isCompleted: Bool) -> String {
        guard isCompleted == false else { return ItemStatus.completed.title }
        guard item.repeatRule != nil else {
            guard item.isOverdue(on: selectedDate, calendar: calendar) else {
                return ItemStatus.inProgress.title
            }

            if calendar.isDate(selectedDate, inSameDayAs: .now) {
                return item.hasExplicitTime ? "已超时" : "已逾期"
            }

            return "已逾期"
        }

        if item.isOverdue(on: selectedDate, calendar: calendar) {
            if calendar.isDate(selectedDate, inSameDayAs: .now) {
                return item.hasExplicitTime ? "已超时" : "已逾期"
            }
            return "已逾期"
        }

        return "待完成"
    }

    private func makeTimelineEntry(for item: Item) -> HomeTimelineEntry {
        let isCompleted = isTimelineCompleted(item)
        let sortedSubtasks = item.subtasks.sorted { $0.sortOrder < $1.sortOrder }
        return HomeTimelineEntry(
            id: item.id,
            presentationID: timelinePresentationID(for: item, isCompleted: isCompleted),
            title: item.title,
            notes: item.notes,
            timeText: timelineTimeText(for: item, isCompleted: isCompleted),
            reminderText: timelineReminderText(for: item, isCompleted: isCompleted),
            statusText: statusText(for: item, isCompleted: isCompleted),
            isUrgent: quickQueues[item.id]?.pendingUrgency ?? item.isUrgent,
            isMuted: isCompleted,
            isCompleted: isCompleted,
            timingUrgency: timingUrgency(for: item, isCompleted: isCompleted),
            relationText: nil,
            primaryAvatar: nil,
            secondaryAvatar: nil,
            lastActionAt: item.lastActionAt,
            createdAt: item.createdAt,
            subtasks: sortedSubtasks,
            subtaskCompletedCount: sortedSubtasks.filter(\.isCompleted).count
        )
    }

    private func timelinePresentationID(for item: Item, isCompleted: Bool) -> String {
        let state = isCompleted ? "completed" : "active"
        let sectionKey = activeTimelineSectionKey(for: timelineHolds[item.id]?.placement ?? item)
        let sectionKind = sectionKey.isUnscheduled ? "created" : "scheduled"
        let sectionTimestamp = Int(sectionKey.dayStart.timeIntervalSince1970)
        return "\(state)-\(sectionKind)-\(sectionTimestamp)-\(item.id.uuidString)"
    }

    private func makeOverdueEntry(for item: Item) -> HomeOverdueEntry {
        HomeOverdueEntry(
            id: item.id,
            title: item.title,
            detailText: overdueDetailText(for: item),
            timeText: timeText(for: item),
            createdAt: item.createdAt
        )
    }

    private func timelineSortDate(for item: Item) -> Date {
        item.occurrenceDueDate(on: selectedDate, calendar: calendar) ?? item.dueAt ?? .distantFuture
    }

    private func hourMinuteText(for date: Date) -> String {
        date.formatted(
            .dateTime
                .locale(Locale(identifier: "zh_CN"))
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
        )
    }

    private func overdueDetailText(for item: Item) -> String {
        guard let dueAt = item.dueAt else {
            return item.hasExplicitTime ? "已超时" : "已逾期"
        }

        let dueDay = calendar.startOfDay(for: dueAt)
        let todayStart = calendar.startOfDay(for: selectedDate)
        let overdueText = item.hasExplicitTime ? "已超时" : "已逾期"
        let dayOffset = calendar.dateComponents([.day], from: dueDay, to: todayStart).day ?? 0

        let dayText: String
        switch dayOffset {
        case 1:
            dayText = "昨天"
        case 2:
            dayText = "前天"
        default:
            dayText = dueAt.formatted(
                .dateTime
                    .locale(Locale(identifier: "zh_CN"))
                    .month(.defaultDigits)
                    .day()
            )
        }

        return "\(dayText) · \(overdueText)"
    }

    private func avatarMetadata(id: UUID, displayName: String, user: User?) -> HomeAvatar {
        HomeAvatar(
            id: id,
            displayName: displayName,
            avatarAsset: user?.avatarAsset ?? .system("person.crop.circle.fill"),
            overrideImage: nil
        )
    }

    private func removeItem(withID itemID: UUID) {
        items.removeAll { $0.id == itemID }
    }

    private func occurrenceKey(for itemID: UUID, on referenceDate: Date) -> HomeItemOccurrenceKey {
        HomeItemOccurrenceKey(
            itemID: itemID,
            dayStart: calendar.startOfDay(for: referenceDate)
        )
    }

    private func isCompleted(_ item: Item, on referenceDate: Date) -> Bool {
        item.isCompleted(on: referenceDate, calendar: calendar) || item.status == .completed
    }

    private func isTimelineCompleted(_ item: Item, on referenceDate: Date) -> Bool {
        isCompleted(item, on: referenceDate) || item.completedAt != nil
    }

    private func isTimelineCompleted(_ item: Item) -> Bool {
        isTimelineCompleted(item, on: selectedDate)
    }

    private func archiveCompletedItemsIfNeeded(in spaceID: UUID) async throws -> Bool {
        guard sessionStore.currentUser?.preferences.completedTaskAutoArchiveEnabled ?? true else {
            return false
        }

        let days = NotificationSettings.normalizedCompletedTaskAutoArchiveDays(
            sessionStore.currentUser?.preferences.completedTaskAutoArchiveDays
            ?? NotificationSettings.defaultCompletedTaskAutoArchiveDays
        )
        return try await itemRepository.archiveCompletedItemsIfNeeded(
            spaceID: spaceID,
            referenceDate: .now,
            autoArchiveDays: days
        )
    }

    private func snoozeItem(_ itemID: UUID, using option: TaskSnoozeOption) async {
        guard
            let spaceID = sessionStore.currentSpace?.id,
            let actorID = sessionStore.currentUser?.id
        else { return }
        guard isPerformingSnooze == false, isBatchSelecting == false else { return }

        guard let original = item(for: itemID) else { return }
        isPerformingSnooze = true
        defer { isPerformingSnooze = false }

        let feedbackGeneration = updateFeedbackGeneration
        do {
            let saved = try await taskApplicationService.snoozeTask(
                in: spaceID,
                taskID: itemID,
                actorID: actorID,
                option: option
            )
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                let shouldRemainVisible = shouldDisplayInCurrentTimeline(saved)
                if shouldRemainVisible {
                    replaceItemPreservingOrder(saved)
                } else {
                    removeItem(withID: saved.id)
                }
            }
            emitTaskMutation(spaceID: spaceID)
            recordUpdateFeedback(before: original, after: saved, generation: feedbackGeneration, isSnooze: true)
        } catch {
            presentOperationError("任务推迟失败，请重试。")
        }
    }

    private func emitTaskMutation(spaceID: UUID) {
        onTaskMutated?(spaceID)
        onTodayDataChanged?()
    }
}

extension HomeViewModel {
    enum CompletionTrigger {
        case inlineControl
        case expandedControl
        case galleryControl
        case swipeAction
        case taskExpansion
    }
}
