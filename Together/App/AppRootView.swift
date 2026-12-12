import PhotosUI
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
    @State private var activeOCRSourceSession: OCRSourceSheetSession?
    @State private var pendingOCRReviewSession: OCRReviewSession?
    @State private var isPresentingDirectOCRPhotoPicker = false
    @State private var directOCRPhotoPickerSelection: [PhotosPickerItem] = []
    @State private var directOCRProcessingTask: Task<Void, Never>?
    @State private var directOCRProcessingSessionID: UUID?
    @State private var directOCRViewModel: OCRImportViewModel?
    @State private var isPresentingDirectOCRCamera = false
    @State private var taskCreationDestination: TaskCreationDestination?
    @State private var pendingCreatedTaskReveal: TaskCreationDestination?
    @State private var activeTaskDetailPresentation: TaskDetailPresentation?
    @State private var screenshotPeek: ScreenshotPeek?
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
            && activeOCRSourceSession == nil
            && pendingOCRReviewSession == nil
            && appContext.router.activeOCRReviewSession == nil
            && isPresentingDirectOCRPhotoPicker == false
            && isPresentingDirectOCRCamera == false
            && taskCreationDestination == nil
    }

    private var homeMascotContext: MascotContext {
        MascotContext(
            isVisible: isHomeSurfaceVisible
                && scenePhase == .active
                && screenshotPeek == nil
                && !isWeeklyReviewMenuPresented
                && !appContext.homeViewModel.isOverdueSheetPresented
                && !appContext.homeViewModel.isWeeklyCompletedSheetPresented
                && appContext.homeViewModel.dateArrangementSession == nil
                && !appContext.sessionStore.isAppLocked,
            isProcessing: directOCRViewModel?.flowState == .processing,
            hasOverdueTasks: displayedRootSurface != .routines
                && appContext.homeViewModel.showsOverdueCapsule,
            isInteracting: isHomeMascotInteracting
        )
    }

    private var observesHomeMascotTime: Bool {
        homeMascotContext.isVisible && scenePhase == .active
    }

    @ViewBuilder
    private var presentedRootContent: some View {
        @Bindable var router = appContext.router

        ZStack {
            NavigationStack(path: $rootNavigationPath) {
                rootSurfaceView(router: router)
                    .modifier(ScreenshotPeekLayer(selection: $screenshotPeek))
                    .allowsHitTesting(activeTaskDetailPresentation == nil)
                    .toolbar {
                        if #available(iOS 26.0, *) {
                            topToolbar(router: router)
                                .sharedBackgroundVisibility(.hidden)
                        } else {
                            topToolbar(router: router)
                        }
                        bottomToolbar(router: router)
                    }
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .navigationBarTitleDisplayMode(.inline)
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
            .blur(radius: weeklyReviewBackgroundBlurRadius)
            .animation(weeklyReviewMenuAnimation, value: isWeeklyReviewMenuPresented)
            .accessibilityHidden(isWeeklyReviewMenuPresented)

            weeklyReviewMenuOverlay
                .zIndex(20)
        }
        .background(Color.clear)
        .sheet(item: $activeOCRSourceSession, onDismiss: {
            guard let pendingOCRReviewSession else { return }
            router.activeOCRReviewSession = pendingOCRReviewSession
            self.pendingOCRReviewSession = nil
        }) { session in
            OCRSourceSheet(
                session: session,
                onReviewReady: { completedSession in
                    pendingOCRReviewSession = OCRReviewSession(
                        viewModel: completedSession.viewModel,
                        availableHeight: completedSession.availableHeight
                    )
                    activeOCRSourceSession = nil
                },
                onRetryCamera: {
                    activeOCRSourceSession = nil
                    isPresentingDirectOCRCamera = true
                }
            )
        }
        .sheet(item: $router.activeOCRReviewSession) { session in
            OCRReviewSheet(
                session: session,
                appContext: appContext
            )
        }
        .photosPicker(
            isPresented: $isPresentingDirectOCRPhotoPicker,
            selection: $directOCRPhotoPickerSelection,
            maxSelectionCount: 6,
            matching: .images,
            preferredItemEncoding: .current
        )
        .onChange(of: directOCRPhotoPickerSelection) { _, newValue in
            loadDirectOCRPhotos(from: newValue)
        }
        .fullScreenCover(isPresented: $isPresentingDirectOCRCamera) {
            OCRNativeCameraPicker(
                onCapture: { image in
                    isPresentingDirectOCRCamera = false
                    handleDirectOCRCapture(image)
                },
                onCancel: {
                    isPresentingDirectOCRCamera = false
                }
            )
            .ignoresSafeArea()
        }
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
        @Bindable var router = appContext.router

        presentedRootContent
        .onChange(of: isHomeSurfaceVisible) { _, visible in
            if !visible { screenshotPeek = nil }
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
            if phase != .active { invalidateUpdateAttention() }
        }
        .onChange(of: appContext.sessionStore.isAppLocked) { _, isLocked in
            if isLocked { invalidateUpdateAttention() }
        }
        .onChange(of: displayedRootSurface) { _, _ in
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
    private func rootSurfaceView(router: AppRouter) -> some View {
        HomeView(
            viewModel: appContext.homeViewModel,
            routinesViewModel: appContext.routinesViewModel,
            isRoutinesModePresented: displayedRootSurface == .routines,
            isRootSurfaceVisible: isHomeSurfaceVisible,
            isScreenshotPeekPresented: screenshotPeek != nil,
            isWeeklyReviewMenuPresented: $isWeeklyReviewMenuPresented,
            weeklyReviewMenuSourceFrame: $weeklyReviewMenuSourceFrame,
            weeklyReviewMenuFocus: $weeklyReviewMenuFocus,
            onCreateTaskTapped: {
                presentTaskCreation(domain: .todo)
            },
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

    private var homeControlVisibility: ScreenshotControlVisibility {
        ScreenshotControlVisibility(peek: screenshotPeek)
    }

    @ToolbarContentBuilder
    private func topToolbar(router: AppRouter) -> some ToolbarContent {
        let showsModePicker = appContext.sessionStore.activeMode == .single
        let isRoutinesModeActive = displayedRootSurface == .routines

        if displayedRootSurface == .today, appContext.homeViewModel.isBatchSelecting {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") {
                    appContext.homeViewModel.cancelBatchSelection()
                }
                .disabled(appContext.homeViewModel.isBatchProcessing)
                .accessibilityIdentifier("together.batch-snooze.cancel")
            }
        } else if displayedRootSurface == .today {
            ToolbarItem(placement: .topBarLeading) {
                ScreenshotPeekCloseButton(selection: $screenshotPeek)
            }
        }

        ToolbarItem(placement: .principal) {
            ZStack {
                if showsModePicker {
                    if dynamicTypeSize.isAccessibilitySize {
                        Menu {
                            Picker("任务模式", selection: rootModeSelection(router: router)) {
                                Text("待办").tag(RootSurface.today)
                                Text("定期").tag(RootSurface.routines)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(isRoutinesModeActive ? "定期" : "待办")
                                Image(systemName: "chevron.down")
                                    .font(.caption.weight(.semibold))
                            }
                            .font(.headline)
                            .foregroundStyle(AppTheme.colors.title)
                        }
                        .accessibilityIdentifier("together.mode-picker")
                        .accessibilityLabel("任务模式")
                        .accessibilityValue(isRoutinesModeActive ? "定期任务" : "待办任务")
                        .accessibilityHint("选择待办或定期模式")
                    } else {
                        HStack(spacing: 0) {
                            rootModeButton(
                                title: "待办",
                                surface: .today,
                                isSelected: isRoutinesModeActive == false,
                                router: router
                            )
                            rootModeButton(
                                title: "定期",
                                surface: .routines,
                                isSelected: isRoutinesModeActive,
                                router: router
                            )
                        }
                        .frame(width: 144, height: 44)
                        .accessibilityIdentifier("together.mode-picker")
                    }
                } else {
                    Text("待办")
                        .font(.headline)
                        .foregroundStyle(AppTheme.colors.title)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .opacity(mascotSession.isShowingUpdateNotice ? 0 : 1)
            .animation(.easeInOut(duration: 0.12), value: mascotSession.isShowingUpdateNotice)
            .allowsHitTesting(!mascotSession.isShowingUpdateNotice)
            .disabled(mascotSession.isShowingUpdateNotice)
            .accessibilityHidden(mascotSession.isShowingUpdateNotice)
            .modifier(homeControlVisibility)
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                HomeInteractionFeedback.selection()
                refreshHomeMascotContext()
                homeMascot.requestAcknowledgement()
                openProfile(router: router)
            } label: {
                BrandMascotView(session: mascotSession, surface: .home, diameter: 40)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(mascotSession.isShowingUpdateNotice)
            .accessibilityHidden(mascotSession.isShowingUpdateNotice)
            .accessibilityLabel("打开个人页")
            .accessibilityHint("查看个人资料和设置")
            .accessibilityIdentifier("together.brand-mascot.profile")
            .modifier(homeControlVisibility)
        }
    }

    @ToolbarContentBuilder
    private func bottomToolbar(router: AppRouter) -> some ToolbarContent {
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
        } else {
            ToolbarItem(placement: .bottomBar) {
                Menu {
                    Button(action: openDirectOCRCamera) {
                        Label("相机", systemImage: "camera")
                    }
                    Button(action: openDirectOCRPhotoPicker) {
                        Label("照片", systemImage: "photo.on.rectangle")
                    }
                    Button { openDirectOCRPaste(.pasteScreenshot) } label: {
                        Label("粘贴截图", systemImage: "viewfinder")
                    }
                    Button { openDirectOCRPaste(.pasteText) } label: {
                        Label("粘贴文字", systemImage: "doc.on.clipboard")
                    }
                } label: {
                    Label("OCR 导入", systemImage: "doc.text.viewfinder")
                        .labelStyle(.iconOnly)
                }
                .modifier(ScreenshotControlVisibility(peek: screenshotPeek, followsDrag: false))
                .accessibilityIdentifier("together.bottom-toolbar.ocr")
                .accessibilityHint("拍摄、选择照片或粘贴截图和文字生成草稿")
            }
            .sharedBackgroundVisibility(screenshotPeek?.expanded == true ? .hidden : .automatic)

            ToolbarSpacer(.flexible, placement: .bottomBar)

            ToolbarItem(placement: .bottomBar) {
                Button {
                    HomeInteractionFeedback.selection()
                    openContextualComposer(router: router)
                } label: {
                    Label("新建", systemImage: "plus")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.white)
                }
                .buttonStyle(.borderedProminent)
                .tint(.black)
                .matchedTransitionSource(
                    id: TaskCreationTransitionSource.addButton,
                    in: taskCreationTransition
                )
                .accessibilityIdentifier("together.bottom-toolbar.add")
                .accessibilityHint("在当前视图下新建一项")
                .modifier(ScreenshotControlVisibility(peek: screenshotPeek, followsDrag: false))
            }
            .sharedBackgroundVisibility(screenshotPeek?.expanded == true ? .hidden : .automatic)
        }
    }

    private func rootModeButton(
        title: String,
        surface: RootSurface,
        isSelected: Bool,
        router: AppRouter
    ) -> some View {
        Button {
            selectRootSurface(surface, router: router)
        } label: {
            HomeModeSelectionLabel(
                title: title,
                isSelected: isSelected
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(HomeModePlainButtonStyle())
        .frame(width: 72, height: 44)
        .accessibilityIdentifier("together.mode-picker.\(surface == .today ? "today" : "routines")")
        .accessibilityLabel("\(title)任务")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isSelected ? "当前模式" : "切换到\(title)任务")
    }

    // MARK: - Surface routing

    private var rootModeAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.18)
            : .spring(response: 0.38, dampingFraction: 0.88)
    }

    private func openProfile(router: AppRouter) {
        guard router.isProfilePresented == false else { return }
        router.isProfilePresented = true
    }

    private func openContextualComposer(router: AppRouter) {
        switch displayedRootSurface {
        case .today:
            presentTaskCreation(domain: .todo)
        case .routines:
            presentTaskCreation(domain: .periodic)
        }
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
            guard appContext.homeViewModel.timelineEntry(for: id)?.isCompleted == false else { return }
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
                    in: taskDetailTransition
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
        guard homeMascotContext.isVisible else { return }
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
        switch route {
        case .newTask:
            presentTaskCreation(domain: .todo, title: title)
        case .newPeriodicTask:
            presentTaskCreation(domain: .periodic, title: title)
        }
    }

    @ViewBuilder
    private func taskCreationView(destination: TaskCreationDestination) -> some View {
        if reduceMotion {
            TaskCreationView(
                destination: destination,
                homeViewModel: appContext.homeViewModel,
                routinesViewModel: appContext.routinesViewModel,
                mascot: mascotSession.editor(id: destination.id),
                onCancel: { taskCreationDestination = nil },
                onCreated: completeTaskCreation
            )
            .navigationTransition(.automatic)
        } else {
            TaskCreationView(
                destination: destination,
                homeViewModel: appContext.homeViewModel,
                routinesViewModel: appContext.routinesViewModel,
                mascot: mascotSession.editor(id: destination.id),
                onCancel: { taskCreationDestination = nil },
                onCreated: completeTaskCreation
            )
            .navigationTransition(
                .zoom(
                    sourceID: TaskCreationTransitionSource.addButton,
                    in: taskCreationTransition
                )
            )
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
            appContext.homeViewModel.revealCommittedTaskCreation(id)
        case .periodic(let id):
            appContext.routinesViewModel.revealCommittedTaskCreation(id)
        }
    }

    private func openDirectOCRPhotoPicker() {
        HomeInteractionFeedback.selection()
        cancelDirectOCRProcessing()
        directOCRPhotoPickerSelection = []
        isPresentingDirectOCRPhotoPicker = true
    }

    private func openDirectOCRCamera() {
        HomeInteractionFeedback.selection()
        cancelDirectOCRProcessing()
        isPresentingDirectOCRCamera = true
    }

    private func openDirectOCRPaste(_ source: OCRSourceKind) {
        HomeInteractionFeedback.selection()
        cancelDirectOCRProcessing()
        activeOCRSourceSession = OCRSourceSheetSession(source: source)
    }

    private func handleDirectOCRCapture(_ image: UIImage) {
        cancelDirectOCRProcessing()
        let sessionID = UUID()
        directOCRProcessingSessionID = sessionID
        directOCRProcessingTask = Task { @MainActor in
            defer { finishDirectOCRProcessing(sessionID: sessionID) }
            guard isCurrentOCRProcessingSession(sessionID) else { return }
            let viewModel = OCRImportViewModel()
            directOCRViewModel = viewModel
            await viewModel.processImages([image])
            guard isCurrentOCRProcessingSession(sessionID) else { return }
            presentDirectOCRResult(viewModel)
        }
    }

    private func loadDirectOCRPhotos(from items: [PhotosPickerItem]) {
        guard items.isEmpty == false else { return }
        directOCRPhotoPickerSelection = []
        cancelDirectOCRProcessing()
        let sessionID = UUID()
        directOCRProcessingSessionID = sessionID
        directOCRProcessingTask = Task { @MainActor in
            defer { finishDirectOCRProcessing(sessionID: sessionID) }
            var images: [UIImage] = []
            for item in items {
                guard isCurrentOCRProcessingSession(sessionID) else { return }
                let data = try? await item.loadTransferable(type: Data.self)
                guard isCurrentOCRProcessingSession(sessionID) else { return }
                if let data, let image = UIImage(data: data) {
                    images.append(image)
                }
            }
            guard images.isEmpty == false else { return }
            let viewModel = OCRImportViewModel()
            directOCRViewModel = viewModel
            await viewModel.processImages(images)
            guard isCurrentOCRProcessingSession(sessionID) else { return }
            presentDirectOCRResult(viewModel)
        }
    }

    private func isCurrentOCRProcessingSession(_ sessionID: UUID) -> Bool {
        !Task.isCancelled && directOCRProcessingSessionID == sessionID
    }

    private func cancelDirectOCRProcessing() {
        directOCRProcessingTask?.cancel()
        directOCRProcessingSessionID = nil
        directOCRProcessingTask = nil
        directOCRViewModel = nil
        refreshHomeMascotContext()
    }

    private func finishDirectOCRProcessing(sessionID: UUID) {
        guard directOCRProcessingSessionID == sessionID else { return }
        directOCRProcessingSessionID = nil
        directOCRProcessingTask = nil
        directOCRViewModel = nil
        refreshHomeMascotContext()
    }

    private func presentDirectOCRResult(_ viewModel: OCRImportViewModel) {
        switch viewModel.flowState {
        case .review:
            appContext.router.activeOCRReviewSession = OCRReviewSession(
                viewModel: viewModel,
                availableHeight: OCRWindowMetrics.availableHeight
            )
        case .failed:
            activeOCRSourceSession = OCRSourceSheetSession(viewModel: viewModel)
        default:
            break
        }
    }

    private func rootModeSelection(router: AppRouter) -> Binding<RootSurface> {
        Binding(
            get: {
                displayedRootSurface == .routines ? .routines : .today
            },
            set: { surface in
                selectRootSurface(surface, router: router)
            }
        )
    }

    private func selectRootSurface(_ surface: RootSurface, router: AppRouter) {
        guard router.isProfilePresented == false else { return }
        guard router.activeComposer == nil else { return }
        guard surface == .today || surface == .routines else { return }
        guard router.currentSurface != surface else { return }

        HomeInteractionFeedback.selection()
        recordHomeMascotActivity()

        withAnimation(rootModeAnimation) {
            router.currentSurface = surface
        }
    }

}

