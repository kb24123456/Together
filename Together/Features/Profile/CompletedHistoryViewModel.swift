import Foundation
import Observation

struct CompletedHistorySection: Identifiable, Hashable {
    let id: String
    let title: String
    let items: [Item]
}

enum CompletedHistoryFilter: Identifiable, Hashable {
    case week
    case month
    case all
    case specificMonth(Date)
    case specificDay(Date)

    var id: String {
        switch self {
        case .week: return "week"
        case .month: return "month"
        case .all: return "all"
        case .specificMonth(let date): return "specificMonth:\(Self.dateKey(for: date, components: [.year, .month]))"
        case .specificDay(let date): return "specificDay:\(Self.dateKey(for: date, components: [.year, .month, .day]))"
        }
    }

    var title: String {
        switch self {
        case .week: return "本周"
        case .month: return "本月"
        case .all: return "全部"
        case .specificMonth(let date):
            let components = Calendar.current.dateComponents([.year, .month], from: date)
            return "\(components.year ?? 0)年\(components.month ?? 1)月"
        case .specificDay(let date):
            let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
            return "\(components.year ?? 0)年\(components.month ?? 1)月\(components.day ?? 1)日"
        }
    }

    var navigationSubtitle: String { title }

    var shortTitle: String {
        switch self {
        case .week, .month, .all:
            return title
        case .specificMonth(let date):
            let components = Calendar.current.dateComponents([.year, .month], from: date)
            return "\(components.year ?? 0).\(components.month ?? 1)"
        case .specificDay(let date):
            let components = Calendar.current.dateComponents([.month, .day], from: date)
            return "\(components.month ?? 1).\(components.day ?? 1)"
        }
    }

    func bounds(for referenceDate: Date, calendar: Calendar) -> CompletedTaskRangeBounds {
        switch self {
        case .week:
            return CompletedTaskRange.week.bounds(for: referenceDate, calendar: calendar)
        case .month:
            return CompletedTaskRange.month.bounds(for: referenceDate, calendar: calendar)
        case .all:
            return CompletedTaskRange.all.bounds(for: referenceDate, calendar: calendar)
        case .specificMonth(let date):
            return CompletedTaskRange.month.bounds(for: date, calendar: calendar)
        case .specificDay(let date):
            let start = calendar.startOfDay(for: date)
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            return CompletedTaskRangeBounds(lowerBound: start, upperBound: end)
        }
    }

    func normalized(calendar: Calendar) -> CompletedHistoryFilter {
        switch self {
        case .specificMonth(let date):
            let components = calendar.dateComponents([.year, .month], from: date)
            let normalized = calendar.date(from: DateComponents(
                year: components.year,
                month: components.month,
                day: 1
            )) ?? calendar.startOfDay(for: date)
            return .specificMonth(normalized)
        case .specificDay(let date):
            return .specificDay(calendar.startOfDay(for: date))
        case .week, .month, .all:
            return self
        }
    }

    var monthSelectionDate: Date? {
        if case .specificMonth(let date) = self {
            return date
        }
        return nil
    }

    var isPrecise: Bool {
        switch self {
        case .specificMonth, .specificDay:
            return true
        case .week, .month, .all:
            return false
        }
    }

    var daySelectionDate: Date? {
        if case .specificDay(let date) = self {
            return date
        }
        return nil
    }

    private static func dateKey(for date: Date, components: Set<Calendar.Component>) -> String {
        let values = Calendar.current.dateComponents(components, from: date)
        let year = values.year ?? 0
        let month = (values.month ?? 1).formatted(.number.precision(.integerLength(2)))
        if components.contains(.day) {
            let day = (values.day ?? 1).formatted(.number.precision(.integerLength(2)))
            return "\(year)-\(month)-\(day)"
        }
        return "\(year)-\(month)"
    }
}
@MainActor
@Observable
final class CompletedHistoryViewModel {
    private let calendar = Calendar.current
    private let sessionStore: SessionStore
    private let itemRepository: ItemRepositoryProtocol
    private let taskApplicationService: TaskApplicationServiceProtocol
    private let taskListRepository: TaskListRepositoryProtocol
    private let projectRepository: ProjectRepositoryProtocol
    private let pageSize = 30

    var onTaskMutated: ((UUID) -> Void)?
    var items: [Item] = []
    var searchText = ""
    var selectedFilter: CompletedHistoryFilter
    var completedStats = CompletedItemStats.empty
    var isLoading = false
    var hasLoaded = false
    var didFailLoading = false
    var canLoadMore = true

    private var projectNames: [UUID: String] = [:]
    private var taskListNames: [UUID: String] = [:]
    private var reloadGeneration = 0

