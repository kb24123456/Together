import SwiftUI

/// 版本信息、品牌小球和帮助入口。
struct ProfileAboutView: View {
    let appVersion: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.spacing.lg) {
                // App 标识
                VStack(spacing: AppTheme.spacing.sm) {
                    NavigationLink {
                        MascotTheatreView()
                    } label: {
                        Image("MascotHappy")
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 92, height: 92)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    // The labelled row below provides the same destination to VoiceOver.
                    .accessibilityHidden(true)

                    Text("一二")
                        .font(AppTheme.typography.sized(20, weight: .bold))
                        .foregroundStyle(AppTheme.colors.title)

                    Text("版本 \(appVersion)")
                        .font(AppTheme.typography.sized(13, weight: .medium))
                        .foregroundStyle(AppTheme.colors.textTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, AppTheme.spacing.xl)
                .padding(.bottom, AppTheme.spacing.sm)

                // 链接列表
                ProfileSettingsGroupCard(title: "") {
                    NavigationLink(destination: MascotTheatreView()) {
                        ProfileSettingsRow(title: "小球剧场", value: "", showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("together.about.theatre")

                    NavigationLink(destination: ProfileFeedbackView()) {
                        ProfileSettingsRow(
                            title: "意见反馈",
                            value: "",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(
                        TapGesture().onEnded { HomeInteractionFeedback.selection() }
                    )

                    NavigationLink(destination: ProfilePrivacyPolicyView()) {
                        ProfileSettingsRow(
                            title: "隐私政策",
                            value: "",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(
                        TapGesture().onEnded { HomeInteractionFeedback.selection() }
                    )

                    NavigationLink(destination: ProfileTermsOfServiceView()) {
                        ProfileSettingsRow(
                            title: "用户协议",
                            value: "",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(
                        TapGesture().onEnded { HomeInteractionFeedback.selection() }
                    )
                }
            }
            .padding(.horizontal, AppTheme.spacing.md)
            .padding(.bottom, AppTheme.spacing.xxl)
        }
        .applySoftScrollEdgeTransition()
        .background(AppTheme.colors.background.ignoresSafeArea())
        .navigationTitle("关于一二")
        .navigationBarTitleDisplayMode(.inline)
    }
}
