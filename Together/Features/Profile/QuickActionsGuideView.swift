import SwiftUI

struct QuickActionsGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.section) {
                steps("一二快速记", [
                    "打开「快捷指令」，点右上角的加号，新建一条快捷指令。",
                    "搜索并添加「一二快速记」，将标题留空，保存快捷指令。",
                    "运行时输入标题并确认，待办就会加入今天。"
                ], note: "请先解锁 iPhone。开启一二的应用锁定后，请在 App 内创建待办。")

                steps("截屏记待办", [
                    "新建快捷指令，先添加系统的「截屏」动作。",
                    "再添加一二的「截屏记待办」，将上一步的截屏结果作为图片传入。",
                    "运行后裁切截图，检查标题和时间，点右上角的勾号保存到今天。"
                ], note: "已有图片也可以从系统分享菜单发给「一二」，确认后才会保存。")

                steps("绑定操作按钮", [
                    "在配有操作按钮的 iPhone 上，打开系统「设置」，选择「操作按钮」。",
                    "滑到「快捷指令」，点下方的选择按钮，选取刚才保存的快捷指令。",
                    "长按操作按钮即可运行。"
                ])

                steps("今日概览小组件", [
                    "长按主屏幕空白处，点「编辑」，再点「添加小组件」。",
                    "搜索「一二」，找到「今日概览」，滑动选择尺寸后添加。",
                    "把小组件移到合适的位置，点「完成」。轻点小组件可回到待办首页。"
                ])
            }
            .padding(.horizontal, AppTheme.hierarchy.spacing.component)
            .padding(.top, AppTheme.hierarchy.spacing.component)
            .padding(.bottom, AppTheme.hierarchy.spacing.section)
        }
        .applySoftScrollEdgeTransition()
        .background(AppTheme.colors.profileBackground.ignoresSafeArea())
        .navigationTitle("快捷操作指南")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func steps(_ title: String, _ instructions: [String], note: String? = nil) -> some View {
        ProfileFlatSection(title: title) {
            VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.component) {
                ForEach(instructions.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: AppTheme.hierarchy.spacing.related) {
                        Text("\(index + 1).")
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.colors.profileAccent)
                        Text(instructions[index])
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let note {
                    Text(note)
                        .font(AppTheme.typography.hierarchy(.supporting))
                        .foregroundStyle(AppTheme.colors.profileAccent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(AppTheme.typography.hierarchy(.primary))
            .foregroundStyle(AppTheme.colors.title)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, AppTheme.hierarchy.spacing.component)
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { QuickActionsGuideView() }
}
#endif
