import SwiftUI

enum TaskDetailRoute: Hashable {
    case todo(UUID)
    case periodic(UUID)

    var id: UUID {
        switch self {
        case .todo(let id), .periodic(let id):
            id
        }
    }

    var domain: TaskMorphDomain {
        switch self {
        case .todo:
            .todo
        case .periodic:
            .periodic
        }
    }
}

extension View {
    @ViewBuilder
    func taskDetailMatchedTransitionSource(
        _ route: TaskDetailRoute,
        in namespace: Namespace.ID?,
        isEnabled: Bool
    ) -> some View {
        if isEnabled, let namespace {
            matchedTransitionSource(id: route, in: namespace)
        } else {
            self
        }
    }
}

struct TaskDetailPresentation: Identifiable, Hashable {
    let id: UUID
    let route: TaskDetailRoute

    init(
        id: UUID = UUID(),
        route: TaskDetailRoute
    ) {
        self.id = id
        self.route = route
    }

    func canReleaseSharedDraft(while activePresentation: TaskDetailPresentation?) -> Bool {
        activePresentation == nil || activePresentation?.id == id
    }
}

private enum TaskDetailCommit {
    case save, complete
}

struct TaskDetailView: View {
    let presentation: TaskDetailPresentation
    @Bindable var homeViewModel: HomeViewModel
    @Bindable var routinesViewModel: RoutinesViewModel
    let mascot: MascotEditorHandle
    let onDidDisappear: @MainActor (TaskDetailPresentation) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @State private var isClosing = false
    @State private var didStartDisappearanceCleanup = false
    @State private var commitRequest: TaskDetailCommit?
    @State private var hasTransientInputChanges = false
    @State private var hasFocusedInput = false

    private var route: TaskDetailRoute {
        presentation.route
    }

    var body: some View {
        NavigationStack {
            Group {
                switch route {
                case .todo(let id):
                    todoDetail(entry: homeViewModel.detailEntry(for: id))
                case .periodic(let id):
                    periodicDetail(id: id)
                }
            }
            .background(AppTheme.colors.background.ignoresSafeArea())
            .navigationTitle("任务详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { navigationHeading }
                ToolbarItem(placement: .cancellationAction) { cancelButton }
                ToolbarItem(placement: .confirmationAction) { confirmationButton }
            }
        }
        .interactiveDismissDisabled(isClosing)
        .background {
            MascotNavigationObserver(mascot: mascot)
                .id(mascot.id)
                .allowsHitTesting(false)
        }
        .accessibilityAction(.escape, cancelAndClose)
        .onDisappear {
            guard didStartDisappearanceCleanup == false else { return }
            didStartDisappearanceCleanup = true
            onDidDisappear(presentation)
        }
    }

    private var cancelButton: some View {
        Button("取消", systemImage: "xmark", action: cancelAndClose)
            .labelStyle(.iconOnly)
            .disabled(isClosing)
            .accessibilityHint("放弃尚未确认的更改")
    }

    @ViewBuilder
    private var confirmationButton: some View {
        if isClosing {
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel("正在保存任务")
        } else {
            Button("确认", systemImage: "checkmark") { requestCommit(.save) }
                .labelStyle(.iconOnly)
                .fontWeight(.semibold)
                .disabled(isConfirmationDisabled)
                .accessibilityHint(confirmationAccessibilityHint)
        }
    }

