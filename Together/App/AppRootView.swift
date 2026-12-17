import SwiftData
import SwiftUI

private enum AppRootRoute: Hashable {
    case profile
    case completedHistory(CompletedHistoryFilter)
    case executionReview
}

struct AppRootView: View {
    @Environment(AppContext.self) private var appContext

    var body: some View {
        @Bindable var context = appContext
        Group {
            if let store = appContext.container.modelContainer {
                ScreenshotTimelineContext { HomeRootContent() }.modelContainer(store)
            } else {
                HomeRootContent()
                    .modifier(ScreenshotBackgroundBlur())
            }
        }
        .environment(appContext)
        .environment(\.isMascotSurfaceUncovered, !appContext.sessionStore.isAppLocked)
        .preferredColorScheme(appContext.appearanceManager.resolvedColorScheme)
        .alert("截图待办尚未导入", isPresented: $context.screenshotImportNeedsRetry) {
            Button("重试") { Task { await appContext.importSharedScreenshots() } }
            Button("稍后", role: .cancel) {}
        } message: {
            Text("已保留截图，下次打开一二时也会再试。")
        }
    }
}

struct HomeRootContent: View {
    @Environment(AppContext.self) private var appContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var mascotSession = MascotPlaybackSession()
    @State private var isHomeMascotInteracting = false
    @State private var rootNavigationPath = NavigationPath()
    @State private var taskCreationDestination: TaskCreationDestination?
    @State private var pendingCreatedTaskReveal: TaskCreationDestination?
    @State private var activeTaskDetailPresentation: TaskDetailPresentation?
    @State private var screenshotPeek: ScreenshotPeek?
    @State private var screenshotSummary = ""
    @Namespace private var galleryTransition
    @Namespace private var screenshotDetailTransition
    @State private var isWeeklyReviewMenuPresented = false
    @State private var weeklyReviewMenuSourceFrame: CGRect = .zero
    @AccessibilityFocusState private var weeklyReviewMenuFocus: HomeWeeklyReviewMenuFocus?
    @Namespace private var taskCreationTransition
    @Namespace private var taskDetailTransition

    private var homeMascot: MascotController { mascotSession.controller }

    private var displayedRootSurface: RootSurface {
        appContext.router.currentSurface
    }

    private var isHomeSurfaceVisible: Bool {
        rootNavigationPath.isEmpty
            && activeTaskDetailPresentation == nil
            && taskCreationDestination == nil
    }

    private var homeMascotContext: MascotContext {
        MascotContext(
            isVisible: isHomeSurfaceVisible
                && scenePhase == .active
                && (screenshotPeek == nil || galleryItem != nil)
                && !isWeeklyReviewMenuPresented
                && !appContext.homeViewModel.isOverdueSheetPresented
                && !appContext.homeViewModel.isWeeklyCompletedSheetPresented
                && appContext.homeViewModel.dateArrangementSession == nil
                && !appContext.sessionStore.isAppLocked,
            hasOverdueTasks: displayedRootSurface == .today
                && appContext.homeViewModel.showsOverdueCapsule,
            isInteracting: isHomeMascotInteracting
        )
    }

    private var observesHomeMascotTime: Bool {
        homeMascotContext.isVisible && scenePhase == .active
    }