private struct HomeModeSelectionLabel: View {
    let title: String
    let isSelected: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Metrics {
        static let inactiveFontSize: CGFloat = 17
        static let activeFontSize: CGFloat = 21.5
        static let transitionDuration = 0.26

        static let inactiveHiddenScale = activeFontSize / inactiveFontSize
        static let activeHiddenScale = inactiveFontSize / activeFontSize
    }

    var body: some View {
        ZStack {
            Text(title)
                .font(
                    AppTheme.typography.scaled(
                        Metrics.inactiveFontSize,
                        weight: .regular,
                        relativeTo: .headline
                    )
                )
                .foregroundStyle(AppTheme.colors.textTertiary)
                .scaleEffect(inactiveScale)
                .opacity(isSelected ? 0 : 1)

            Text(title)
                .font(
                    AppTheme.typography.scaled(
                        Metrics.activeFontSize,
                        weight: .bold,
                        relativeTo: .headline
                    )
                )
                .foregroundStyle(AppTheme.colors.title)
                .scaleEffect(activeScale)
                .opacity(isSelected ? 1 : 0)
        }
        .animation(selectionAnimation, value: isSelected)
    }

    private var inactiveScale: CGFloat {
        guard reduceMotion == false else { return 1 }
        return isSelected ? Metrics.inactiveHiddenScale : 1
    }

    private var activeScale: CGFloat {
        guard reduceMotion == false else { return 1 }
        return isSelected ? 1 : Metrics.activeHiddenScale
    }

    private var selectionAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.16)
            : .smooth(duration: Metrics.transitionDuration, extraBounce: 0)
    }
}

private struct HomeModePlainButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.94 : 1))
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(pressAnimation(isPressed: configuration.isPressed), value: configuration.isPressed)
    }

    private func pressAnimation(isPressed: Bool) -> Animation {
        if reduceMotion {
            return .easeOut(duration: 0.08)
        }
        return isPressed
            ? .easeOut(duration: 0.09)
            : .smooth(duration: 0.18, extraBounce: 0)
    }
}
