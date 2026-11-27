import SwiftUI

struct TaskDateArrangementSheet: View {
    let title: String
    let initialDate: Date
    @Binding var dates: Set<DateComponents>
    let isSaving: Bool
    let hasSavedTasks: Bool
    let errorMessage: String?
    let onCancel: () -> Void
    let onConfirm: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.spacing.md) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(AppTheme.colors.title)
                        .fixedSize(horizontal: false, vertical: true)

                    DateTimePickerMonthCalendar(
                        selection: .constant(initialDate),
                        selectionFeedback: HomeInteractionFeedback.selection,
                        selectedDates: selectedDates
                    )
                        .disabled(isSaving || hasSavedTasks)

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(AppTheme.colors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, AppTheme.spacing.lg)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(AppTheme.colors.surface)
            .navigationTitle("安排到多个日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", action: onCancel)
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView().accessibilityLabel("正在安排任务")
                    } else {
                        Button(hasSavedTasks ? "重试" : "安排", action: onConfirm)
                            .disabled(dates.isEmpty)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(580), .large])
        .presentationDragIndicator(.visible)
    }

    private var selectedDates: Binding<Set<Date>> {
        Binding(
            get: { TaskDateArrangementSession.normalizedDates(dates) },
            set: { days in
                dates = Set(days.map { Calendar.current.dateComponents([.era, .year, .month, .day], from: $0) })
            }
        )
    }
}