    init(
        sessionStore: SessionStore,
        itemRepository: ItemRepositoryProtocol,
        taskApplicationService: TaskApplicationServiceProtocol,
        taskListRepository: TaskListRepositoryProtocol,
        projectRepository: ProjectRepositoryProtocol,
        initialFilter: CompletedHistoryFilter = .week
    ) {
        self.sessionStore = sessionStore
        self.itemRepository = itemRepository
        self.taskApplicationService = taskApplicationService
        self.taskListRepository = taskListRepository
        self.projectRepository = projectRepository
        self.selectedFilter = initialFilter.normalized(calendar: calendar)
    }

    var sections: [CompletedHistorySection] {
        let grouped = Dictionary(grouping: items) { item in
            sectionKey(for: sectionDate(for: item))
        }

        return grouped.keys.sorted(by: >).compactMap { key in
            guard let sectionItems = grouped[key] else { return nil }
            let sortedItems = sectionItems.sorted {
                sectionDate(for: $0) > sectionDate(for: $1)
            }

            return CompletedHistorySection(
                id: key,
                title: sectionTitle(for: key),
                items: sortedItems
            )
        }
    }

    var isEmpty: Bool {
        hasLoaded && items.isEmpty
    }

    var isInitialLoading: Bool {
        didFailLoading == false && (hasLoaded == false || (isLoading && items.isEmpty))
    }

    func lifecycleReview(itemID: UUID) async throws -> TaskLifecycleReview {
        try await itemRepository.fetchTaskLifecycleReview(itemID: itemID)
    }

    func loadIfNeeded() async {
        guard hasLoaded == false else { return }
        await reload()
    }

    func reload() async {
        reloadGeneration += 1
        let generation = reloadGeneration

        guard let spaceID = sessionStore.currentSpace?.id else {
            items = []
            canLoadMore = false
            hasLoaded = true
            didFailLoading = false
            return
        }

        isLoading = true
        didFailLoading = false
        defer {
            if generation == reloadGeneration {
                isLoading = false
            }
        }

        await refreshReferenceNames(spaceID: spaceID)
        await runAutoArchiveIfNeeded(spaceID: spaceID)

        do {
            let bounds = selectedFilter.bounds(for: .now, calendar: calendar)
            let fetched = try await itemRepository.fetchCompletedItems(
                spaceID: spaceID,
                searchText: normalizedSearchText,
                completedFrom: bounds.lowerBound,
                completedBefore: bounds.upperBound,
                before: nil,
                limit: pageSize
            )
            guard generation == reloadGeneration else { return }
            items = fetched
            canLoadMore = fetched.count == pageSize
            hasLoaded = true
            didFailLoading = false
        } catch {
            guard generation == reloadGeneration else { return }
            items = []
            canLoadMore = false
            hasLoaded = true
            didFailLoading = true
        }

    }

    func loadMoreIfNeeded(currentItem item: Item) async {
        guard canLoadMore, isLoading == false else { return }
        guard item.id == items.last?.id else { return }
        await loadMore()
    }

    func applyFilter(_ filter: CompletedHistoryFilter) {
        let normalized = filter.normalized(calendar: calendar)
        guard selectedFilter != normalized else { return }
        reloadGeneration += 1
        selectedFilter = normalized
        items = []
        canLoadMore = true
        hasLoaded = false
        didFailLoading = false
    }

    func refreshCompletedStats() async {
        guard let spaceID = sessionStore.currentSpace?.id else {
            completedStats = .empty
            return
        }

        if let stats = try? await itemRepository.completedItemStats(
            spaceID: spaceID,
            referenceDate: .now
        ) {
            completedStats = stats
        }
    }

    func restore(_ item: Item) async {
        guard let actorID = sessionStore.currentUser?.id else { return }

        do {
            let restored = try await itemRepository.markIncomplete(
                itemID: item.id,
                actorID: actorID,
                referenceDate: item.completedAt ?? .now
            )
            items.removeAll { $0.id == restored.id }
            canLoadMore = true
            if let spaceID = restored.spaceID ?? sessionStore.currentSpace?.id {
                onTaskMutated?(spaceID)
            }
        } catch {
            return
        }
    }

    func delete(_ item: Item) async {
        guard let actorID = sessionStore.currentUser?.id else {
            return
        }
        guard let spaceID = item.spaceID ?? sessionStore.currentSpace?.id else { return }

        do {
            try await taskApplicationService.deleteTask(
                in: spaceID,
                taskID: item.id,
                actorID: actorID
            )
        } catch {
            do {
                // Historical rows can outlive profile repair. Tombstone the
                // current history row directly so users can clean stale entries.
                try await itemRepository.deleteItem(itemID: item.id)
            } catch {
                return
            }
        }

        items.removeAll { $0.id == item.id }
        canLoadMore = true
        onTaskMutated?(spaceID)
    }

    func subtitle(for item: Item) -> String {
        if item.subtasks.isEmpty == false {
            return "\(item.subtasks.filter(\.isCompleted).count)/\(item.subtasks.count) 子任务"
        }
        if let notes = item.notes, notes.isEmpty == false {
            return notes
        }
        guard let completedAt = item.completedAt else { return "完成时间未知" }
        return "完成于 \(completedAt.formatted(.dateTime.year().month().day()))"
    }

