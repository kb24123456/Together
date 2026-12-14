import SwiftData
import SwiftUI
import TogetherCore
import UniformTypeIdentifiers

private struct GalleryTask: Identifiable {
    let task: Item
    var id: UUID { task.id }
    var completed: Bool { task.completedAt != nil || task.status == .completed }
}

private struct GalleryDay: Identifiable {
    let id: Date
    let tasks: [GalleryTask]
}

struct ScreenshotGallery: View {
    let viewModel: HomeViewModel
    let filter: ScreenshotFilter
    @Binding var scroll: UUID?
    let detailTransition: Namespace.ID?
    let onOpen: (TaskDetailRoute) -> Void
    @Environment(AppContext.self) private var appContext
    @Environment(\.taskScreenshots) private var attachments
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.calendar) private var calendar
    @State private var registry = ScreenshotTileRegistry()
    @State private var deleting: GalleryTask?
    @State private var reviewing: GalleryTask?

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
        let visible = tasks.filter { filter.includes(completed: $0.completed) }
        let days = Dictionary(grouping: visible) { calendar.startOfDay(for: $0.task.createdAt) }
            .sorted { $0.key > $1.key }
            .map { GalleryDay(id: $0.key, tasks: $0.value) }
        return GeometryReader { proxy in
            let inset = AppTheme.spacing.xl
            let width = max(1, proxy.size.width - 2 * inset)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        Text(filter == .all
                             ? "\(tasks.count) 张 · \(tasks.filter { !$0.completed }.count) 项未完成"
                             : "\(filter.title) · \(visible.count) 张")
                            .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
                            .foregroundStyle(AppTheme.colors.bodySecondary)
                            .id("gallery-top")

                        if let error = viewModel.operationErrorMessage {
                            Button { viewModel.dismissOperationError() } label: {
                                Label(error, systemImage: "xmark.circle")
                            }
                        }
                        if visible.isEmpty {
                            ContentUnavailableView(
                                tasks.isEmpty ? "还没有截图" : "没有\(filter.title)的截图",
                                systemImage: "photo.on.rectangle",
                                description: Text(tasks.isEmpty
                                    ? "截屏后分享给「一二」，或使用「截屏记待办」快捷指令。"
                                    : "可以在右上角切换筛选条件。")
                            )
                            .padding(.top, 72)
                        }
                        ForEach(days) { day in
                            section(day, blocks: blocks(for: day, width: width), width: width)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, inset)
                    .padding(.top, 6)
                    .padding(.bottom, 36)
                }
                .environment(\.screenshotGalleryPages, ScreenshotGalleryPages(
                    ids: visible.map(\.id), registry: registry
                ) { id in
                    // Lazy rows are keyed by their first task, including stacked and paired tiles.
                    for day in days {
                        guard let offset = day.tasks.firstIndex(where: { $0.id == id }),
                              let row = blocks(for: day, width: width).last(where: { $0.id <= offset }) else { continue }
                        reader.scrollTo(day.tasks[row.id].id, anchor: .center)
                        break
                    }
                })
                .scrollPosition(id: $scroll, anchor: .top)
                .applySoftScrollEdgeTransition()
                .onChange(of: appContext.router.scrollToTopRevision) { _, _ in
                    guard appContext.router.currentSurface == .screenshots else { return }
                    withAnimation(reduceMotion ? nil : .smooth) { reader.scrollTo("gallery-top", anchor: .top) }
                }
                .onChange(of: filter) { _, _ in reader.scrollTo("gallery-top", anchor: .top) }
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

    @ScaledMetric(relativeTo: .subheadline) private var minimum: CGFloat = 104
    @ScaledMetric(relativeTo: .subheadline) private var caption: CGFloat = 54
    @Environment(\.dynamicTypeSize) private var typeSize

    private func blocks(for day: GalleryDay, width: CGFloat) -> [ScreenshotCanvas.Block] {
        let aspects = day.tasks.map { entry -> CGFloat in
            guard let data = attachments[entry.id]?.thumbnail, let size = UIImage(data: data)?.size,
                  size.height > 0 else { return 1 }
            return size.width / size.height
        }
        return ScreenshotCanvas.blocks(aspects: aspects, width: width,
                                        minimum: typeSize.isAccessibilitySize ? width : minimum, caption: caption)
    }

    private func section(_ day: GalleryDay, blocks: [ScreenshotCanvas.Block], width: CGFloat) -> some View {
        let gap = ScreenshotCanvas.gap
        func tile(_ block: ScreenshotCanvas.Block, _ offset: Int) -> some View {
            let index = block.id + offset
            return card(day.tasks[index], size: block.sizes[offset], sideWidth: block.sideCaption ? width : nil)
        }
        return Section {
            ForEach(blocks) { block in
                HStack(alignment: .top, spacing: gap) {
                    if block.stacked {
                        tile(block, 0)
                        VStack(spacing: gap) {
                            tile(block, 1)
                            tile(block, 2)
                        }
                    } else {
                        ForEach(block.sizes.indices, id: \.self) { index in
                            tile(block, index)
                        }
                    }
                }
                .id(day.tasks[block.id].id)
            }
        } header: {
            HStack {
                Text(dayName(day.id))
                    .font(AppTheme.typography.hierarchy(.title, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(day.tasks.count) 张")
                    .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
                    .foregroundStyle(AppTheme.colors.bodySecondary)
            }
        }
    }

    private func card(_ entry: GalleryTask, size: CGSize, sideWidth: CGFloat? = nil) -> some View {
        let item = entry.task
        let done = entry.completed
        let layout = sideWidth == nil ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                      : AnyLayout(HStackLayout(alignment: .top, spacing: ScreenshotCanvas.gap))
        return layout {
            TaskScreenshotButton(taskID: item.id, size: size, radius: 18, title: item.title)
                .id(item.id)
                .saturation(done ? 0.52 : 1)
                .contentShape(.contextMenuPreview, .rect(cornerRadius: 18))
                .contextMenu {
                    if !done {
                        Button("编辑待办", systemImage: "pencil") { edit(item) }
                        Button("推迟到明天", systemImage: "calendar") {
                            Task { await viewModel.snoozeItemToTomorrow(item.id) }
                        }
                    }
                    if let store = appContext.container.modelContainer {
                        ShareLink(item: GalleryImage(id: item.id, store: store), preview: SharePreview("截图")) {
                            Label("分享截图", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button("删除待办和截图", systemImage: "trash", role: .destructive) { deleting = entry }
                }
            HStack(alignment: .top, spacing: 0) {
                Button { toggle(entry) } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(done ? AppTheme.colors.warmAccent : AppTheme.colors.bodySecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(done ? "恢复待办，\(item.title)" : "完成待办，\(item.title)")
                Button {
                    if done { reviewing = entry } else { edit(item) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(AppTheme.typography.hierarchy(.supporting, weight: .semibold))
                            .foregroundStyle(done ? AppTheme.colors.bodySecondary : AppTheme.colors.title)
                            .strikethrough(done)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        Text(done ? "已完成" : schedule(item))
                            .font(.caption)
                            .foregroundStyle(!done && item.isOverdue(on: .now, calendar: calendar) ? AppTheme.colors.warmText : AppTheme.colors.bodySecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .taskDetailMatchedTransitionSource(.todo(item.id), in: detailTransition, isEnabled: !done)
            }
        }
        .buttonStyle(.plain)
        .frame(width: sideWidth ?? size.width, alignment: .leading)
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
        HomeInteractionFeedback.selection()
        Task { await viewModel.completeItem(entry.id, trigger: .taskExpansion) }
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

// The home query deliberately omits prior completions. Join only the current space's attached tasks.
private struct GalleryQuery<Content: View>: View {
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

private nonisolated struct GalleryImage: Transferable {
    let id: UUID
    let store: ModelContainer

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { value in
            let id = value.id
            var query = FetchDescriptor<PersistentTaskScreenshot>(predicate: #Predicate { $0.taskID == id })
            query.fetchLimit = 1
            guard let image = try ModelContext(value.store).fetch(query).first?.image else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            return image
        }
    }
}
