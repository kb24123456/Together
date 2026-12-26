import SwiftUI

struct HomeModeTimelineWaveSequence: Equatable {
    let activeTaskIDs: [UUID]
    var dateHeaderIndex: Int? { activeTaskIDs.isEmpty ? nil : 0 }
    var elementCount: Int { activeTaskIDs.isEmpty ? 0 : activeTaskIDs.count + 1 }

    func taskIndex(for taskID: UUID) -> Int? {
        activeTaskIDs.firstIndex(of: taskID).map { $0 + 1 }
    }
}

struct HomeView: View {
    @Environment(AppContext.self) private var appContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.homeBottomBarTop) private var bottomBarTop
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var viewModel: HomeViewModel
    @Bindable var routinesViewModel: RoutinesViewModel
    private var currentSurface: RootSurface { appContext.router.currentSurface }
    var screenshotDetailTransition: Namespace.ID?
    var isRootSurfaceVisible = true
    var isScreenshotPeekPresented = false
    @Binding var isCompletionMenuPresented: Bool
    let completionMenuDismissRevision: Int
    let completionTransition: Namespace.ID
    let onExecutionReviewTapped: () -> Void
    @State private var completionAnchor: CGRect = .zero
    let onCreateTask: () -> Void
    let taskDetailTransition: Namespace.ID
    let onOpenTaskDetail: (TaskDetailRoute) -> Void
    let onCompletedRecordsTapped: (HomeCompletionScope) -> Void
    var onOverdueResolved: (() -> Void)? = nil
    var onInteractionChanged: ((Bool) -> Void)? = nil
    var onReadTask: (() -> Void)? = nil
    var onDateHeaderChanged: (() -> Void)? = nil
    @State private var disclosure: TodoTimelineHold.Token?
    private var expandedTimelineID: UUID? { disclosure?.taskID }
    @State private var compactScrollRange: CGFloat = 0
    @State private var collapseReturn: TodoDisclosureScrollBehavior.Return?
    @State private var closing: (token: TodoTimelineHold.Token, height: CGFloat)?
    @State private var highlightedTaskID: UUID?
    @State private var isTimelineReorderingActive = false
    @State private var hasHandledInitialSelectedDateTask = false
    @State private var pendingFocusTaskID: UUID?
    @State private var timelinePosition = ScrollPosition(idType: String.self, edge: .top)
    @State private var timelineDateBarSelection = HomeTimelineDateBarSelection()
    @State private var timelineDateBarBoundaryMaxY: CGFloat = 0
    @State private var timelineViewportSize: CGSize = .zero
    @State private var timelineViewportBottom: CGFloat?
    @State private var modeTaskRowsPresented = false
    @State private var deletingTaskIDs: Set<UUID> = []

    private let timelineRowHorizontalInset: CGFloat = AppTheme.spacing.xl
    private let timelineRowVerticalInset = TaskMorphListSpacing.compactExternalInset
    private func disclosureAnimation(opening: Bool) -> Animation? {
        guard !reduceMotion else { return nil }
        return TodoDisclosureMotion.animation(opening: opening)
    }

    var body: some View {
        AmbientParticleHost(
            isEnabled: appContext.ambientBackgroundSettings.isEnabled,
            isMotionSuppressed: isAmbientParticleMotionSuppressed,
            isSurfaceVisible: isRootSurfaceVisible && currentSurface != .screenshots
        ) { particles in
            homeTabs(particles: particles)
                .allowsHitTesting(!isCompletionMenuPresented)
                .accessibilityHidden(isCompletionMenuPresented)
        }
        .overlay {
            if currentSurface == .today, !viewModel.isBatchSelecting, !completionAnchor.isEmpty,
               isCompletionMenuPresented || (initialTimelineReady && nonBlockingStatusMessage == nil) {
                HomeCompletionMenu(
                    viewModel: viewModel,
                    globalSlot: completionAnchor,
                    isPresented: $isCompletionMenuPresented,
                    dismissRevision: completionMenuDismissRevision,
                    transition: completionTransition,
                    onExecutionReview: onExecutionReviewTapped,
                    onRecords: onCompletedRecordsTapped
                )
            }
        }
        .font(AppTheme.typography.body)
        .task {
            await viewModel.loadIfNeeded()
            await viewModel.performDeferredMaintenanceIfNeeded()
        }
        .task(priority: .utility) {
            if !reduceMotion {
                await TaskCompletionMark.prepareShader()
                await SubtaskFeedback.prepareShaders()
                await HomeCompletionLiftOverlay.prepareShader()
                await TaskSwipeJelly.prepareShader()
            }
        }
        .task(id: initialTimelineReady) {
            guard !modeTaskRowsPresented, initialTimelineReady else { return }
            if currentSurface == .today && !reduceMotion {
                try? await Task.sleep(for: HomeModeTaskTransitionTiming.revealDelay)
            }
            guard !Task.isCancelled else { return }
            modeTaskRowsPresented = true
        }
        .task(id: viewModel.selectedDateKey) {
            guard hasHandledInitialSelectedDateTask else {
                hasHandledInitialSelectedDateTask = true
                return
            }
            await viewModel.reload(reason: .dateChange)
        }
        .sheet(
            isPresented: Binding(
                get: { viewModel.isOverdueSheetPresented },
                set: { if !$0 { viewModel.dismissOverdueSheet() } }
            ),
            onDismiss: {
                if viewModel.consumeOverdueRelief() { onOverdueResolved?() }
            }
        ) {
            HomeOverdueSummarySheet(viewModel: viewModel)
                .modifier(ScreenshotBackgroundBlur())
        }
        .sheet(item: Binding(
            get: { viewModel.dateArrangementSession },
            set: { if $0 == nil { viewModel.discardDateArrangement() } }
        )) { _ in
            TaskDateArrangementSheet(
                title: viewModel.dateArrangementSession?.source.title ?? "",
                initialDate: viewModel.dateArrangementSession?.source.dueAt ?? .now,
                dates: Binding(
                    get: { viewModel.dateArrangementSelection },
                    set: { viewModel.updateDateArrangementSelection($0) }
                ),
                isSaving: viewModel.dateArrangementSession?.isSaving == true,
                hasSavedTasks: viewModel.dateArrangementSession?.savedTaskIDs.isEmpty == false,
                errorMessage: viewModel.dateArrangementSession?.errorMessage,
                onCancel: { viewModel.discardDateArrangement() },
                onConfirm: {
                    Task {
                        if await viewModel.commitDateArrangement() {
                            HomeInteractionFeedback.completion()
                        } else { HomeInteractionFeedback.validation() }
                    }
                }
            )
        }
        .onDisappear {
            modeTaskRowsPresented = true
            viewModel.cancelBatchSelection()
            onInteractionChanged?(false)
        }
        .onChange(of: currentSurface) { _, _ in
            discardDisclosure()
            modeTaskRowsPresented = true
            isCompletionMenuPresented = false
        }
        .onChange(of: viewModel.selectedDateKey) { _, _ in
            discardDisclosure()
            viewModel.cancelBatchSelection()
        }
        .onChange(of: viewModel.isBatchSelecting) { _, selecting in
            if selecting {
                discardDisclosure()
                isCompletionMenuPresented = false
            }
        }
        .onChange(of: appContext.startupRestorePresentationState) { oldValue, newValue in
            guard oldValue.isVisible, newValue == .idle else { return }
            Task {
                await viewModel.reload(reason: .startupRestore)
            }
        }
    }

    private var isAmbientParticleMotionSuppressed: Bool {
        viewModel.isOverdueSheetPresented
            || viewModel.dateArrangementSession != nil
            || isScreenshotPeekPresented
            || isCompletionMenuPresented
    }

    private var showsStartupRestoreStatus: Bool {
        appContext.startupRestorePresentationState.isVisible
            && appContext.sessionStore.activeMode == .single
            && currentSurface == .today
    }

    private var showsStartupRestorePlaceholder: Bool {
        guard showsStartupRestoreStatus else { return false }
        if case .restoring = appContext.startupRestorePresentationState {
            return true
        }
        return false
    }

    private var initialTimelineReady: Bool {
        !showsStartupRestorePlaceholder && (viewModel.loadState == .loaded || !viewModel.items.isEmpty)
    }

    private var startupRestorePlaceholder: some View {
        VStack(spacing: AppTheme.spacing.md) {
            Image("EmptyCalendar")
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 132, height: 132)
                .accessibilityHidden(true)

            VStack(spacing: AppTheme.spacing.xs) {
                Text(startupRestorePlaceholderTitle)
                    .font(AppTheme.typography.sized(17, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.body.opacity(0.66))
                    .multilineTextAlignment(.center)

                Text(startupRestorePlaceholderMessage)
                    .font(AppTheme.typography.sized(14, weight: .medium))
                    .foregroundStyle(AppTheme.colors.body.opacity(0.42))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var startupRestorePlaceholderTitle: String {
        switch appContext.startupRestorePresentationState {
        case .failed:
            return "网络暂时不可用"
        case .idle, .restoring:
            return "正在恢复你的数据"
        }
    }

    private var startupRestorePlaceholderMessage: String {
        switch appContext.startupRestorePresentationState {
        case .failed:
            return "稍后会自动重试"
        case .restoring(let isSlow):
            return isSlow ? "仍在同步，请稍候" : "通常只需要几秒钟"
        case .idle:
            return ""
        }
    }

    private var restoreTransitionAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.18) : AppTheme.motion.smooth
    }

    private var hidesTabBar: Bool {
        isScreenshotPeekPresented || viewModel.isBatchSelecting
    }

    private func activateTab(_ tab: RootSurface) {
        guard isRootSurfaceVisible, !hidesTabBar, !isCompletionMenuPresented else { return }
        appContext.router.selectTab(tab)
    }

    private func homeTabs(particles: AmbientParticleLayer) -> some View {
        let activeTab = currentSurface
        return TabView(selection: Binding(get: { currentSurface }, set: activateTab)) {
            ForEach(RootSurface.allCases, id: \.self) { surface in
                Tab(value: surface) {
                    tabPage(surface)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .background {
                            // A system tab can provide an opaque canvas. Draw above
                            // that canvas but below all scroll content and controls.
                            GradientGridBackground(
                                particles: surface == activeTab && surface != .screenshots ? particles : nil
                            )
                        }
                        .toolbar(.hidden, for: .tabBar)
                } label: {
                    Text(surface.tabTitle)
                }
            }
        }
        .tabViewStyle(.tabBarOnly)
    }

    @ViewBuilder
    private func tabPage(_ surface: RootSurface) -> some View {
        switch surface {
        case .today:
            tasksContent
        case .routines:
            routinesModeContent
        case .screenshots:
            ScreenshotGallery(
                viewModel: viewModel,
                detailTransition: screenshotDetailTransition, onOpen: onOpenTaskDetail
            )
            .onScrollPhaseChange { _, phase in
                guard currentSurface == .screenshots else { return }
                onInteractionChanged?(phase != .idle)
            }
        }
    }

    // Share one projection across the header, lazy sections and row animations.
    // Its lifetime is one render so date and reminder changes need no cache invalidation.
    private struct TimelineContent {
        let sections: [HomeTimelineSection]
        let sectionIDs: [String]
        let overdueCount: Int
        let wave: HomeModeTimelineWaveSequence

        var isEmpty: Bool { sections.isEmpty && overdueCount == 0 }

        func dateBarSection(for id: String?) -> HomeTimelineSection? {
            guard let id else { return sections.first }
            return sections.first { $0.id == id } ?? sections.first
        }

        @MainActor init(_ model: HomeViewModel) {
            sections = model.activeTimelineSections
            sectionIDs = sections.map(\.id)
            overdueCount = model.isViewingToday ? model.overdueEntryCount : 0
            wave = HomeModeTimelineWaveSequence(activeTaskIDs: sections.flatMap { $0.entries.map(\.itemID) })
        }
    }

    private var tasksContent: some View {
        let timeline = TimelineContent(viewModel)
        return ZStack(alignment: .top) {
            if showsStartupRestorePlaceholder {
                ScrollView {
                    startupRestorePlaceholder
                        .padding(.horizontal, AppTheme.spacing.xl)
                        .padding(.top, 52)
                        .padding(.bottom, AppTheme.spacing.lg)
                }
                .onScrollPhaseChange { _, phase in reportScrollInteraction(phase, routines: false) }
                .onDisappear { reportScrollInteraction(.idle, routines: false) }
                .id("startup-restore-\(viewModel.selectedDateKey)")
                .scrollIndicators(.hidden)
                .applySoftScrollEdgeTransition()
                .transition(timelineTransition)
            } else if viewModel.items.isEmpty,
                      viewModel.loadState == .loading || viewModel.loadState == .idle {
                homeLoadingState
            } else if viewModel.items.isEmpty,
                      case .failed = viewModel.loadState {
                homeLoadFailureState
            } else if timeline.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppTheme.spacing.md) { // normalized 14→16
                        emptyTimelineSection
                    }
                    .padding(.horizontal, AppTheme.spacing.xl)
                    .padding(.top, AppTheme.spacing.md) // normalized 14→16
                    .padding(.bottom, AppTheme.spacing.lg)
                }
                .onScrollPhaseChange { _, phase in reportScrollInteraction(phase, routines: false) }
                .onDisappear { reportScrollInteraction(.idle, routines: false) }
                .safeAreaBar(edge: .top, alignment: .trailing, spacing: 0) {
                    emptyCompletionBar
                }
                .id("empty-\(viewModel.selectedDateKey)")
                .scrollIndicators(.hidden)
                .applySoftScrollEdgeTransition()
                .transition(timelineTransition)
            } else {
                ScrollViewReader { scrollProxy in
                    timelineList(timeline)
                        .id("timeline-\(viewModel.selectedDateKey)")
                        .transition(timelineTransition)
                        .onReceive(NotificationCenter.default.publisher(for: .openTaskFromNudge)) { notif in
                            guard let id = notif.userInfo?["task_id"] as? UUID else { return }
                            _ = appContext.consumePendingHighlightTaskID()
                            requestExternalFocus(id, via: scrollProxy)
                        }
                        .task {
                            // Cold-launch path: openTaskFromNotification fires before this
                            // ScrollViewReader is alive, so onReceive never fires. Drain the
                            // pending highlight stored on AppContext and apply it now.
                            guard let id = appContext.consumePendingHighlightTaskID() else { return }
                            requestExternalFocus(id, via: scrollProxy)
                        }
                }
            }

            if let statusMessage = nonBlockingStatusMessage {
                homeStatusBanner(
                    message: statusMessage,
                    retriesLoad: hasNonBlockingLoadFailure,
                    retriesExternalRoute: viewModel.failedExternalRouteTaskID != nil
                )
                    .padding(.horizontal, AppTheme.spacing.xl)
                    .padding(.top, AppTheme.spacing.sm)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(4)
            }
        }
        .onChange(of: timeline.wave.activeTaskIDs) { _, ids in
            if let expandedTimelineID, !ids.contains(expandedTimelineID) {
                discardDisclosure()
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.88), value: viewModel.selectedDateKey)
        .animation(restoreTransitionAnimation, value: appContext.startupRestorePresentationState)
    }

    private var hasNonBlockingLoadFailure: Bool {
        guard viewModel.items.isEmpty == false else { return false }
        if case .failed = viewModel.loadState { return true }
        return false
    }

    private var nonBlockingStatusMessage: String? {
        if let externalRouteErrorMessage = viewModel.externalRouteErrorMessage {
            return externalRouteErrorMessage
        }
        if hasNonBlockingLoadFailure, case let .failed(message) = viewModel.loadState {
            return message
        }
        return viewModel.operationErrorMessage
    }

    private var homeLoadingState: some View {
        VStack(spacing: AppTheme.spacing.md) {
            ProgressView()
            Text("正在加载任务")
                .font(AppTheme.typography.sized(15, weight: .medium))
                .foregroundStyle(AppTheme.colors.body.opacity(0.64))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 96)
        .accessibilityElement(children: .combine)
    }

    private var homeLoadFailureState: some View {
        VStack(spacing: AppTheme.spacing.md) {
            EmptyStateCard(
                title: "任务加载失败",
                message: "本地数据仍然保留，点击重试后会重新读取。",
                systemImage: "exclamationmark.arrow.triangle.2.circlepath",
                usesNeutralBackground: true
            )

            Button("重试") {
                Task { await viewModel.reload() }
            }
            .font(AppTheme.typography.sized(15, weight: .semibold))
        }
        .padding(.horizontal, AppTheme.spacing.xl)
        .padding(.top, 52)
    }

    private func homeStatusBanner(
        message: String,
        retriesLoad: Bool,
        retriesExternalRoute: Bool
    ) -> some View {
        HStack(spacing: AppTheme.spacing.sm) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(AppTheme.colors.body.opacity(0.72))

            Text(message)
                .font(AppTheme.typography.sized(13, weight: .medium))
                .foregroundStyle(AppTheme.colors.body.opacity(0.78))
                .frame(maxWidth: .infinity, alignment: .leading)

            if retriesLoad || retriesExternalRoute {
                Button("重试") {
                    if retriesLoad {
                        Task { await viewModel.reload() }
                    } else {
                        viewModel.retryExternalTaskRoute()
                    }
                }
                .font(AppTheme.typography.sized(13, weight: .semibold))
            } else {
                Button {
                    if viewModel.externalRouteErrorMessage != nil {
                        viewModel.clearExternalRouteFailure()
                    } else {
                        viewModel.dismissOperationError()
                    }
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

    /// Scroll to and briefly highlight a task row. Called from both the hot path
    /// (onReceive) and the cold-launch path (.task drain on ScrollViewReader).
    private func highlight(_ id: UUID, via proxy: ScrollViewProxy) {
        highlightedTaskID = id
        let presentationID = viewModel.timelineEntry(for: id)?.presentationID
        withAnimation {
            if let presentationID {
                proxy.scrollTo(presentationID, anchor: .center)
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            highlightedTaskID = nil
        }
    }

    private func requestExternalFocus(_ id: UUID, via proxy: ScrollViewProxy) {
        pendingFocusTaskID = id
        highlight(id, via: proxy)
        openPendingExternalFocusIfPossible()
    }

    private func openPendingExternalFocusIfPossible() {
        guard let itemID = pendingFocusTaskID,
              let entry = viewModel.timelineEntry(for: itemID)
        else { return }
        guard entry.isCompleted == false else {
            pendingFocusTaskID = nil
            return
        }
        onOpenTaskDetail(.todo(entry.itemID))
        pendingFocusTaskID = nil
    }

    private func completeTimelineEntry(_ entry: HomeTimelineEntry) {
        Task { @MainActor in
            await viewModel.waitForQuickChanges(for: entry.itemID)
            await viewModel.completeItem(entry.itemID)
        }
    }

    private var routinesModeContent: some View {
        RoutinesListContent(
            viewModel: routinesViewModel,
            isPresented: currentSurface == .routines,
            contentTopPadding: 0,
            contentBottomPadding: 104,
            showsCanvasBackground: false,
            taskDetailTransition: taskDetailTransition,
            onOpenTaskDetail: onOpenTaskDetail
        )
        .onScrollPhaseChange { _, phase in reportScrollInteraction(phase, routines: true) }
        .onDisappear { reportScrollInteraction(.idle, routines: true) }
    }

    private func reportScrollInteraction(_ phase: ScrollPhase, routines: Bool) {
        guard currentSurface == (routines ? .routines : .today) else { return }
        onInteractionChanged?(isRootSurfaceVisible && phase != .idle)
    }

    private func timelineList(_ timeline: TimelineContent) -> some View {
        VStack(spacing: 0) {
            if #unavailable(iOS 26.0), timeline.overdueCount > 0 {
                overdueSummaryButton(count: timeline.overdueCount)
                    .zIndex(2)
            }

            ZStack(alignment: .topLeading) {
                if #available(iOS 26.0, *) {
                    timelineScrollView(
                        timeline,
                        usesDateBar: true
                    )
                        .safeAreaBar(edge: .top, alignment: .leading, spacing: 0) {
                            VStack(spacing: 0) {
                                if timeline.overdueCount > 0 {
                                    overdueSummaryButton(count: timeline.overdueCount)
                                }
                                if let section = timeline.dateBarSection(for: timelineDateBarSelection.activeSectionID) {
                                    timelineDateBar(section, waveSequence: timeline.wave)
                                } else {
                                    emptyCompletionBar
                                }
                            }
                        }
                        .applySoftScrollEdgeTransition()
                } else {
                    timelineScrollView(
                        timeline,
                        usesDateBar: false
                    )
                        .applySoftScrollEdgeTransition()
                }
            }
            .coordinateSpace(name: HomeTimelineFocusCoordinateSpace.name)
            .onChange(of: timeline.sectionIDs, initial: true) { _, sectionIDs in
                var selection = timelineDateBarSelection
                selection.reconcile(sectionIDs: sectionIDs)
                guard selection != timelineDateBarSelection else { return }
                timelineDateBarSelection = selection
            }
        }
    }

    private func overdueSummaryButton(count: Int) -> some View {
        Button {
            HomeInteractionFeedback.selection()
            viewModel.presentOverdueSheet()
        } label: {
            HStack(spacing: AppTheme.spacing.xs) {
                Text("当前已逾期")
                    .font(AppTheme.typography.hierarchy(.supporting, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.body.opacity(0.86))

                Text(verbatim: String(count))
                    .font(AppTheme.typography.hierarchy(.supporting, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.colors.overdueAccent)
                    .contentTransition(reduceMotion ? .opacity : .numericText())
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeOverdueSummaryButtonStyle())
        .animation(timelineDateBarContentAnimation, value: count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("当前已逾期 \(count) 项")
        .accessibilityHint("打开逾期任务列表")
    }

    private func timelineScrollView(
        _ timeline: TimelineContent,
        usesDateBar: Bool
    ) -> some View {
        let waveSequence = timeline.wave
        let behavior = TodoDisclosureScrollBehavior(
            dateBarBottom: timelineDateBarBoundaryMaxY, bottomBarTop: bottomBarTop
        )
        @ViewBuilder func rows() -> some View {
            ForEach(timeline.sections) { section in
                Section {
                    timelineRows(section.entries, waveSequence: waveSequence, rowTransition: activeRowTransition)
                } header: {
                    timelineSectionHeader(section, timeline: timeline, usesDateBar: usesDateBar)
                }
            }
            Color.clear.frame(height: behavior.trailingSpace(viewport: timelineViewportSize.height))
        }

        return ScrollView {
            Group {
                // A single tall disclosure can dominate the lazy height estimate
                // for an entire short list. Lay out up to one screen of rows exactly.
                if usesDateBar && waveSequence.activeTaskIDs.count <= 16 {
                    VStack(alignment: .leading, spacing: 0) { rows() }
                        .scrollTargetLayout()
                } else {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: usesDateBar ? [] : [.sectionHeaders]) {
                        rows()
                    }
                    .scrollTargetLayout()
                }
            }
            // Keep the scroll extent alive while the viewport returns. Otherwise
            // the lazy stack can clamp the offset in one frame during collapse.
            .frame(minHeight: max(closing?.height ?? 0,
                                  timelineViewportSize.height + TodoDisclosureScrollBehavior.scrollReserve),
                   alignment: .top)
        }
        .modifier(TaskSwipeContainer())
        .scrollTargetBehavior(behavior)
        .onScrollGeometryChange(for: CGSize.self) { geometry in
            geometry.containerSize
        } action: { _, size in
            timelineViewportSize = size
        }
        .scrollPosition($timelinePosition)
        .onScrollGeometryChange(for: CGFloat?.self) { geometry in
            disclosure == nil && closing == nil ? TodoDisclosureScrollBehavior.compactRange(geometry) : nil
        } action: { _, range in
            if let range { compactScrollRange = range }
        }
        .onScrollGeometryChange(for: TodoDisclosureScrollBehavior.Return?.self) { geometry in
            guard disclosure != nil else { return nil }
            return TodoDisclosureScrollBehavior.collapseReturn(geometry, compactRange: compactScrollRange)
        } action: { _, target in
            collapseReturn = target
        }
        .onChange(of: appContext.router.scrollToTopRevision) { _, _ in
            guard currentSurface == .today else { return }
            withAnimation(reduceMotion ? nil : .smooth) { timelinePosition.scrollTo(edge: .top) }
        }
        .onScrollPhaseChange { _, phase in reportScrollInteraction(phase, routines: false) }
        .onDisappear { reportScrollInteraction(.idle, routines: false) }
        .defaultScrollAnchor(.top, for: .alignment)
        .scrollIndicators(.hidden)
        .safeAreaPadding(.top, 0)
        .safeAreaPadding(.bottom, behavior.bottomPadding(viewportBottom: timelineViewportBottom))
        .onGeometryChange(for: CGFloat.self) { proxy in
            // Measure the fixed scroll frame outside our own padding, not a moving row.
            proxy.frame(in: .global).maxY
        } action: { bottom in
            timelineViewportBottom = bottom
        }
    }

    @ViewBuilder
    private func timelineSectionHeader(
        _ section: HomeTimelineSection,
        timeline: TimelineContent,
        usesDateBar: Bool
    ) -> some View {
        if usesDateBar, section.id == timeline.sections.first?.id {
            EmptyView()
        } else if usesDateBar {
            timelineSectionHeaderLayout(section)
                .opacity(timelineDateBarSelection.activeSectionID == section.id ? 0 : 1)
                .accessibilityHidden(timelineDateBarSelection.activeSectionID == section.id)
                .onGeometryChange(for: Bool.self) { proxy in
                    guard timelineDateBarBoundaryMaxY > 0 else { return false }
                    return proxy.frame(in: .global).maxY <= timelineDateBarBoundaryMaxY + 0.5
                } action: { hasCrossedDateBar in
                    var selection = timelineDateBarSelection
                    selection.setCrossed(
                        hasCrossedDateBar,
                        sectionID: section.id,
                        sectionIDs: timeline.sectionIDs
                    )
                    guard selection != timelineDateBarSelection else { return }
                    if selection.activeSectionID != timelineDateBarSelection.activeSectionID {
                        onDateHeaderChanged?()
                    }
                    timelineDateBarSelection = selection
                }
        } else {
            timelineSectionHeader(section, timeline: timeline)
        }
    }

    private func timelineDateBar(_ section: HomeTimelineSection, waveSequence: HomeModeTimelineWaveSequence) -> some View {
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    timelineDateBarTitle(section, waveSequence: waveSequence)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        completionMenuSlot
                    }
                }
                .padding(.horizontal, timelineRowHorizontalInset)
                .padding(.vertical, AppTheme.spacing.xs)
            } else {
                HStack(spacing: AppTheme.spacing.sm) {
                    timelineDateBarTitle(section, waveSequence: waveSequence)

                    Spacer(minLength: AppTheme.spacing.sm)

                    completionMenuSlot
                }
                .padding(.horizontal, timelineRowHorizontalInset)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).maxY
        } action: { maxY in
            guard abs(maxY - timelineDateBarBoundaryMaxY) > 0.5 else { return }
            timelineDateBarBoundaryMaxY = maxY
        }
    }

    private func timelineDateBarTitle(
        _ section: HomeTimelineSection,
        waveSequence: HomeModeTimelineWaveSequence
    ) -> some View {
        HomeTimelineDateSectionHeaderContent(section: section)
            .accessibilityIdentifier("together.home.current-date")
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .animation(timelineDateBarContentAnimation, value: section.id)
            .homeModeTaskWave(progress: modeTaskRowsPresented ? 1 : 0)
            .animation(
                modeTaskRowAnimation(
                    index: waveSequence.dateHeaderIndex ?? 0,
                    taskCount: waveSequence.elementCount
                ),
                value: modeTaskRowsPresented
            )
    }

    private var emptyCompletionBar: some View {
        completionMenuSlot
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, timelineRowHorizontalInset)
    }

    // Reserve the date-bar slot without painting a second button under the morphing surface.
    private var completionMenuSlot: some View {
        HomeCompletionLabel(count: viewModel.completionCounts[.today])
            .hidden()
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                if !frame.isEmpty, frame != completionAnchor { completionAnchor = frame }
            }
            .frame(minHeight: 44)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func timelineSectionHeader(_ section: HomeTimelineSection, timeline: TimelineContent) -> some View {
        if section.id == timeline.sections.first?.id {
            let waveSequence = timeline.wave
            timelineSectionHeaderLayout(section)
                .homeModeTaskWave(progress: modeTaskRowsPresented ? 1 : 0)
                .animation(
                    modeTaskRowAnimation(
                        index: waveSequence.dateHeaderIndex ?? 0,
                        taskCount: waveSequence.elementCount
                    ),
                    value: modeTaskRowsPresented
                )
        } else {
            timelineSectionHeaderLayout(section)
        }
    }

    private var timelineDateBarContentAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.14)
            : .smooth(duration: 0.26, extraBounce: 0)
    }

    private func timelineSectionHeaderLayout(_ section: HomeTimelineSection) -> some View {
        HomeTimelineDateSectionHeader(section: section)
            .padding(.horizontal, timelineRowHorizontalInset)
            .padding(.vertical, AppTheme.hierarchy.spacing.related)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
    }

    private var timelineReorderingControl: some View {
        Button {
            HomeInteractionFeedback.selection()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                isTimelineReorderingActive = false
            }
        } label: {
            HStack(spacing: AppTheme.spacing.xs) {
                Image(systemName: "line.3.horizontal")
                    .font(AppTheme.typography.sized(12, weight: .bold))
                Text("完成排序")
                    .font(AppTheme.typography.sized(13, weight: .semibold))
            }
            .foregroundStyle(AppTheme.colors.sky)
            .padding(.horizontal, AppTheme.spacing.md)
            .padding(.vertical, AppTheme.spacing.xs)
            .background(
                Capsule(style: .continuous)
                    .fill(AppTheme.colors.sky.opacity(0.12))
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("退出任务排序模式")
    }

    private func discardDisclosure() {
        if let disclosure { viewModel.discardTimelineInteraction(disclosure) }
        disclosure = nil
        closing = nil
    }

    private func toggleInlineTask(_ entry: HomeTimelineEntry) {
        HomeInteractionFeedback.soft()
        if let disclosure {
            // Retire the opening ID anchor. Only move if the old viewport
            // would extend beyond the compact list, in the same transaction.
            var transaction = Transaction(animation: disclosureAnimation(opening: false))
            transaction.scrollContentOffsetAdjustmentBehavior = .disabled
            transaction.addAnimationCompletion(criteria: .removed) {
                if closing?.token == disclosure { closing = nil }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) {
                    viewModel.finishTimelineInteraction(disclosure)
                }
            }
            withTransaction(transaction) {
                self.disclosure = nil
                timelinePosition = ScrollPosition(idType: String.self)
                if let collapseReturn {
                    closing = (disclosure, collapseReturn.minimumHeight)
                    if collapseReturn.targetY == 0 {
                        timelinePosition.scrollTo(edge: .top)
                    } else {
                        timelinePosition.scrollTo(y: collapseReturn.targetY)
                    }
                }
            }
        } else {
            onReadTask?()
            withAnimation(disclosureAnimation(opening: true)) {
                closing = nil
                disclosure = viewModel.holdTimelinePosition(for: entry.id)
                timelinePosition.scrollTo(id: entry.presentationID, anchor: .bottom)
            }
        }
    }

    private func timelineRows(
        _ entries: [HomeTimelineEntry],
        waveSequence: HomeModeTimelineWaveSequence,
        rowTransition: AnyTransition? = nil
    ) -> some View {
        ForEach(entries.enumerated(), id: \.element.presentationID) { index, entry in
            let expanded = expandedTimelineID == entry.id && !viewModel.isBatchSelecting
            let outside = expandedTimelineID != nil && !expanded && !viewModel.isBatchSelecting
            let draft = expanded ? viewModel.timelineDraft(for: entry.id) : nil
            let updating = viewModel.isUpdatingTimelineItem(entry.id)
            let item = viewModel.item(for: entry.id)
            VStack(alignment: .leading, spacing: 0) {
                timelineRow(entry: entry, draft: draft, isFollowed: item?.isFollowed == true)
                TodoQuickActions(entry: entry, draft: draft, viewModel: viewModel) { change in
                    viewModel.submitQuickChange(change, for: entry.id)
                }
            }
            .modifier(SubtaskFeedback(
                subtasks: draft?.subtasks ?? [],
                availableSize: CGSize(
                    width: timelineViewportSize.width - (item?.isFollowed == true ? 34 : 0)
                        - (draft?.isUrgent == true ? (item?.isFollowed == true ? 35 : 23) : 0),
                    height: timelineViewportSize.height
                ),
                isVisible: isRootSurfaceVisible && currentSurface == .today && !isScreenshotPeekPresented
            ))
            .disabled(viewModel.isUpdatingTaskFollow(entry.id))
            .modifier(
                TaskRowSwipeActions(
                    id: entry.id,
                    isEnabled: !updating && !entry.isCompleted && !viewModel.isBatchSelecting
                        && expandedTimelineID == nil && !deletingTaskIDs.contains(entry.id),
                    canDelete: viewModel.canDeleteItem(entry.itemID),
                    snoozeTitle: viewModel.primarySnoozeTitle,
                    snoozeAccessibilityTitle: viewModel.primarySnoozeAccessibilityTitle,
                    onSnooze: {
                        HomeInteractionFeedback.selection()
                        Task { await viewModel.snoozeItem(entry.itemID) }
                    },
                    onDelete: { requestTaskDeletion(entry.itemID) },
                    attributes: swipeAttributes(for: item, urgent: entry.isUrgent)
                )
            )
            .contextMenu {
                if !updating, !viewModel.isBatchSelecting, viewModel.canBeginDateArrangement(entry.itemID) {
                    Button {
                        HomeInteractionFeedback.selection()
                        viewModel.beginDateArrangement(from: entry.itemID)
                    } label: {
                        Label("安排到多个日期", systemImage: "calendar.badge.plus")
                    }
                }
                if !updating, !viewModel.isBatchSelecting, !entry.isCompleted {
                    if viewModel.canBeginBatchSelection(entry.itemID) {
                        Button {
                            HomeInteractionFeedback.selection()
                            viewModel.beginBatchSelection(from: entry.itemID)
                        } label: {
                            Label("批量选择", systemImage: "checkmark.circle")
                        }
                    }

                    Button {
                        HomeInteractionFeedback.selection()
                        Task { await viewModel.snoozeItemToTomorrow(entry.itemID) }
                    } label: {
                        Label("推迟到明天", systemImage: "calendar.badge.clock")
                    }

                    if viewModel.isFriday {
                        Button {
                            HomeInteractionFeedback.selection()
                            Task { await viewModel.snoozeItemToNextMonday(entry.itemID) }
                        } label: {
                            Label("推迟到下周一", systemImage: "calendar.badge.clock")
                        }
                    }

                    Button {
                        HomeInteractionFeedback.selection()
                        Task { await viewModel.convertItemToPeriodicTask(entry.itemID) }
                    } label: {
                        Label("转为定期任务", systemImage: "arrow.triangle.2.circlepath")
                    }

                    if viewModel.canDeleteItem(entry.itemID) {
                        Button(role: .destructive) {
                            requestTaskDeletion(entry.itemID)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            }
            .padding(.horizontal, TodoInlineLayout.edgeInset)
            .padding(.vertical, expanded ? TodoInlineLayout.verticalInset : 0)
            .modifier(TodoInlineSurface(expanded: expanded, taskID: entry.itemID, transition: taskDetailTransition))
            .padding(.horizontal, timelineRowHorizontalInset - TodoInlineLayout.edgeInset)
            .padding(.top, expanded && index > 0 ? 10 : timelineRowVerticalInset)
            .padding(.bottom, expanded && index + 1 < entries.count ? 12 : timelineRowVerticalInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(!outside)
            .accessibilityHidden(outside)
            .overlay {
                if outside {
                    // Consume the first tap anywhere in a different row, including
                    // its checkbox, screenshot and whitespace, without blocking drags.
                    Button {
                        guard expandedTimelineID != nil else { return }
                        toggleInlineTask(entry)
                    } label: {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(TaskRowTapStyle())
                    .accessibilityLabel("收起当前任务")
                    .accessibilityIdentifier("together.todo.dismiss")
                    .transition(.identity)
                }
            }
            .id(entry.presentationID)
            .insertedListItemMotion(
                isInserted: viewModel.isAnimatingInsertion(for: entry.itemID),
                onAnimationCompleted: {
                    viewModel.completeInsertionAnimation(for: entry.itemID)
                }
            )
            .applyTransition(
                rowTransition,
                removal: deletingTaskIDs.contains(entry.itemID)
                    ? taskRemovalTransition
                    : .opacity
            )
            .homeModeTaskWave(progress: modeTaskRowsPresented ? 1 : 0)
            .animation(
                modeTaskRowAnimation(
                    index: waveSequence.taskIndex(for: entry.itemID) ?? index,
                    taskCount: waveSequence.elementCount
                ),
                value: modeTaskRowsPresented
            )
        }
    }

    private func swipeAttributes(for item: Item?, urgent: Bool) -> TaskRowSwipeActions.Attributes? {
        guard let item, item.repeatRule == nil, !item.isArchived, !item.isDraft,
              item.status != .completed, item.completedAt == nil else { return nil }
        let id = item.id
        let followed = item.isFollowed
        return .init(
            urgent: urgent, followed: followed,
            holdUrgentPosition: { [viewModel] in
                guard let token = viewModel.holdTimelinePosition(for: id) else { return nil }
                return { viewModel.finishTimelineInteraction(token) }
            },
            toggleUrgent: {
                HomeInteractionFeedback.selection()
                viewModel.submitQuickChange(.urgent(!urgent), for: id)
            },
            toggleFollow: {
                HomeInteractionFeedback.selection()
                Task { await viewModel.setTaskFollowed(id, isFollowed: !followed) }
            }
        )
    }

    private func timelineRow(entry: HomeTimelineEntry, draft: TaskDraft?, isFollowed: Bool) -> some View {
        HomeTimelineRow(
            entry: entry,
            isAnimatingCompletion: viewModel.isAnimatingCompletion(for: entry.itemID, on: viewModel.selectedDate),
            isAnimatingReopening: viewModel.isAnimatingReopening(for: entry.itemID, on: viewModel.selectedDate),
            isDetailPresented: false,
            isDetailExpanded: false,
            isUrgent: draft?.isUrgent ?? entry.isUrgent,
            isFollowed: isFollowed,
            expandedTitle: entry.title,
            expandedNotes: entry.notes,
            isEditingNotes: false,
            motion: .compact,
            requestsInitialTitleFocus: false,
            isBatchSelecting: viewModel.isBatchSelecting,
            isBatchSelectable: viewModel.canBatchSelect(entry.itemID),
            isBatchSelected: viewModel.batchSelectedItemIDs.contains(entry.itemID),
            onEditTask: draft == nil ? nil : {
                Task { @MainActor in
                    await viewModel.waitForQuickChanges(for: entry.id)
                    guard expandedTimelineID == entry.id, isRootSurfaceVisible else { return }
                    onOpenTaskDetail(.todo(entry.id))
                }
            },
            onClearUrgency: {
                HomeInteractionFeedback.selection()
                guard let token = viewModel.clearTitleUrgency(entry.itemID) else { return }
                // A collapsed row can reorder as soon as the flag is gone.
                // Reopening it replaces this token and keeps its place.
                let duration = reduceMotion ? 0.12 : TaskSwipeMotion.departureDuration
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(duration))
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) {
                        viewModel.finishTimelineInteraction(token)
                    }
                }
            },
            onUnfollow: {
                HomeInteractionFeedback.selection()
                Task { await viewModel.setTaskFollowed(entry.itemID, isFollowed: false) }
            },
            onToggleCompletion: {
                if viewModel.isBatchSelecting {
                    HomeInteractionFeedback.selection()
                    viewModel.toggleBatchSelection(entry.itemID)
                    return
                }
                entry.isCompleted
                    ? HomeInteractionFeedback.selection()
                    : HomeInteractionFeedback.completion()
                completeTimelineEntry(entry)
            },
            onOpenDetail: {
                if viewModel.isBatchSelecting {
                    HomeInteractionFeedback.selection()
                    viewModel.toggleBatchSelection(entry.itemID)
                } else {
                    toggleInlineTask(entry)
                }
            },
            onUpdateTitle: viewModel.updateDraftTitle,
            onUpdateNotes: viewModel.updateDraftNotes,
            onBeginNoteEditing: {},
            onEndNoteEditing: {},
            onInlineFocus: { _ in }
        )
    }

    private func requestTaskDeletion(_ itemID: UUID) {
        guard deletingTaskIDs.insert(itemID).inserted else { return }
        HomeInteractionFeedback.delete()
        Task { @MainActor in
            defer { deletingTaskIDs.remove(itemID) }
            await viewModel.deleteItem(
                itemID,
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

    private var emptyTimelineSection: some View {
        VStack(spacing: AppTheme.spacing.xl) {
            VStack(spacing: AppTheme.spacing.md) {
                Image("EmptyCalendar")
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 120, height: 120)
                    .accessibilityHidden(true)

                Text("暂无待办")
                    .font(AppTheme.typography.sized(17, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.body.opacity(0.6))

                Text("点加号新建待办，也可以通过系统分享添加截图")
                    .font(AppTheme.typography.sized(14, weight: .medium))
                    .foregroundStyle(AppTheme.colors.body.opacity(0.38))
            }

            Button(action: onCreateTask) {
                HStack(spacing: AppTheme.spacing.xs) {
                    Image(systemName: "plus")
                        .font(AppTheme.typography.sized(14, weight: .semibold))

                    Text("新建任务")
                        .font(AppTheme.typography.sized(15, weight: .semibold))
                }
                .foregroundStyle(AppTheme.colors.title)
                .padding(.horizontal, AppTheme.spacing.lg)
                .padding(.vertical, AppTheme.spacing.md)
                .background(
                    Capsule(style: .continuous)
                        .fill(AppTheme.colors.surfaceElevated)
                )
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private func modeTaskRowAnimation(index: Int, taskCount: Int) -> Animation {
        HomeModeTaskTransitionTiming.animation(
            index: index, elementCount: taskCount, isPresented: modeTaskRowsPresented, reduceMotion: reduceMotion
        )
    }

    private var timelineTransition: AnyTransition {
        .opacity
    }

    private var activeRowTransition: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: VerticalMotionModifier(offsetY: -34, scale: 0.985, opacity: 0),
                identity: VerticalMotionModifier(offsetY: 0, scale: 1, opacity: 1)
            ),
            removal: .opacity
        )
    }

}

#if DEBUG
#Preview("Home Default") {
    makeHomePreview()
}

#Preview("Home No Overdue Capsule") {
    makeHomePreview(selectedDateOffset: 1)
}

#Preview("Home Empty State") {
    makeHomePreview(selectedDateOffset: 14)
}

@MainActor
private func makeHomePreview(selectedDateOffset: Int? = nil) -> some View {
    let context = AppContext.makeBootstrappedContext()
    if let selectedDateOffset {
        context.homeViewModel.selectDate(
            Calendar.current.date(byAdding: .day, value: selectedDateOffset, to: MockDataFactory.now) ?? MockDataFactory.now
        )
    }

    return HomePreviewContainer(context: context)
}

private struct HomePreviewContainer: View {
    let context: AppContext
    @State private var isCompletionMenuPresented = false
    @Namespace private var taskDetailTransition

    var body: some View {
        HomeView(
            viewModel: context.homeViewModel,
            routinesViewModel: context.routinesViewModel,
            isCompletionMenuPresented: $isCompletionMenuPresented,
            completionMenuDismissRevision: 0,
            completionTransition: taskDetailTransition,
            onExecutionReviewTapped: {},
            onCreateTask: {},
            taskDetailTransition: taskDetailTransition,
            onOpenTaskDetail: { _ in },
            onCompletedRecordsTapped: { _ in }
        )
        .environment(HomeCompletionFeedback())
    }
}
#endif

enum HomeInlineTaskLayoutMetrics {
    static let actionSlotWidth: CGFloat = 40
    static let checkboxSize: CGFloat = 28
    static let titleGap: CGFloat = AppTheme.spacing.md
    static let titleLeadingInset: CGFloat = actionSlotWidth + titleGap
    static let rowMinHeight: CGFloat = 44
    static let compactRowMinHeight: CGFloat = 32
    static let detailVerticalSpacing: CGFloat = 0
    static let subtaskSpacing: CGFloat = 3
    static let taskTitleLeadingInset: CGFloat = checkboxSize + AppTheme.spacing.sm
    static let attributeLeadingInset: CGFloat = taskTitleLeadingInset
    /// The 20pt subtask mark is centered inside a 28pt action slot, so its
    /// visible left edge begins 4pt inside the detail content.
    static let expandedAttributeLeadingInset: CGFloat = 4
    static let attributeSpacing: CGFloat = 18
    static let attributeMinHeight: CGFloat = TaskAttributeToolbarMetrics.rowHeight
    static let attributeHorizontalPadding: CGFloat = 2
    static let attributeIconSize: CGFloat = 14
    static let attributeIconWidth: CGFloat = 16
    static let attributeTextSize: CGFloat = 14
    /// The shared title identity rests 12pt above its compact origin. Pull the
    /// disclosure upward far enough to preserve the compact stack's 4pt visual
    /// gap between the expanded title and the first detail row.
    static let detailTitleOverlap: CGFloat = 20
    static let detailTopPadding: CGFloat = 0
    static let attributeTopOverlap: CGFloat = 6
    static let detailBottomPadding: CGFloat = 0
    static let lifecycleInlineHeight: CGFloat = 28
    static let creationActionHeight: CGFloat = 44

    static func estimatedDetailHeight(
        subtaskCount: Int,
        showsAddNote: Bool = true,
        note: String? = nil,
        includesCreationActions: Bool = false
    ) -> CGFloat {
        let leadingRowCount = showsAddNote ? 1 : 0
        let rowCount = max(subtaskCount + leadingRowCount + 2, 1)
        let compactRows = CGFloat(leadingRowCount + 1) * compactRowMinHeight
        let subtaskRows = CGFloat(subtaskCount) * rowMinHeight
        let noteHeight: CGFloat = if let note, note.isEmpty == false {
            estimatedNoteHeight(note)
        } else {
            0
        }
        let rowHeights = compactRows + subtaskRows + attributeMinHeight + noteHeight
        let spacings = CGFloat(max(rowCount - 1, 0)) * detailVerticalSpacing
        let subtaskSpacings = CGFloat(max(subtaskCount - 1, 0)) * subtaskSpacing
        return detailTopPadding
            + rowHeights
            + spacings
            + subtaskSpacings
            - attributeTopOverlap
            + lifecycleInlineHeight
            + (includesCreationActions ? creationActionHeight + AppTheme.spacing.sm : 0)
            + detailVerticalSpacing
            + detailBottomPadding
    }

    private static func estimatedNoteHeight(_ note: String) -> CGFloat {
        let explicitLines = max(1, note.split(separator: "\n", omittingEmptySubsequences: false).count)
        let wrappedLines = max(1, Int(ceil(Double(note.count) / 24)))
        return min(CGFloat(max(explicitLines, wrappedLines)) * 20, 260)
    }
}

enum HomeInlineFocusTarget: Hashable {
    case title
    case notes
    case newSubtask
    case subtask(UUID)

    func anchorID(for itemID: UUID) -> String {
        switch self {
        case .title:
            return "inline-title-\(itemID.uuidString)"
        case .notes:
            return "inline-notes-\(itemID.uuidString)"
        case .newSubtask:
            return "inline-new-subtask-\(itemID.uuidString)"
        case .subtask(let subtaskID):
            return "inline-subtask-\(itemID.uuidString)-\(subtaskID.uuidString)"
        }
    }

    var scrollAnchor: UnitPoint {
        .center
    }
}

enum HomeTimelineSubtitleText {
    static func propertyText(for entry: HomeTimelineEntry) -> String {
        var components: [String] = []
        if entry.timeText.isEmpty == false {
            components.append(entry.timeText)
        }

        if entry.reminderText.isEmpty == false {
            components.append(entry.reminderText)
        }

        if entry.subtasks.isEmpty == false {
            components.append("子任务 \(entry.subtaskCompletedCount)/\(entry.subtasks.count)")
        }

        return components.joined(separator: " · ")
    }

    static func text(for entry: HomeTimelineEntry) -> String {
        let properties = propertyText(for: entry)
        return properties
    }
}

struct HomeTimelineRowDisplayText: Equatable {
    let note: String?
    let summary: String?

    var primarySubtitle: String { note ?? summary ?? "" }
    var propertyText: String? { note == nil ? nil : summary }

    init(notes: String?, properties: String, expanded: Bool) {
        let trimmed = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        note = trimmed?.isEmpty == false ? trimmed : nil
        summary = expanded || properties.isEmpty ? nil : properties
    }

    static func text(for entry: HomeTimelineEntry) -> HomeTimelineRowDisplayText {
        text(for: entry, notes: entry.notes)
    }

    static func text(for entry: HomeTimelineEntry, notes: String?, expanded: Bool = false) -> HomeTimelineRowDisplayText {
        HomeTimelineRowDisplayText(
            notes: notes,
            properties: HomeTimelineSubtitleText.propertyText(for: entry),
            expanded: expanded
        )
    }
}

struct TaskSharedElementVisual: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    let element: TaskSharedElement
    let content: TaskSharedIdentityContent
    var titleLineLimit: Int? = 2
    var noteLineLimit: Int? = nil
    var noteFontSize: CGFloat = 15
    var usesTaskFocusText = false
    var fillsAvailableWidth = true

    @ViewBuilder
    var body: some View {
        switch element {
        case .completion:
            completionMark
        case .title:
            Text(content.title)
                .font(AppTheme.typography.hierarchy(.primary, weight: .semibold))
                .foregroundStyle(titleColor)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : titleLineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: fillsAvailableWidth ? .infinity : nil, alignment: .leading)
        case .note:
            if let note = content.note {
                Text(note)
                    .font(AppTheme.typography.scaled(noteFontSize, weight: .medium, relativeTo: .subheadline))
                    .foregroundStyle(subtitleColor)
                    .lineLimit(noteLineLimit)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .progress:
            if content.totalSubtaskCount > 0 {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .strokeBorder(AppTheme.colors.body.opacity(0.16), lineWidth: 2.2)
                        Circle()
                            .inset(by: 1.1)
                            .trim(from: 0, to: progressFraction)
                            .stroke(
                                AppTheme.colors.sky,
                                style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 17, height: 17)

                    Text("\(content.completedSubtaskCount)/\(content.totalSubtaskCount)")
                        .font(AppTheme.typography.scaled(14, weight: .medium, relativeTo: .subheadline))
                        .fontDesign(.rounded)
                }
                .foregroundStyle(subtitleColor)
                .fixedSize()
            }
        case .time:
            if let timeSummary = content.timeSummary {
                attributeToken(icon: "clock", text: timeSummary, color: subtitleColor)
            }
        case .reminder:
            if let reminderSummary = content.reminderSummary {
                attributeToken(icon: "bell", text: reminderSummary, color: subtitleColor)
            }
        case .urgent:
            if content.isUrgent, content.isCompleted == false {
                attributeToken(icon: "flag.fill", text: "", color: AppTheme.colors.coral)
            }
        }
    }

    private var completionMark: some View {
        TaskCompletionMark(isChecked: content.isCompleted)
    }

    private func attributeToken(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(AppTheme.typography.scaled(14, weight: .medium, relativeTo: .subheadline))
                .frame(width: 16)
            if text.isEmpty == false {
                Text(text)
                    .font(AppTheme.typography.scaled(14, weight: .medium, relativeTo: .subheadline))
                    .fontDesign(.rounded)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(color)
        .fixedSize()
    }

    private var progressFraction: CGFloat {
        guard content.totalSubtaskCount > 0 else { return 0 }
        return CGFloat(content.completedSubtaskCount) / CGFloat(content.totalSubtaskCount)
    }

    private var subtitleColor: Color {
        if usesTaskFocusText, colorScheme == .light, content.isMuted == false {
            return AppTheme.colors.taskFocusBody
        }
        return AppTheme.colors.body.opacity(content.isMuted ? 0.4 : 0.74)
    }

    private var titleColor: Color {
        if usesTaskFocusText, colorScheme == .light, content.isMuted == false {
            return AppTheme.colors.taskFocusTitle
        }
        return content.isMuted ? AppTheme.colors.body.opacity(0.45) : AppTheme.colors.title
    }
}

