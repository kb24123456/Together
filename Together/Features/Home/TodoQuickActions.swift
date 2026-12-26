import SwiftUI

struct TodoDisclosureScrollBehavior: ScrollTargetBehavior {
    let dateBarBottom: CGFloat
    let bottomBarTop: CGFloat?
    var reservesTrailingSpace = true
    static let scrollReserve: CGFloat = 64
    private static let gradientGap: CGFloat = 24

    // ScrollGeometry.containerSize already excludes the safe-area bars.
    // scrollTo(y:) uses distance from the top, including the top inset once.
    static func compactRange(_ geometry: ScrollGeometry) -> CGFloat {
        let range = geometry.contentSize.height - geometry.containerSize.height
        return range > scrollReserve + 0.5 ? range : 0
    }

    struct Return: Equatable {
        let minimumHeight: CGFloat
        let targetY: CGFloat
    }

    static func collapseReturn(_ geometry: ScrollGeometry, compactRange: CGFloat) -> Return? {
        guard geometry.contentOffset.y + geometry.contentInsets.top > compactRange + 0.5 else { return nil }
        return Return(minimumHeight: geometry.contentSize.height, targetY: compactRange)
    }

    // Reserve the actual obscured area in the viewport too. A lazy stack may
    // re-anchor to the viewport edge when its estimated content height changes.
    func bottomPadding(viewportBottom: CGFloat?) -> CGFloat {
        guard let viewportBottom, let bottomBarTop else { return Self.gradientGap }
        return max(0, viewportBottom - bottomBarTop + Self.gradientGap)
    }

    // The parent TabView may pass on all, part or none of the bottom bar inset.
    // Compare usable heights, so the gradient is counted exactly once.
    func clearance(viewport: CGFloat) -> CGFloat {
        guard let bottomBarTop, dateBarBottom > 0, bottomBarTop > dateBarBottom else { return 0 }
        let room = max(44, bottomBarTop - dateBarBottom - Self.gradientGap)
        return max(0, viewport - room)
    }

    func trailingSpace(viewport: CGFloat) -> CGFloat {
        Self.scrollReserve + clearance(viewport: viewport)
    }

    func disclosureRect(_ row: CGRect, viewport: CGFloat) -> CGRect {
        guard viewport > 0 else { return row }
        let extra = clearance(viewport: viewport)
        let height = min(viewport, row.height + extra)
        return CGRect(x: row.minX, y: row.maxY + extra - height, width: row.width, height: height)
    }

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard context.axes.contains(.vertical) else { return }
        let height = context.containerSize.height
        // A short list can bounce, but should not settle in its empty reserve.
        if reservesTrailingSpace, target.anchor == nil, target.rect.height == height,
           context.contentSize.height <= height + Self.scrollReserve {
            target.rect.origin.y = 0
            return
        }
        // Only the explicit bottom-anchored disclosure uses the adjusted rect.
        // Clearing the anchor keeps fully visible rows stationary.
        guard target.anchor == .bottom else { return }
        target.rect = disclosureRect(target.rect, viewport: height)
        target.anchor = nil
    }
}

struct TodoQuickActions: View {
    let entry: HomeTimelineEntry
    let draft: TaskDraft?
    let viewModel: HomeViewModel
    let onChange: (TodoQuickChange) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let draft {
                TodoQuickContent(entry: entry, draft: draft, onChange: onChange)
                    .transition(reduceMotion ? .identity : .todoDisclosure())
            }

            // Keep the timing boundary mounted in both directions. Only
            // insertion and removal change the footer animation, never edits.
            VStack(spacing: 0) {
                if let draft {
                    HomeTaskAttributeFooter(
                        entry: entry, viewModel: viewModel, isExpanded: true,
                        allowsZoomTransition: true, draft: draft, onQuickChange: onChange
                    )
                    .padding(.top, AppTheme.hierarchy.spacing.inline)
                    .transition(reduceMotion ? .identity : .todoDisclosure(footer: true))
                }
            }
            .transaction(value: draft != nil) { transaction in
                guard !reduceMotion, !transaction.disablesAnimations, transaction.animation != nil else { return }
                transaction.animation = TodoDisclosureMotion.footerAnimation(
                    opening: draft != nil, subtaskCount: draft?.subtasks.count ?? 0
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TodoDisclosureMask(expanded: draft != nil))
    }
}

private struct TodoQuickContent: View {
    @Environment(\.subtaskPresentation) private var progress
    let entry: HomeTimelineEntry
    let draft: TaskDraft
    let onChange: (TodoQuickChange) -> Void
    @Environment(\.taskScreenshots) private var screenshots

    var body: some View {
        let note = TaskSharedIdentityContent.make(entry: entry).note
        let hasAttachment = screenshots[entry.id]?.thumbnail != nil
        VStack(alignment: .leading, spacing: 0) {
            if let progress, progress.belowTitle {
                SubtaskProgressView(progress: progress)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if hasAttachment {
                TaskScreenshotButton(taskID: entry.itemID)
                    .padding(.leading, HomeInlineTaskLayoutMetrics.taskTitleLeadingInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if note == nil && draft.subtasks.isEmpty {
                TodoElapsedTime(createdAt: entry.createdAt)
                    .padding(.leading, HomeInlineTaskLayoutMetrics.taskTitleLeadingInset)
                    .padding(.bottom, AppTheme.hierarchy.spacing.inline)
                    .accessibilityIdentifier("together.todo.created")
            }
            ForEach(draft.subtasks.enumerated(), id: \.element.id) { index, subtask in
                TodoQuickSubtask(subtask: subtask) {
                    progress?.record(subtask.id, !subtask.isCompleted)
                    onChange(.subtask(subtask.id, completed: !subtask.isCompleted))
                }
                .padding(.top, index == 0 ? AppTheme.hierarchy.spacing.inline : 0)
            }
        }
    }
}

/// The text is deliberately read-only. Editing a title belongs to TaskDetailView.
private struct TodoQuickSubtask: View {
    @Environment(\.subtaskPresentation) private var progress
    let subtask: TaskSubtaskDraft
    let toggle: () -> Void

    var body: some View {
        Button {
            if subtask.isCompleted { HomeInteractionFeedback.selection() }
            else { HomeInteractionFeedback.completion() }
            toggle()
        } label: {
            HStack(spacing: AppTheme.spacing.sm) {
                TaskCompletionMark(isChecked: subtask.isCompleted, size: 20)
                    .transaction { transaction in
                        if subtask.isCompleted && progress?.tap(for: subtask.id) == nil {
                            transaction.disablesAnimations = true
                        }
                    }
                    .frame(width: HomeInlineTaskLayoutMetrics.checkboxSize)
                SubtaskTitle(subtask: subtask)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("子任务，\(subtask.title)")
        .accessibilityValue(subtask.isCompleted ? "已完成" : "未完成")
        .accessibilityHint(subtask.isCompleted ? "轻点恢复子任务" : "轻点完成子任务")
    }
}