    private var navigationHeading: some View {
        HStack(spacing: AppTheme.spacing.xs) {
            Text("任务详情")
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.tail)
                // Keep the inline bar compact; the content editor retains full Dynamic Type.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            BrandMascotView(session: mascot.session, surface: mascot.surface, diameter: 30)
                .frame(height: 44, alignment: .top)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("任务详情")
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func todoDetail(entry: HomeTimelineEntry?) -> some View {
        if let entry, homeViewModel.selectedItemID == entry.itemID,
           let draft = homeViewModel.detailDraft {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.spacing.md) {
                    TodoTaskDetailEditor(
                        entry: entry,
                        initialDraft: draft,
                        viewModel: homeViewModel,
                        mascot: mascot,
                        isClosing: isClosing,
                        commitRequest: commitRequest,
                        onInputCommitted: inputCommitted,
                        onComplete: { requestCommit(.complete) },
                        onTransientInputChange: {
                            hasTransientInputChanges = $0
                        },
                        onFocusChange: {
                            hasFocusedInput = $0
                        }
                    )

                    detailError
                }
                .padding(.horizontal, AppTheme.spacing.lg)
                .padding(.top, AppTheme.spacing.sm)
                .padding(.bottom, AppTheme.spacing.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .safeAreaBar(edge: .bottom, alignment: .leading, spacing: 0) {
                HomeTaskAttributeFooter(
                    entry: entry,
                    viewModel: homeViewModel,
                    isExpanded: !isClosing,
                    allowsZoomTransition: !hasFocusedInput,
                    draft: draft
                )
                .padding(.horizontal, AppTheme.spacing.lg)
                .padding(.top, AppTheme.spacing.xs)
                .padding(.bottom, AppTheme.spacing.sm)
            }
            .allowsHitTesting(!isClosing)
        } else {
            unavailableDetail
        }
    }

    @ViewBuilder
    private func periodicDetail(id: UUID) -> some View {
        if let task = routinesViewModel.tasks.first(where: { $0.id == id }),
           let draft = routinesViewModel.detailDraft {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.spacing.md) {
                    PeriodicTaskDetailEditor(
                        task: task,
                        initialDraft: draft,
                        viewModel: routinesViewModel,
                        mascot: mascot,
                        isClosing: isClosing,
                        commitRequest: commitRequest,
                        onInputCommitted: inputCommitted,
                        onComplete: { requestCommit(.complete) },
                        onFocusChange: {
                            hasFocusedInput = $0
                        }
                    )

                    detailError
                }
                .padding(.horizontal, AppTheme.spacing.lg)
                .padding(.top, AppTheme.spacing.sm)
                .padding(.bottom, AppTheme.spacing.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .safeAreaBar(edge: .bottom, alignment: .leading, spacing: 0) {
                PeriodicTaskAttributeFooter(
                    task: task,
                    viewModel: routinesViewModel,
                    isExpanded: isClosing == false,
                    allowsZoomTransition: hasFocusedInput == false
                )
                .padding(.horizontal, AppTheme.spacing.lg)
                .padding(.top, AppTheme.spacing.xs)
                .padding(.bottom, AppTheme.spacing.sm)
            }
        } else {
            unavailableDetail
        }
    }

    @ViewBuilder
    private var detailError: some View {
        if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                .font(AppTheme.typography.scaled(13, weight: .medium, relativeTo: .footnote))
                .foregroundStyle(AppTheme.colors.danger)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, AppTheme.spacing.sm)
        }
    }

    private var unavailableDetail: some View {
        ContentUnavailableView(
            "无法打开任务",
            systemImage: "exclamationmark.triangle",
            description: Text("任务可能已被删除或移动，请返回列表刷新后重试。")
        )
        .onAppear {
            if commitRequest != nil {
                commitRequest = nil
                isClosing = false
            }
        }
    }

    private var hasUnsavedChanges: Bool {
        if hasTransientInputChanges { return true }

        return switch route {
        case .todo:
            homeViewModel.hasUnsavedDetailChanges
        case .periodic(let id):
            routinesViewModel.tasks
                .first(where: { $0.id == id })
                .map(routinesViewModel.hasUnsavedInlineChanges(for:))
                ?? false
        }
    }

    private var hasValidTitle: Bool {
        let title = switch route {
        case .todo:
            homeViewModel.detailDraft?.title
        case .periodic:
            routinesViewModel.detailDraft?.title
        }
        return title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    private var isConfirmationDisabled: Bool {
        !isCurrentDetailAvailable || !hasUnsavedChanges || !hasValidTitle
    }

    private var confirmationAccessibilityHint: String {
        if hasValidTitle == false {
            return "请先输入任务标题"
        }
        return hasUnsavedChanges
            ? "保存更改并关闭任务详情"
            : "任务内容尚未更改"
    }

    private func closeDetail() {
        mascot.beginReturn()
        dismiss()
    }

    private func cancelAndClose() {
        guard isClosing == false else { return }
        mascot.stopTyping()
        isClosing = true
        errorMessage = nil
        closeDetail()
    }

    private func requestCommit(_ request: TaskDetailCommit) {
        guard !isClosing, commitRequest == nil, isCurrentDetailAvailable else { return }
        mascot.stopTyping()
        isClosing = true
        errorMessage = nil
        commitRequest = request
    }

    // Only the mounted editor knows the focused field and its marked text.
    private func inputCommitted(_ request: TaskDetailCommit) {
        guard commitRequest == request else { return }
        commitRequest = nil
        guard hasValidTitle else {
            errorMessage = "请先填写任务标题。"
            isClosing = false
            return
        }
        Task {
            guard isCurrentDetailAvailable,
                  await persistCurrentDetail(allowsUpdateFeedback: request == .save) else {
                isClosing = false
                return
            }
            if request == .complete {
                await completeAndClose()
            } else {
                closeDetail()
            }
        }
    }

    private var isCurrentDetailAvailable: Bool {
        switch route {
        case .todo(let id):
            homeViewModel.selectedItemID == id && homeViewModel.item(for: id) != nil && homeViewModel.detailDraft != nil
        case .periodic(let id):
            routinesViewModel.tasks.contains(where: { $0.id == id })
                && routinesViewModel.detailDraft != nil
        }
    }

    @MainActor
    private func completeAndClose() async {
        let didComplete: Bool
        switch route {
        case .todo(let id):
            homeViewModel.dismissOperationError()
            let saved = await homeViewModel.completeItem(id, trigger: .expandedControl)
            didComplete = saved && homeViewModel.detailEntry(for: id)?.isCompleted == true
            if didComplete == false {
                errorMessage = homeViewModel.operationErrorMessage ?? "任务状态更新失败，请重试。"
            }
        case .periodic(let id):
            routinesViewModel.dismissOperationError()
            await routinesViewModel.toggleCompletion(taskID: id)
            if let task = routinesViewModel.tasks.first(where: { $0.id == id }) {
                didComplete = routinesViewModel.isCompleted(task)
            } else {
                didComplete = false
            }
            if didComplete == false {
                errorMessage = routinesViewModel.operationErrorMessage ?? "定期任务状态更新失败，请重试。"
            }
        }

        guard didComplete else {
            isClosing = false
            return
        }

        closeDetail()
    }

    @MainActor
    private func persistCurrentDetail(allowsUpdateFeedback: Bool = false) async -> Bool {
        switch route {
        case .todo:
            let didSave = await homeViewModel.saveInlineDetailDraft(
                allowsUpdateFeedback: allowsUpdateFeedback
            )
            if didSave == false {
                errorMessage = homeViewModel.operationErrorMessage ?? "任务保存失败，请重试。"
            }
            return didSave
        case .periodic:
            let didSave = await routinesViewModel.saveInlineDetailDraft(allowsUpdateFeedback: allowsUpdateFeedback)
            if didSave == false {
                errorMessage = routinesViewModel.operationErrorMessage ?? "定期任务保存失败，请重试。"
            }
            return didSave
        }
    }

}