struct HomeTimelineDateBarSelection: Equatable {
    private(set) var crossedSectionIDs: Set<String> = []
    private(set) var activeSectionID: String?

    mutating func reconcile(sectionIDs: [String]) {
        crossedSectionIDs.formIntersection(sectionIDs)
        activeSectionID = sectionIDs.last(where: crossedSectionIDs.contains)
            ?? sectionIDs.first
    }

    mutating func setCrossed(
        _ hasCrossed: Bool,
        sectionID: String,
        sectionIDs: [String]
    ) {
        guard sectionIDs.contains(sectionID) else { return }
        if hasCrossed {
            crossedSectionIDs.insert(sectionID)
        } else {
            crossedSectionIDs.remove(sectionID)
        }
        reconcile(sectionIDs: sectionIDs)
    }
}

private struct HomeTimelineDateSectionHeaderContent: View {
    let section: HomeTimelineSection

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.hierarchy.spacing.related) {
            Text(section.title)
                .font(AppTheme.typography.hierarchy(.title, weight: .semibold))
                .fontDesign(.rounded)
                .foregroundStyle(AppTheme.colors.title)
                .lineLimit(1)

            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(section.context)·")

                Text(verbatim: "\(section.count)")
                    .contentTransition(.numericText(value: Double(section.count)))
                    .animation(.snappy(duration: 0.22), value: section.count)

                Text("项")
            }
            .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
            .fontDesign(.rounded)
            .foregroundStyle(AppTheme.colors.title)
            .lineLimit(1)
        }
        .frame(minHeight: 28, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct HomeTimelineDateSectionHeader: View {
    let section: HomeTimelineSection

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            HomeTimelineDateSectionHeaderContent(section: section)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }
}

