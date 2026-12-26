import SwiftUI
import UserNotifications
import AppIntents

@main
struct TogetherApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var notificationDelegate = AppNotificationDelegate()
    @State private var appBootstrapper: AppBootstrapper
    @State private var pendingDeepLinkURL: URL?
    @State private var mascotSession = MascotPlaybackSession()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let appBootstrapper = AppBootstrapper()
        _appBootstrapper = State(initialValue: appBootstrapper)
        #if DEBUG
        DebugResetCoordinator.applyPendingNukeIfNeeded()
        #endif
        StartupTrace.mark("TogetherApp.init")
        AppDependencyManager.shared.add(dependency: appBootstrapper)
        AppDependencyManager.shared.add(
            dependency: { @Sendable () async throws -> any TaskFollowIntentHandling in
                try await TaskFollowIntentHandler.make()
            }
        )
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                switch appBootstrapper.phase {
                case .ready:
                    if let appContext = appBootstrapper.appContext {
                        AppRootView(mascotSession: mascotSession)
                            .environment(appContext)
                            .environment(\.isScreenshotEditorPresented, screenshotCaptureBinding.wrappedValue != nil)
                            .overlay {
                                if appContext.sessionStore.isAppLocked {
                                    AppLockOverlay(
                                        biometricService: appContext.container.biometricAuthService,
                                        onUnlocked: {
                                            appContext.sessionStore.isAppLocked = false
                                            Task { await appContext.importSharedScreenshots() }
                                        }
                                    )
                                    .transition(.opacity)
                                }
                            }
                            .animation(.easeInOut(duration: 0.3), value: appContext.sessionStore.isAppLocked)
                    }
                case .restoringIdentity(let isSlow):
                    PersonalIdentityBootstrapView(
                        title: isSlow ? "数据恢复时间较长" : "正在恢复你的数据",
                        message: isSlow
                            ? "请保持网络连接；一二不会在恢复完成前创建第二个空间。"
                            : "正在从你的私人 iCloud 数据库恢复。",
                        primaryButtonTitle: nil,
                        onPrimaryAction: nil,
                        onUseLocally: {
                            Task { await appBootstrapper.startLocally() }
                        }
                    )
                case .requiresLocalStart:
                    PersonalIdentityBootstrapView(
                        title: "开始使用一二",
                        message: "iCloud 中没有发现已有数据。确认后将创建你的个人空间。",
                        primaryButtonTitle: "开始使用",
                        onPrimaryAction: {
                            Task { await appBootstrapper.startLocally() }
                        },
                        onUseLocally: nil
                    )
                case .identityFailed(let message):
                    PersonalIdentityBootstrapView(
                        title: "个人空间暂时不可用",
                        message: message,
                        primaryButtonTitle: "重试",
                        onPrimaryAction: {
                            Task { await appBootstrapper.retryIdentityResolution() }
                        },
                        onUseLocally: nil
                    )
                case .idle, .bootstrapping:
                    AppTheme.colors.background.ignoresSafeArea()
                case .persistenceFailed(let failure):
                    AppPersistenceFailureView(
                        failure: failure,
                        onRetry: {
                            Task {
                                await appBootstrapper.retryPersistenceBootstrap()
                            }
                        }
                    )
                }
            }
            .modifier(AppLaunchPresentation(
                session: mascotSession, phase: appBootstrapper.phase,
                isCovered: appBootstrapper.appContext?.sessionStore.isAppLocked == true
                    || screenshotCaptureBinding.wrappedValue != nil
            ))
            .preferredColorScheme(appBootstrapper.appContext?.appearanceManager.resolvedColorScheme)
            .fullScreenCover(item: screenshotCaptureBinding) { capture in
                if let appContext = appBootstrapper.appContext {
                    ScreenshotCaptureView(capture: capture, saveScreenshot: appContext.saveCapturedScreenshot) {
                        appBootstrapper.dismissScreenshotCapture(id: capture.id)
                    }
                    .modifier(MascotPlaybackEnvironment(session: nil))
                    .environment(\.isMascotSurfaceUncovered, !appContext.sessionStore.isAppLocked)
                    .presentationBackground(.clear)
                    .preferredColorScheme(appContext.appearanceManager.resolvedColorScheme)
                    .overlay {
                        if scenePhase != .active || appContext.sessionStore.isAppLocked {
                            Rectangle().fill(.background).ignoresSafeArea()
                        }
                    }
                    .accessibilityHidden(scenePhase != .active || appContext.sessionStore.isAppLocked)
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
                .task {
                    StartupTrace.mark("TogetherApp.root.task.start")
                    UNUserNotificationCenter.current().delegate = notificationDelegate
                    UNUserNotificationCenter.current().setNotificationCategories(
                        NotificationActionCatalog.categories
                    )
                    appDelegate.bootstrapper = appBootstrapper
                    await appBootstrapper.bootstrapIfNeeded()
                    await TaskCreationFeedbackActivity.dismissOrphanedActivities()
                    StartupTrace.mark("TogetherApp.root.task.end")
                }
                .task(id: appBootstrapper.isReady) {
                    guard appBootstrapper.isReady,
                          let appContext = appBootstrapper.appContext else { return }
                    StartupTrace.mark("TogetherApp.ready.task.start")
                    notificationDelegate.configure(appContext: appContext)
                    await appContext.performPostLaunchWorkIfNeeded()
                    // Keep cold-launch notification destinations pending until
                    // identity restoration or the user's local start finishes.
                    if let taskID = appDelegate.consumePendingTaskIDFromNotification() {
                        appContext.rememberDeepLinkTaskID(taskID)
                        await appContext.consumeDeepLinkTaskIDIfAny()
                    }
                    if let pendingDeepLinkURL {
                        self.pendingDeepLinkURL = nil
                        appContext.handleDeepLink(url: pendingDeepLinkURL)
                    }
                    StartupTrace.mark("TogetherApp.ready.task.end")
                }
                .onOpenURL { url in
                    if appBootstrapper.isReady, let appContext = appBootstrapper.appContext {
                        appContext.handleDeepLink(url: url)
                    } else {
                        pendingDeepLinkURL = url
                    }
                }
                .onChange(of: scenePhase) { _, newPhase in
                    guard let appContext = appBootstrapper.appContext,
                          appBootstrapper.phase == .ready
                    else { return }

                    switch newPhase {
                    case .background:
                        appContext.handleAppEnteredBackground()
                        let lockEnabled = appContext.sessionStore.currentUser?.preferences.appLockEnabled == true
                        if lockEnabled {
                            appContext.sessionStore.isAppLocked = true
                        }
                        // SwiftData handles CloudKit scheduling for the private database.
                    case .active:
                        appContext.updateSyncPolling()
                        Task { await appContext.handleAppBecameActive() }
                    default:
                        break
                    }
                }
        }
    }

    private var screenshotCaptureBinding: Binding<ScreenshotCapture?> {
        Binding {
            guard appBootstrapper.isReady,
                  appBootstrapper.appContext?.sessionStore.isAppLocked == false else { return nil }
            return appBootstrapper.screenshotCapture
        } set: { capture in
            if capture == nil, let id = appBootstrapper.screenshotCapture?.id,
               appBootstrapper.appContext?.sessionStore.isAppLocked == false {
                appBootstrapper.dismissScreenshotCapture(id: id)
            }
        }
    }
}
