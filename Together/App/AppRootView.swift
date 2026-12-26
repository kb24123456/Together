import SwiftData
import SwiftUI

private enum AppRootRoute: Hashable {
    case completedRecords(HomeCompletionScope)
    case completedHistory(CompletedHistoryFilter)
    case executionReview
    case mascotTheatre
}

struct AppRootView: View {
    let mascotSession: MascotPlaybackSession
    @Environment(AppContext.self) private var appContext

    var body: some View {
        @Bindable var context = appContext
        Group {
            if let store = appContext.container.modelContainer {
                ScreenshotTimelineContext {
                    HomeRootContent(mascotSession: mascotSession)
                }.modelContainer(store)
            } else {
                HomeRootContent(mascotSession: mascotSession)
                    .modifier(ScreenshotBackgroundBlur())
            }
        }
        .environment(appContext)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    let mascotSession: MascotPlaybackSession
    @State private var isHomeMascotInteracting = false
    @State private var isFollowingDrag = false
    @State private var theatreInvitation: UUID?
    @State private var pendingGift: UInt64?
    @State private var rootNavigationPath = NavigationPath()
    @State private var taskCreationDestination: TaskCreationDestination?
    @State private var pendingCreatedTaskReveal: TaskCreationDestination?
    @State private var activeTaskDetailPresentation: TaskDetailPresentation?
    @State private var screenshotPeek: ScreenshotPeek?
    @Namespace private var screenshotDetailTransition
    @State private var isCompletionMenuPresented = false
    @State private var completionFeedback = HomeCompletionFeedback()
    @State private var completionMenuDismissRevision = 0
    @Namespace private var completionTransition
    @Namespace private var taskCreationTransition
    @Namespace private var taskDetailTransition

    private var homeMascot: MascotController { mascotSession.controller }

    private var displayedRootSurface: RootSurface {
        appContext.router.currentSurface
    }

    private var isHomeSurfaceVisible: Bool {
        rootNavigationPath.isEmpty
            && !appContext.router.isProfilePresented
            && activeTaskDetailPresentation == nil
            && taskCreationDestination == nil
    }

    private var homeMascotContext: MascotContext {
        MascotContext(
            isVisible: isHomeSurfaceVisible
                && scenePhase == .active
                && (screenshotPeek == nil || galleryItem != nil)
                && !appContext.homeViewModel.isOverdueSheetPresented
                && appContext.homeViewModel.dateArrangementSession == nil
                && !appContext.sessionStore.isAppLocked,
            hasOverdueTasks: displayedRootSurface == .today
                && appContext.homeViewModel.showsOverdueCapsule,
            isInteracting: isHomeMascotInteracting || isFollowingDrag || isCompletionMenuPresented || screenshotPeek != nil
                || appContext.homeViewModel.isBatchSelecting || mascotSession.isShowingUpdateNotice,
            allowsStories: displayedRootSurface == .today && appContext.homeViewModel.isViewingToday
                && appContext.homeViewModel.loadState == .loaded
        )
    }

    private var canGreetMascot: Bool {
        let context = homeMascotContext
        return context.isVisible && !context.isInteracting && !mascotSession.isEditing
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
                        enabled: isHomeSurfaceVisible && screenshotPeek == nil && !isCompletionMenuPresented,
                        creationTransition: taskCreationTransition, create: createTask
                    ))
                    .modifier(ScreenshotPeekLayer(selection: $screenshotPeek))
                    .allowsHitTesting(activeTaskDetailPresentation == nil)
                    .toolbar {
                        topToolbar(router: router)
                        batchToolbar()
                    }
                    .modifier(HomeTitleAlignment())
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationDestination(for: AppRootRoute.self) { route in
                        switch route {
                        case .completedRecords(let scope):
                            HomeCompletedPage(scope: scope, viewModel: appContext.homeViewModel) {
                                let filter: CompletedHistoryFilter = scope == .today ? .specificDay(.now) : .week
                                rootNavigationPath.append(AppRootRoute.completedHistory(filter))
                            }
                            .homeCompletionZoom(in: completionTransition, reduceMotion: reduceMotion)
                        case .completedHistory(let filter):
                            CompletedHistoryView(
                                viewModel: appContext.profileViewModel.makeCompletedHistoryViewModel(initialFilter: filter)
                            )
                        case .executionReview:
                            ExecutionReviewView(
                                loadReview: appContext.profileViewModel.executionReview,
                                loadTaskReview: appContext.profileViewModel.taskLifecycleReview
                            )
                            .homeCompletionZoom(in: completionTransition, reduceMotion: reduceMotion)
                        case .mascotTheatre:
                            MascotTheatreView()
                        }
                    }
            }
            .overlay {
                if displayedRootSurface == .screenshots {
                    GalleryMascotHost(session: mascotSession)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                } else if displayedRootSurface == .today, homeMascotContext.isVisible,
                          screenshotPeek == nil, !isCompletionMenuPresented,
                          !appContext.homeViewModel.isBatchSelecting, !reduceMotion {
                    HomeCompletionLiftOverlay(viewModel: appContext.homeViewModel, feedback: completionFeedback)
                }
            }
            .environment(completionFeedback)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                completionFeedback.reset()
                discardGift()
                homeMascot.recordUserActivity()
                Task { await appContext.homeViewModel.refreshCompletionCounts() }
            }
        }
        .allowsHitTesting(!router.isProfilePresented)
        .accessibilityHidden(router.isProfilePresented)
        .overlay {
            // Keep the tab and its scroll position alive below a separate settings stack.
            ZStack {
                if router.isProfilePresented {
                    NavigationStack {
                        ProfileView(viewModel: appContext.profileViewModel)
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .leading))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(
                reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.32),
                value: router.isProfilePresented
            )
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
        .onChange(of: isCompletionMenuPresented) { _, presented in
            if presented {
                mascotSession.cancelUpdateNotice()
            } else if !mascotSession.isEditing {
                presentPendingUpdateFeedback()
            }
        }
    }

    private var routedContent: some View {
        let router = appContext.router
        return presentedRootContent
        .onChange(of: isHomeSurfaceVisible) { _, visible in
            if !visible { screenshotPeek = nil }
        }
        .onChange(of: observesPageTouches) { _, enabled in
            if !enabled { isFollowingDrag = false }
        }
        .onChange(of: galleryItem?.id) { _, id in
            if id != nil { mascotSession.cancelUpdateNotice() }
        }
        .onChange(of: rootNavigationPath.count) { _, count in
            if count > 0 { invalidateUpdateAttention() }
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
    }

    private var homeActivityContent: some View {
        routedContent
        .onChange(of: homeMascotContext, initial: true) { _, _ in
            pendingGift = nil
            if !canGreetMascot { theatreInvitation = nil }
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
        .onChange(of: displayedRootSurface) { previous, _ in
            if previous == .routines { appContext.routinesViewModel.releaseCard(showFeedback: false) }
            screenshotPeek = nil
            isCompletionMenuPresented = false
            appContext.homeViewModel.cancelBatchSelection()
            invalidateUpdateAttention()
            isHomeMascotInteracting = false
            isFollowingDrag = false
            recordHomeMascotActivity(changedPage: true)
            let x: Float = switch displayedRootSurface {
            case .today: -0.94
            case .routines: -0.50
            case .screenshots: -0.12
            }
            mascotSession.followPage(SIMD2(x, -0.92), duration: 0.50)
        }
    }

    var body: some View {
        homeActivityContent
        .task(id: theatreInvitation) {
            guard let invitation = theatreInvitation else { return }
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            guard theatreInvitation == invitation else { return }
            theatreInvitation = nil
        }
        .onChange(of: mascotSession.animationAllowed) { _, allowed in
            if !allowed {
                theatreInvitation = nil
                discardGift()
            }
        }
        .onChange(of: completionFeedback.pulse?.id) { _, id in
            // Follow the settled +N once, not each tap while the count is changing.
            guard let id, displayedRootSurface == .today, !dynamicTypeSize.isAccessibilitySize else { return }
            respondToCompletion(.count)
            pendingGift = canReceiveGift(id) ? id : nil
        }
        .task(id: pendingGift) {
            guard let revision = pendingGift else { return }
            // Wait for the number and the glance to settle. A touch, a cover,
            // or a new local revision invalidates this cue.
            do { try await Task.sleep(for: .seconds(MascotFeedback.Kind.count.duration + 0.16)) }
            catch { return }
            guard pendingGift == revision, !Task.isCancelled else { return }
            if canReceiveGift(revision) { homeMascot.offerGift() }
            if homeMascot.presentation.episode != .gift { pendingGift = nil }
        }
        .onChange(of: pendingGift.map(canReceiveGift)) { _, eligible in
            guard eligible == false else { return }
            pendingGift = nil
            if homeMascot.presentation.episode == .gift { homeMascot.recordUserActivity() }
        }
        .onChange(of: pendingGift == nil ? nil : homeMascot.presentation.episode) { old, next in
            if old == .gift && next != .gift { pendingGift = nil }
        }
        .onChange(of: appContext.homeViewModel.galleryCompletionRevision) { _, _ in
            if displayedRootSurface == .screenshots { respondToCompletion(.acknowledge) }
        }
        .onChange(of: appContext.routinesViewModel.completionFeedbackRevision) { _, _ in
            if displayedRootSurface == .routines { respondToCompletion(.celebrate) }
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
            pendingGift = nil
            isHomeMascotInteracting = false
            invalidateUpdateAttention(preservingEditsFor: activeTaskDetailPresentation?.route.id)
            mascotSession.updateHomeContext(MascotContext(), observingToday: false)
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
            isRootSurfaceVisible: isHomeSurfaceVisible,
            isScreenshotPeekPresented: screenshotPeek != nil,
            isCompletionMenuPresented: $isCompletionMenuPresented,
            completionMenuDismissRevision: completionMenuDismissRevision,
            completionTransition: completionTransition,
            onExecutionReviewTapped: {
                guard rootNavigationPath.isEmpty else { return }
                rootNavigationPath.append(AppRootRoute.executionReview)
            },
            onCreateTask: createTask,
            taskDetailTransition: taskDetailTransition,
            onOpenTaskDetail: openTaskDetail,
            onCompletedRecordsTapped: { scope in
                guard rootNavigationPath.isEmpty else { return }
                rootNavigationPath.append(AppRootRoute.completedRecords(scope))
            },
            onOverdueResolved: {
                if displayedRootSurface == .today { respondToCompletion(.relief) }
            },
            onInteractionChanged: updateHomeMascotInteraction,
            onReadTask: {
                guard canGreetMascot else { return }
                if UIAccessibility.isVoiceOverRunning { recordHomeMascotActivity() }
                mascotSession.followPage(SIMD2(-0.78, -0.98), duration: 1.35)
            },
            onDateHeaderChanged: {
                guard isHomeMascotInteracting, displayedRootSurface == .today else { return }
                mascotSession.followPage(SIMD2(-0.98, -0.32), duration: 0.62)
            }
        )
        .gesture(MascotPageObservation(
            enabled: observesPageTouches,
            activity: { recordHomeMascotActivity() },
            dragging: { isFollowingDrag = $0 },
            look: { mascotSession.followPage($0, duration: 0.32) }
        ))
    }

    private var observesPageTouches: Bool {
        homeMascotContext.isVisible && !isCompletionMenuPresented && screenshotPeek == nil
            && !appContext.homeViewModel.isBatchSelecting && mascotSession.animationAllowed
    }

    private var galleryItem: ScreenshotPeek? {
        screenshotPeek?.gallery == nil ? nil : screenshotPeek
    }

    private func createTask() {
        guard isHomeSurfaceVisible, screenshotPeek == nil, !isCompletionMenuPresented,
              !appContext.homeViewModel.isBatchSelecting else { return }
        HomeInteractionFeedback.selection()
        openComposer(displayedRootSurface.composer)
    }

    private func refreshHomeMascotContext(changedPage: Bool = false) {
        let context = homeMascotContext
        if !context.isVisible { isHomeMascotInteracting = false }
        mascotSession.updateHomeContext(context, observingToday: displayedRootSurface == .today
            && appContext.homeViewModel.isViewingToday, changedPage: changedPage)
    }

    private func respondToCompletion(_ kind: MascotFeedback.Kind) {
        guard homeMascotContext.isVisible, !isHomeMascotInteracting, !isCompletionMenuPresented,
              !mascotSession.isEditing, !mascotSession.isShowingUpdateNotice, screenshotPeek == nil else { return }
        refreshHomeMascotContext()
        homeMascot.requestFeedback(kind)
    }

    private func canReceiveGift(_ revision: UInt64) -> Bool {
        canGreetMascot && mascotSession.animationAllowed && homeMascotContext.allowsStories
            && !homeMascotContext.hasOverdueTasks && !dynamicTypeSize.isAccessibilitySize
            && appContext.homeViewModel.isFinalCheckToday(revision)
    }

    private func updateHomeMascotInteraction(_ isInteracting: Bool) {
        let next = isInteracting && homeMascotContext.isVisible
        guard next != isHomeMascotInteracting else { return }
        isHomeMascotInteracting = next
        refreshHomeMascotContext()
    }

    private func discardGift() {
        appContext.homeViewModel.discardFinalCheck()
        pendingGift = nil
    }

    private func recordHomeMascotActivity(changedPage: Bool = false) {
        discardGift()
        theatreInvitation = nil
        refreshHomeMascotContext(changedPage: changedPage)
        homeMascot.recordUserActivity(changedPage: changedPage)
    }

    private func openMascotTheatre() {
        guard canGreetMascot else { return }
        theatreInvitation = nil
        rootNavigationPath.append(AppRootRoute.mascotTheatre)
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
                Button {
                    if isCompletionMenuPresented {
                        // Let the menu finish its reverse morph before releasing the home controls.
                        completionMenuDismissRevision &+= 1
                        return
                    }
                    guard isHomeSurfaceVisible, screenshotPeek == nil else { return }
                    HomeInteractionFeedback.selection()
                    invalidateUpdateAttention()
                    router.isProfilePresented = true
                } label: {
                    HomeActionIcon.settings
                }
                .accessibilityLabel("设置")
                .accessibilityIdentifier("together.home.settings")
                .opacity(hidden ? 0 : 1)
                .disabled(hidden)
                .accessibilityHidden(hidden || isCompletionMenuPresented)
            }
        }
        .sharedBackgroundVisibility(hidden ? .hidden : .automatic)

        let item = galleryItem
        let heading = item?.heading
        HomeToolbarTitle(title: heading?.title ?? surface.tabTitle,
                         subtitle: item.flatMap { heading?.subtitle(index: $0.currentIndex, count: $0.ids.count) },
                         mascot: mascotSession, hidden: hidden || item?.zoomed == true,
                         interactive: canGreetMascot, invited: theatreInvitation != nil,
                         onContact: discardGift,
                         invite: { if canGreetMascot { theatreInvitation = UUID() } },
                         openTheatre: openMascotTheatre)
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

    private func openTaskDetail(_ route: TaskDetailRoute) {
        guard isHomeSurfaceVisible, !mascotSession.isEditing else { return }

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
        appContext.homeViewModel.invalidateUpdateFeedback(preservingEditsFor: route.id)
        appContext.routinesViewModel.invalidateUpdateFeedback(preservingCard: true)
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
        guard homeMascotContext.isVisible, galleryItem == nil, !isCompletionMenuPresented else { return }
        let todoFeedback = appContext.homeViewModel.consumeUpdateFeedback()
        let periodicFeedback = appContext.routinesViewModel.consumeUpdateFeedback()
        guard let feedback = displayedRootSurface == .routines ? periodicFeedback : todoFeedback else { return }
        mascotSession.presentUpdateNotice(feedback)
    }

    private func invalidateUpdateAttention(preservingEditsFor editorID: UUID? = nil) {
        mascotSession.cancelUpdateNotice()
        appContext.homeViewModel.invalidateUpdateFeedback(preservingEditsFor: editorID)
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
    let interactive: Bool
    let invited: Bool
    let onContact: () -> Void
    let invite: () -> Void
    let openTheatre: () -> Void

    var body: some ToolbarContent {
        if interactive && invited {
            ToolbarItem(placement: .principal) {
                Button(action: openTheatre) {
                    HStack(spacing: 4) {
                        Text("小球剧场").font(.headline)
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    }
                    .lineLimit(1)
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("together.home.mascot.theatre")
            }
        } else {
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
                .overlay {
                    if interactive {
                        MascotHomeControl(session: mascot, onContact: onContact, invite: invite, openTheatre: openTheatre)
                            .frame(width: 44, height: 44)
                    }
                }
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
