import SwiftUI

enum HomeModeTaskTransitionTiming {
    static let revealDelay: Duration = .milliseconds(70)
    static let rowDuration: Double = 0.24
    static let rowDelay: Double = 0.05
    static let linearCascadeRowCount = 8
    static let maximumCascadeDelay: Double = 0.46

    private static let tailHalfDistance = 8.0

    static func animation(
        index: Int,
        elementCount: Int,
        isPresented: Bool,
        reduceMotion: Bool
    ) -> Animation {
        let delay = HomeModeTaskTransitionTiming.delay(
            for: index,
            taskCount: elementCount,
            isPresented: isPresented,
            reduceMotion: reduceMotion
        )
        return reduceMotion
            ? .easeInOut(duration: 0.18)
            : .linear(duration: HomeModeTaskTransitionTiming.rowDuration).delay(delay)
    }

    static func delay(
        for index: Int,
        taskCount: Int,
        isPresented: Bool,
        reduceMotion: Bool
    ) -> Double {
        guard reduceMotion == false else { return 0 }
        let rowCount = max(taskCount, 1)
        let rowIndex = min(max(index, 0), rowCount - 1)
        let delayIndex = isPresented ? rowIndex : rowCount - rowIndex - 1
        return cascadingDelay(for: delayIndex)
    }

    private static func cascadingDelay(for index: Int) -> Double {
        let clampedIndex = max(index, 0)
        let linearEndIndex = linearCascadeRowCount - 1
        guard clampedIndex > linearEndIndex else {
            return Double(clampedIndex) * rowDelay
        }

        // Keep a readable cadence across a phoneful of rows, then compress the
        // offscreen tail so a large task collection never stalls the switch.
        let linearEndDelay = Double(linearEndIndex) * rowDelay
        let tailDistance = Double(clampedIndex - linearEndIndex)
        let tailProgress = tailDistance / (tailDistance + tailHalfDistance)
        return linearEndDelay
            + (maximumCascadeDelay - linearEndDelay) * tailProgress
    }
}

struct HomeModeTaskWaveModifier: AnimatableModifier {
    var progress: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let values = TaskMorphCascadeValues.resolve(
            progress: progress,
            reduceMotion: reduceMotion
        )
        content
            .offset(x: values.offset.width, y: values.offset.height)
            .opacity(values.opacity)
            .allowsHitTesting(values.progress >= 0.999)
            .accessibilityHidden(values.progress < 0.999)
    }
}

extension View {
    func homeModeTaskWave(progress: CGFloat) -> some View {
        modifier(HomeModeTaskWaveModifier(progress: progress))
    }
}

private struct RoutinesListLoadKey: Hashable {
    let spaceID: UUID?
    let isPresented: Bool
}

struct RoutinesListContent: View {
    @Bindable var viewModel: RoutinesViewModel
    let isPresented: Bool
    let contentTopPadding: CGFloat
    let contentBottomPadding: CGFloat
    let showsCanvasBackground: Bool
    let taskDetailTransition: Namespace.ID
    let onOpenTaskDetail: (TaskDetailRoute) -> Void

    @Environment(AppContext.self) private var appContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var cycleIndicatorNamespace
    @State private var cycleAwaitingReveal: PeriodicCycle?
    @State private var closingCard: UUID?
    @State private var position = ScrollPosition(idType: UUID.self, edge: .top)
    @State private var compactRange: CGFloat = 0
    @State private var collapseReturn: TodoDisclosureScrollBehavior.Return?
    @State private var closingHeight: CGFloat = 0
    @Environment(\.homeBottomBarTop) private var bottomBarTop
    private var expandedID: UUID? { closingCard == nil ? viewModel.heldTaskID : nil }
    @State private var deletingTaskIDs: Set<UUID> = []

    private let rowHorizontalInset: CGFloat = AppTheme.spacing.xl
    private let rowTopInset = TaskMorphListSpacing.compactExternalInset
    private let rowBottomInset = TaskMorphListSpacing.compactExternalInset
    private let listTopAnchor = "routines-list-top"

