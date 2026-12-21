import SwiftData
import SwiftUI
import TogetherCore

struct GalleryTask: Identifiable, Equatable {
    let task: Item
    var id: UUID { task.id }
    var completed: Bool { task.completedAt != nil || task.status == .completed }
}

struct GalleryDay: Identifiable {
    let id: Date
    var tasks: [GalleryTask]
}

struct GalleryContent {
    nonisolated enum Scope: Hashable { case pending, completed }

    let scope: Scope
    let tasks: [GalleryTask]
    let pendingCount: Int
    let completedCount: Int
    private(set) var days: [GalleryDay] = []

    // Filter once. Both counts refer to the same query; only the selected scope needs day groups.
    init(tasks: [GalleryTask], calendar: Calendar, scope: Scope) {
        self.scope = scope
        self.tasks = tasks.filter { $0.completed == (scope == .completed) }
        pendingCount = scope == .pending ? self.tasks.count : tasks.count - self.tasks.count
        completedCount = tasks.count - pendingCount
        for entry in self.tasks {
            let date = calendar.startOfDay(for: entry.task.createdAt)
            if days.last?.id != date { days.append(GalleryDay(id: date, tasks: [])) }
            days[days.count - 1].tasks.append(entry)
        }
    }

    // The SwiftData query can publish before the completion feedback has finished.
    // Keep only tapped cards in place. Removals and unrelated updates still follow the query.
    static func displaying(_ tasks: [GalleryTask], holding originals: [UUID: GalleryTask]) -> [GalleryTask] {
        guard !originals.isEmpty else { return tasks }
        return tasks.map { originals[$0.id] ?? $0 }
    }

    var pageIDs: [UUID] { tasks.map(\.id) }
}

private enum GalleryScrollTarget: Hashable {
    case scopes
    case row(UUID)
}

struct ScreenshotGallery: View {
    let viewModel: HomeViewModel
    let detailTransition: Namespace.ID?
    let onOpen: (TaskDetailRoute) -> Void
    @Environment(AppContext.self) private var appContext
    @Environment(\.taskScreenshots) private var attachments
    @Environment(\.calendar) private var calendar
    @State private var registry = ScreenshotTileRegistry()
    @State private var scope: GalleryContent.Scope = .pending
    @State private var completing: [UUID: GalleryTask] = [:]
    @State private var pendingScroll: GalleryScrollTarget? = .scopes
    @State private var completedScroll: GalleryScrollTarget? = .scopes

    var body: some View {
        if let space = appContext.sessionStore.currentSpace?.id, !attachments.isEmpty {
            GalleryQuery(space: space, ids: Array(attachments.keys)) { tasks in
                gallery(tasks)
            }
        } else {
            gallery([])
        }
    }

    private func gallery(_ tasks: [GalleryTask]) -> some View {
        let displayed = GalleryContent.displaying(tasks, holding: completing)
        let content = GalleryContent(tasks: displayed, calendar: calendar, scope: scope)
        return ScreenshotGalleryCanvas(
            content: content, registry: registry, viewModel: viewModel, completing: $completing, selection: $scope,
            scroll: scope == .pending ? $pendingScroll : $completedScroll,
            detailTransition: detailTransition, onOpen: onOpen
        )
        .onChange(of: scope) { _, _ in registry.visibleTiles.removeAll() }
        .onChange(of: displayed, initial: true) { _, tasks in registry.update(tasks) }
    }
}

// Keep the same shape alive when switching, including a reversal mid-animation.
nonisolated struct ScreenshotScopeIndicator: Shape {
    let pending: CGRect
    let completed: CGRect
    var animatableData: CGFloat

    func path(in rect: CGRect) -> Path {
        let t = min(1, max(0, animatableData))
        let frame = CGRect(
            x: pending.minX + (completed.minX - pending.minX) * t,
            y: pending.minY + (completed.minY - pending.minY) * t,
            width: pending.width + (completed.width - pending.width) * t,
            height: pending.height + (completed.height - pending.height) * t
        )
        return Capsule().path(in: frame)
    }
}

