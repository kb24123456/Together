import SwiftUI
import UIKit

struct ReminderTestView: View {
    let viewModel: ProfileViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var confirmAlarm = false
    @State private var request: ReminderTestRequest?

    private var usesAlarm: Bool { viewModel.reminderDelivery == .alarm }

    private var notificationStatus: String {
        switch viewModel.notificationAuthorization {
        case .authorized: "已允许"
        case .denied: "已关闭"
        case .notDetermined: "未授权"
        }
    }

    private var alarmStatus: String {
        switch viewModel.alarmAuthorization {
        case .authorized: "已允许"
        case .denied: "已关闭"
        case .notDetermined: "未授权"
        case .unavailable: "不可用"
        }
    }

    private var denied: Bool {
        usesAlarm ? viewModel.alarmAuthorization == .denied : viewModel.notificationAuthorization == .denied
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.section) {
                ProfileFlatSection(title: "系统权限") {
                    ProfileFlatValueRow(title: "普通通知", value: notificationStatus,
                                        icon: .notification, trailingSymbol: "")
                    ProfileGroupedDivider()
                    ProfileFlatValueRow(title: "Apple 闹钟", value: alarmStatus, icon: .alarm, trailingSymbol: "")
                }
                VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.related) {
                    ProfileFlatSection(title: usesAlarm ? "测试 Apple 闹钟" : "测试普通通知") {
                        action
                            .buttonStyle(ReminderTestButtonStyle())
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .disabled(viewModel.isTestingReminder || request != nil)
                    }
                    Text(explanation)
                        .font(AppTheme.typography.hierarchy(.supporting))
                        .foregroundStyle(AppTheme.colors.profileAccent)
                        .padding(.horizontal, AppTheme.hierarchy.spacing.component)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, AppTheme.hierarchy.spacing.component)
            .padding(.vertical, AppTheme.hierarchy.spacing.component)
        }
        .applySoftScrollEdgeTransition()
        .background(AppTheme.colors.profileBackground.ignoresSafeArea())
        .navigationTitle("提醒检测")
        .navigationBarTitleDisplayMode(.inline)
        .alert("要让 Apple 闹钟响铃吗？", isPresented: $confirmAlarm) {
            Button("取消", role: .cancel) {}
            Button("确认测试闹钟") { request = .confirmedAlarm }
        } message: {
            Text("允许后约 10 秒响铃。即使处于静音或专注模式，闹钟也可能发出声音。")
        }
        .task(id: request) {
            guard let request else { return }
            await viewModel.testReminder(request)
            self.request = nil
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            viewModel.finishReminderTestIfDue()
            await viewModel.refreshReminderAuthorization()
        }
        .task(id: viewModel.testReminderDate) {
            guard let date = viewModel.testReminderDate else { return }
            try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
            if !Task.isCancelled { viewModel.finishReminderTestIfDue() }
        }
    }

    @ViewBuilder private var action: some View {
        if let date = viewModel.testReminderDate {
            Button("取消测试（\(date.formatted(date: .omitted, time: .standard))）") {
                Task { await viewModel.cancelReminderTest() }
            }
        } else if !viewModel.taskReminderEnabled {
            Text("任务提醒已关闭")
        } else if usesAlarm && viewModel.alarmAuthorization == .unavailable {
            Text("当前设备无法测试闹钟")
        } else if denied {
            Button("前往系统设置") {
                let address = usesAlarm ? UIApplication.openSettingsURLString : UIApplication.openNotificationSettingsURLString
                if let url = URL(string: address) { openURL(url) }
            }
        } else {
            Button(usesAlarm ? "测试响铃" : "发送测试通知") {
                if usesAlarm { confirmAlarm = true } else { request = .notification }
            }
            .accessibilityIdentifier("together.settings.reminder-test.send")
        }
    }

    private var explanation: String {
        if viewModel.testReminderDate != nil { return "已安排一次测试，离开此页不会取消。" }
        if denied { return "请先允许所选提醒方式，再返回此页测试。" }
        if usesAlarm && viewModel.alarmAuthorization == .unavailable { return "可返回设置，改用普通通知后再测试。" }
        if let message = viewModel.reminderTestMessage { return message }
        return usesAlarm
            ? "确认后约 10 秒响铃一次。只测试闹钟，不会改用普通通知。"
            : "约 10 秒后发送一条普通通知。专注模式或通知显示设置可能影响提醒。"
    }
}

private struct ReminderTestButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}
