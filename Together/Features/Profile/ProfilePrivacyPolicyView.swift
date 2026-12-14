import SwiftUI

struct ProfilePrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.spacing.lg) {
                legalHeader

                policySection(
                    title: "一、应用处理的信息",
                    content: """
                    1. 本机生成的用户 ID：用于个人资料展示和数据归属。
                    2. 昵称与头像：用于个人资料展示。
                    3. 应用内创建的内容：待办、子任务、定期任务、备注和任务履历，用于核心功能、同步与恢复。

                    这些内容保存在本机和您的私人 iCloud 数据库中，开发者不提供浏览用户私人任务的服务器后台。当前版本不集成第三方广告、行为分析或崩溃分析 SDK，不进行广告追踪。
                    """
                )

                policySection(
                    title: "二、权限使用",
                    content: """
                    拍摄头像时，一二会请求相机权限。选择头像时，应用仅接收您选中的照片。通过系统分享或快捷指令添加截图时，文字识别在设备上完成。您确认后，应用才会保存截图及对应待办。

                    通知和系统闹钟用于任务提醒；Face ID 或 Touch ID 用于应用锁定。应用不读取或保存面容、指纹模板。任务内容可能按您的设置显示在通知、小组件、锁定屏幕和实时活动中。

                    当前版本不提供语音输入功能，不请求麦克风或语音识别权限；也不使用定位、通讯录、短信或通话记录。
                    """
                )

                policySection(
                    title: "三、数据存储与处理方",
                    content: """
                    本应用会在设备本地保存核心数据，并使用 Apple iCloud/CloudKit 在您的私人 iCloud 数据库中进行跨设备同步与恢复。

                    当前版本不提供付费购买、权益状态同步或第三方协作后端。
                    """
                )

                policySection(
                    title: "四、数据共享",
                    content: """
                    您的数据默认仅属于您个人使用。除 Apple iCloud/CloudKit 为同步与恢复所必需的处理外，我们不会出售、出租或用于广告追踪。

                    如果您主动通过邮件联系支持，开发者会收到您发送的邮箱地址、邮件内容和附件，并仅用于处理该请求。请不要发送密码、验证码或无关私人任务。
                    """
                )

                policySection(
                    title: "五、您的权利",
                    content: """
                    您可以在应用内查看、修改个人资料，或通过个人设置中的“数据管理”删除全部数据。云端删除受网络与 iCloud 同步状态影响；仅卸载应用不等于删除 iCloud 数据。

                    本政策适用于 2.0 个人待办版本。旧版第三方服务中的数据不会自动迁入 iCloud；旧版政策保留在线上文档中。
                    """
                )

                legalLinks

                Text("更新日期：2026 年 9 月 18 日")
                    .font(AppTheme.typography.sized(13, weight: .medium))
                    .foregroundStyle(AppTheme.colors.textTertiary)
                    .padding(.top, AppTheme.spacing.sm)
            }
            .padding(.horizontal, AppTheme.spacing.xl)
            .padding(.top, AppTheme.spacing.lg)
            .padding(.bottom, AppTheme.spacing.xxl)
        }
        .applySoftScrollEdgeTransition()
        .background(AppTheme.colors.background.ignoresSafeArea())
        .navigationTitle("隐私政策")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var legalHeader: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.xs) {
            Text("一二隐私政策")
                .font(AppTheme.typography.textStyle(.title3, weight: .bold))
                .foregroundStyle(AppTheme.colors.title)

            Text("本页与正式法律文档保持同一口径；完整版本以线上文档为准。")
                .font(AppTheme.typography.textStyle(.subheadline))
                .foregroundStyle(AppTheme.colors.body)
        }
    }

    private var legalLinks: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.sm) {
            Link("打开完整隐私政策", destination: LegalURLs.privacy)
                .font(AppTheme.typography.textStyle(.body, weight: .semibold))
                .foregroundStyle(AppTheme.colors.title)

            Text("联系邮箱：billy357831193+together@gmail.com")
                .font(AppTheme.typography.textStyle(.footnote))
                .foregroundStyle(AppTheme.colors.textTertiary)
        }
        .padding(.top, AppTheme.spacing.sm)
    }

    private func policySection(title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.xs) {
            Text(title)
                .font(AppTheme.typography.textStyle(.headline, weight: .semibold))
                .foregroundStyle(AppTheme.colors.title)

            Text(content)
                .font(AppTheme.typography.textStyle(.subheadline, weight: .regular))
                .foregroundStyle(AppTheme.colors.body)
                .lineSpacing(5)
        }
    }
}