private struct ScreenshotScopeAnchors: PreferenceKey {
    typealias Value = [GalleryContent.Scope: Anchor<CGRect>]
    static var defaultValue: Value { [:] }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct ScreenshotScopeBar: View {
    @Binding var selection: GalleryContent.Scope
    let pending: Int
    let completed: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activation = 0

    var body: some View {
        HStack(spacing: 4) {
            button(.pending, title: "待处理", count: pending)
            button(.completed, title: "已完成", count: completed)
        }
        .backgroundPreferenceValue(ScreenshotScopeAnchors.self) { anchors in
            if !reduceMotion, let start = anchors[.pending], let end = anchors[.completed] {
                GeometryReader { proxy in
                    ScreenshotScopeIndicator(pending: proxy[start], completed: proxy[end],
                                             animatableData: selection == .pending ? 0 : 1)
                        .fill(Color(.secondarySystemFill))
                        .allowsHitTesting(false)
                }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.24), value: selection)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.9), trigger: activation)
        .accessibilityElement(children: .contain)
    }

    private func button(_ scope: GalleryContent.Scope, title: String, count: Int) -> some View {
        let selected = selection == scope
        return Button {
            activation &+= 1
            if selection != scope { selection = scope }
        } label: {
            ViewThatFits(in: .horizontal) {
                Text("\(title) \(count)")
                VStack(spacing: 0) {
                    Text(title)
                    Text(count, format: .number)
                }
            }
            .font(.body.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(selected ? Color.primary : Color.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background {
                if reduceMotion {
                    Capsule().fill(Color(.secondarySystemFill)).opacity(selected ? 1 : 0)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .anchorPreference(key: ScreenshotScopeAnchors.self, value: .bounds) { [scope: $0] }
        .accessibilityLabel(title)
        .accessibilityValue("\(count) 张")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(scope == .pending ? "together.screenshots.pending" : "together.screenshots.completed")
    }
}

private struct ScreenshotGalleryCanvas: View {
    let content: GalleryContent
    let registry: ScreenshotTileRegistry
    let viewModel: HomeViewModel
    @Binding var completing: [UUID: GalleryTask]
    @Binding var selection: GalleryContent.Scope
    @Binding var scroll: GalleryScrollTarget?
    @Environment(\.screenshotPeek) private var peek
    let detailTransition: Namespace.ID?
    let onOpen: (TaskDetailRoute) -> Void
    @Environment(AppContext.self) private var appContext
    @Environment(\.taskScreenshots) private var attachments
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.calendar) private var calendar
    @State private var deleting: GalleryTask?
    @State private var reviewing: GalleryTask?

    var body: some View {
        // Keep the row layout stable while the current query tracks removals.
        let canvas = peek.wrappedValue?.gallery?.content ?? content
        return GeometryReader { proxy in
            let inset = AppTheme.spacing.xl
            let width = max(1, proxy.size.width - 2 * inset)
            let rows = layout(canvas, width: width)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ScreenshotScopeBar(selection: $selection, pending: canvas.pendingCount,
                                           completed: canvas.completedCount)
                            .padding(.top, 6)
                            .id(GalleryScrollTarget.scopes)

                        if let error = viewModel.operationErrorMessage {
                            Button { viewModel.dismissOperationError() } label: {
                                Label(error, systemImage: "xmark.circle")
                            }
                            .padding(.top, 24)
                        }
                        if canvas.scope == .completed && canvas.tasks.isEmpty {
                            ContentUnavailableView("暂无已完成截图", systemImage: "checkmark.circle")
                                .padding(.top, 72)
                        } else if canvas.tasks.isEmpty && canvas.completedCount == 0 {
                            ContentUnavailableView(
                                "还没有截图",
                                systemImage: "photo.on.rectangle",
                                description: Text("截屏后分享给「一二」，或使用「截屏记待办」快捷指令。")
                            )
                            .padding(.top, 72)
                        } else if canvas.tasks.isEmpty {
                            Text("截图待办已全部完成")
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 36)
                        }
                        ForEach(rows) { row in
                            galleryRow(row, in: canvas)
                                .id(GalleryScrollTarget.row(row.id))
                        }
                    }
                    .id("gallery-top")
                    .scrollTargetLayout()
                    .padding(.horizontal, inset)
                    .padding(.bottom, 36)
                }
                .environment(\.screenshotGalleryPages, ScreenshotGalleryPages(
                    content: canvas, registry: registry, calendar: calendar
                ) { id in
                    if let rowID = registry.rowID(containing: id) {
                        scroll = .row(rowID)
                    }
                })
                .scrollPosition(id: $scroll, anchor: .top)
                .onChange(of: rows, initial: true) { previous, current in
                    registry.rows = current
                    if let page = peek.wrappedValue, let gallery = page.gallery, gallery.registry === registry {
                        gallery.reveal(page.currentID)
                        return
                    }
                    guard case let .row(id) = scroll, !current.contains(where: { $0.id == id }) else { return }
                    if let anchor = ScreenshotCanvas.anchor(for: id, from: previous, in: current) {
                        scroll = .row(anchor)
                    } else {
                        scroll = .scopes
                    }
                }
                .scrollBounceBehavior(.always, axes: .vertical)
                .applySoftScrollEdgeTransition()
                .onChange(of: appContext.router.scrollToTopRevision) { _, _ in
                    guard appContext.router.currentSurface == .screenshots else { return }
                    withAnimation(reduceMotion ? nil : .smooth) { reader.scrollTo("gallery-top", anchor: .top) }
                }
            }
        }
        .alert("删除待办和截图？", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { entry in
            Button("删除", role: .destructive) { Task { await viewModel.deleteItem(entry.id) } }
            Button("取消", role: .cancel) {}
        } message: { entry in
            Text("「\(entry.task.title)」及关联截图将一起删除，无法撤销。")
        }
        .alert(reviewing?.task.title ?? "已完成", isPresented: Binding(
            get: { reviewing != nil }, set: { if !$0 { reviewing = nil } }
        ), presenting: reviewing) { entry in
            Button("恢复为未完成") { toggle(entry) }
            Button("关闭", role: .cancel) {}
        } message: { entry in
            Text([schedule(entry.task), entry.task.notes].compactMap { $0 }.joined(separator: "\n"))
        }
    }

    @ScaledMetric(relativeTo: .footnote) private var minimum: CGFloat = 140
    @Environment(\.dynamicTypeSize) private var typeSize

    private func layout(_ content: GalleryContent, width: CGFloat) -> [ScreenshotCanvas.Row] {
        let year = calendar.dateInterval(of: .year, for: .now).map { $0.start..<$0.end }
        let days = content.days.map { day in
            let items = day.tasks.map { entry in
                let aspect = registry.aspect(for: entry.id, thumbnail: attachments[entry.id]?.thumbnail)
                return (id: entry.id, aspect: aspect)
            }
            return ScreenshotCanvas.Day(items: items, headerFits: year?.contains(day.id) == true)
        }
        return ScreenshotCanvas.rows(days: days, width: width, minimum: typeSize.isAccessibilitySize ? width : minimum)
    }

    private func galleryRow(_ row: ScreenshotCanvas.Row, in canvas: GalleryContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let header = row.header, !row.pairedDays {
                dayHeader(canvas.days[header])
            }
            HStack(alignment: .top, spacing: ScreenshotCanvas.gap) {
                ForEach(canvas.tasks[row.indices]) { entry in
                    VStack(alignment: .leading, spacing: 0) {
                        if let header = row.header, row.pairedDays {
                            dayHeader(canvas.days[entry.id == row.id ? header : header + 1])
                        }
                        card(entry, size: row.size)
                    }
                    .frame(width: row.size.width, alignment: .leading)
                    .accessibilityElement(children: .contain)
                }
            }
        }
        // The preceding caption already reserves 24 pt below its last line.
        .padding(.top, row.start == 0 ? 24 : (row.header == nil ? 0 : 8))
    }

    private func dayHeader(_ day: GalleryDay) -> some View {
        let title = Text(dayName(day.id)).font(.headline)
        let count = Text("\(day.tasks.count) 张")
            .font(.caption)
            .foregroundStyle(AppTheme.colors.body)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title
                count
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 4) {
                title
                count
            }
        }
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func card(_ entry: GalleryTask, size: CGSize) -> some View {
        let item = entry.task
        let done = entry.completed
        return VStack(alignment: .leading, spacing: 0) {
            TaskScreenshotButton(taskID: item.id, size: size, radius: ScreenshotCanvas.radius, title: item.title)
                .saturation(done ? 0.52 : 1)
                .accessibilityValue(Text("\(item.createdAt, format: .dateTime.year().month().day().hour().minute()) 加入"))
                .contentShape(.contextMenuPreview, .rect(cornerRadius: ScreenshotCanvas.radius))
                .contextMenu {
                    if !done {
                        Button("编辑待办", systemImage: "pencil") { edit(item) }
                        Button("推迟到明天", systemImage: "calendar") {
                            Task { await viewModel.snoozeItemToTomorrow(item.id) }
                        }
                    }
                    Button("删除待办和截图", systemImage: "trash", role: .destructive) { deleting = entry }
                }
            ScreenshotTaskCaption(
                entry: entry, schedule: done ? "" : schedule(item), detailTransition: detailTransition,
                isCompleting: viewModel.isAnimatingCompletion(for: item.id, on: viewModel.selectedDate),
                toggle: { toggle(entry) }, open: { showTask(entry) }
            )
        }
        .buttonStyle(.plain)
        .allowsHitTesting(completing[item.id] == nil)
    }

    private func showTask(_ entry: GalleryTask) {
        guard appContext.router.currentSurface == .screenshots, !appContext.sessionStore.isAppLocked else { return }
        if entry.completed { reviewing = entry } else { edit(entry.task) }
    }

    private func edit(_ item: Item) {
        // The attachment query may publish before a foreground import finishes refreshing Home.
        if viewModel.item(for: item.id)?.updatedAt == item.updatedAt {
            onOpen(.todo(item.id))
            return
        }
        Task {
            await viewModel.reload(reason: .sync)
            guard appContext.router.currentSurface == .screenshots, !appContext.sessionStore.isAppLocked else { return }
            guard viewModel.detailEntry(for: item.id)?.isCompleted == false else {
                viewModel.presentOperationStatus("暂时无法打开这条待办，请稍后重试。")
                return
            }
            onOpen(.todo(item.id))
        }
    }

    private func toggle(_ entry: GalleryTask) {
        guard completing[entry.id] == nil else { return }
        if entry.completed {
            HomeInteractionFeedback.selection()
            Task { await viewModel.completeItem(entry.id, trigger: .taskExpansion) }
            return
        }
        HomeInteractionFeedback.completion()
        completing[entry.id] = entry
        Task {
            await viewModel.completeItem(entry.id, trigger: .expandedControl)
            completing[entry.id] = nil
        }
    }

    private func dayName(_ date: Date) -> String {
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        if calendar.isDateInTomorrow(date) { return "明天" }
        let year = calendar.component(.year, from: date)
        let prefix = year == calendar.component(.year, from: .now) ? "" : "\(year)年"
        return "\(prefix)\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    private func schedule(_ task: Item) -> String {
        guard let date = task.dueAt else { return "未安排" }
        return dayName(date) + (task.hasExplicitTime ? " " + HomeTaskDateLabel.text(for: task, calendar: calendar) : "")
    }

}