private enum HomeTimelineFocusCoordinateSpace {
    static let name = "home-timeline-focus"
}

private struct HomeTimelineRowShell<Symbol: View, Content: View>: View {
    let symbol: Symbol
    let content: Content

    init(
        @ViewBuilder symbol: () -> Symbol,
        @ViewBuilder content: () -> Content
    ) {
        self.symbol = symbol()
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .taskTitleCenter, spacing: AppTheme.spacing.sm) {
            symbol
                .alignmentGuide(.taskTitleCenter) { dimensions in
                    dimensions[VerticalAlignment.center]
                }
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TitleBadgeCenter: PreferenceKey {
    static var defaultValue: Anchor<CGPoint>? { nil }

    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
        value = nextValue() ?? value
    }
}

struct HomeTimelineRow: View {
    @Environment(\.subtaskPresentation) private var subtaskProgress
    @Environment(\.swipeFlagTarget) private var swipeFlagTarget
    @Environment(\.swipeFollowTarget) private var swipeFollowTarget
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.taskMorphBackgroundTextOpacity) private var backgroundTextOpacity
    let entry: HomeTimelineEntry
    let isAnimatingCompletion: Bool
    let isAnimatingReopening: Bool
    let isDetailPresented: Bool
    let isDetailExpanded: Bool
    let isUrgent: Bool
    let isFollowed: Bool
    let expandedTitle: String
    let expandedNotes: String?
    let isEditingNotes: Bool
    let motion: TaskExpansionMotion
    let requestsInitialTitleFocus: Bool
    let isBatchSelecting: Bool
    let isBatchSelectable: Bool
    let isBatchSelected: Bool
    let onEditTask: (() -> Void)?
    let onClearUrgency: (() -> Void)?
    let onUnfollow: (() -> Void)?
    let inputCommitRequestRevision: UInt
    let onToggleCompletion: () -> Void
    let onOpenDetail: () -> Void
    let onUpdateTitle: (String) -> Void
    let onUpdateNotes: (String) -> Void
    let onBeginNoteEditing: () -> Void
    let onEndNoteEditing: () -> Void
    let onInlineFocus: (HomeInlineFocusTarget) -> Void
    @FocusState private var isTitleFocused: Bool
    @FocusState private var isNotesFocused: Bool
    @AccessibilityFocusState private var isTitleAccessibilityFocused: Bool
    @State private var titleDraft = ""
    @State private var notesDraft = ""
    @State private var isEditingTitle = false
    @State private var isCommittingTitle = false
    @State private var isCommittingNotes = false
    @State private var didRequestInitialTitleFocus = false
    @State private var keepsFlagSlot = false
    @State private var keepsFollowSlot = false

