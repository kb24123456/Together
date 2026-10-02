import SwiftUI

struct ProfileTermsOfServiceView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.spacing.lg) {
                legalHeader

                termSection(
                    title: "一、服务说明",
                    content: """
                    一二提供个人待办、子任务、定期安排、任务提醒、图片文字识别草稿和执行回顾。当前版本不提供双人协作、共享空间或独立项目页面。

                    使用本应用需要遵守适用法律、Apple 平台规则和本服务条款。
                    """
                )

                termSection(
                    title: "二、费用",
                    content: """
                    当前版本没有应用内购买和付费解锁入口。应用下载价格以 App Store 页面为准；Apple 可能对额外 iCloud 存储空间单独收费。

                    本版本不承诺自动取消或退款历史订阅。旧版购买问题可通过 Apple 购买支持或开发者处理，历史购买者的法定权利不受本次更新影响。
                    """
                )

                termSection(
                    title: "三、用户内容与责任",
                    content: """
                    您创建或导入的任务、备注、头像和识别内容属于您。应用仅在提供本地功能和 Apple iCloud 同步所必需的范围内处理这些内容。

                    请仅输入或导入您有权使用的内容。识别与草稿解析可能出错，请在确认导入前检查任务内容。
                    """
                )

                termSection(
                    title: "四、系统服务与数据保留",
                    content: """
                    提醒受权限、设备状态和 Apple 系统机制影响；iCloud 同步与恢复依赖您的 Apple 账户、网络和可用空间，不保证所有提醒或同步即时完成。

                    请在永久删除或更换设备前保留重要内容。应用不能恢复已永久删除且无备份的数据。本条款不排除适用法律赋予您的权利，也不免除开发者依法应承担的责任。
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
        .navigationTitle("用户协议")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var legalHeader: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.xs) {
            Text("一二服务条款")
                .font(AppTheme.typography.textStyle(.title3, weight: .bold))
                .foregroundStyle(AppTheme.colors.title)

            Text("本页与正式法律文档保持同一口径；完整版本以线上文档为准。")
                .font(AppTheme.typography.textStyle(.subheadline))
                .foregroundStyle(AppTheme.colors.body)
        }
    }

    private var legalLinks: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.sm) {
            Link("打开完整服务条款", destination: LegalURLs.terms)
                .font(AppTheme.typography.textStyle(.body, weight: .semibold))
                .foregroundStyle(AppTheme.colors.title)

            Text("联系邮箱：billy357831193+together@gmail.com")
                .font(AppTheme.typography.textStyle(.footnote))
                .foregroundStyle(AppTheme.colors.textTertiary)
        }
        .padding(.top, AppTheme.spacing.sm)
    }

    private func termSection(title: String, content: String) -> some View {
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
