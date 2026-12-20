import SwiftUI

struct HomeInlineTaskDetailCard: View {
    let entry: HomeTimelineEntry
    @Bindable var viewModel: HomeViewModel
    let isExpanded: Bool
    let isCollapsing: Bool
    let cascadeElapsed: TimeInterval
    let cascadeRowCount: Int
    var usesGlobalConfirmation = false
    var inputCommitRequestRevision: UInt = 0
    var onTransientInputChange: (Bool) -> Void = { _ in }

    @State private var newSubtaskTitle = ""
    @State private var notesDraft = ""
    @State private var activeSubtaskID: UUID?
    @State private var activeSubtaskTitle = ""
    @State private var showsSubtaskComposer = false
    @State private var isCommittingSubtask = false
    @State private var isEditingNotes = false
    @State private var isCommittingNotes = false
    @FocusState private var focusedField: FocusedField?
    @Environment(\.colorScheme) private var colorScheme

    private enum FocusedField: Hashable {
        case existingSubtask(UUID)
        case newSubtask
        case notes
    }

    var body: some View {
        let subtasks = viewModel.inlineDetailDraft?.subtasks ?? []

        VStack(alignment: .leading, spacing: HomeInlineTaskLayoutMetrics.detailVerticalSpacing) {
            notesRow
                .taskMorphCascade(
                    elapsed: cascadeElapsed,
                    index: 0,
                    rowCount: cascadeRowCount,
                    isCollapsing: isCollapsing
                )

            VStack(alignment: .leading, spacing: HomeInlineTaskLayoutMetrics.subtaskSpacing) {
                ForEach(subtasks, id: \.id) { subtask in
                    subtaskRow(subtask)
                        .taskMorphCascade(
                            elapsed: cascadeElapsed,
                            index: cascadeIndex(for: subtask, in: subtasks),
                            rowCount: cascadeRowCount,
                            isCollapsing: isCollapsing
                        )
                }
            }

            if showsSubtaskComposer {
                newSubtaskRow
                    .taskMorphCascade(
                        elapsed: cascadeElapsed,
                        index: subtasks.count + 1,
                        rowCount: cascadeRowCount,
                        isCollapsing: isCollapsing
                    )
            } else {
                disclosureButton(title: "添加子任务", systemImage: "plus") {
                    HomeInteractionFeedback.selection()
                    showsSubtaskComposer = true
                    Task { @MainActor in
                        await Task.yield()
                        focusedField = .newSubtask
                    }
                }
                .taskMorphCascade(
                    elapsed: cascadeElapsed,
                    index: subtasks.count + 1,
                    rowCount: cascadeRowCount,
                    isCollapsing: isCollapsing
                )
            }

            TaskLifecycleInlineSection(createdAt: entry.createdAt)
                .taskMorphCascade(
                    elapsed: cascadeElapsed,
                    index: subtasks.count + 2,
                    rowCount: cascadeRowCount,
                    isCollapsing: isCollapsing
                )
        }
        .padding(.top, HomeInlineTaskLayoutMetrics.detailTopPadding)
        .padding(.bottom, HomeInlineTaskLayoutMetrics.detailBottomPadding)
        .onChange(of: focusedField) { oldValue, newValue in
            if oldValue == .notes, newValue != .notes, isCommittingNotes == false {
                commitNotes()
            }
            guard case let .existingSubtask(id) = oldValue,
                  newValue != oldValue,
                  isCommittingSubtask == false
            else { return }
            commitExistingSubtask(id)
        }
        .onChange(of: viewModel.inlineDetailDraft?.subtasks) { _, subtasks in
            guard let activeSubtaskID,
                  subtasks?.contains(where: { $0.id == activeSubtaskID }) == true
            else {
                self.activeSubtaskID = nil
                activeSubtaskTitle = ""
                return
            }
        }
        .onChange(of: inputCommitRequestRevision) { _, revision in
            guard revision > 0 else { return }
            flushFocusedInputForCommit()
        }
        .onAppear { notesDraft = viewModel.inlineDetailDraft?.notes ?? entry.notes ?? "" }
        .onChange(of: isExpanded) { _, expanded in
            guard expanded == false else { return }
            guard isEditingNotes else { return }
            commitNotes()
        }
    }