    init(
        entry: HomeTimelineEntry,
        isAnimatingCompletion: Bool,
        isAnimatingReopening: Bool,
        isDetailPresented: Bool,
        isDetailExpanded: Bool,
        isUrgent: Bool,
        isFollowed: Bool,
        expandedTitle: String,
        expandedNotes: String?,
        isEditingNotes: Bool,
        motion: TaskExpansionMotion,
        requestsInitialTitleFocus: Bool,
        isBatchSelecting: Bool = false,
        isBatchSelectable: Bool = false,
        isBatchSelected: Bool = false,
        onEditTask: (() -> Void)? = nil,
        onClearUrgency: (() -> Void)? = nil,
        onUnfollow: (() -> Void)? = nil,
        inputCommitRequestRevision: UInt = 0,
        onToggleCompletion: @escaping () -> Void,
        onOpenDetail: @escaping () -> Void,
        onUpdateTitle: @escaping (String) -> Void,
        onUpdateNotes: @escaping (String) -> Void,
        onBeginNoteEditing: @escaping () -> Void,
        onEndNoteEditing: @escaping () -> Void,
        onInlineFocus: @escaping (HomeInlineFocusTarget) -> Void
    ) {
        self.entry = entry
        self.isAnimatingCompletion = isAnimatingCompletion
        self.isAnimatingReopening = isAnimatingReopening
        self.isDetailPresented = isDetailPresented
        self.isDetailExpanded = isDetailExpanded
        self.isUrgent = isUrgent
        self.isFollowed = isFollowed
        self.expandedTitle = expandedTitle
        self.expandedNotes = expandedNotes
        self.isEditingNotes = isEditingNotes
        self.motion = motion
        self.requestsInitialTitleFocus = requestsInitialTitleFocus
        self.isBatchSelecting = isBatchSelecting
        self.isBatchSelectable = isBatchSelectable
        self.isBatchSelected = isBatchSelected
        self.onEditTask = onEditTask
        self.onClearUrgency = onClearUrgency
        self.onUnfollow = onUnfollow
        self.inputCommitRequestRevision = inputCommitRequestRevision
        self.onToggleCompletion = onToggleCompletion
        self.onOpenDetail = onOpenDetail
        self.onUpdateTitle = onUpdateTitle
        self.onUpdateNotes = onUpdateNotes
        self.onBeginNoteEditing = onBeginNoteEditing
        self.onEndNoteEditing = onEndNoteEditing
        self.onInlineFocus = onInlineFocus
        _titleDraft = State(initialValue: expandedTitle)
        _notesDraft = State(initialValue: expandedNotes ?? "")
        _keepsFlagSlot = State(initialValue: isUrgent)
        _keepsFollowSlot = State(initialValue: isFollowed)
        _isEditingTitle = State(
            initialValue: requestsInitialTitleFocus && isDetailPresented
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HomeTimelineRowShell {
                Button(action: onToggleCompletion) {
                    Group {
                        if isBatchSelecting {
                            Image(systemName: isBatchSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 24, weight: .regular))
                                .foregroundStyle(
                                    isBatchSelected
                                        ? AppTheme.colors.selectionTint
                                        : AppTheme.colors.bodySecondary
                                )
                        } else {
                            TaskCompletionMark(
                                isChecked: (entry.isCompleted || isAnimatingCompletion) && !isAnimatingReopening
                            )
                        }
                    }
                    .frame(width: 44, height: 44)
                }
                .padding(.horizontal, -8)
                .buttonStyle(.plain)
                .contentShape(Rectangle())
                .disabled(isBatchSelecting && !isBatchSelectable)
                .accessibilityLabel(
                    isBatchSelecting
                        ? (isBatchSelected ? "取消选择\(entry.title)" : "选择\(entry.title)")
                        : (entry.isCompleted ? "恢复\(entry.title)" : "完成\(entry.title)")
                )
            } content: {
                HStack(alignment: onEditTask == nil ? .center : .taskTitleCenter,
                       spacing: AppTheme.hierarchy.spacing.related) {
                    titleContent
                    if let onEditTask {
                        if let subtaskProgress, !subtaskProgress.belowTitle {
                            SubtaskProgressView(progress: subtaskProgress)
                                .alignmentGuide(.taskTitleCenter) { $0[VerticalAlignment.center] }
                        }
                        Button(action: onEditTask) {
                            TaskAttributeLabel(
                                title: "编辑", isConfigured: true, actionIcon: .edit,
                                usesContinuousCapsule: true, horizontalPadding: 10,
                                isFocusForeground: true, usesLightweightBackground: true
                            )
                        }
                        .buttonStyle(TaskMorphAttributeButtonStyle())
                        .fixedSize()
                        .accessibilityLabel("编辑")
                        .accessibilityHint("打开完整详情，编辑标题、备注和子任务")
                        .accessibilityIdentifier("together.todo.edit")
                        .alignmentGuide(.taskTitleCenter) { $0[VerticalAlignment.center] }
                    } else if !isBatchSelecting {
                        TaskScreenshotButton(taskID: entry.itemID)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scaleEffect(motion.identityScale, anchor: .topLeading)
            .offset(x: motion.identityOffsetX, y: motion.identityOffsetY)
        }
        .opacity(isBatchSelecting && !isBatchSelectable ? 0.5 : 1)
        .onAppear {
            titleDraft = expandedTitle
            notesDraft = expandedNotes ?? ""
        }
        .task {
            guard requestsInitialTitleFocus,
                  didRequestInitialTitleFocus == false
            else { return }
            didRequestInitialTitleFocus = true
            await Task.yield()
            guard Task.isCancelled == false, isDetailPresented else { return }
            onInlineFocus(.title)
            isTitleFocused = true
        }
        .onChange(of: inputCommitRequestRevision) { _, revision in
            guard revision > 0 else { return }
            commitTitleAfterFocusUpdate()
            commitNotesAfterFocusUpdate()
        }
        .onChange(of: expandedTitle) { _, title in
            guard isTitleFocused == false, isEditingTitle == false else { return }
            titleDraft = title
        }
        .onChange(of: expandedNotes) { _, notes in
            guard isNotesFocused == false, isEditingNotes == false else { return }
            notesDraft = notes ?? ""
        }
        .onChange(of: isEditingNotes) { _, isEditing in
            if isEditing {
                notesDraft = expandedNotes ?? ""
                onInlineFocus(.notes)
                Task { @MainActor in
                    await Task.yield()
                    isNotesFocused = true
                }
            } else {
                isNotesFocused = false
            }
        }
        .onChange(of: isDetailExpanded) { _, isExpanded in
            guard isExpanded == false, isEditingNotes || isNotesFocused else { return }
            commitNotesAfterFocusUpdate()
        }
        .onChange(of: isDetailPresented) { _, isPresented in
            guard isPresented == false else { return }
            isEditingTitle = false
            isCommittingTitle = false
            isTitleFocused = false
            isCommittingNotes = false
            isNotesFocused = false
            onEndNoteEditing()
            Task { @MainActor in
                await Task.yield()
                isTitleAccessibilityFocused = true
            }
        }
    }

    private var displaySubtitle: String {
        rowDisplayText.primarySubtitle
    }

    private var displayPropertyText: String? {
        rowDisplayText.propertyText
    }

    private var rowDisplayText: HomeTimelineRowDisplayText {
        HomeTimelineRowDisplayText.text(for: entry, notes: visibleNotes, expanded: onEditTask != nil)
    }

    private var visibleNotes: String? {
        isDetailPresented ? expandedNotes : entry.notes
    }

    private var showsSubtitle: Bool {
        displaySubtitle.isEmpty == false || (isDetailPresented && isEditingNotes)
    }

    private var titleContent: some View {
        titleStack
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay {
                if entry.isCompleted == false {
                    Button {
                        if isDetailPresented {
                            beginTitleEditing()
                        } else {
                            onOpenDetail()
                        }
                    } label: {
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(TaskRowTapStyle())
                    .allowsHitTesting(isEditingTitle == false && isEditingNotes == false && (!isBatchSelecting || isBatchSelectable))
                    .disabled(isBatchSelecting && !isBatchSelectable)
                    .accessibilityFocused($isTitleAccessibilityFocused)
                    .accessibilityLabel(
                        isBatchSelecting
                            ? (isBatchSelected ? "取消选择\(entry.title)" : "选择\(entry.title)")
                            : (isDetailPresented ? "编辑任务标题" : (onEditTask == nil ? "展开任务" : "收起任务"))
                    )
                }
            }
            // One hit strip above the disclosure button. When both badges
            // are present their 44pt targets meet between the two glyphs.
            .overlayPreferenceValue(TitleBadgeCenter.self) { center in
                if let center, !isBatchSelecting, swipeFlagTarget == nil, swipeFollowTarget == nil {
                    GeometryReader { proxy in
                        let point = proxy[center]
                        let x = layoutDirection == .rightToLeft ? proxy.size.width - point.x : point.x
                        HStack(spacing: 0) {
                            if showsFlag, let onClearUrgency {
                                badgeButton("取消紧急", id: "together.todo.titleClearUrgency",
                                            active: isUrgent, action: onClearUrgency)
                            }
                            if showsBall, let onUnfollow {
                                badgeButton("取消关注", id: "together.todo.titleUnfollow",
                                            active: isFollowed, action: onUnfollow)
                            }
                        }
                        .fixedSize()
                        // Center the seam in the gap, not over the larger ball.
                        .position(x: x - (showsFlag && showsBall ? TaskSwipeMotion.badgeCenterCorrection : 0),
                                  y: point.y)
                    }
                }
            }
    }

    private func badgeButton(_ label: String, id: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            if active { action() }
        } label: {
            Color.clear.frame(width: TaskSwipeMotion.hit, height: TaskSwipeMotion.hit)
        }
        .buttonStyle(TaskRowTapStyle())
        .accessibilityLabel(label)
        .accessibilityHint("不改变任务的展开或收起状态")
        .accessibilityIdentifier(id)
        .accessibilityHidden(!active)
    }

    private var titleStack: some View {
        VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.inline) {
            Group {
                if isEditingTitle {
                    expandedTitleEditor
                } else if isDetailPresented {
                    TaskMorphInterpolatedHeightRegion(
                        progress: motion.layoutProgress,
                        compact: { sourceTitleVisual(lineLimit: 2) },
                        expanded: { sourceTitleVisual(lineLimit: nil) },
                        visible: { sourceTitleVisual(lineLimit: nil) }
                    )
                } else {
                    sourceTitleVisual(lineLimit: onEditTask == nil ? 2 : nil)
                }
            }
            .alignmentGuide(.taskTitleCenter) { dimensions in
                // A wrapped title grows downwards from the first control row.
                let center = dimensions[VerticalAlignment.center]
                return onEditTask == nil ? center : min(center, TaskAttributeToolbarMetrics.rowHeight / 2)
            }

            if isDetailPresented {
                if showsSubtitle || displayPropertyText != nil {
                    TaskMorphMeasuredRegion(
                        progress: motion.compactHeightProgress,
                        isInteractive: false
                    ) {
                        compactContent
                            .opacity(motion.collapsedOpacity)
                    }
                }
            } else {
                // Keep the same note in the title stack in both directions.
                let display = rowDisplayText
                if let note = display.note {
                    subtitleText(note)
                }
                if let summary = display.summary {
                    propertySubtitleText(summary)
                        .transition(reduceMotion ? .identity : .todoSummary)
                }
            }
        }
        .frame(maxWidth: isDetailPresented ? .infinity : nil, alignment: .leading)
        .opacity(backgroundTextOpacity)
    }

    private var compactContent: some View {
        VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.inline) {
            if showsSubtitle {
                subtitleContent
            }

            if let displayPropertyText {
                propertySubtitleText(displayPropertyText)
            }
        }
        .frame(maxWidth: isDetailPresented ? .infinity : nil, alignment: .leading)
    }

