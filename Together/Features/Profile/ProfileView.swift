import SwiftUI
import UIKit

struct ProfileView: View {
    @Environment(AppContext.self) private var appContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Bindable var viewModel: ProfileViewModel
    @State private var isSyncSheetPresented = false

    var body: some View {
        @Bindable var ambientBackgroundSettings = appContext.ambientBackgroundSettings

        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.section) {
                ProfileFlatSection(title: "提醒") {
                    ProfileFlatToggleRow(
                        title: "任务提醒",
                        icon: .bell
                    ) {
                        Toggle("任务提醒", isOn: Binding(
                            get: { viewModel.taskReminderEnabled },
                            set: { viewModel.updateTaskReminderEnabled($0) }
                        ))
                        .labelsHidden()
                    }

                    if viewModel.taskReminderEnabled {
                        VStack(spacing: 0) {
                            ProfileGroupedDivider()

                            ProfileFlatOptionRow(
                                title: "提醒方式",
                                value: viewModel.reminderDelivery == .alarm ? "Apple 闹钟" : "普通通知",
                                icon: viewModel.reminderDelivery == .alarm ? .alarm : .notification
                            ) {
                                Picker(
                                    "提醒方式",
                                    selection: Binding(
                                        get: { viewModel.reminderDelivery },
                                        set: { viewModel.updateReminderDelivery($0) }
                                    )
                                ) {
                                    Text("Apple 闹钟").tag(PeriodicReminderDelivery.alarm)
                                    Text("普通通知").tag(PeriodicReminderDelivery.notification)
                                }
                            }

                            if viewModel.reminderDelivery == .alarm,
                               viewModel.alarmAuthorization == .notDetermined,
                               viewModel.loadState == .loaded {
                                ProfileInlineNotice(
                                    message: "允许闹钟在静音或专注模式下响铃。",
                                    actionTitle: "允许",
                                    action: viewModel.requestAppleAlarmAuthorization
                                )
                            } else if viewModel.reminderDelivery == .alarm,
                                      viewModel.alarmAuthorization == .denied {
                                ProfileInlineNotice(
                                    message: viewModel.notificationAuthorization == .denied
                                        ? "闹钟和通知都已关闭，无法送达提醒。"
                                        : "闹钟权限已关闭，改用普通通知。",
                                    actionTitle: "前往设置",
                                    action: openAlarmSettings
                                )
                            } else if viewModel.reminderDelivery == .alarm,
                                      viewModel.alarmAuthorization == .unavailable {
                                Text("此设备暂不支持闹钟，改用普通通知。")
                                    .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
                                    .foregroundStyle(AppTheme.colors.profileAccent)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, ProfileFlatRowMetrics.iconTitleInset)
                                    .padding(.bottom, AppTheme.hierarchy.spacing.related)
                            }

                            ProfileGroupedDivider()

                            ProfileFlatToggleRow(
                                title: "每日摘要",
                                subtitle: "早间提醒，晚间总结",
                                icon: .digest
                            ) {
                                Toggle("每日摘要", isOn: Binding(
                                    get: { viewModel.dailySummaryEnabled },
                                    set: { viewModel.updateDailySummaryEnabled($0) }
                                ))
                                .labelsHidden()
                                .accessibilityHint("早上提醒今天的任务，晚上汇总未完成的任务")
                            }

                            if viewModel.notificationAuthorization == .denied,
                               viewModel.reminderDelivery != .alarm || viewModel.alarmAuthorization != .denied {
                                ProfileInlineNotice(
                                    message: "通知已关闭，普通通知和每日摘要无法送达。",
                                    actionTitle: "前往设置",
                                    action: openAppSettings
                                )
                            }
                            ProfileGroupedDivider()

                            NavigationLink(value: ProfileRoute.reminderTest) {
                                ProfileFlatDestinationRow(title: "提醒检测", icon: .test)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.loadState != .loaded)
                            .accessibilityIdentifier("together.settings.reminder-test")
                        }
                        .transition(conditionalSettingsTransition)
                    }
                }