    private func cascadeIndex(
        for subtask: TaskSubtaskDraft,
        in subtasks: [TaskSubtaskDraft]
    ) -> Int {
        (subtasks.firstIndex(where: { $0.id == subtask.id }) ?? 0) + 1
    }

    @ViewBuilder
    private var notesRow: some View {
        if isEditingNotes {
            HStack(alignment: .center, spacing: AppTheme.spacing.sm) {
                Image(systemName: "note.text")
                    .font(AppTheme.typography.sized(14, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.body.opacity(secondaryActionIconOpacity))
                    .frame(width: HomeInlineTaskLayoutMetrics.checkboxSize, height: 32)

                TextField("添加备注", text: $notesDraft, axis: .vertical)
                    .font(AppTheme.typography.scaled(14, weight: .medium, relativeTo: .subheadline))
                    .foregroundStyle(taskFocusBodyColor)
                    .lineLimit(1...4)
                    .focused($focusedField, equals: .notes)
                    .submitLabel(.done)
                    .onSubmit(commitNotes)
                    .onChange(of: notesDraft) { _, notes in
                        guard isEditingNotes else { return }
                        viewModel.updateDraftNotes(notes)
                    }

                if usesGlobalConfirmation == false {
                    Button("确认", action: commitNotes)
                        .font(AppTheme.typography.sized(13, weight: .semibold))
                        .foregroundStyle(AppTheme.colors.sky)
                        .frame(minWidth: 44, minHeight: 44)
                        .padding(.vertical, -6)
                        .buttonStyle(.plain)
                }
            }
        } else {
            let notes = viewModel.inlineDetailDraft?.notes ?? entry.notes ?? ""
            disclosureButton(
                title: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "添加备注" : notes,
                systemImage: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "plus" : "note.text",
                isPlaceholder: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
                notesDraft = notes
                isEditingNotes = true
                Task { @MainActor in
                    await Task.yield()
                    focusedField = .notes
                }
            }
        }
    }

    private func disclosureButton(
        title: String,
        systemImage: String,
        isPlaceholder: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: AppTheme.spacing.sm) {
            Image(systemName: systemImage)
                .font(AppTheme.typography.sized(14, weight: .semibold))
                .foregroundStyle(
                    AppTheme.colors.body.opacity(
                        isPlaceholder ? secondaryActionIconOpacity : secondaryActionValueIconOpacity
                    )
                )
                .frame(
                    width: HomeInlineTaskLayoutMetrics.checkboxSize,
                    height: 32
                )

            Button(action: action) {
                Text(title)
                    .font(AppTheme.typography.sized(15, weight: .medium))
                    .foregroundStyle(disclosureTextColor(isPlaceholder: isPlaceholder))
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .frame(minHeight: 44)
            .padding(.vertical, -6)
            .buttonStyle(.plain)
        }
    }

    private func subtaskRow(_ subtask: TaskSubtaskDraft) -> some View {
        HStack(alignment: .center, spacing: AppTheme.spacing.sm) {
            Button {
                subtask.isCompleted
                    ? HomeInteractionFeedback.selection()
                    : HomeInteractionFeedback.completion()
                viewModel.toggleDetailDraftSubtask(subtask.id)
            } label: {
                SubtaskCompletionMark(isCompleted: subtask.isCompleted)
                    .frame(width: 20, height: 20)
                    .frame(width: 44, height: 44, alignment: .center)
            }
            .padding(.horizontal, -8)
            .padding(.vertical, -10)
            .buttonStyle(.plain)
            .accessibilityLabel(subtask.isCompleted ? "恢复子任务" : "完成子任务")

            if activeSubtaskID == subtask.id {
                TextField("子任务标题", text: $activeSubtaskTitle)
                    .font(AppTheme.typography.sized(15, weight: .medium))
                    .foregroundStyle(taskFocusBodyColor)
                    .strikethrough(subtask.isCompleted)
                    .focused($focusedField, equals: .existingSubtask(subtask.id))
                    .submitLabel(.done)
                    .onChange(of: activeSubtaskTitle) { _, title in
                        viewModel.updateDetailDraftSubtask(subtask.id, title: title)
                    }
                    .onSubmit { commitExistingSubtaskAfterSnapshot(subtask.id) }

                if usesGlobalConfirmation == false {
                    Button("确认") {
                        HomeInteractionFeedback.selection()
                        commitExistingSubtaskAfterSnapshot(subtask.id)
                    }
                    .font(AppTheme.typography.sized(13, weight: .semibold))
                    .foregroundStyle(AppTheme.colors.sky)
                    .frame(minWidth: 44, minHeight: 44)
                    .padding(.vertical, -6)
                    .buttonStyle(.plain)
                }

                Button(role: .destructive) {
                    HomeInteractionFeedback.delete()
                    viewModel.deleteDetailDraftSubtask(subtask.id)
                    activeSubtaskID = nil
                    focusedField = nil
                } label: {
                    Image(systemName: "trash")
                        .frame(width: 40, height: 44)
                }
                .padding(.vertical, -6)
                .buttonStyle(.plain)
                .accessibilityLabel("删除子任务")
            } else {
                Button {
                    HomeInteractionFeedback.selection()
                    activeSubtaskID = subtask.id
                    activeSubtaskTitle = subtask.title
                    Task { @MainActor in
                        await Task.yield()
                        focusedField = .existingSubtask(subtask.id)
                    }
                } label: {
                    Text(subtask.title)
                        .font(AppTheme.typography.sized(15, weight: .medium))
                        .foregroundStyle(taskFocusBodyColor)
                        .strikethrough(subtask.isCompleted)
                        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑子任务 \(subtask.title)")
            }
        }
    }

    private var newSubtaskRow: some View {
        HStack(alignment: .center, spacing: AppTheme.spacing.sm) {
            Image(systemName: "plus")
                .font(AppTheme.typography.sized(14, weight: .semibold))
                .foregroundStyle(AppTheme.colors.body.opacity(secondaryActionIconOpacity))
                .frame(
                    width: HomeInlineTaskLayoutMetrics.checkboxSize,
                    height: 32
                )

            TextField("添加子任务", text: $newSubtaskTitle)
                .font(AppTheme.typography.sized(15, weight: .medium))
                .foregroundStyle(taskFocusBodyColor)
                .focused($focusedField, equals: .newSubtask)
                .submitLabel(.done)
                .onSubmit(addSubtaskAfterSnapshot)
                .onChange(of: newSubtaskTitle) { _, title in
                    onTransientInputChange(
                        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    )
                }

            Button("添加", action: addSubtaskAfterSnapshot)
                .font(AppTheme.typography.sized(13, weight: .semibold))
                .foregroundStyle(AppTheme.colors.sky)
                .frame(minWidth: 44, minHeight: 44)
                .padding(.vertical, -6)
                .buttonStyle(.plain)
                .accessibilityHint("提交当前输入的子任务")
        }
    }

    private func commitNotes() {
        guard isEditingNotes, isCommittingNotes == false else { return }
        isCommittingNotes = true
        notesDraft = TextInputSnapshotReader.resolvedText(fallback: notesDraft)
        focusedField = nil
        viewModel.updateDraftNotes(notesDraft)
        isEditingNotes = false
        isCommittingNotes = false
    }

    private var secondaryActionIconOpacity: CGFloat {
        colorScheme == .dark ? 0.68 : 0.76
    }

    private var secondaryActionValueIconOpacity: CGFloat {
        colorScheme == .dark ? 0.76 : 0.82
    }

    private var secondaryActionTextOpacity: CGFloat {
        colorScheme == .dark ? 0.72 : 0.84
    }

    private var secondaryActionValueTextOpacity: CGFloat {
        colorScheme == .dark ? 0.82 : 0.88
    }

    private var taskFocusBodyColor: Color {
        colorScheme == .light ? AppTheme.colors.taskFocusBody : AppTheme.colors.title
    }

    private func disclosureTextColor(isPlaceholder: Bool) -> Color {
        guard colorScheme == .light else {
            return AppTheme.colors.body.opacity(
                isPlaceholder ? secondaryActionTextOpacity : secondaryActionValueTextOpacity
            )
        }
        return isPlaceholder ? AppTheme.colors.taskFocusPlaceholder : AppTheme.colors.taskFocusBody
    }

    private func addSubtaskAfterSnapshot() {
        Task { @MainActor in
            newSubtaskTitle = TextInputSnapshotReader.resolvedText(fallback: newSubtaskTitle)
            focusedField = nil
            await Task.yield()
            addSubtask()
        }
    }

    private func addSubtask() {
        let trimmed = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else {
            focusedField = .newSubtask
            return
        }
        viewModel.addDetailDraftSubtask(title: trimmed)
        HomeInteractionFeedback.selection()
        newSubtaskTitle = ""
        onTransientInputChange(false)
        showsSubtaskComposer = false
    }

    private func flushFocusedInputForCommit() {
        switch focusedField {
        case .notes:
            commitNotes()
        case .existingSubtask(let id):
            activeSubtaskTitle = TextInputSnapshotReader.resolvedText(
                fallback: activeSubtaskTitle
            )
            focusedField = nil
            commitExistingSubtask(id)
        case .newSubtask:
            newSubtaskTitle = TextInputSnapshotReader.resolvedText(
                fallback: newSubtaskTitle
            )
            focusedField = nil
            addSubtask()
        case nil:
            break
        }
    }

    private func commitExistingSubtaskAfterSnapshot(_ id: UUID) {
        guard isCommittingSubtask == false else { return }
        isCommittingSubtask = true
        Task { @MainActor in
            activeSubtaskTitle = TextInputSnapshotReader.resolvedText(fallback: activeSubtaskTitle)
            focusedField = nil
            await Task.yield()
            commitExistingSubtask(id)
            isCommittingSubtask = false
        }
    }

    private func commitExistingSubtask(_ id: UUID) {
        guard activeSubtaskID == id else { return }
        let trimmed = activeSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }
        viewModel.updateDetailDraftSubtask(id, title: trimmed)
        activeSubtaskID = nil
        activeSubtaskTitle = ""
    }
}

private struct TaskLifecycleInlineSection: View {
    let createdAt: Date
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Divider()
                .frame(maxWidth: 148)
                .opacity(colorSchemeContrast == .increased ? 0.46 : 0.20)