    private var sharedIdentityContent: TaskSharedIdentityContent {
        TaskSharedIdentityContent.make(
            entry: entry,
            title: isDetailPresented ? expandedTitle : entry.title,
            notes: visibleNotes
        )
    }

    private var sharedAttributeAccessibilityLabel: String {
        var labels: [String] = []
        if sharedIdentityContent.totalSubtaskCount > 0 {
            labels.append("子任务 \(sharedIdentityContent.completedSubtaskCount) / \(sharedIdentityContent.totalSubtaskCount)")
        }
        if let time = sharedIdentityContent.timeSummary { labels.append(time) }
        if let reminder = sharedIdentityContent.reminderSummary { labels.append("提醒 \(reminder)") }
        if sharedIdentityContent.isUrgent { labels.append("紧急") }
        return labels.joined(separator: "，")
    }

    private var showsFlag: Bool { isUrgent || keepsFlagSlot || swipeFlagTarget != nil }
    private var showsBall: Bool { isFollowed || keepsFollowSlot || swipeFollowTarget != nil }

    @ViewBuilder
    private func sourceTitleVisual(lineLimit: Int?) -> some View {
        HStack(alignment: .center, spacing: AppTheme.spacing.sm) {
            TaskSharedElementVisual(
                element: .title,
                content: sharedIdentityContent,
                titleLineLimit: lineLimit,
                usesTaskFocusText: isDetailPresented || onEditTask != nil,
                fillsAvailableWidth: isDetailPresented
            )

            if isDetailPresented == false,
               entry.isCompleted == false,
               showsFlag || showsBall {
                HStack(spacing: AppTheme.spacing.xs) {
                    if let swipeFlagTarget {
                        Image(systemName: "flag.fill")
                            .frame(width: TaskSwipeMotion.titleFlagWidth, height: 18)
                            .modifier(SwipeTitleSlot(target: swipeFlagTarget, flag: true))
                            .onAppear { keepsFlagSlot = false }
                    } else if showsFlag {
                        Image(systemName: "flag.fill")
                            .foregroundStyle(AppTheme.colors.coral)
                            .modifier(TitleBadgeMotion(
                                active: isUrgent, expanded: onEditTask != nil, keepsSlot: $keepsFlagSlot
                            ))
                            .frame(width: TaskSwipeMotion.titleFlagWidth, height: 18)
                    }

                    if let swipeFollowTarget {
                        Color.clear
                            .frame(width: TaskSwipeMotion.ballDiameter, height: TaskSwipeMotion.ballDiameter)
                            .modifier(SwipeTitleSlot(target: swipeFollowTarget, flag: false))
                            .onAppear { keepsFollowSlot = false }
                    } else if isFollowed || keepsFollowSlot {
                        titleFollowBall
                    }
                }
                .font(AppTheme.typography.sized(15, weight: .semibold))
                .fixedSize()
                .anchorPreference(key: TitleBadgeCenter.self, value: .center) { $0 }
                .padding(.trailing, showsFlag && showsBall ? 12 : 0)
            }
        }
    }