                VStack(spacing: AppTheme.hierarchy.spacing.related) {
                    ProfileFlatSection(title: "整理") {
                        ProfileFlatToggleRow(
                            title: "已完成自动归档",
                            subtitle: "归档后仍可查看",
                            icon: .archive
                        ) {
                            Toggle("已完成自动归档", isOn: Binding(
                                get: { viewModel.completedTaskAutoArchiveEnabled },
                                set: { viewModel.updateCompletedTaskAutoArchiveEnabled($0) }
                            ))
                            .labelsHidden()
                        }

                        if viewModel.completedTaskAutoArchiveEnabled {
                            ProfileGroupedDivider()

                            ProfileFlatOptionRow(
                                title: "归档时间",
                                value: "\(viewModel.completedTaskAutoArchiveDays) 天后",
                                icon: .archiveTime
                            ) {
                                ForEach(viewModel.completedTaskAutoArchiveOptions, id: \.self) { days in
                                    Button {
                                        HomeInteractionFeedback.selection()
                                        viewModel.updateCompletedTaskAutoArchiveDays(days)
                                    } label: {
                                        if viewModel.completedTaskAutoArchiveDays == days {
                                            Label("\(days) 天后", systemImage: "checkmark")
                                        } else {
                                            Text("\(days) 天后")
                                        }
                                    }
                                }
                            }
                            .transition(conditionalSettingsTransition)
                        }
                    }

                    ProfileFlatSection {
                        NavigationLink(value: ProfileRoute.completedHistory) {
                            ProfileFlatDestinationRow(title: "全部已完成", icon: .completed)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("together.settings.history")
                    }
                }

                ProfileFlatSection(title: "显示") {
                    ProfileAppearanceRow()

                    ProfileGroupedDivider()

                    ProfileFlatToggleRow(
                        title: "动态背景",
                        icon: .ambient
                    ) {
                        Toggle("动态背景", isOn: $ambientBackgroundSettings.isEnabled)
                            .labelsHidden()
                    }
                }

                ProfileFlatSection(title: "隐私与数据") {
                    ProfileFlatToggleRow(
                        title: "应用锁定",
                        icon: .lock
                    ) {
                        Toggle("应用锁定", isOn: Binding(
                            get: { viewModel.appLockEnabled },
                            set: { viewModel.updateAppLockEnabled($0) }
                        ))
                        .labelsHidden()
                        .accessibilityHint("使用 \(viewModel.biometricTypeName)")
                    }

                    ProfileGroupedDivider()

                    Button {
                        HomeInteractionFeedback.selection()
                        isSyncSheetPresented = true
                    } label: {
                        ProfileFlatValueRow(
                            title: "iCloud 同步",
                            value: viewModel.iCloudStatusSummary,
                            icon: .cloud
                        )
                    }
                    .buttonStyle(.plain)

                    ProfileGroupedDivider()

                    NavigationLink(value: ProfileRoute.dataManagement) {
                        ProfileFlatValueRow(
                            title: "数据管理",
                            value: "导出与删除",
                            icon: .storage
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("together.settings.data")
                }

                ProfileFlatSection {
                    NavigationLink(value: ProfileRoute.quickActionsGuide) {
                        ProfileFlatDestinationRow(title: "快捷操作指南", icon: .guide)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("together.settings.guide")

                    ProfileGroupedDivider()

                    NavigationLink(value: ProfileRoute.about) {
                        ProfileFlatValueRow(
                            title: "关于一二",
                            value: viewModel.appVersionString,
                            icon: .about
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, AppTheme.hierarchy.spacing.component)
            .padding(.top, AppTheme.hierarchy.spacing.component)
            .padding(.bottom, AppTheme.hierarchy.spacing.section)
        }
        .applySoftScrollEdgeTransition()
        .background(AppTheme.colors.profileBackground.ignoresSafeArea())
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .close, action: closeSettings)
                    .accessibilityLabel("关闭设置")
                    .accessibilityIdentifier("together.settings.close")
            }
        }
        .accessibilityAction(.escape, closeSettings)
        .navigationDestination(for: ProfileRoute.self) { route in
            switch route {
            case .completedHistory:
                CompletedHistoryView(viewModel: viewModel.makeCompletedHistoryViewModel(initialFilter: .all))
            case .dataManagement:
                ProfileDataManagementView(viewModel: viewModel)
            case .accountDeletion:
                ProfileAccountDeletionView(viewModel: viewModel)
            case .reminderTest:
                ReminderTestView(viewModel: viewModel)
            case .quickActionsGuide:
                QuickActionsGuideView()
            case .about:
                ProfileAboutView(appVersion: viewModel.appVersionString)
            }
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $isSyncSheetPresented) {
            NavigationStack {
                ProfileSyncRecoveryView(viewModel: viewModel)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") {
                                HomeInteractionFeedback.selection()
                                isSyncSheetPresented = false
                            }
                        }
                    }
            }
            .presentationSizing(.fitted)
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.16) : AppTheme.motion.micro,
            value: viewModel.taskReminderEnabled
        )
        .animation(
            reduceMotion ? .easeOut(duration: 0.16) : AppTheme.motion.micro,
            value: viewModel.completedTaskAutoArchiveEnabled
        )
    }

    private var conditionalSettingsTransition: AnyTransition {
        .opacity
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        openURL(url)
    }

    private func openAlarmSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func closeSettings() {
        appContext.router.isProfilePresented = false
    }
}

#if DEBUG
#Preview("Profile") {
    let context = AppContext.makeBootstrappedContext()
    NavigationStack {
        ProfileView(viewModel: context.profileViewModel)
    }
    .environment(context)
}
#endif