    private var displayedCycle: PeriodicCycle {
        viewModel.selectedCycle
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            taskScrollView
                .onChange(of: appContext.router.scrollToTopRevision) { _, _ in
                    guard isPresented else { return }
                    withAnimation(reduceMotion ? nil : .smooth) { scrollProxy.scrollTo(listTopAnchor, anchor: .top) }
                }
                .onChange(of: viewModel.selectedCycle) { _, cycle in
                    discardCard()
                    appContext.router.pendingPeriodicCycle = cycle
                    var transaction = Transaction()
                    transaction.animation = nil
                    withTransaction(transaction) {
                        scrollProxy.scrollTo(listTopAnchor, anchor: .top)
                    }
                }
        }
        .background {
            if showsCanvasBackground {
                GradientGridBackground()
            }
        }
        .task(
            id: RoutinesListLoadKey(
                spaceID: appContext.sessionStore.currentSpace?.id,
                isPresented: isPresented
            )
        ) {
            guard isPresented else { return }
            await viewModel.loadIfNeeded()
            appContext.router.pendingPeriodicCycle = viewModel.selectedCycle
            selectPendingRouterCycleIfNeeded()
        }
        .task(id: cycleAwaitingReveal) {
            guard let cycle = cycleAwaitingReveal else { return }
            if !reduceMotion {
                do { try await Task.sleep(for: HomeModeTaskTransitionTiming.revealDelay) }
                catch { return }
            }
            guard !Task.isCancelled, cycleAwaitingReveal == cycle else { return }
            cycleAwaitingReveal = nil
        }
        .task(id: viewModel.nextDeferredTaskResumeDate) {
            await refreshWhenNextDeferredTaskResumes()
        }
        .onChange(of: isPresented) { _, newValue in
            guard newValue == false else { return }
            discardCard()
            viewModel.clearTemporaryCycleIfNeeded()
        }
        .onChange(of: cardIsUnavailable) { _, unavailable in
            if unavailable { discardCard() }
        }
        .onDisappear {
            cycleAwaitingReveal = nil
            if viewModel.heldTaskID == nil { viewModel.clearTemporaryCycleIfNeeded() }
        }
    }

    // MARK: - Fixed dimension header

    private var fixedDimensionHeader: some View {
        VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.component) {
            cycleRail
            periodHeader
        }
        .padding(.horizontal, AppTheme.spacing.xl)
        .padding(.top, contentTopPadding + AppTheme.hierarchy.spacing.related)
        .padding(.bottom, AppTheme.hierarchy.spacing.component)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cycleRail: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(viewModel.visibleCycles, id: \.self) { cycle in
                cycleButton(cycle)
                    .frame(maxWidth: .infinity)
            }

            dimensionManagementMenu
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    private func cycleButton(_ cycle: PeriodicCycle) -> some View {
        let isSelected = displayedCycle == cycle
        return Button {
            changeCycle {
                viewModel.selectCycle(cycle)
            }
        } label: {
            VStack(spacing: AppTheme.hierarchy.spacing.inline) {
                Text(cycle.title)
                    .font(AppTheme.typography.hierarchy(.supporting, weight: isSelected ? .bold : .semibold))
                    .foregroundStyle(isSelected ? AppTheme.colors.title : AppTheme.colors.body.opacity(0.48))

                ZStack {
                    Color.clear.frame(height: 3)
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(AppTheme.colors.sky)
                            .frame(width: 24, height: 3)
                            .matchedGeometryEffect(id: "routine-cycle-indicator", in: cycleIndicatorNamespace)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var dimensionManagementMenu: some View {
        Menu {
            ForEach(PeriodicCycle.allCases, id: \.self) { cycle in
                let isVisible = viewModel.persistedVisibleCycles.contains(cycle)
                Toggle(
                    cycle.title,
                    isOn: Binding(
                        get: { viewModel.persistedVisibleCycles.contains(cycle) },
                        set: { updateCycleVisibility(cycle, isVisible: $0) }
                    )
                )
                .disabled(isVisible && viewModel.canHideCycle(cycle) == false)
            }
        } label: {
            VStack(spacing: AppTheme.hierarchy.spacing.inline) {
                Image(systemName: "ellipsis")
                    .font(AppTheme.typography.sized(15, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.body.opacity(0.48))

                Color.clear.frame(height: 3)
            }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("管理定期任务维度")
    }

    private func updateCycleVisibility(_ cycle: PeriodicCycle, isVisible: Bool) {
        changeCycle {
            viewModel.setCycle(cycle, isVisible: isVisible)
        }
    }

    // Restoring a tab or resolving a routed cycle should never replay the row cascade.
    private func changeCycle(_ update: () -> Void) {
        HomeInteractionFeedback.selection()
        let previous = displayedCycle
        withAnimation(cycleAnimation) {
            update()
            if previous != displayedCycle {
                cycleAwaitingReveal = displayedCycle
            }
        }
    }

    private var periodHeader: some View {
        let summary = viewModel.currentList
        return HStack(alignment: .center, spacing: AppTheme.hierarchy.spacing.component) {
            VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.related) {
                Text(displayedCycle.currentPeriodPrefix)
                    .font(AppTheme.typography.hierarchy(.title, weight: .bold))
                    .foregroundStyle(AppTheme.colors.title.opacity(0.78))

                HStack(spacing: AppTheme.hierarchy.spacing.related) {
                    Text("\(summary.pendingCount) 项未完成")
                        .foregroundStyle(AppTheme.colors.body.opacity(0.52))

                    Text(daysRemainingText(summary))
                        .foregroundStyle(AppTheme.colors.textTertiary)
                }
                .font(AppTheme.typography.hierarchy(.supporting, weight: .semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Gauge(value: summary.completionProgress, in: 0...1) {
                Text("完成进度")
            } currentValueLabel: {
                Text("\(summary.completedCount)/\(summary.totalCount)")
                    .font(AppTheme.typography.hierarchy(.micro, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.75)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(AppTheme.colors.sky)
            .frame(width: 52, height: 52)
            .accessibilityLabel("\(displayedCycle.title)完成进度")
            .accessibilityValue("已完成 \(summary.completedCount) 项，共 \(summary.totalCount) 项")
        }
        .contentTransition(.numericText())
    }

    private func daysRemainingText(_ summary: RoutineCycleList) -> String {
        if displayedCycle == .daily {
            return "今天"
        }
        return "还剩 \(summary.daysRemaining) 天"
    }

    // MARK: - Task stream

    private var taskScrollView: some View {
        VStack(spacing: 0) {
            fixedDimensionHeader

            GeometryReader { viewport in
                let behavior = TodoDisclosureScrollBehavior(
                    dateBarBottom: viewport.frame(in: .global).minY, bottomBarTop: bottomBarTop,
                    reservesTrailingSpace: false
                )
                let measuringCompactList = viewModel.heldTaskID == nil
                let cardOpen = expandedID != nil
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Color.clear
                            .frame(height: 1)
                            .id(listTopAnchor)

                        if let statusMessage = displayedStatusMessage {
                            routinesStatusBanner(
                                message: statusMessage,
                                retriesLoad: hasNonBlockingLoadFailure
                            )
                            .padding(.horizontal, AppTheme.spacing.xl)
                            .padding(.top, AppTheme.spacing.sm)
                        }

                        taskStream
                            .id(displayedCycle)
                            .transition(cycleContentTransition)

                        Color.clear
                            .frame(height: contentBottomPadding)
                            .allowsHitTesting(false)
                    }
                    .scrollTargetLayout()
                    .padding(.bottom, AppTheme.spacing.md)
                    .frame(
                        minHeight: max(viewport.size.height, closingHeight),
                        alignment: .top
                    )
                }
                .modifier(TaskSwipeContainer())
                .scrollPosition($position)
                .scrollTargetBehavior(behavior)
                .onScrollGeometryChange(for: CGFloat?.self) { geometry in
                    measuringCompactList ? max(0, geometry.contentSize.height - geometry.containerSize.height) : nil
                } action: { _, range in
                    if let range { compactRange = range }
                }
                .onScrollGeometryChange(for: TodoDisclosureScrollBehavior.Return?.self) { geometry in
                    guard cardOpen else { return nil }
                    return TodoDisclosureScrollBehavior.collapseReturn(geometry, compactRange: compactRange)
                } action: { _, target in collapseReturn = target }
                .safeAreaPadding(.bottom, 0)
                .scrollIndicators(.hidden)
                .applySoftScrollEdgeTransition()
            }
        }
        .animation(cycleAnimation, value: displayedCycle)
    }

    @ViewBuilder
    private var taskStream: some View {
        switch viewModel.taskStreamPresentation {
        case .loading:
            routinesLoadingState
        case .failure:
            routinesFailureState
        case .allEmpty:
            routinesEmptyState
        case .cycleEmpty:
            emptyTabState
        case .content(let currentTasks):
            let pending = viewModel.currentList.pendingCount
            ForEach(currentTasks.enumerated(), id: \.element.id) { index, task in
                routineRow(
                    task,
                    index: index,
                    taskCount: currentTasks.count,
                    completed: index >= pending
                )
            }
        }
    }

    private var hasNonBlockingLoadFailure: Bool {
        guard viewModel.tasks.isEmpty == false else { return false }
        if case .failed = viewModel.loadState { return true }
        return false
    }

    private var nonBlockingStatusMessage: String? {
        if hasNonBlockingLoadFailure, case let .failed(message) = viewModel.loadState {
            return message
        }
        return viewModel.operationErrorMessage
    }

    private var displayedStatusMessage: String? {
        nonBlockingStatusMessage
    }

    private var routinesLoadingState: some View {
        VStack(spacing: AppTheme.spacing.md) {
            ProgressView()
            Text("正在加载定期任务")
                .font(AppTheme.typography.sized(15, weight: .medium))
                .foregroundStyle(AppTheme.colors.body.opacity(0.64))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 96)
        .accessibilityElement(children: .combine)
    }

    private var routinesFailureState: some View {
        VStack(spacing: AppTheme.spacing.md) {
            EmptyStateCard(
                title: "定期任务加载失败",
                message: "已有数据不会被清空，点击重试后会重新读取。",
                systemImage: "exclamationmark.arrow.triangle.2.circlepath",
                usesNeutralBackground: true
            )

            Button("重试") {
                Task { await viewModel.reload(showsLoading: true) }
            }
            .font(AppTheme.typography.sized(15, weight: .semibold))
        }
        .padding(.horizontal, AppTheme.spacing.xl)
        .padding(.top, 52)
    }

    private func routinesStatusBanner(message: String, retriesLoad: Bool) -> some View {
        HStack(spacing: AppTheme.spacing.sm) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(AppTheme.colors.body.opacity(0.72))

            Text(message)
                .font(AppTheme.typography.sized(13, weight: .medium))
                .foregroundStyle(AppTheme.colors.body.opacity(0.78))
                .frame(maxWidth: .infinity, alignment: .leading)

            if retriesLoad {
                Button("重试") {
                    Task { await viewModel.reload() }
                }
                .font(AppTheme.typography.sized(13, weight: .semibold))
            } else {
                Button {
                    viewModel.dismissOperationError()
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel("关闭错误提示")
            }
        }
        .padding(.horizontal, AppTheme.spacing.md)
        .padding(.vertical, AppTheme.spacing.sm)
        .background(
            Capsule(style: .continuous)
                .fill(AppTheme.colors.surfaceElevated)
                .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
        )
    }

    private func routineRow(
        _ task: PeriodicTask,
        index: Int,
        taskCount: Int,
        completed: Bool
    ) -> some View {
        let expanded = expandedID == task.id
        let outside = expandedID != nil && !expanded
        let completing = viewModel.isAnimatingCompletion(taskID: task.id)
        let reopening = viewModel.isAnimatingReopening(taskID: task.id)
        return RoutinesTaskRow(
            task: task, viewModel: viewModel, isCompleted: completed,
            isAnimatingCompletion: completing, isAnimatingReopening: reopening,
            expanded: expanded,
            onToggleCard: { toggleCard(task.id) },
            onEdit: { openEditor(task.id) },
            onToggleCompletion: {
                Task { await viewModel.toggleCompletion(taskID: task.id) }
            }
        )
        .disabled(expanded && (completing || reopening))
        .padding(.horizontal, TodoInlineLayout.edgeInset)
        .padding(.vertical, expanded ? TodoInlineLayout.verticalInset : 0)
        .modifier(TodoInlineSurface(expanded: expanded, route: .periodic(task.id), transition: taskDetailTransition))
        .padding(.horizontal, rowHorizontalInset - TodoInlineLayout.edgeInset)
        .padding(.top, expanded && index > 0 ? 10 : rowTopInset)
        .padding(.bottom, expanded && index + 1 < taskCount ? 12 : rowBottomInset)
        .modifier(
            TaskRowSwipeActions(
                id: task.id,
                isEnabled: !completing && !reopening && expandedID == nil && !deletingTaskIDs.contains(task.id),
                canDelete: viewModel.canDeletePeriodicTask(task),
                snoozeTitle: viewModel.primaryDeferTitle,
                snoozeAccessibilityTitle: viewModel.primaryDeferAccessibilityTitle,
                onSnooze: {
                    HomeInteractionFeedback.selection()
                    Task {
                        await viewModel.deferTaskUntilNextWorkday(taskID: task.id)
                    }
                },
                onDelete: {
                    requestTaskDeletion(task.id)
                },
                leadingOnly: true
            )
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(!outside)
        .accessibilityHidden(outside)
        .overlay {
            if outside {
                Button {
                    if let expandedID { toggleCard(expandedID) }
                } label: {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(TaskRowTapStyle())
                .accessibilityLabel("收起当前任务")
                .transition(.identity)
            }
        }
        .id(task.id)
        .homeModeTaskWave(progress: taskRowsPresented ? 1 : 0)
        .animation(
            HomeModeTaskTransitionTiming.animation(
                index: index,
                elementCount: taskCount,
                isPresented: taskRowsPresented,
                reduceMotion: reduceMotion
            ),
            value: taskRowsPresented
        )
        .contextMenu {
            if !outside, !completed,
               viewModel.canEditPeriodicTask(task) {
                Button {
                    openEditor(task.id)
                } label: {
                    Label("编辑", systemImage: "pencil")
                }
            }

            if !outside, viewModel.canDeletePeriodicTask(task) {
                Button {
                    HomeInteractionFeedback.selection()
                    Task {
                        await viewModel.deferTaskUntilTomorrow(taskID: task.id)
                    }
                } label: {
                    Label("推迟到明天", systemImage: "calendar.badge.clock")
                }

                Button(role: .destructive) {
                    requestTaskDeletion(task.id)
                } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
        .applyTaskRemovalTransition(
            isDeleting: deletingTaskIDs.contains(task.id),
            transition: taskRemovalTransition
        )
        .insertedListItemMotion(
            isInserted: viewModel.isAnimatingInsertion(taskID: task.id),
            onAnimationCompleted: {
                viewModel.completeInsertionAnimation(taskID: task.id)
            }
        )
    }

    private var cardIsUnavailable: Bool {
        guard let id = viewModel.heldTaskID else { return false }
        let list = viewModel.currentList
        return !list.rows.prefix(list.pendingCount).contains { $0.id == id }
    }

    private func openEditor(_ id: UUID) {
        Task { @MainActor in
            await viewModel.waitForSchedule(id)
            guard isPresented, appContext.router.currentSurface == .routines,
                  viewModel.currentList.rows.contains(where: { $0.id == id }) else { return }
            onOpenTaskDetail(.periodic(id))
        }
    }

    private func discardCard() {
        position = ScrollPosition(idType: UUID.self)
        closingCard = nil
        closingHeight = 0
        viewModel.releaseCard(showFeedback: false)
    }

    private func toggleCard(_ id: UUID) {
        HomeInteractionFeedback.soft()
        let opening = expandedID == nil
        var transaction = Transaction(animation: reduceMotion ? nil : TodoDisclosureMotion.animation(opening: opening))
        if opening {
            withTransaction(transaction) {
                closingCard = nil
                closingHeight = 0
                viewModel.holdCard(id)
                position.scrollTo(id: id, anchor: .bottom)
            }
        } else {
            let token = UUID()
            transaction.scrollContentOffsetAdjustmentBehavior = .disabled
            transaction.addAnimationCompletion(criteria: .removed) {
                guard closingCard == token else { return }
                closingHeight = 0
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) {
                    viewModel.releaseCard(showFeedback: true)
                    closingCard = nil
                }
            }
            withTransaction(transaction) {
                closingCard = token
                position = ScrollPosition(idType: UUID.self)
                if let collapseReturn {
                    closingHeight = collapseReturn.minimumHeight
                    if collapseReturn.targetY == 0 { position.scrollTo(edge: .top) }
                    else { position.scrollTo(y: collapseReturn.targetY) }
                }
            }
        }
    }

    private func requestTaskDeletion(_ taskID: UUID) {
        guard deletingTaskIDs.insert(taskID).inserted else { return }
        HomeInteractionFeedback.delete()
        Task { @MainActor in
            defer { deletingTaskIDs.remove(taskID) }
            await viewModel.deleteTask(
                taskID: taskID,
                removalAnimation: taskRemovalAnimation
            )
        }
    }

    private var taskRemovalAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .smooth(duration: 0.20, extraBounce: 0)
    }

    private var taskRemovalTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .move(edge: .top))
    }

    private func refreshWhenNextDeferredTaskResumes() async {
        guard let resumeDate = viewModel.nextDeferredTaskResumeDate else { return }
        let delay = max(0, resumeDate.timeIntervalSinceNow)
        do {
            try await Task.sleep(for: .seconds(delay))
        } catch {
            return
        }
        guard Task.isCancelled == false else { return }
        viewModel.refreshReferenceDate()
    }

    // MARK: - Empty states

    private var routinesEmptyState: some View {
        emptyState(
            title: "还没有定期任务",
            subtitle: "先从每天、每周或每月的节奏开始",
            buttonTitle: "新建定期任务"
        )
    }

    private var emptyTabState: some View {
        emptyState(
            title: "暂无\(displayedCycle.title)任务",
            subtitle: "给这个维度添加一个固定节奏",
            buttonTitle: "新建\(displayedCycle.title)任务"
        )
    }

    private func emptyState(title: String, subtitle: String, buttonTitle: String) -> some View {
        VStack(spacing: AppTheme.spacing.xl) {
            VStack(spacing: AppTheme.spacing.md) {
                Image("EmptyRoutines")
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 120, height: 120)
                    .accessibilityHidden(true)

                VStack(spacing: AppTheme.spacing.xs) {
                    Text(title)
                        .font(AppTheme.typography.sized(17, weight: .semibold))
                        .foregroundStyle(AppTheme.colors.body.opacity(0.6))

                    Text(subtitle)
                        .font(AppTheme.typography.sized(14, weight: .medium))
                        .foregroundStyle(AppTheme.colors.body.opacity(0.38))
                }
            }

            Button {
                HomeInteractionFeedback.selection()
                appContext.router.pendingPeriodicCycle = viewModel.selectedCycle
                appContext.router.requestComposer(.newPeriodicTask)
            } label: {
                Label(buttonTitle, systemImage: "plus")
                    .font(AppTheme.typography.sized(15, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.title)
                    .padding(.horizontal, AppTheme.spacing.lg)
                    .padding(.vertical, AppTheme.spacing.sm)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.colors.surfaceElevated)
                    )
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AppTheme.spacing.xl)
        .padding(.top, 72)
    }

    // MARK: - Routing and presentation helpers

    private func selectPendingRouterCycleIfNeeded() {
        if let pendingCycle = appContext.router.pendingPeriodicCycle {
            if viewModel.persistedVisibleCycles.contains(pendingCycle) {
                viewModel.selectCycle(pendingCycle)
            } else {
                viewModel.selectCycleTemporarily(pendingCycle)
            }
        }

        guard appContext.router.shouldAutoSelectPendingCycle else { return }
        appContext.router.shouldAutoSelectPendingCycle = false

        let attention = viewModel.attentionSummary(referenceDate: viewModel.referenceDate)
        if let firstAttention = attention.first {
            withAnimation(cycleAnimation) {
                if viewModel.persistedVisibleCycles.contains(firstAttention.0) {
                    viewModel.selectCycle(firstAttention.0)
                } else {
                    viewModel.selectCycleTemporarily(firstAttention.0)
                }
            }
        }
    }

    private var cycleAnimation: Animation? {
        reduceMotion ? .easeInOut(duration: 0.16) : .smooth(duration: 0.26, extraBounce: 0)
    }

    private var cycleContentTransition: AnyTransition {
        guard reduceMotion == false else { return .opacity }
        return .asymmetric(
            insertion: .identity,
            removal: .opacity
        )
    }

    private var taskRowsPresented: Bool {
        cycleAwaitingReveal != displayedCycle
    }
}

private extension View {
    @ViewBuilder
    func applyTaskRemovalTransition(
        isDeleting: Bool,
        transition: AnyTransition
    ) -> some View {
        if isDeleting {
            self.transition(transition)
        } else {
            self
        }
    }
}
