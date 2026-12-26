import SwiftUI

struct ScreenshotCaptureView: View {
    let capture: ScreenshotCapture
    let saveScreenshot: (SharedScreenshot) async throws -> Void
    let finish: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isMascotSurfaceUncovered) private var uncovered
    @State private var thinkingCrop: CGRect?
    @State private var draft = ScreenshotCaptureDraft()
    @State private var didSignalReady = false
    @State private var isDragging = false
    @State private var isSaving = false
    @State private var showsSaveError = false
    @State private var showsTime = false
    @State private var pickerSeed = Date.now
    @FocusState private var editingTitle: Bool

    private var title: String { draft.fields.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var waitingCrop: CGRect? {
        guard draft.suggestion == nil, !isDragging, !editingTitle, !isSaving, !showsTime,
              !showsSaveError, scenePhase == .active, uncovered else { return nil }
        return draft.selection
    }

    var body: some View {
        NavigationStack {
            let landscape = verticalSizeClass == .compact
            let layout = landscape ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                ScreenshotCropEditor(image: capture.image, selection: Binding(
                    get: { draft.selection }, set: { draft.select($0) }
                ), isDragging: $isDragging)
                .onTapGesture { editingTitle = false }
                draftBar
                    .frame(maxWidth: landscape ? 320 : .infinity)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            .containerBackground(.clear, for: .navigation)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if let waitingCrop, thinkingCrop == waitingCrop {
                        RecognitionMascot()
                            .frame(width: 42, height: 42)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", systemImage: "xmark", action: cancel)
                        .labelStyle(.iconOnly)
                }
                if draft.selection != ScreenshotCrop.full {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("还原") { draft.select(ScreenshotCrop.full) }
                            .disabled(isDragging)
                            .accessibilityLabel("恢复整张截图")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView().accessibilityLabel("正在保存待办")
                    } else {
                        Button("添加到今天", systemImage: "checkmark", action: save)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glassProminent)
                            .tint(Color(uiColor: .label))
                            .foregroundStyle(Color(uiColor: .systemBackground))
                            .disabled(isDragging || title.isEmpty)
                    }
                }
            }
        }
        .background {
            if reduceTransparency {
                Color(uiColor: .systemBackground).ignoresSafeArea()
            }
        }
        .disabled(isSaving)
        .interactiveDismissDisabled(isSaving)
        .accessibilityAction(.escape, cancel)
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active, !didSignalReady else { return }
            didSignalReady = true
            HomeInteractionFeedback.soft()
        }
        // Only committed crop changes (including Reset and VoiceOver) produce a tick.
        .sensoryFeedback(.selection, trigger: draft.selection)
        .sensoryFeedback(.selection, trigger: editingTitle) { _, focused in focused }
        .sensoryFeedback(.error, trigger: showsSaveError) { _, shown in shown }
        // This visual delay is independent of the OCR debounce. Never delay the draft.
        .task(id: waitingCrop) { [crop = waitingCrop] in
            thinkingCrop = nil
            guard let crop else { return }
            do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
            guard !Task.isCancelled, waitingCrop == crop else { return }
            thinkingCrop = crop
        }
        // A recognition result can change the height of the notes and move the crop handles.
        .task(id: isDragging ? nil : draft.selection) { [selection = draft.selection] in
            guard !isDragging, draft.suggestion == nil else { return }
            do {
                try await Task.sleep(for: .milliseconds(350))
                let fields: ScreenshotFields
                if let cropped = capture.cropped(to: selection) {
                    fields = await ScreenshotFields.suggested(in: UIImage(cgImage: cropped))
                } else {
                    fields = ScreenshotFields()
                }
                try Task.checkCancellation()
                draft.accept(fields, for: selection)
            } catch is CancellationError {
                return
            } catch {
                draft.accept(ScreenshotFields(), for: selection)
            }
        }
        .alert("未能保存截图待办", isPresented: $showsSaveError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("裁切范围已保留，可以重新添加。")
        }
    }

    private var draftBar: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(.secondary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 3]))
                .frame(width: 19, height: 19)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                TextField("待办标题", text: Binding(
                    get: { draft.fields.title }, set: { draft.editedTitle = $0 }
                ))
                .font(.body.weight(.medium))
                .focused($editingTitle)
                .submitLabel(.done)
                .onSubmit { editingTitle = false }
                .accessibilityLabel("待办标题")
                HStack(spacing: 6) {
                    Text("今天")
                    if let time = draft.fields.time { Text(time, style: .time) }
                    if draft.suggestion == nil && !isDragging && !isSaving {
                        ProgressView().controlSize(.mini).accessibilityLabel("正在识别")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                if let notes = draft.fields.notes, !notes.isEmpty {
                    ScrollView {
                        Text(notes).font(.footnote).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: 48)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { editingTitle = true }
            Button {
                HomeInteractionFeedback.selection()
                editingTitle = false
                let now = Date.now
                pickerSeed = ExistingTaskScheduleEditorPolicy.roundedTime(draft.fields.time ?? now, on: now)
                showsTime = true
            } label: {
                Image(systemName: "clock").font(.title3)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置今天的时间")
            .popover(isPresented: $showsTime) {
                ScreenshotTimePicker(seed: pickerSeed) { draft.editedTime = $0 }
                    .frame(
                        width: InlineTimePickerPopoverMetrics.pickerWidth,
                        height: InlineTimePickerPopoverMetrics.pickerHeight
                    )
                    .clipped()
                    .padding(.vertical, InlineTimePickerPopoverMetrics.verticalInset)
                    .frame(width: InlineTimePickerPopoverMetrics.width)
                    .presentationCompactAdaptation(.popover)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .rect(cornerRadius: 32))
    }

    private func cancel() {
        guard !isSaving else { return }
        HomeInteractionFeedback.selection()
        finish()
    }

    private func save() {
        guard !isSaving, !isDragging, !title.isEmpty else { return }
        guard let cropped = capture.cropped(to: draft.selection) else {
            showsSaveError = true
            return
        }
        isSaving = true
        editingTitle = false
        var fields = draft.fields
        fields.title = title
        let date = Date.now
        Task {
            do {
                let attachment = try await ScreenshotCapture.attachment(from: cropped)
                try await saveScreenshot(SharedScreenshot(id: capture.id, date: date, fields: fields, attachment: attachment))
                HomeInteractionFeedback.completion()
                finish()
                AccessibilityNotification.Announcement("已添加到今天").post()
            } catch {
                isSaving = false
                showsSaveError = true
            }
        }
    }
}

private struct ScreenshotTimePicker: UIViewRepresentable {
    let seed: Date
    let select: (Date) -> Void

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .wheels
        picker.minuteInterval = ExistingTaskScheduleEditorPolicy.timeMinuteInterval
        picker.date = seed
        picker.addAction(UIAction { [weak picker] _ in
            if let picker { select(picker.date) }
        }, for: .valueChanged)
        return picker
    }

    func updateUIView(_ uiView: UIDatePicker, context: Context) {}
}

/// The full-screen capture covers the root navigation artwork. Only its own
/// real pending recognition can show this pose. Progress remains accessible.
private struct RecognitionMascot: UIViewRepresentable {
    @Environment(\.allowsMascotMotion) private var play
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> MascotRuntime { MascotRuntime() }

    func makeUIView(context: Context) -> MascotCanvas {
        let canvas = context.coordinator.canvas
        canvas.fallback.image = UIImage(named: "MascotThinking")
        return canvas
    }

    func updateUIView(_ view: MascotCanvas, context: Context) {
        context.coordinator.synchronize(
            MascotPresentation(mode: 3, isPlaying: play, staticPose: .thinking), isDark: scheme == .dark
        )
        context.coordinator.display(play)
    }

    static func dismantleUIView(_ view: MascotCanvas, coordinator: MascotRuntime) {
        coordinator.display(false)
    }
}
