import SwiftUI
import UIKit

/// Both task editors keep ownership of saving and cancelling the schedule.
struct TaskTimePickerSheet: View {
    static let initialHeight: CGFloat = 320
    let onChange: (ExistingTaskScheduleDraft) -> Void
    private let onContentHeightChange: ((CGFloat) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .largeTitle) private var digitSize = TaskTimeWheelLayout.defaultDigitSize
    @ScaledMetric(relativeTo: .footnote) private var hintHeight: CGFloat = 20
    @State private var wheel: TaskTimeWheelSelection
    @State private var publishedDraft: ExistingTaskScheduleDraft
    @State private var contentHeight = TaskTimePickerSheet.initialHeight
    @State private var lastFeedbackTime: TimeInterval = 0
    @State private var feedback = UISelectionFeedbackGenerator()

    init(
        presentation: ExistingTaskScheduleEditorPresentation,
        onChange: @escaping (ExistingTaskScheduleDraft) -> Void
    ) {
        self.init(
            initialDraft: presentation.initialDraft,
            onChange: onChange
        )
    }

    init(
        initialDraft: ExistingTaskScheduleDraft,
        calendar: Calendar = .current,
        seed: Date = .now,
        onContentHeightChange: ((CGFloat) -> Void)? = nil,
        onChange: @escaping (ExistingTaskScheduleDraft) -> Void
    ) {
        self.onChange = onChange
        self.onContentHeightChange = onContentHeightChange
        _wheel = State(initialValue: TaskTimeWheelSelection(draft: initialDraft, seed: seed, calendar: calendar))
        _publishedDraft = State(initialValue: initialDraft)
    }

    var body: some View {
        GeometryReader { geometry in
            let compact = verticalSizeClass == .compact
            let padding = TaskTimeWheelLayout.verticalPadding(
                bottomInset: geometry.safeAreaInsets.bottom, hintHeight: hintHeight, compact: compact
            )
            let width = max(0, geometry.size.width - 2 * 24)
            let size = min(digitSize, width / 3.2, compact ? 55 : 88)
            let columnWidth = TaskTimeWheelLayout.columnWidth(availableWidth: width, size: size)
            let dot = TaskTimeWheelLayout.dotDiameter(size: size)
            HStack(spacing: 0) {
                column(.hour, size: size)
                    .frame(width: columnWidth)
                column(.minute, size: size)
                    .frame(width: columnWidth)
                    .id(wheel.minutes)
            }
            .environment(\.layoutDirection, .leftToRight)
            .overlay {
                VStack(spacing: size * 0.20) {
                    Circle().frame(width: dot, height: dot)
                    Circle().frame(width: dot, height: dot)
                }
                .foregroundStyle(AppTheme.colors.warmAccent)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .opacity(wheel.draft.hasExplicitTime || contrast == .increased ? 1 : 0.55)
            .padding(.horizontal, 24)
            .padding(.top, padding.top)
            .padding(.bottom, padding.bottom)
            .overlay(alignment: .bottom) {
                if !wheel.draft.hasExplicitTime {
                    Text("未设置时间")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(height: padding.bottom)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                contentHeight = $0
                onContentHeightChange?($0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .background(AppTheme.colors.surface)
        .presentationBackground(AppTheme.colors.surface)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(contentHeight)])
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.hidden)
        .accessibilityAction(.escape) { dismiss() }
        .onDisappear { publishChange() }
    }

    private func column(_ column: TaskTimeWheelSelection.Column, size: CGFloat) -> some View {
        let isHour = column == .hour
        let values = isHour ? wheel.hours : wheel.minutes
        return TaskTimeWheelColumn(
            column: column,
            values: values,
            selection: isHour ? wheel.hour : wheel.minute,
            displayedValue: isHour ? wheel.hour : wheel.displayedMinute,
            hasTime: wheel.draft.hasExplicitTime,
            size: size,
            onSelect: { value in
                guard isHour || values == wheel.minutes else { return }
                let previous = wheel.draft
                wheel.select(column, value: value)
                guard wheel.draft != previous else { return }
                let now = ProcessInfo.processInfo.systemUptime
                guard now - lastFeedbackTime >= 0.09 else { return }
                lastFeedbackTime = now
                feedback.selectionChanged()
            },
            onSettle: publishChange
        )
    }

    private func publishChange() {
        guard wheel.draft != publishedDraft else { return }
        publishedDraft = wheel.draft
        onChange(wheel.draft)
    }
}