    private var titleFollowBall: some View {
        // A row already followed on mount, or receiving the swipe ball,
        // starts at rest. Only a newly inserted inline badge springs in.
        let arriving = onEditTask != nil && isFollowed && !keepsFollowSlot
        let eyesClosed = !reduceMotion && (arriving || !isFollowed)
        return TaskFollowMascotView(colorScheme: colorScheme, eyeOpenness: eyesClosed ? 0.14 : 1)
            .animation(eyesClosed ? .easeInOut(duration: TaskSwipeMotion.eyeCloseDuration)
                                  : .easeOut(duration: 0.12).delay(0.06), value: eyesClosed)
            .frame(width: TaskSwipeMotion.ballDiameter, height: TaskSwipeMotion.ballDiameter)
            .modifier(TitleBadgeMotion(
                active: isFollowed, expanded: onEditTask != nil, keepsSlot: $keepsFollowSlot
            ))
            .frame(width: TaskSwipeMotion.ballDiameter, height: TaskSwipeMotion.ballDiameter)
    }

    @ViewBuilder
    private var subtitleContent: some View {
        if isDetailPresented, isEditingNotes {
            HStack(alignment: .center, spacing: AppTheme.spacing.sm) {
                TextField("添加备注", text: $notesDraft, axis: .vertical)
                    .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
                    .foregroundStyle(subtitleColor)
                    .lineLimit(1...4)
                    .textInputAutocapitalization(.sentences)
                    .focused($isNotesFocused)
                    .id(HomeInlineFocusTarget.notes.anchorID(for: entry.itemID))
                    .onSubmit {
                        commitNotesAfterFocusUpdate()
                    }
                    .onChange(of: isNotesFocused) { _, focused in
                        if focused {
                            onInlineFocus(.notes)
                        } else if isEditingNotes, isCommittingNotes == false {
                            commitNotesAfterFocusUpdate()
                        }
                    }

                if requestsInitialTitleFocus == false {
                    inlineSaveButton {
                        commitNotesAfterFocusUpdate()
                    }
                }
            }
        } else if visibleNotes?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            Button {
                guard isDetailPresented else { return }
                onBeginNoteEditing()
            } label: {
                subtitleText(displaySubtitle)
                    .frame(
                        maxWidth: isDetailPresented ? .infinity : nil,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(isDetailPresented)
            .accessibilityLabel("编辑备注")
        } else {
            propertySubtitleText(displaySubtitle)
        }
    }

    private func subtitleText(_ text: String) -> some View {
        Text(text)
            .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
            .foregroundStyle(subtitleColor)
            .lineLimit(isDetailPresented || onEditTask != nil ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: isDetailPresented ? .infinity : nil, alignment: .leading)
    }

    private func propertySubtitleText(_ text: String) -> some View {
        var attributedText = AttributedString(text)
        if let labelRange = attributedText.range(of: "子任务 ") {
            attributedText[labelRange].foregroundColor = subtitleColor.opacity(0.72)
        }

        return Text(attributedText)
            .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
            .foregroundStyle(subtitleColor)
            .lineLimit(isDetailPresented ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: isDetailPresented ? .infinity : nil, alignment: .leading)
    }

    private func beginTitleEditing() {
        titleDraft = expandedTitle
        isEditingTitle = true
        onInlineFocus(.title)

        Task { @MainActor in
            await Task.yield()
            isTitleFocused = true
        }
    }

    private var expandedTitleEditor: some View {
        HStack(alignment: .center, spacing: AppTheme.spacing.sm) {
            TextField(
                "任务标题",
                text: $titleDraft,
                axis: .vertical
            )
            .font(AppTheme.typography.hierarchy(.primary, weight: .semibold))
            .foregroundStyle(expandedTitleColor)
            .textInputAutocapitalization(.sentences)
            .submitLabel(.done)
            .lineLimit(1...4)
            .focused($isTitleFocused)
            .onChange(of: titleDraft) { _, title in
                guard isDetailPresented else { return }
                onUpdateTitle(title)
            }
            .onSubmit {
                commitTitleAfterFocusUpdate()
            }
            .id(HomeInlineFocusTarget.title.anchorID(for: entry.itemID))
            .onAppear {
                titleDraft = expandedTitle
            }
            .onChange(of: isTitleFocused) { _, isFocused in
                if isFocused {
                    isEditingTitle = true
                    titleDraft = expandedTitle
                    onInlineFocus(.title)
                } else if isCommittingTitle == false, isEditingTitle {
                    commitTitleAfterFocusUpdate()
                }
            }

            if requestsInitialTitleFocus == false {
                inlineSaveButton {
                    commitTitleAfterFocusUpdate()
                }
            }
        }
    }

    private func inlineSaveButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("确认", systemImage: "checkmark")
                .font(AppTheme.typography.sized(12, weight: .bold))
                .foregroundStyle(AppTheme.colors.sky)
                .labelStyle(.titleAndIcon)
                .frame(minWidth: 54, minHeight: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("确认文本")
    }

    private func commitTitleAfterFocusUpdate(then action: (() -> Void)? = nil) {
        guard isEditingTitle || isTitleFocused else {
            action?()
            return
        }

        isCommittingTitle = true
        Task { @MainActor in
            titleDraft = TextInputSnapshotReader.resolvedText(fallback: titleDraft)
            isTitleFocused = false
            await Task.yield()
            commitTitle()
            isEditingTitle = false
            isCommittingTitle = false
            action?()
        }
    }

    private func commitTitle() {
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false, trimmed != expandedTitle else { return }
        onUpdateTitle(trimmed)
    }

    private func commitNotesAfterFocusUpdate() {
        guard isEditingNotes || isNotesFocused else { return }
        guard isCommittingNotes == false else { return }
        isCommittingNotes = true
        Task { @MainActor in
            notesDraft = TextInputSnapshotReader.resolvedText(fallback: notesDraft)
            isNotesFocused = false
            await Task.yield()
            onUpdateNotes(notesDraft)
            onEndNoteEditing()
            isCommittingNotes = false
        }
    }

    private var subtitleColor: Color {
        if isDetailPresented, colorScheme == .light, entry.isMuted == false {
            return AppTheme.colors.taskFocusBody
        }
        return AppTheme.colors.body.opacity(entry.isMuted ? 0.4 : 0.74)
    }

    private var expandedTitleColor: Color {
        if isDetailPresented, colorScheme == .light, entry.isMuted == false {
            return AppTheme.colors.taskFocusTitle
        }
        return entry.isMuted ? AppTheme.colors.body.opacity(0.45) : AppTheme.colors.title
    }

}

private struct HomeOverdueSummarySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var viewModel: HomeViewModel
    @State private var screenshotPeek: ScreenshotPeek?
    @State private var displayedEntries: [HomeOverdueEntry] = []
    @State private var animatingCompletionIDs: Set<UUID> = []
    @State private var reschedulingIDs: Set<UUID> = []
    @State private var isReschedulingAll = false
    @State private var batchFailureCount = 0
    @State private var batchProgressCompleted = 0
    @State private var batchProgressTotal = 0

