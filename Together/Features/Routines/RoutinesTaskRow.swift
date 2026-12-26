import SwiftUI

enum RoutineInlineLayoutMetrics {
    static let actionSlotWidth: CGFloat = 28
    static let titleGap: CGFloat = AppTheme.spacing.sm
    static let titleLeadingInset = actionSlotWidth + titleGap
    static let attributeLeadingInset = HomeInlineTaskLayoutMetrics.expandedAttributeLeadingInset
    static let rowMinHeight: CGFloat = 44
    static let compactRowMinHeight: CGFloat = 32
    static let detailVerticalSpacing: CGFloat = 0
    static let attributeMinHeight: CGFloat = TaskAttributeToolbarMetrics.rowHeight
    static let detailTitleOverlap: CGFloat = HomeInlineTaskLayoutMetrics.detailTitleOverlap
    static let detailTopPadding: CGFloat = HomeInlineTaskLayoutMetrics.detailTopPadding
    static let attributeTopOverlap: CGFloat = HomeInlineTaskLayoutMetrics.attributeTopOverlap
    static let detailBottomPadding: CGFloat = 0

    static func estimatedDetailHeight(showsAddNote: Bool) -> CGFloat {
        let visibleRowCount = showsAddNote ? 2 : 1
        let rowHeights = attributeMinHeight + (showsAddNote ? compactRowMinHeight : 0)
        let spacings = CGFloat(max(visibleRowCount - 1, 0)) * detailVerticalSpacing
        let overlap = showsAddNote ? attributeTopOverlap : 0
        return detailTopPadding + rowHeights + spacings - overlap + detailBottomPadding
    }
}