    @ViewBuilder
    private var presentedRootContent: some View {
        let router = appContext.router

        ZStack {
            NavigationStack(path: $rootNavigationPath) {
                rootSurfaceView()
                    .modifier(HomeBottomBar(
                        visible: !appContext.homeViewModel.isBatchSelecting,
                        enabled: isHomeSurfaceVisible && screenshotPeek == nil && !isWeeklyReviewMenuPresented,
                        creationTransition: taskCreationTransition, create: createTask
                    ))
                    .modifier(ScreenshotPeekLayer(selection: $screenshotPeek))
                    .allowsHitTesting(activeTaskDetailPresentation == nil)
                    .toolbar {
                        topToolbar(router: router)
                        batchToolbar()
                    }
                    .modifier(HomeTitleAlignment())
                    .environment(\.screenshotSummary, $screenshotSummary)
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationDestination(item: galleryBinding) { item in
                        ScreenshotGalleryDetail(item: item, namespace: galleryTransition, mascot: mascotSession)
                    }
                    .navigationDestination(for: AppRootRoute.self) { route in
                        switch route {
                        case .profile:
                            ProfileView(viewModel: appContext.profileViewModel)
                        case .completedHistory(let filter):
                            CompletedHistoryView(
                                viewModel: appContext.profileViewModel.makeCompletedHistoryViewModel(initialFilter: filter)
                            )
                        case .executionReview:
                            ExecutionReviewView(
                                loadReview: appContext.profileViewModel.executionReview,
                                loadTaskReview: appContext.profileViewModel.taskLifecycleReview
                            )
                        }
                    }
            }
            .overlay {
                if displayedRootSurface == .screenshots {
                    GalleryMascotHost(session: mascotSession)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .blur(radius: weeklyReviewBackgroundBlurRadius)
            .animation(weeklyReviewMenuAnimation, value: isWeeklyReviewMenuPresented)
            .accessibilityHidden(isWeeklyReviewMenuPresented)

            weeklyReviewMenuOverlay
                .zIndex(20)
        }
        .background(Color.clear)
        .fullScreenCover(item: $activeTaskDetailPresentation, onDismiss: didDismissTaskDetail) { presentation in
            taskDetailView(presentation: presentation)
        }
        .fullScreenCover(item: $taskCreationDestination, onDismiss: revealCreatedTaskIfNeeded) { destination in
            taskCreationView(destination: destination)
        }
        .environment(\.symbolVariants, .none)
        .font(AppTheme.typography.body)
        .tint(AppTheme.colors.title)
        .preferredColorScheme(appContext.appearanceManager.resolvedColorScheme)
        .modifier(MascotPlaybackEnvironment(session: mascotSession))
    }

    var body: some View {
        let router = appContext.router

        presentedRootContent
        .onChange(of: isHomeSurfaceVisible) { _, visible in
            if !visible { screenshotPeek = nil }
        }
        .onChange(of: galleryItem?.id) { _, id in
            if id != nil { mascotSession.cancelUpdateNotice() }
        }
        .onChange(of: router.isProfilePresented) { _, isPresented in
            guard isPresented else { return }
            guard rootNavigationPath.count == 0 else { return }
            rootNavigationPath.append(AppRootRoute.profile)
        }
        .onChange(of: rootNavigationPath.count) { _, count in
            if count == 0 {
                router.isProfilePresented = false
            } else {
                invalidateUpdateAttention()
            }
        }
        .onChange(of: router.rootResetRevision) { _, _ in
            screenshotPeek = nil
            rootNavigationPath = NavigationPath()
        }
        .onChange(of: router.composerRequestRevision) { _, _ in
            synchronizeComposerPresentation(router: router)
        }
        .onAppear {
            synchronizeComposerPresentation(router: router)
        }
        .onChange(of: homeMascotContext, initial: true) { _, _ in
            refreshHomeMascotContext()
            if !homeMascotContext.isVisible { mascotSession.cancelUpdateNotice() }
            else if !mascotSession.isEditing { presentPendingUpdateFeedback() }
        }
        .onChange(of: appContext.homeViewModel.updateFeedback?.id) { _, _ in
            if homeMascotContext.isVisible && !mascotSession.isEditing { presentPendingUpdateFeedback() }
        }
        .onChange(of: appContext.routinesViewModel.updateFeedback?.id) { _, _ in
            if homeMascotContext.isVisible && !mascotSession.isEditing { presentPendingUpdateFeedback() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                screenshotPeek = nil
                invalidateUpdateAttention()
            }
        }
        .onChange(of: appContext.sessionStore.isAppLocked) { _, isLocked in
            if isLocked {
                screenshotPeek = nil
                invalidateUpdateAttention()
            }
        }
        .onChange(of: displayedRootSurface) { _, _ in
            screenshotPeek = nil
            isWeeklyReviewMenuPresented = false
            appContext.homeViewModel.cancelBatchSelection()
            invalidateUpdateAttention()
            isHomeMascotInteracting = false
            recordHomeMascotActivity()
        }
        .onChange(of: appContext.homeViewModel.completionFeedbackRevision) { _, _ in
            refreshHomeMascotContext()
            homeMascot.requestCelebration()
        }
        .onChange(of: appContext.routinesViewModel.completionFeedbackRevision) { _, _ in
            refreshHomeMascotContext()
            homeMascot.requestCelebration()
        }
        .task(id: observesHomeMascotTime) {
            guard observesHomeMascotTime else { return }
            refreshHomeMascotContext()
            // Refresh time-derived overdue status without reloading repositories or polling frames.
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                guard !Task.isCancelled else { return }
                refreshHomeMascotContext()
            }
        }
        .onDisappear {
            isHomeMascotInteracting = false
            invalidateUpdateAttention()
            mascotSession.updateHomeContext(MascotContext())
        }
        .task {
            StartupTrace.mark("AppRootView.visible")
        }
    }

    @ViewBuilder
    private func rootSurfaceView() -> some View {
        HomeView(
            viewModel: appContext.homeViewModel,
            routinesViewModel: appContext.routinesViewModel,
            screenshotDetailTransition: screenshotDetailTransition,
            galleryTransition: galleryTransition,
            isRootSurfaceVisible: isHomeSurfaceVisible && galleryItem == nil,
            isScreenshotPeekPresented: screenshotPeek != nil,
            isWeeklyReviewMenuPresented: $isWeeklyReviewMenuPresented,
            weeklyReviewMenuSourceFrame: $weeklyReviewMenuSourceFrame,
            weeklyReviewMenuFocus: $weeklyReviewMenuFocus,
            onCreateTask: createTask,
            taskDetailTransition: taskDetailTransition,
            onOpenTaskDetail: openTaskDetail,
            onCompletedHistoryTapped: { filter in
                rootNavigationPath.append(AppRootRoute.completedHistory(filter))
            },
            onInteractionChanged: updateHomeMascotInteraction
        )
        .simultaneousGesture(TapGesture().onEnded { recordHomeMascotActivity() })
        .simultaneousGesture(
            DragGesture(minimumDistance: 10).onEnded { _ in recordHomeMascotActivity() }
        )
    }

    private var galleryItem: ScreenshotPeek? {
        screenshotPeek?.gallery == nil ? nil : screenshotPeek
    }

    private var galleryBinding: Binding<ScreenshotPeek?> {
        Binding(get: { galleryItem }, set: { value in
            if value != nil || galleryItem != nil { screenshotPeek = value }
        })
    }

    private func createTask() {
        guard isHomeSurfaceVisible, screenshotPeek == nil, !isWeeklyReviewMenuPresented,
              !appContext.homeViewModel.isBatchSelecting else { return }
        HomeInteractionFeedback.selection()
        openComposer(displayedRootSurface.composer)
    }

    private func refreshHomeMascotContext() {
        let context = homeMascotContext
        if !context.isVisible { isHomeMascotInteracting = false }
        mascotSession.updateHomeContext(context)
    }

    private func updateHomeMascotInteraction(_ isInteracting: Bool) {
        let next = isInteracting && homeMascotContext.isVisible
        guard next != isHomeMascotInteracting else { return }
        isHomeMascotInteracting = next
        refreshHomeMascotContext()
    }

    private func recordHomeMascotActivity() {
        refreshHomeMascotContext()
        homeMascot.recordUserActivity()
    }

    private var weeklyReviewMenuOverlay: some View {
        GeometryReader { proxy in
            let containerFrame = proxy.frame(in: .global)
            let menuWidth = HomeWeeklyReviewMenuLayout.actionWidth(
                containerWidth: proxy.size.width,
                usesAccessibilityLayout: dynamicTypeSize.isAccessibilitySize
            )
            let menuOrigin = HomeWeeklyReviewMenuLayout.actionOrigin(
                sourceFrame: weeklyReviewMenuSourceFrame,
                containerFrame: containerFrame,
                containerWidth: proxy.size.width,
                actionWidth: menuWidth
            )

            ZStack(alignment: .topLeading) {
                weeklyReviewMenuBackdrop

                if weeklyReviewMenuSourceFrame != .zero {
                    weeklyReviewSpeedDialActions
                        .frame(width: menuWidth)
                        .offset(x: menuOrigin.x, y: menuOrigin.y)
                        .zIndex(1)
                }
            }
        }
        .allowsHitTesting(isWeeklyReviewMenuPresented)
        .accessibilityHidden(!isWeeklyReviewMenuPresented)
    }

    private var weeklyReviewMenuBackdrop: some View {
        Color(uiColor: .systemBackground)
            .opacity(isWeeklyReviewMenuPresented ? weeklyReviewBackdropOpacity : 0)
            .animation(weeklyReviewMenuAnimation, value: isWeeklyReviewMenuPresented)
            .contentShape(Rectangle())
            .onTapGesture {
                dismissWeeklyReviewMenu(restoresAccessibilityFocus: true)
            }
            .ignoresSafeArea()
    }

    private var weeklyReviewSpeedDialActions: some View {
        VStack(alignment: .trailing, spacing: HomeWeeklyReviewMenuLayout.rowSpacing) {
            weeklyReviewSpeedDialRow(
                index: 0,
                title: "本周已完成"
            ) {
                dismissWeeklyReviewMenu(restoresAccessibilityFocus: false)
                HomeInteractionFeedback.selection()
                Task {
                    await appContext.homeViewModel.presentWeeklyCompletedSheet()
                }
            }
            .accessibilityFocused($weeklyReviewMenuFocus, equals: .completed)

            weeklyReviewSpeedDialRow(
                index: 1,
                title: "执行回顾"
            ) {
                dismissWeeklyReviewMenu(restoresAccessibilityFocus: false)
                HomeInteractionFeedback.selection()
                rootNavigationPath.append(AppRootRoute.executionReview)
            }
            .accessibilityFocused($weeklyReviewMenuFocus, equals: .executionReview)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("本周回顾菜单")
    }

    private func weeklyReviewSpeedDialRow(
        index: Int,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppTheme.typography.scaled(15, weight: .semibold, relativeTo: .body))
                .foregroundStyle(AppTheme.colors.title)
                .fontDesign(.rounded)
                .lineLimit(1)
                .frame(
                    maxWidth: .infinity,
                    minHeight: weeklyReviewMenuRowHeight,
                    alignment: .trailing
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(HomeWeeklyReviewMenuRowButtonStyle(reduceMotion: reduceMotion))
        .opacity(isWeeklyReviewMenuPresented ? 1 : 0)
        .scaleEffect(
            reduceMotion || isWeeklyReviewMenuPresented ? 1 : 0.42,
            anchor: .trailing
        )
        .offset(
            y: isWeeklyReviewMenuPresented
                ? 0
                : -CGFloat(index) * (weeklyReviewMenuRowHeight + HomeWeeklyReviewMenuLayout.rowSpacing)
        )
        .animation(weeklyReviewMenuItemAnimation, value: isWeeklyReviewMenuPresented)
        .zIndex(Double(2 - index))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("打开\(title)")
    }

    private var weeklyReviewMenuRowHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 56 : HomeWeeklyReviewMenuLayout.rowHeight
    }

    private var weeklyReviewBackgroundBlurRadius: CGFloat {
        guard reduceMotion == false, reduceTransparency == false else { return 0 }
        return isWeeklyReviewMenuPresented ? 3 : 0
    }

    private var weeklyReviewBackdropOpacity: Double {
        if reduceTransparency {
            return 0.86
        }
        if reduceMotion {
            return 0.18
        }
        return 0.12
    }

    private var weeklyReviewMenuItemAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.14)
            : .smooth(duration: 0.27, extraBounce: 0)
    }

    private var weeklyReviewMenuAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.14)
            : .smooth(duration: 0.22, extraBounce: 0)
    }

    private func dismissWeeklyReviewMenu(restoresAccessibilityFocus: Bool) {
        guard isWeeklyReviewMenuPresented else { return }
        isWeeklyReviewMenuPresented = false
        if restoresAccessibilityFocus {
            weeklyReviewMenuFocus = .trigger
        }
    }

    // MARK: - Navigation toolbars

    @ToolbarContentBuilder
    private func topToolbar(router: AppRouter) -> some ToolbarContent {
        let surface = displayedRootSurface
        let hidden = mascotSession.isShowingUpdateNotice

        ToolbarItem(placement: .topBarLeading) {
            if displayedRootSurface == .today, appContext.homeViewModel.isBatchSelecting {
                Button("取消") {
                    appContext.homeViewModel.cancelBatchSelection()
                }
                .disabled(appContext.homeViewModel.isBatchProcessing)
                .accessibilityIdentifier("together.batch-snooze.cancel")
            } else {
                Button("设置", systemImage: "gearshape") {
                    guard screenshotPeek == nil else { return }
                    HomeInteractionFeedback.selection()
                    openProfile(router: router)
                }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("together.home.settings")
                .opacity(hidden ? 0 : 1)
                .disabled(hidden)
                .accessibilityHidden(hidden)
            }
        }
        .sharedBackgroundVisibility(hidden ? .hidden : .automatic)

        HomeToolbarTitle(title: surface.tabTitle, subtitle: surface == .screenshots ? screenshotSummary : nil,
                         mascot: mascotSession, hidden: hidden)
    }

    @ToolbarContentBuilder
    private func batchToolbar() -> some ToolbarContent {
        if displayedRootSurface == .today, appContext.homeViewModel.isBatchSelecting {
            ToolbarItem(placement: .bottomBar) {
                Text("已选 \(appContext.homeViewModel.batchSelectedCount) 项")
                    .foregroundStyle(AppTheme.colors.bodySecondary)
                    .accessibilityIdentifier("together.batch-snooze.count")
            }

            ToolbarSpacer(.flexible, placement: .bottomBar)

            ToolbarItem(placement: .bottomBar) {
                Button(role: .destructive) {
                    HomeInteractionFeedback.selection()
                    Task {
                        _ = await appContext.homeViewModel.deleteBatchSelectedItems(
                            removalAnimation: reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.20)
                        )
                    }
                }
                label: {
                    if appContext.homeViewModel.isBatchDeleting { ProgressView().accessibilityLabel("正在删除") }
                    else { Text("删除") }
                }
                .disabled(appContext.homeViewModel.batchSelectedCount == 0 || appContext.homeViewModel.isBatchProcessing)
                .accessibilityLabel("删除已选 \(appContext.homeViewModel.batchSelectedCount) 项任务")
                .accessibilityIdentifier("together.batch-delete.commit")
            }

            ToolbarItem(placement: .bottomBar) {
                Button {
                    HomeInteractionFeedback.selection()
                    Task {
                        let result = await appContext.homeViewModel.snoozeSelectedItemsToNextWorkday()
                        if displayedRootSurface == .today,
                           result.succeededCount > 0,
                           result.failedCount == 0 {
                            mascotSession.presentBatchSnoozeNotice(count: result.succeededCount)
                        }
                    }
                } label: {
                    if appContext.homeViewModel.isBatchSnoozing {
                        ProgressView(
                            value: Double(appContext.homeViewModel.batchSnoozeCompletedCount),
                            total: Double(max(appContext.homeViewModel.batchSnoozeTotalCount, 1))
                        )
                    } else {
                        Text("推迟到下个工作日")
                    }
                }
                .disabled(appContext.homeViewModel.batchSelectedCount == 0 || appContext.homeViewModel.isBatchProcessing)
                .accessibilityLabel("将已选 \(appContext.homeViewModel.batchSelectedCount) 项推迟到下个工作日")
                .accessibilityIdentifier("together.batch-snooze.commit")
            }
        }
    }

    // MARK: - Surface routing

    private func openProfile(router: AppRouter) {
        guard router.isProfilePresented == false else { return }
        router.isProfilePresented = true
    }

    private func openTaskDetail(_ route: TaskDetailRoute) {
        guard rootNavigationPath.isEmpty,
              taskCreationDestination == nil,
              activeTaskDetailPresentation == nil,
              !mascotSession.isEditing
        else { return }

        let didPrepare: Bool
        switch route {
        case .todo(let id):
            guard appContext.homeViewModel.detailEntry(for: id)?.isCompleted == false else { return }
            appContext.homeViewModel.presentItemDetail(id)
            appContext.homeViewModel.markDetailForExpandedEditing()
            didPrepare = appContext.homeViewModel.selectedItemID == id
        case .periodic(let id):
            didPrepare = appContext.routinesViewModel.presentDetailForMorph(id)
        }

        guard didPrepare else { return }
        let presentation = TaskDetailPresentation(route: route)
        appContext.homeViewModel.invalidateUpdateFeedback()
        appContext.routinesViewModel.invalidateUpdateFeedback()
        mascotSession.beginEditing(id: presentation.id)
        activeTaskDetailPresentation = presentation
        HomeInteractionFeedback.soft()
    }

    @ViewBuilder
    private func taskDetailView(presentation: TaskDetailPresentation) -> some View {
        let route = presentation.route
        let detail = TaskDetailView(
            presentation: presentation,
            homeViewModel: appContext.homeViewModel,
            routinesViewModel: appContext.routinesViewModel,
            mascot: mascotSession.editor(id: presentation.id),
            onDidDisappear: finishTaskDetailPresentation
        )

        if reduceMotion {
            detail.navigationTransition(.automatic)
        } else {
            detail.navigationTransition(
                .zoom(
                    sourceID: route,
                    in: displayedRootSurface == .screenshots ? screenshotDetailTransition : taskDetailTransition
                )
            )
        }
    }

    @MainActor
    private func finishTaskDetailPresentation(
        _ presentation: TaskDetailPresentation
    ) {
        guard ownsTaskDetailDraft(for: presentation) else { return }
        releaseTaskDetailPresentation(presentation)
    }

    @MainActor
    private func releaseTaskDetailPresentation(_ presentation: TaskDetailPresentation) {
        guard ownsTaskDetailDraft(for: presentation) else { return }

        switch presentation.route {
        case .todo:
            appContext.homeViewModel.dismissItemDetail()
        case .periodic:
            appContext.routinesViewModel.finishMorphDetail()
        }
        if activeTaskDetailPresentation?.id == presentation.id {
            activeTaskDetailPresentation = nil
        }
    }

    private func ownsTaskDetailDraft(for presentation: TaskDetailPresentation) -> Bool {
        guard presentation.canReleaseSharedDraft(
            while: activeTaskDetailPresentation
        ) else { return false }

        return switch presentation.route {
        case .todo(let id):
            appContext.homeViewModel.selectedItemID == id
        case .periodic(let id):
            appContext.routinesViewModel.expandedTaskID == id
        }
    }

    private func finishMascotEditing() {
        guard let id = mascotSession.ownership.editorID else { return }
        refreshHomeMascotContext()
        mascotSession.finishEditing(id: id)
    }

    private func didDismissTaskDetail() {
        // Native completion, including a committed interactive dismissal, is the handoff.
        finishMascotEditing()
        presentPendingUpdateFeedback()
    }

    private func presentPendingUpdateFeedback() {
        guard homeMascotContext.isVisible, galleryItem == nil else { return }
        let todoFeedback = appContext.homeViewModel.consumeUpdateFeedback()
        let periodicFeedback = appContext.routinesViewModel.consumeUpdateFeedback()
        guard let feedback = displayedRootSurface == .routines ? periodicFeedback : todoFeedback else { return }
        mascotSession.presentUpdateNotice(feedback)
    }

    private func invalidateUpdateAttention() {
        mascotSession.cancelUpdateNotice()
        appContext.homeViewModel.invalidateUpdateFeedback()
        appContext.routinesViewModel.invalidateUpdateFeedback()
    }

    private func presentTaskCreation(
        domain: TaskMorphDomain,
        title: String? = nil
    ) {
        guard taskCreationDestination == nil, activeTaskDetailPresentation == nil,
              !mascotSession.isEditing else { return }
        switch domain {
        case .todo:
            appContext.homeViewModel.beginTaskCreation()
            if let title, title.isEmpty == false {
                appContext.homeViewModel.updateTaskCreationDraft { $0.title = title }
            }
            guard let session = appContext.homeViewModel.taskCreationSession else { return }
            mascotSession.beginEditing(id: session.id)
            taskCreationDestination = .todo(session.id)
        case .periodic:
            appContext.routinesViewModel.beginTaskCreation(
                defaultCycle: appContext.router.pendingPeriodicCycle ?? appContext.routinesViewModel.selectedCycle
            )
            if let title, title.isEmpty == false {
                appContext.routinesViewModel.updateCreationDraft { $0.title = title }
            }
            guard let session = appContext.routinesViewModel.creationSession else { return }
            mascotSession.beginEditing(id: session.id)
            taskCreationDestination = .periodic(session.id)
        }
    }

    private func synchronizeComposerPresentation(router: AppRouter) {
        guard let route = router.activeComposer else { return }

        guard taskCreationDestination == nil else {
            router.clearComposerRequest()
            return
        }
        let title = router.pendingComposerTitle
        router.clearComposerRequest()
        openComposer(route, title: title)
    }

    private func openComposer(_ route: ComposerRoute, title: String? = nil) {
        switch route {
        case .newTask:
            presentTaskCreation(domain: .todo, title: title)
        case .newPeriodicTask:
            presentTaskCreation(domain: .periodic, title: title)
        }
    }

    @ViewBuilder
    private func taskCreationView(destination: TaskCreationDestination) -> some View {
        let creation = TaskCreationView(
            destination: destination,
            homeViewModel: appContext.homeViewModel,
            routinesViewModel: appContext.routinesViewModel,
            mascot: mascotSession.editor(id: destination.id),
            onCancel: { taskCreationDestination = nil },
            onCreated: completeTaskCreation
        )
        if !reduceMotion {
            creation.navigationTransition(
                .zoom(sourceID: TaskCreationTransitionSource.addButton, in: taskCreationTransition)
            )
        } else {
            creation.navigationTransition(.automatic)
        }
    }

    private func completeTaskCreation(domain: TaskMorphDomain, id: UUID) {
        pendingCreatedTaskReveal = switch domain {
        case .todo:
            .todo(id)
        case .periodic:
            .periodic(id)
        }
        taskCreationDestination = nil
    }

    private func revealCreatedTaskIfNeeded() {
        finishMascotEditing()
        guard let pendingCreatedTaskReveal else {
            // Interactive dismissal is equivalent to the explicit cancel action.
            appContext.homeViewModel.discardTaskCreation()
            appContext.routinesViewModel.discardTaskCreation()
            return
        }
        self.pendingCreatedTaskReveal = nil
        switch pendingCreatedTaskReveal {
        case .todo(let id):
            appContext.router.currentSurface = .today
            appContext.homeViewModel.revealCommittedTaskCreation(id)
        case .periodic(let id):
            appContext.routinesViewModel.revealCommittedTaskCreation(id)
        }
    }
}

struct HomeTitleAlignment: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27.2, *) {
            content.toolbarTitleAlignment(.center)
        } else {
            content
        }
    }
}

struct HomeToolbarTitle: ToolbarContent {
    let title: String
    let subtitle: String?
    let mascot: MascotPlaybackSession
    let hidden: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .title) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("together.home.title")
                .contentTransition(.opacity)
                .opacity(hidden ? 0 : 1)
                .accessibilityHidden(hidden)
        }
        if let subtitle {
            ToolbarItem(placement: .subtitle) {
                Text(subtitle)
                    .font(.footnote)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .opacity(hidden ? 0 : 1)
                    .accessibilityHidden(hidden)
                    .accessibilityIdentifier("together.home.subtitle")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            BrandMascotView(session: mascot, surface: .home, diameter: 40)
                .frame(width: 44, height: 44)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