private enum TaskDetailEditorFocus: Hashable {
    case title
    case notes
    case existingSubtask(UUID)
    case newSubtask
}

private enum TaskDetailEditorLayout {
    static let actionColumnWidth: CGFloat = 44
    static let columnSpacing: CGFloat = 2
    static let textColumnInset = actionColumnWidth + columnSpacing
}

private struct TodoTaskDetailEditor: View {
    let entry: HomeTimelineEntry
    @Bindable var viewModel: HomeViewModel
    let mascot: MascotEditorHandle
    let isClosing: Bool
    let commitRequest: TaskDetailCommit?
    let onInputCommitted: (TaskDetailCommit) -> Void
    let onComplete: () -> Void
    let onTransientInputChange: (Bool) -> Void
    let onFocusChange: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focusedField: TaskDetailEditorFocus?
    @State private var title: String
    @State private var notes: String
    @State private var editingSubtaskID: UUID?
    @State private var editingSubtaskTitle = ""
    @State private var newSubtaskTitle = ""
    @State private var didRequestInitialFocus = false

    init(
        entry: HomeTimelineEntry,
        initialDraft: TaskDraft,
        viewModel: HomeViewModel,
        mascot: MascotEditorHandle,
        isClosing: Bool,
        commitRequest: TaskDetailCommit?,
        onInputCommitted: @escaping (TaskDetailCommit) -> Void,
        onComplete: @escaping () -> Void,
        onTransientInputChange: @escaping (Bool) -> Void,
        onFocusChange: @escaping (Bool) -> Void
    ) {
        self.entry = entry
        self.viewModel = viewModel
        self.mascot = mascot
        self.isClosing = isClosing
        self.commitRequest = commitRequest
        self.onInputCommitted = onInputCommitted
        self.onComplete = onComplete
        self.onTransientInputChange = onTransientInputChange
        self.onFocusChange = onFocusChange
        _title = State(initialValue: initialDraft.title)
        _notes = State(initialValue: initialDraft.notes ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.md) {
            identitySection
            subtaskSection
            TaskDetailMetadataFooter(createdAt: entry.createdAt)
        }
        .task {
            guard didRequestInitialFocus == false else { return }
            didRequestInitialFocus = true
            await Task.yield()
            guard Task.isCancelled == false, isClosing == false else { return }
            focusedField = .title
        }
        .onChange(of: focusedField) { oldValue, newValue in
            mascot.stopTyping()
            onFocusChange(newValue != nil)
            guard case .existingSubtask(let id) = oldValue,
                  newValue != oldValue
            else { return }
            commitExistingSubtask(id)
        }
        .onChange(of: viewModel.detailDraft?.subtasks) { _, subtasks in
            guard let editingSubtaskID,
                  subtasks?.contains(where: { $0.id == editingSubtaskID }) == true
            else {
                self.editingSubtaskID = nil
                editingSubtaskTitle = ""
                return
            }
        }
        .onChange(of: commitRequest) { _, request in
            guard let request else { return }
            flushFocusedInputForCommit()
            onInputCommitted(request)
        }
        .onDisappear {
            mascot.stopTyping()
            onFocusChange(false)
        }
    }