struct RoutinesTaskRow: View {
    let task: PeriodicTask
    let viewModel: RoutinesViewModel
    let isCompleted: Bool
    let isAnimatingCompletion: Bool
    let isAnimatingReopening: Bool
    let expanded: Bool
    let onToggleCard: () -> Void
    let onEdit: () -> Void
    let onToggleCompletion: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .taskTitleCenter, spacing: AppTheme.spacing.sm) {
                completionButton
                    .padding(.horizontal, -8)
                    .alignmentGuide(.taskTitleCenter) { $0[VerticalAlignment.center] }

                Button(action: onToggleCard) {
                    titleStack
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TaskRowTapStyle())
                .disabled(isCompleted || isAnimatingCompletion || isAnimatingReopening)
                .accessibilityHint(isCompleted ? "" : expanded ? "收起定期任务" : "展开定期任务")

                if expanded {
                    Button(action: onEdit) {
                        TaskAttributeLabel(
                            title: "编辑", isConfigured: true, actionIcon: .edit,
                            usesContinuousCapsule: true, horizontalPadding: 10,
                            isFocusForeground: true, usesLightweightBackground: true
                        )
                    }
                    .buttonStyle(TaskMorphAttributeButtonStyle())
                    .fixedSize()
                    .alignmentGuide(.taskTitleCenter) { $0[VerticalAlignment.center] }
                    .accessibilityLabel("编辑定期任务")
                    .accessibilityIdentifier("together.routines.edit")
                    .transition(reduceMotion ? .identity : .todoDisclosure())
                }
            }
            VStack(spacing: 0) {
                if expanded {
                    PeriodicTaskAttributeFooter(
                        task: task, viewModel: viewModel, isExpanded: true,
                        allowsZoomTransition: true, savesInline: true
                    )
                    .padding(.top, AppTheme.hierarchy.spacing.inline)
                    .transition(reduceMotion ? .identity : .todoDisclosure(footer: true))
                }
            }
            .transaction(value: expanded) { transaction in
                guard !reduceMotion, !transaction.disablesAnimations, transaction.animation != nil else { return }
                transaction.animation = TodoDisclosureMotion.footerAnimation(opening: expanded, subtaskCount: 0)
            }
            .modifier(TodoDisclosureMask(expanded: expanded))
        }
    }

    private var titleStack: some View {
        let display = RoutineTaskDisplayText.text(for: task, isCompleted: isCompleted)
        let focused = expanded && colorScheme == .light
        return VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.inline) {
            Text(task.title)
                .font(AppTheme.typography.hierarchy(.primary, weight: .semibold))
                .foregroundStyle(focused ? AppTheme.colors.taskFocusTitle
                                 : isCompleted ? AppTheme.colors.body.opacity(0.45) : AppTheme.colors.title)
                .lineLimit(expanded || dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                .alignmentGuide(.taskTitleCenter) { $0[VerticalAlignment.center] }

            if display.hasNotes {
                subtitle(display.primarySubtitle)
            }
            if !expanded {
                if !display.hasNotes {
                    subtitle(display.primarySubtitle).transition(reduceMotion ? .identity : .todoSummary)
                } else if let property = display.propertyText {
                    subtitle(property).transition(reduceMotion ? .identity : .todoSummary)
                }
            }
        }
    }

    private func subtitle(_ text: String) -> some View {
        Text(text)
            .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
            .foregroundStyle(expanded && colorScheme == .light ? AppTheme.colors.taskFocusBody
                             : AppTheme.colors.body.opacity(isCompleted ? 0.4 : 0.74))
            .lineLimit(expanded ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var completionButton: some View {
        Button {
            if isCompleted {
                HomeInteractionFeedback.selection()
            } else {
                HomeInteractionFeedback.completion()
            }
            onToggleCompletion()
        } label: {
            TaskCompletionMark(isChecked: (isCompleted || isAnimatingCompletion) && !isAnimatingReopening)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel(isCompleted ? "标记为未完成" : "完成定期任务")
    }

}

struct PeriodicTaskAttributeFooter: View {
    let task: PeriodicTask
    @Bindable var viewModel: RoutinesViewModel
    let isExpanded: Bool
    let allowsZoomTransition: Bool
    var savesInline = false

    @State private var sheetDraft: RoutineInlineDraft?
    @State private var originalDraft: RoutineInlineDraft?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var attributeTransition
    @State private var attributeSheetPresentation: TaskAttributeEditorTransitionPresentation?
    @State private var initialAttributeRule: PeriodicReminderRule?
    @State private var timeIconEffectTrigger = 0
    @State private var reminderIconEffectTrigger = 0

    var body: some View {
        expandedControls
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .allowsHitTesting(isExpanded)
            .sheet(item: $attributeSheetPresentation, onDismiss: finishPicking) { presentation in
                PeriodicTaskAttributeSheet(draft: selection, source: presentation.source)
                    .taskAttributeEditorNavigationTransition(
                        from: presentation.source,
                        in: attributeTransition,
                        reduceMotion: reduceMotion,
                        allowsZoomTransition: presentation.allowsZoomTransition
                    )
            }
    }

    private var expandedControls: some View {
        TaskAttributeAdaptiveRail {
            attributeControls(fillsAvailableWidth: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, RoutineInlineLayoutMetrics.attributeLeadingInset)
    }

    @ViewBuilder
    private func attributeControls(fillsAvailableWidth: Bool) -> some View {
        attributeButton(
            title: cycle.title,
            systemImage: "arrow.triangle.2.circlepath",
            isConfigured: true,
            fillsAvailableWidth: fillsAvailableWidth,
            transitionSource: .periodicCycle,
            accessibilityLabel: "周期，当前为\(cycle.title)"
        )
        attributeButton(
            title: PeriodicTaskAttributeText.targetDayTitle(cycle: cycle, rule: rule),
            systemImage: "calendar",
            isConfigured: cycle == .daily || rule?.hasTargetDay == true,
            fillsAvailableWidth: fillsAvailableWidth,
            transitionSource: .periodicTargetDay,
            accessibilityLabel: "目标日，当前为\(PeriodicTaskAttributeText.targetDayTitle(cycle: cycle, rule: rule))"
        )
        .taskAttributeClearMenu("清除目标日", isEnabled: cycle != .daily && rule?.hasTargetDay == true) {
            change { $0.clearDraftTargetDay() }
        }
        attributeButton(
            title: PeriodicTaskAttributeText.targetTimeTitle(rule: rule),
            systemImage: "clock",
            isConfigured: rule?.hasTargetTime == true,
            fillsAvailableWidth: fillsAvailableWidth,
            transitionSource: .periodicTargetTime,
            accessibilityLabel: "目标时间，当前为\(PeriodicTaskAttributeText.targetTimeTitle(rule: rule))",
            iconEffect: .rotate,
            iconEffectTrigger: timeIconEffectTrigger
        )
        .taskAttributeClearMenu("清除时间", isEnabled: rule?.hasTargetTime == true) {
            change { $0.clearDraftTargetTime() }
        }
        attributeButton(
            title: PeriodicTaskAttributeText.reminderTitle(rule: rule),
            systemImage: "bell",
            isConfigured: rule?.hasReminder == true,
            fillsAvailableWidth: fillsAvailableWidth,
            transitionSource: .periodicReminder,
            accessibilityLabel: "提醒，当前为\(PeriodicTaskAttributeText.reminderTitle(rule: rule))",
            iconEffect: .wiggle,
            iconEffectTrigger: reminderIconEffectTrigger
        )
        .taskAttributeClearMenu("清除提醒", isEnabled: rule?.hasReminder == true) {
            change { $0.updateDraftReminder(leadMinutes: nil) }
        }
    }

    private func attributeButton(
        title: String,
        systemImage: String,
        isConfigured: Bool,
        fillsAvailableWidth: Bool,
        transitionSource: TaskAttributeEditorTransitionSource,
        accessibilityLabel: String,
        iconEffect: TaskAttributeIconEffect = .none,
        iconEffectTrigger: Int = 0
    ) -> some View {
        Button {
            HomeInteractionFeedback.selection()
            if savesInline {
                let base = viewModel.inlineDraft(for: task)
                originalDraft = base
                sheetDraft = base
            }
            initialAttributeRule = rule
            attributeSheetPresentation = TaskAttributeEditorTransitionPresentation(
                source: transitionSource,
                allowsZoomTransition: allowsZoomTransition
            )
        } label: {
            TaskAttributeLabel(
                icon: systemImage,
                title: title,
                isConfigured: isConfigured,
                usesContinuousCapsule: true,
                alignsToCardCorner: true,
                horizontalPadding: 8,
                isFocusForeground: true,
                fillsAvailableWidth: fillsAvailableWidth,
                usesLightweightBackground: true,
                animatesTitleChanges: true,
                iconEffect: iconEffect,
                iconEffectTrigger: iconEffectTrigger,
                transitionSource: transitionSource,
                transitionNamespace: attributeTransition
            )
        }
        .frame(maxWidth: fillsAvailableWidth ? .infinity : nil)
        .buttonStyle(TaskMorphAttributeButtonStyle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("轻点编辑定期任务属性")
    }

    private var selection: Binding<RoutineInlineDraft> {
        Binding(
            get: {
                if savesInline { return sheetDraft ?? viewModel.inlineDraft(for: task) }
                return viewModel.detailDraft ?? RoutineInlineDraft(task: task)
            },
            set: { draft in
                if savesInline { sheetDraft = draft }
                else if viewModel.expandedTaskID == task.id { viewModel.detailDraft = draft }
            }
        )
    }

    private var cycle: PeriodicCycle { selection.wrappedValue.cycle }
    private var rule: PeriodicReminderRule? { selection.wrappedValue.reminderRules.first }

    private func change(_ mutation: (inout RoutineInlineDraft) -> Void) {
        var next = selection.wrappedValue
        mutation(&next)
        if savesInline { viewModel.submitSchedule(next, for: task.id) }
        else { selection.wrappedValue = next }
    }

    private func finishPicking() {
        triggerAttributeIconEffects()
        if savesInline, let sheetDraft, sheetDraft != originalDraft {
            viewModel.submitSchedule(sheetDraft, for: task.id)
        }
        sheetDraft = nil
        originalDraft = nil
    }

    private func triggerAttributeIconEffects() {
        let updatedRule = rule
        if initialAttributeRule?.hour != updatedRule?.hour
            || initialAttributeRule?.minute != updatedRule?.minute {
            timeIconEffectTrigger += 1
        }
        if initialAttributeRule?.reminderLeadMinutes != updatedRule?.reminderLeadMinutes {
            reminderIconEffectTrigger += 1
        }
        initialAttributeRule = nil
    }

}

private enum PeriodicTaskAttributeText {
    static func targetDayTitle(
        cycle: PeriodicCycle,
        rule: PeriodicReminderRule?
    ) -> String {
        guard let timing = rule?.timing else {
            return cycle == .daily ? "每天" : "目标日"
        }
        switch cycle {
        case .daily:
            return "每天"
        case .weekly:
            if case .dayOfPeriod(let day) = timing {
                return RoutineTargetText.weekdayText(for: day)
            }
            return "目标日"
        case .monthly:
            switch timing {
            case .dayOfPeriod(let day) where day >= 31: return "最后一天"
            case .dayOfPeriod(let day): return "\(day)号"
            case .businessDayOfPeriod(let day): return "第\(day)工作日"
            case .daysBeforeEnd(1): return "最后一天"
            case .daysBeforeEnd(let days): return "提前\(days)天"
            case .weekdayOfMonth(let ordinal, let weekday):
                return "\(ordinal.title)\(RoutineTargetText.absoluteWeekdayText(for: weekday))"
            case .lastBusinessDay: return "最后工作日"
            }
        case .quarterly, .yearly:
            switch timing {
            case .dayOfPeriod(let day): return "第\(day)天"
            case .businessDayOfPeriod(let day): return "第\(day)工作日"
            case .daysBeforeEnd(1): return "最后一天"
            case .daysBeforeEnd(let days): return "提前\(days)天"
            case .lastBusinessDay: return "最后工作日"
            case .weekdayOfMonth: return "目标日"
            }
        }
    }

    static func targetTimeTitle(rule: PeriodicReminderRule?) -> String {
        guard let hour = rule?.hour, let minute = rule?.minute else { return "时间" }
        return String(format: "%02d:%02d", hour, minute)
    }

    static func reminderTitle(rule: PeriodicReminderRule?) -> String {
        guard let rule, rule.hasReminder else { return "提醒" }
        switch rule.reminderLeadMinutes {
        case 0: return "准时"
        case 5: return "提前5分"
        case 15: return "提前15分"
        case 30: return "提前30分"
        case 60: return "提前1时"
        case 1_440: return "提前1天"
        default: return "提醒"
        }
    }
}