private struct ScreenshotTaskCaption: View {
    let entry: GalleryTask
    let schedule: String
    var detailTransition: Namespace.ID?
    let isCompleting: Bool
    let toggle: () -> Void
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.calendar) private var calendar
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let item = entry.task
        let done = entry.completed
        HStack(alignment: .top, spacing: 0) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.footnote.weight(done ? .regular : .medium))
                        .foregroundStyle(done && contrast != .increased ? AppTheme.colors.body : AppTheme.colors.title)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    if !done {
                        Text(schedule)
                            .font(.caption)
                            .foregroundStyle(item.isOverdue(on: .now, calendar: calendar) ? AppTheme.colors.warmText : AppTheme.colors.body)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(item.title)
            .accessibilityValue(done ? "已完成" : "待处理，\(schedule)")
            .accessibilityHint(done ? "查看待办，可恢复为未完成" : "编辑待办")
            .accessibilityIdentifier("together.screenshots.caption.\(item.id)")
            .taskDetailMatchedTransitionSource(.todo(item.id), in: detailTransition, isEnabled: !done)

            if !done {
                Button(action: toggle) {
                    TaskCompletionMark(isChecked: isCompleting)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("完成待办，\(item.title)")
            }
        }
        .buttonStyle(.plain)
    }
}

// The home query deliberately omits prior completions. Join only the current space's attached tasks.
struct GalleryQuery<Content: View>: View {
    @Query private var records: [PersistentItem]
    let content: ([GalleryTask]) -> Content

    init(space: UUID, ids: [UUID], @ViewBuilder content: @escaping ([GalleryTask]) -> Content) {
        _records = Query(PersistentTaskScreenshot.tasks(in: space, ids: ids))
        self.content = content
    }

    var body: some View {
        content(records.map { GalleryTask(task: $0.domainModel()) })
    }
}