            HStack(spacing: 4) {
                Image(systemName: "hourglass")
                    .font(AppTheme.typography.scaled(9, weight: .regular, relativeTo: .caption2))
                    .accessibilityHidden(true)

                Text(elapsedSummary)
                    .font(AppTheme.typography.scaled(11, weight: .regular, relativeTo: .caption2))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .multilineTextAlignment(.trailing)
            }
            .foregroundStyle(
                AppTheme.colors.body.opacity(colorSchemeContrast == .increased ? 0.78 : 0.44)
            )
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(elapsedSummary)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.top, 7)
        .padding(.trailing, 6)
        .padding(.bottom, 3)
    }

    private var elapsedSummary: String {
        "创建至今 \(TaskLifecycleFormatting.relativeDuration(since: createdAt))"
    }
}

struct HomeTaskAttributeFooter: View {
    let entry: HomeTimelineEntry
    @Bindable var viewModel: HomeViewModel
    let isExpanded: Bool
    let allowsZoomTransition: Bool
    let draft: TaskDraft
    var onQuickChange: ((TodoQuickChange) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var attributeTransition
    @State private var schedulePresentation: ExistingTaskScheduleEditorPresentation?
    @State private var initialScheduleDraft: ExistingTaskScheduleDraft?
    @State private var latestScheduleDraft: ExistingTaskScheduleDraft?
    @State private var timeIconEffectTrigger = 0
    @State private var reminderIconEffectTrigger = 0

    var body: some View {
        expandedControls
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .allowsHitTesting(isExpanded)
            .sheet(item: $schedulePresentation, onDismiss: finishScheduleSelection) { presentation in
                Group {
                    if presentation.transitionSource == .time {
                        TaskTimePickerSheet(
                            presentation: presentation,
                            onChange: updateScheduleDraft
                        )
                    } else {
                        DateTimePickerSheet(
                            presentation: presentation,
                            selectionFeedback: HomeInteractionFeedback.selection,
                            onChange: updateScheduleDraft
                        )
                    }
                }
                .taskAttributeEditorNavigationTransition(
                    from: presentation.transitionSource,
                    in: attributeTransition,
                    reduceMotion: reduceMotion,
                    allowsZoomTransition: presentation.allowsZoomTransition
                )
            }
    }

    private func updateScheduleDraft(_ draft: ExistingTaskScheduleDraft) {
        latestScheduleDraft = draft
        // Keep picker changes local to a timeline row until the sheet closes.
        guard onQuickChange == nil else { return }
        viewModel.updateDraftSchedule(
            date: draft.selectedDate,
            time: draft.selectedTime,
            reminderOffset: draft.reminderOffset
        )
    }

    private var expandedControls: some View {
        Group {
            if onQuickChange != nil {
                // Keep both toggles reachable even with a long reminder or a narrow screen.
                HStack(spacing: AppTheme.hierarchy.spacing.inline) {
                    TaskAttributeToolbarRail { scheduleControls }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: TaskAttributeToolbarMetrics.horizontalSpacing) {
                        toggleControls
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.trailing, -5) // Align the 34pt mark, keeping its full 44pt hit area.
            } else {
                TaskAttributeAdaptiveRail {
                    scheduleControls
                    toggleControls
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, HomeInlineTaskLayoutMetrics.expandedAttributeLeadingInset)
    }

    @ViewBuilder
    private var scheduleControls: some View {
        attributeButton(
            title: dateTitle,
            systemImage: "calendar",
            isConfigured: draft.dueAt != nil,
            transitionSource: .date
        ) {
            openSchedule(from: .date)
        }
        attributeButton(
            title: timeTitle,
            systemImage: "clock",
            isConfigured: draft.hasExplicitTime,
            transitionSource: .time,
            iconEffect: .rotate,
            iconEffectTrigger: timeIconEffectTrigger
        ) {
            openSchedule(from: .time)
        }
        .taskAttributeClearMenu("清除时间", isEnabled: draft.hasExplicitTime) {
            if let onQuickChange { onQuickChange(.clearTime) }
            else { viewModel.clearDraftDueTime() }
        }

        attributeButton(
            title: reminderTitle,
            systemImage: "bell",
            isConfigured: draft.remindAt != nil,
            transitionSource: .reminder,
            iconEffect: .wiggle,
            iconEffectTrigger: reminderIconEffectTrigger
        ) {
            openSchedule(from: .reminder)
        }
        .taskAttributeClearMenu("清除提醒", isEnabled: draft.remindAt != nil) {
            if let onQuickChange { onQuickChange(.clearReminder) }
            else { viewModel.updateDraftReminder(nil) }
        }
    }

    @ViewBuilder
    private var toggleControls: some View {
        Button {
            HomeInteractionFeedback.selection()
            if let onQuickChange { onQuickChange(.urgent(!draft.isUrgent)) }
            else { viewModel.updateDraftUrgent(!draft.isUrgent) }
        } label: {
            TaskAttributeLabel(
                icon: draft.isUrgent ? "flag.fill" : "flag",
                title: "",
                isConfigured: draft.isUrgent,
                tint: draft.isUrgent ? AppTheme.colors.coral : nil,
                isCircular: true,
                alignsToCardCorner: onQuickChange == nil,
                isFocusForeground: true,
                usesLightweightBackground: true,
                iconEffect: .replace
            )
        }
        .buttonStyle(TaskMorphAttributeButtonStyle())
        .accessibilityLabel("紧急")
        .accessibilityValue(draft.isUrgent ? "已开启" : "已关闭")

        if canShowFollowButton {
            Button {
                HomeInteractionFeedback.selection()
                Task { await viewModel.toggleTaskFollow(entry.itemID) }
            } label: {
                TaskAttributeLabel(
                    title: "",
                    isConfigured: isFollowed,
                    usesFollowMascot: true,
                    isCircular: true,
                    alignsToCardCorner: onQuickChange == nil,
                    isFocusForeground: true,
                    usesLightweightBackground: true
                )
            }
            .buttonStyle(TaskMorphAttributeButtonStyle())
            .disabled(viewModel.isUpdatingTaskFollow(entry.itemID))
            .accessibilityLabel(isFollowed ? "已关注" : "关注任务")
            .accessibilityValue(isFollowed ? "已开启" : "已关闭")
            .accessibilityHint(isFollowed ? "轻点取消关注" : "轻点在实时活动中关注此任务")
        }
    }

    private var isFollowed: Bool {
        viewModel.item(for: entry.itemID)?.isFollowed == true
    }

    private var canShowFollowButton: Bool {
        guard let item = viewModel.item(for: entry.itemID) else { return false }
        return item.repeatRule == nil && item.status != .completed && item.completedAt == nil
    }

    private func attributeButton(
        title: String,
        systemImage: String,
        isConfigured: Bool,
        transitionSource: TaskAttributeEditorTransitionSource,
        iconEffect: TaskAttributeIconEffect = .none,
        iconEffectTrigger: Int = 0,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HomeInteractionFeedback.selection()
            action()
        } label: {
            TaskAttributeLabel(
                icon: systemImage,
                title: title,
                isConfigured: isConfigured,
                usesContinuousCapsule: true,
                alignsToCardCorner: onQuickChange == nil,
                horizontalPadding: 8,
                isFocusForeground: true,
                usesLightweightBackground: true,
                animatesTitleChanges: true,
                iconEffect: iconEffect,
                iconEffectTrigger: iconEffectTrigger,
                transitionSource: transitionSource,
                transitionNamespace: attributeTransition
            )
        }
        .buttonStyle(TaskMorphAttributeButtonStyle())
    }

    private var dateTitle: String {
        guard let date = draft.dueAt else { return "日期" }
        if Calendar.current.isDateInToday(date) { return "今天" }
        return date.formatted(.dateTime.month().day())
    }

    private var timeTitle: String {
        guard draft.hasExplicitTime,
              let date = draft.dueAt
        else { return "时间" }
        return date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }

    private var reminderTitle: String {
        guard let remindAt = draft.remindAt
        else { return "提醒" }
        return TaskSharedAttributeText.reminderLead(
            dueAt: draft.dueAt,
            hasExplicitTime: draft.hasExplicitTime,
            remindAt: remindAt,
            calendar: .current
        )
    }

    private func openSchedule(from transitionSource: TaskAttributeEditorTransitionSource) {
        let presentation = ExistingTaskScheduleEditorPresentation(
            dueAt: draft.dueAt,
            hasExplicitTime: draft.hasExplicitTime,
            remindAt: draft.remindAt,
            fallbackDate: viewModel.selectedDate,
            transitionSource: transitionSource,
            allowsZoomTransition: allowsZoomTransition
        )
        initialScheduleDraft = presentation.initialDraft
        latestScheduleDraft = presentation.initialDraft
        schedulePresentation = presentation
    }

    private func finishScheduleSelection() {
        guard let initialScheduleDraft, let latestScheduleDraft else {
            self.initialScheduleDraft = nil
            self.latestScheduleDraft = nil
            return
        }

        if initialScheduleDraft != latestScheduleDraft {
            onQuickChange?(.schedule(date: latestScheduleDraft.selectedDate,
                                     time: latestScheduleDraft.selectedTime,
                                     reminderOffset: latestScheduleDraft.reminderOffset))
        }
        if initialScheduleDraft.selectedTime != latestScheduleDraft.selectedTime {
            timeIconEffectTrigger += 1
        }
        if initialScheduleDraft.reminderOffset != latestScheduleDraft.reminderOffset {
            reminderIconEffectTrigger += 1
        }

        self.initialScheduleDraft = nil
        self.latestScheduleDraft = nil
    }

}

struct SubtaskCompletionMark: View {
    let isCompleted: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    isCompleted ? Color.clear : AppTheme.colors.body.opacity(0.34),
                    lineWidth: 1.1
                )

            if isCompleted {
                Image(systemName: "checkmark")
                    .font(AppTheme.typography.sized(13, weight: .bold))
                    .foregroundStyle(AppTheme.colors.coral)
                    .transition(.symbolEffect(.drawOn))
            }
        }
        .animation(
            reduceMotion
                ? .easeInOut(duration: 0.12)
                : .smooth(duration: 0.20, extraBounce: 0),
            value: isCompleted
        )
    }
}