    private var entries: [HomeOverdueEntry] {
        viewModel.overdueSummaryEntries
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, AppTheme.spacing.xl)
                .padding(.top, AppTheme.spacing.lg) // normalized 22→20
                .padding(.bottom, AppTheme.spacing.sm)

            overdueList
                .padding(.horizontal, AppTheme.spacing.xl)
                .padding(.bottom, AppTheme.spacing.xs) // normalized 8→6
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            syncDisplayedEntries(with: entries)
        }
        .onChange(of: entries) { _, newValue in
            guard isReschedulingAll == false else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.20)) {
                syncDisplayedEntries(with: newValue)
            }
            dismissIfFinished()
        }
        .onChange(of: viewModel.overdueEntryCount) { _, newValue in
            guard isReschedulingAll == false else { return }
            guard newValue == 0 else { return }
            dismissIfFinished()
        }
        .safeAreaInset(edge: .bottom) {
            if viewModel.isOverdueBatchSelecting {
                HStack {
                    Text("已选 \(viewModel.batchSelectedCount) 项")
                    Spacer()
                    Button(role: .destructive) {
                        HomeInteractionFeedback.selection()
                        Task {
                            _ = await viewModel.deleteBatchSelectedItems(
                                removalAnimation: reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.20)
                            )
                        }
                    }
                    label: {
                        if viewModel.isBatchDeleting { ProgressView().accessibilityLabel("正在删除") }
                        else { Text("删除") }
                    }
                    .disabled(viewModel.batchSelectedCount == 0 || viewModel.isBatchProcessing)
                    .accessibilityLabel("删除已选 \(viewModel.batchSelectedCount) 项逾期任务")
                }
                .padding(.horizontal, AppTheme.spacing.xl)
                .frame(minHeight: 44)
                .background(.bar)
            }
        }
        .onDisappear {
            if viewModel.isOverdueBatchSelecting { viewModel.cancelBatchSelection() }
        }
        .modifier(ScreenshotPeekLayer(selection: $screenshotPeek))
        .interactiveDismissDisabled(viewModel.isBatchProcessing || screenshotPeek != nil)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationContentInteraction(.scrolls)
        .presentationCornerRadius(nil)
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: AppTheme.spacing.md) {
                headerSummary
                Spacer(minLength: AppTheme.spacing.md)
                headerAction
            }

            VStack(alignment: .leading, spacing: AppTheme.spacing.xxs) {
                headerSummary
                headerAction
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    @ViewBuilder
    private var headerAction: some View {
        if viewModel.isOverdueBatchSelecting {
            Button("取消") { viewModel.cancelBatchSelection() }
                .frame(minHeight: 44)
                .disabled(viewModel.isBatchProcessing)
        } else {
            rescheduleAllButton
        }
    }

    private var headerSummary: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.xxs) {
            Text("逾期任务")
                .font(AppTheme.typography.sized(24, weight: .bold))
                .foregroundStyle(AppTheme.colors.title)

            if viewModel.isOverdueBatchSelecting, let error = viewModel.operationErrorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(AppTheme.colors.danger)
            }

            Text("统一在这里处理所有已逾期任务")
                .font(AppTheme.typography.sized(13, weight: .medium))
                .foregroundStyle(AppTheme.colors.body.opacity(0.62))

            Text(viewModel.isOverdueBatchSelecting ? "已选 \(viewModel.batchSelectedCount) 项" : batchFailureCount > 0 ? "\(batchFailureCount) 项失败，可重试" : "共 \(displayedEntries.count) 项")
                .font(AppTheme.typography.sized(12, weight: .semibold))
                .foregroundStyle(batchFailureCount > 0 ? AppTheme.colors.warmText : AppTheme.colors.bodySecondary)
        }
    }

    private var rescheduleAllButton: some View {
        Button {
            HomeInteractionFeedback.selection()
            Task {
                await handleRescheduleAllToToday()
            }
        } label: {
            HStack(spacing: AppTheme.spacing.xs) {
                if isReschedulingAll {
                    ProgressView(
                        value: Double(batchProgressCompleted),
                        total: Double(max(batchProgressTotal, 1))
                    )
                        .progressViewStyle(.circular)
                        .controlSize(.small)
                }
                Text("全部改到今天")
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(AppTheme.colors.sky)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .fixedSize(horizontal: true, vertical: false)
        .buttonStyle(.plain)
        .disabled(isReschedulingAll || !animatingCompletionIDs.isEmpty || displayedEntries.isEmpty)
        .accessibilityLabel(isReschedulingAll ? "正在全部改到今天" : "全部改到今天")
        .accessibilityValue(
            isReschedulingAll
                ? "已处理 \(batchProgressCompleted) 项，共 \(batchProgressTotal) 项"
                : ""
        )
        .accessibilityHint("将当前所有逾期任务迁移到今天")
    }

    private var overdueList: some View {
        ScrollView {
            LazyVStack(spacing: AppTheme.spacing.md) {
                overdueRows
            }
            .padding(.top, 2) // specific visual offset, not a tier
            .padding(.bottom, AppTheme.spacing.sm)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var overdueRows: some View {
        ForEach(displayedEntries) { entry in
            VStack(alignment: .leading, spacing: AppTheme.spacing.xs) {
                HomeTimelineRow(
                    entry: HomeTimelineEntry(
                        id: entry.id,
                        presentationID: "overdue-\(entry.id.uuidString)",
                        title: entry.title,
                        notes: entry.detailText,
                        timeText: entry.timeText,
                        reminderText: "",
                        statusText: "已逾期",
                        isUrgent: false,
                        isMuted: false,
                        isCompleted: false,
                        timingUrgency: .overdue,
                        relationText: nil,
                        primaryAvatar: nil,
                        secondaryAvatar: nil,
                        lastActionAt: nil,
                        createdAt: entry.createdAt,
                        subtasks: [],
                        subtaskCompletedCount: 0
                    ),
                    isAnimatingCompletion: viewModel.isAnimatingCompletion(for: entry.id, on: viewModel.selectedDate),
                    isAnimatingReopening: false,
                    isDetailPresented: false,
                    isDetailExpanded: false,
                    isUrgent: false,
                    isFollowed: false,
                    expandedTitle: entry.title,
                    expandedNotes: entry.detailText,
                    isEditingNotes: false,
                    motion: .compact,
                    requestsInitialTitleFocus: false,
                    isBatchSelecting: viewModel.isOverdueBatchSelecting,
                    isBatchSelectable: viewModel.canBatchSelect(entry.id),
                    isBatchSelected: viewModel.batchSelectedItemIDs.contains(entry.id),
                    onToggleCompletion: {
                        if viewModel.isOverdueBatchSelecting {
                            viewModel.toggleBatchSelection(entry.id)
                            return
                        }
                        HomeInteractionFeedback.completion()
                        Task {
                            await handleCompletion(for: entry.id)
                        }
                    },
                    onOpenDetail: {
                        HomeInteractionFeedback.selection()
                        if viewModel.isOverdueBatchSelecting { viewModel.toggleBatchSelection(entry.id) }
                    },
                    onUpdateTitle: { _ in },
                    onUpdateNotes: { _ in },
                    onBeginNoteEditing: {},
                    onEndNoteEditing: {},
                    onInlineFocus: { _ in }
                )

                if !viewModel.isOverdueBatchSelecting {
                    overdueRescheduleButton(for: entry)
                        .padding(.leading, HomeInlineTaskLayoutMetrics.actionSlotWidth + AppTheme.spacing.md)
                }
            }
            .padding(.vertical, AppTheme.spacing.sm)
            .transition(
                reduceMotion
                    ? .opacity
                    : .opacity.combined(with: .move(edge: .top))
            )
            .contextMenu {
                if !viewModel.isBatchSelecting, !isReschedulingAll,
                   animatingCompletionIDs.isEmpty, reschedulingIDs.isEmpty {
                    Button {
                        HomeInteractionFeedback.selection()
                        viewModel.beginOverdueBatchSelection(from: entry.id)
                    } label: {
                        Label("批量选择", systemImage: "checkmark.circle")
                    }
                }
            }
            .allowsHitTesting(
                !isReschedulingAll && !viewModel.isBatchProcessing && !animatingCompletionIDs.contains(entry.id)
            )
        }
    }

    private func overdueRescheduleButton(for entry: HomeOverdueEntry) -> some View {
        Button {
            HomeInteractionFeedback.selection()
            Task {
                await handleRescheduleToToday(for: entry.id)
            }
        } label: {
            Label("改到今天", systemImage: "calendar")
                .font(AppTheme.typography.sized(13, weight: .semibold))
                .foregroundStyle(AppTheme.colors.title.opacity(reschedulingIDs.contains(entry.id) ? 0.32 : 0.68))
                .padding(.horizontal, AppTheme.spacing.sm)
                .frame(minHeight: 32)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(uiColor: .secondarySystemFill).opacity(0.62))
                )
        }
        .buttonStyle(.plain)
        .disabled(reschedulingIDs.contains(entry.id) || isReschedulingAll)
        .accessibilityLabel("将逾期任务改到今天")
    }

    private func handleCompletion(for itemID: UUID) async {
        guard animatingCompletionIDs.insert(itemID).inserted else { return }

        guard await viewModel.completeItem(itemID, trigger: .expandedControl) else {
            animatingCompletionIDs.remove(itemID)
            return
        }

        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.28)) {
            displayedEntries.removeAll { $0.id == itemID }
        }
        if batchFailureCount > 0 {
            batchFailureCount = displayedEntries.count
        }

        animatingCompletionIDs.remove(itemID)
        dismissIfFinished()
    }

    private func handleRescheduleToToday(for itemID: UUID) async {
        guard reschedulingIDs.insert(itemID).inserted else { return }

        let didSucceed = await viewModel.rescheduleOverdueItemToToday(itemID)
        guard didSucceed else {
            reschedulingIDs.remove(itemID)
            return
        }

        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .smooth(duration: 0.26)) {
            displayedEntries.removeAll { $0.id == itemID }
        }
        if batchFailureCount > 0 {
            batchFailureCount = displayedEntries.count
        }

        reschedulingIDs.remove(itemID)
        dismissIfFinished()
    }

    private func handleRescheduleAllToToday() async {
        guard isReschedulingAll == false, displayedEntries.isEmpty == false else { return }
        isReschedulingAll = true
        batchFailureCount = 0
        batchProgressCompleted = 0
        batchProgressTotal = displayedEntries.count

        let result = await viewModel.rescheduleAllOverdueItemsToToday { completedCount, totalCount in
            batchProgressCompleted = completedCount
            batchProgressTotal = totalCount
        }
        let succeededIDs = Set(result.succeededIDs)
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .smooth(duration: 0.28)) {
            displayedEntries.removeAll { succeededIDs.contains($0.id) }
        }

        if result.succeededIDs.isEmpty == false, reduceMotion == false {
            try? await Task.sleep(for: .milliseconds(220))
        }

        batchFailureCount = result.failedIDs.count
        isReschedulingAll = false
        batchProgressCompleted = 0
        batchProgressTotal = 0
        syncDisplayedEntries(with: entries)
        if result.isCompleteSuccess {
            dismissIfFinished()
        }
    }

    private func syncDisplayedEntries(with sourceEntries: [HomeOverdueEntry]) {
        var remainingEntries = Dictionary(uniqueKeysWithValues: sourceEntries.map { ($0.id, $0) })
        var nextEntries: [HomeOverdueEntry] = []

        for entry in displayedEntries {
            if let updatedEntry = remainingEntries.removeValue(forKey: entry.id) {
                nextEntries.append(updatedEntry)
            } else if animatingCompletionIDs.contains(entry.id)
                || reschedulingIDs.contains(entry.id) {
                nextEntries.append(entry)
            }
        }

        for entry in sourceEntries where remainingEntries[entry.id] != nil {
            nextEntries.append(entry)
            remainingEntries.removeValue(forKey: entry.id)
        }

        displayedEntries = nextEntries
        if batchFailureCount > displayedEntries.count {
            batchFailureCount = displayedEntries.count
        }
    }

    private func dismissIfFinished() {
        guard displayedEntries.isEmpty, viewModel.overdueEntryCount == 0 else { return }
        dismiss()
    }
}

private struct VerticalMotionModifier: ViewModifier {
    let offsetY: CGFloat
    let scale: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .offset(y: offsetY)
            .scaleEffect(scale, anchor: .center)
            .opacity(opacity)
    }
}

private struct HomeOverdueSummaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.64 : 1)
    }
}

private extension View {
    @ViewBuilder
    func applyTransition(
        _ transition: AnyTransition?,
        removal: AnyTransition = .opacity
    ) -> some View {
        if let transition {
            self.transition(.asymmetric(insertion: transition, removal: removal))
        } else {
            self
        }
    }
}