    func completedDateText(for item: Item) -> String {
        guard let completedAt = item.completedAt else { return "完成时间未知" }
        return completedAt.formatted(date: .abbreviated, time: .shortened)
    }

    func archivedDateText(for item: Item) -> String {
        guard let archivedAt = item.archivedAt else { return "尚未归档" }
        return archivedAt.formatted(date: .abbreviated, time: .omitted)
    }

    func isArchived(_ item: Item) -> Bool {
        item.isArchived && item.archivedAt != nil
    }

    func avatarAsset(forUserID userID: UUID?) -> UserAvatarAsset {
        guard let userID else { return .system("person.fill") }
        if userID == sessionStore.currentUser?.id {
            return sessionStore.currentUser?.avatarAsset ?? .system("person.crop.circle.fill")
        }
        return .system("person.fill")
    }

    func displayName(forUserID userID: UUID?) -> String {
        guard let userID else { return "未知完成者" }
        if userID == sessionStore.currentUser?.id {
            return sessionStore.currentUser?.displayName ?? "我"
        }
        return "未知完成者"
    }

    private var normalizedSearchText: String? {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func loadMore() async {
        guard let spaceID = sessionStore.currentSpace?.id else { return }
        let cursor = items.last?.historySortDate

        isLoading = true
        defer { isLoading = false }

        do {
            let bounds = selectedFilter.bounds(for: .now, calendar: calendar)
            let fetched = try await itemRepository.fetchCompletedItems(
                spaceID: spaceID,
                searchText: normalizedSearchText,
                completedFrom: bounds.lowerBound,
                completedBefore: bounds.upperBound,
                before: cursor,
                limit: pageSize
            )
            items.append(contentsOf: fetched)
            canLoadMore = fetched.count == pageSize
        } catch {
            canLoadMore = false
        }
    }

    private func refreshReferenceNames(spaceID: UUID) async {
        async let taskLists = taskListRepository.fetchTaskLists(spaceID: spaceID)
        async let projects = projectRepository.fetchProjects(spaceID: spaceID)

        if let lists = try? await taskLists {
            taskListNames = Dictionary(uniqueKeysWithValues: lists.map { ($0.id, $0.name) })
        }
        if let projects = try? await projects {
            projectNames = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.name) })
        }
    }

    private func runAutoArchiveIfNeeded(spaceID: UUID) async {
        guard sessionStore.currentUser?.preferences.completedTaskAutoArchiveEnabled ?? true else {
            return
        }

        let days = NotificationSettings.normalizedCompletedTaskAutoArchiveDays(
            sessionStore.currentUser?.preferences.completedTaskAutoArchiveDays
            ?? NotificationSettings.defaultCompletedTaskAutoArchiveDays
        )
        _ = try? await itemRepository.archiveCompletedItemsIfNeeded(
            spaceID: spaceID,
            referenceDate: .now,
            autoArchiveDays: days
        )
    }

    private func monthKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        let year = components.year ?? 0
        let month = components.month ?? 1
        let monthText = month.formatted(.number.precision(.integerLength(2)))
        return "\(year)-\(monthText)"
    }

    private func monthTitle(for key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2 else { return key }
        return "\(parts[0])年\(parts[1])月"
    }

    private func dayKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 0
        let month = (components.month ?? 1).formatted(.number.precision(.integerLength(2)))
        let day = (components.day ?? 1).formatted(.number.precision(.integerLength(2)))
        return "\(year)-\(month)-\(day)"
    }

    private func sectionDate(for item: Item) -> Date {
        switch selectedFilter {
        case .week, .specificDay:
            return item.completedAt ?? item.historySortDate
        default:
            return item.historySortDate
        }
    }

    private func sectionKey(for date: Date) -> String {
        switch selectedFilter {
        case .week:
            return weekdaySortKey(for: date)
        case .month, .specificMonth(_), .specificDay(_):
            return dayKey(for: date)
        case .all:
            return monthKey(for: date)
        }
    }

    private func sectionTitle(for key: String) -> String {
        switch selectedFilter {
        case .week:
            return weekdayTitle(forSortKey: key)
        case .month, .specificMonth(_), .specificDay(_):
            return dayTitle(for: key)
        case .all:
            return monthTitle(for: key)
        }
    }

    private func weekdaySortKey(for date: Date) -> String {
        let weekday = calendar.component(.weekday, from: date)
        return String((weekday - calendar.firstWeekday + 7) % 7)
    }

    private func weekdayTitle(forSortKey key: String) -> String {
        guard let offset = Int(key) else { return "" }
        let titles = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return titles[(calendar.firstWeekday - 1 + offset) % 7]
    }

    private func dayTitle(for key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return key
        }
        return "\(month)月\(day)日"
    }
}

private extension Item {
    var historySortDate: Date {
        archivedAt ?? completedAt ?? updatedAt
    }
}