    private var identitySection: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.sm) {
            titleRow

            TextField("添加备注", text: textInputBinding($notes, for: .notes), axis: .vertical)
                .font(AppTheme.typography.scaled(15, weight: .regular, relativeTo: .body))
                .foregroundStyle(taskBodyColor)
                .textInputAutocapitalization(.sentences)
                .lineLimit(1...6)
                .focused($focusedField, equals: .notes)
                .onChange(of: notes) { _, value in
                    viewModel.updateDraftNotes(value)
                }
                .padding(.leading, TaskDetailEditorLayout.textColumnInset)
                .accessibilityIdentifier("together.task-detail.notes")
        }
        .padding(.vertical, AppTheme.spacing.xs)
    }

    private var titleRow: some View {
        HStack(alignment: .top, spacing: TaskDetailEditorLayout.columnSpacing) {
            completionButton

            TextField("任务标题", text: textInputBinding($title, for: .title), axis: .vertical)
                .font(AppTheme.typography.scaled(22, weight: .bold, relativeTo: .title2))
                .foregroundStyle(taskTitleColor)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 1...8 : 1...4)
                .focused($focusedField, equals: .title)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .onChange(of: title) { _, value in
                    viewModel.updateDraftTitle(value)
                }
                .onSubmit(commitTitleSnapshot)
                .accessibilityIdentifier("together.task-detail.title")
        }
    }

    private var completionButton: some View {
        Button(action: onComplete) {
            TaskCompletionMark(
                isChecked: entry.isCompleted || viewModel.isAnimatingCompletion(for: entry.itemID, on: viewModel.selectedDate),
                size: 28
            )
                .frame(
                    width: TaskDetailEditorLayout.actionColumnWidth,
                    height: TaskDetailEditorLayout.actionColumnWidth
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isTitleEmpty)
        .allowsHitTesting(!isClosing)
        .accessibilityLabel("完成任务")
        .accessibilityHint("保存当前更改并完成任务")
    }

    private var subtaskSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(subtasks, id: \.id) { subtask in
                subtaskRow(subtask)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity
                                    .combined(with: .offset(y: 8))
                                    .combined(with: .scale(scale: 0.98, anchor: .topLeading)),
                                removal: .opacity
                            )
                    )
            }

            newSubtaskRow
        }
    }

    private var subtasks: [TaskSubtaskDraft] {
        viewModel.detailDraft?.subtasks ?? []
    }

    private func subtaskRow(_ subtask: TaskSubtaskDraft) -> some View {
        HStack(spacing: TaskDetailEditorLayout.columnSpacing) {
            Button {
                subtask.isCompleted
                    ? HomeInteractionFeedback.selection()
                    : HomeInteractionFeedback.completion()
                viewModel.toggleDetailDraftSubtask(subtask.id)
            } label: {
                TaskCompletionMark(isChecked: subtask.isCompleted, size: 20)
                    .frame(
                        width: TaskDetailEditorLayout.actionColumnWidth,
                        height: TaskDetailEditorLayout.actionColumnWidth
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(subtask.isCompleted ? "恢复子任务" : "完成子任务")

            if editingSubtaskID == subtask.id {
                TextField(
                    "子任务标题",
                    text: textInputBinding($editingSubtaskTitle, for: .existingSubtask(subtask.id))
                )
                    .font(AppTheme.typography.scaled(16, weight: .medium, relativeTo: .body))
                    .foregroundStyle(taskBodyColor)
                    .focused($focusedField, equals: .existingSubtask(subtask.id))
                    .submitLabel(.done)
                    .onChange(of: editingSubtaskTitle) { _, value in
                        viewModel.updateDetailDraftSubtask(subtask.id, title: value)
                    }
                    .onSubmit {
                        commitExistingSubtaskSnapshot(subtask.id)
                    }

                Button(role: .destructive) {
                    HomeInteractionFeedback.delete()
                    if reduceMotion {
                        viewModel.deleteDetailDraftSubtask(subtask.id)
                    } else {
                        withAnimation(.smooth(duration: 0.22, extraBounce: 0)) {
                            viewModel.deleteDetailDraftSubtask(subtask.id)
                        }
                    }
                    editingSubtaskID = nil
                    editingSubtaskTitle = ""
                    focusedField = nil
                } label: {
                    Image(systemName: "trash")
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除子任务")
            } else {
                Button {
                    HomeInteractionFeedback.selection()
                    editingSubtaskID = subtask.id
                    editingSubtaskTitle = subtask.title
                    focusedField = .existingSubtask(subtask.id)
                } label: {
                    Text(subtask.title)
                        .font(AppTheme.typography.scaled(16, weight: .medium, relativeTo: .body))
                        .foregroundStyle(taskBodyColor)
                        .strikethrough(subtask.isCompleted)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑子任务 \(subtask.title)")
            }
        }
    }

    private var newSubtaskRow: some View {
        HStack(spacing: TaskDetailEditorLayout.columnSpacing) {
            Image(systemName: "plus")
                .font(AppTheme.typography.scaled(15, weight: .semibold, relativeTo: .body))
                .foregroundStyle(AppTheme.colors.bodySecondary)
                .frame(
                    width: TaskDetailEditorLayout.actionColumnWidth,
                    height: TaskDetailEditorLayout.actionColumnWidth
                )

            TextField("添加子任务", text: textInputBinding($newSubtaskTitle, for: .newSubtask))
                .font(AppTheme.typography.scaled(16, weight: .medium, relativeTo: .body))
                .foregroundStyle(taskBodyColor)
                .focused($focusedField, equals: .newSubtask)
                .submitLabel(.done)
                .onSubmit(addSubtaskSnapshot)
                .onChange(of: newSubtaskTitle) { _, value in
                    onTransientInputChange(
                        value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    )
                }

            Button("添加", action: addSubtaskSnapshot)
                .font(AppTheme.typography.scaled(13, weight: .semibold, relativeTo: .footnote))
                .frame(minWidth: 44, minHeight: 44)
                .buttonStyle(.plain)
                .opacity(canAddSubtask ? 1 : 0)
                .disabled(canAddSubtask == false)
                .accessibilityHidden(canAddSubtask == false)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: canAddSubtask)
        }
    }

    private var canAddSubtask: Bool {
        newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    private var isTitleEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var taskTitleColor: Color {
        colorScheme == .light ? AppTheme.colors.taskFocusTitle : AppTheme.colors.title
    }

    private var taskBodyColor: Color {
        colorScheme == .light ? AppTheme.colors.taskFocusBody : AppTheme.colors.body
    }

    private func commitTitleSnapshot() {
        mascot.stopTyping()
        title = TextInputSnapshotReader.resolvedText(fallback: title)
        viewModel.updateDraftTitle(title)
    }

    private func commitExistingSubtaskSnapshot(_ id: UUID) {
        mascot.stopTyping()
        editingSubtaskTitle = TextInputSnapshotReader.resolvedText(
            fallback: editingSubtaskTitle
        )
        focusedField = nil
        commitExistingSubtask(id)
    }

    private func commitExistingSubtask(_ id: UUID) {
        guard editingSubtaskID == id else { return }
        let trimmed = editingSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }
        viewModel.updateDetailDraftSubtask(id, title: trimmed)
        editingSubtaskID = nil
        editingSubtaskTitle = ""
    }

    private func addSubtaskSnapshot() {
        mascot.stopTyping()
        newSubtaskTitle = TextInputSnapshotReader.resolvedText(fallback: newSubtaskTitle)
        focusedField = nil
        addSubtask()
    }

    private func addSubtask() {
        let trimmed = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }
        if reduceMotion || isClosing {
            viewModel.addDetailDraftSubtask(title: trimmed)
        } else {
            withAnimation(.smooth(duration: 0.30, extraBounce: 0)) {
                viewModel.addDetailDraftSubtask(title: trimmed)
            }
        }
        HomeInteractionFeedback.selection()
        newSubtaskTitle = ""
        onTransientInputChange(false)
    }

    private func flushFocusedInputForCommit() {
        switch focusedField {
        case .title:
            commitTitleSnapshot()
        case .notes:
            notes = TextInputSnapshotReader.resolvedText(fallback: notes)
            viewModel.updateDraftNotes(notes)
        case .existingSubtask(let id):
            commitExistingSubtaskSnapshot(id)
        case .newSubtask:
            newSubtaskTitle = TextInputSnapshotReader.resolvedText(fallback: newSubtaskTitle)
        case nil:
            break
        }
        // A sheet or interactive keyboard dismissal may have ended focus already.
        if canAddSubtask {
            addSubtask()
        }
    }

    private func textInputBinding(_ source: Binding<String>, for field: TaskDetailEditorFocus) -> Binding<String> {
        Binding(
            get: { source.wrappedValue },
            set: { value in
                guard source.wrappedValue != value else { return }
                source.wrappedValue = value
                if focusedField == field, isClosing == false {
                    mascot.recordTextInput()
                }
            }
        )
    }
}

private struct PeriodicTaskDetailEditor: View {
    let task: PeriodicTask
    @Bindable var viewModel: RoutinesViewModel
    let mascot: MascotEditorHandle
    let isClosing: Bool
    let commitRequest: TaskDetailCommit?
    let onInputCommitted: (TaskDetailCommit) -> Void
    let onComplete: () -> Void
    let onFocusChange: (Bool) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focusedField: TaskDetailEditorFocus?
    @State private var title: String
    @State private var notes: String
    @State private var didRequestInitialFocus = false

    init(
        task: PeriodicTask,
        initialDraft: RoutineInlineDraft,
        viewModel: RoutinesViewModel,
        mascot: MascotEditorHandle,
        isClosing: Bool,
        commitRequest: TaskDetailCommit?,
        onInputCommitted: @escaping (TaskDetailCommit) -> Void,
        onComplete: @escaping () -> Void,
        onFocusChange: @escaping (Bool) -> Void
    ) {
        self.task = task
        self.viewModel = viewModel
        self.mascot = mascot
        self.isClosing = isClosing
        self.commitRequest = commitRequest
        self.onInputCommitted = onInputCommitted
        self.onComplete = onComplete
        self.onFocusChange = onFocusChange
        _title = State(initialValue: initialDraft.title)
        _notes = State(initialValue: initialDraft.notes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing.md) {
            VStack(alignment: .leading, spacing: AppTheme.spacing.sm) {
                titleRow

                TextField("添加备注", text: textInputBinding($notes, for: .notes), axis: .vertical)
                    .font(AppTheme.typography.scaled(15, weight: .regular, relativeTo: .body))
                    .foregroundStyle(taskBodyColor)
                    .textInputAutocapitalization(.sentences)
                    .lineLimit(1...6)
                    .focused($focusedField, equals: .notes)
                    .onChange(of: notes) { _, value in
                        viewModel.updateDraftNotes(value)
                    }
                    .padding(.leading, TaskDetailEditorLayout.textColumnInset)
                    .accessibilityIdentifier("together.periodic-task-detail.notes")
            }
            .padding(.vertical, AppTheme.spacing.xs)

            TaskDetailMetadataFooter(createdAt: task.createdAt)
        }
        .task {
            guard didRequestInitialFocus == false else { return }
            didRequestInitialFocus = true
            await Task.yield()
            guard Task.isCancelled == false, isClosing == false else { return }
            focusedField = .title
        }
        .onChange(of: focusedField) { _, newValue in
            mascot.stopTyping()
            onFocusChange(newValue != nil)
        }
        .onChange(of: commitRequest) { _, request in
            guard let request else { return }
            flushFocusedInputForCommit()
            onInputCommitted(request)
        }
        .onDisappear {
            mascot.stopTyping()
            onFocusChange(false)
        }
    }

    private var titleRow: some View {
        HStack(alignment: .top, spacing: TaskDetailEditorLayout.columnSpacing) {
            completionButton

            TextField("定期任务标题", text: textInputBinding($title, for: .title), axis: .vertical)
                .font(AppTheme.typography.scaled(22, weight: .bold, relativeTo: .title2))
                .foregroundStyle(taskTitleColor)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 1...8 : 1...4)
                .focused($focusedField, equals: .title)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .onChange(of: title) { _, value in
                    viewModel.updateDraftTitle(value)
                }
                .onSubmit(commitTitleSnapshot)
                .accessibilityIdentifier("together.periodic-task-detail.title")
        }
    }

    private var completionButton: some View {
        Button(action: onComplete) {
            TaskCompletionMark(
                isChecked: viewModel.isCompleted(task) || viewModel.isAnimatingCompletion(taskID: task.id),
                size: 28
            )
                .frame(
                    width: TaskDetailEditorLayout.actionColumnWidth,
                    height: TaskDetailEditorLayout.actionColumnWidth
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isTitleEmpty)
        .allowsHitTesting(!isClosing)
        .accessibilityLabel("完成定期任务")
        .accessibilityHint("保存当前更改并完成本周期任务")
    }

    private var isTitleEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var taskTitleColor: Color {
        colorScheme == .light ? AppTheme.colors.taskFocusTitle : AppTheme.colors.title
    }

    private var taskBodyColor: Color {
        colorScheme == .light ? AppTheme.colors.taskFocusBody : AppTheme.colors.body
    }

    private func commitTitleSnapshot() {
        mascot.stopTyping()
        title = TextInputSnapshotReader.resolvedText(fallback: title)
        viewModel.updateDraftTitle(title)
    }

    private func flushFocusedInputForCommit() {
        switch focusedField {
        case .title:
            commitTitleSnapshot()
        case .notes:
            notes = TextInputSnapshotReader.resolvedText(fallback: notes)
            viewModel.updateDraftNotes(notes)
        case .existingSubtask, .newSubtask, nil:
            break
        }
    }

    private func textInputBinding(_ source: Binding<String>, for field: TaskDetailEditorFocus) -> Binding<String> {
        Binding(
            get: { source.wrappedValue },
            set: { value in
                guard source.wrappedValue != value else { return }
                source.wrappedValue = value
                if focusedField == field, isClosing == false {
                    mascot.recordTextInput()
                }
            }
        )
    }
}

private struct TaskDetailMetadataFooter: View {
    let createdAt: Date
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        Label {
            Text("创建至今 \(TaskLifecycleFormatting.relativeDuration(since: createdAt))")
        } icon: {
            Image(systemName: "hourglass")
                .accessibilityHidden(true)
        }
        .font(AppTheme.typography.scaled(11, weight: .regular, relativeTo: .caption2))
        .foregroundStyle(
            AppTheme.colors.body.opacity(colorSchemeContrast == .increased ? 0.78 : 0.48)
        )
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }
}
