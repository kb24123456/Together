import SwiftUI
import UIKit

struct HomeCompletionLabel: View {
    let count: Int?
    var isVisibleTrigger = false
    @Environment(HomeCompletionFeedback.self) private var feedback
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var numberSize: CGFloat = 15
    @State private var highlighted = false

    var body: some View {
        let displayed = feedback.pending?.baseline ?? count
        HStack(spacing: 5) {
            Text("已完成")
            ZStack {
                // Reserve two digits and let larger totals grow toward the leading edge.
                Text(verbatim: "00").hidden()
                Text(verbatim: displayed.map(String.init) ?? "–")
                    .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(displayed ?? 0)))
                    .animation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.32), value: displayed)
            }
            .font(.system(size: numberSize, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(highlighted ? AppTheme.colors.coral : Color.primary)
            .background {
                Circle()
                    .fill(RadialGradient(colors: [AppTheme.colors.coral.opacity(0.20), .clear],
                                         center: .center, startRadius: 0, endRadius: 15))
                    .frame(width: 30, height: 30)
                    .opacity(highlighted ? 1 : 0)
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                isVisibleTrigger ? proxy.frame(in: .global) : .zero
            } action: { frame in
                if !frame.isEmpty { feedback.numberFrame = frame }
            }
            .onDisappear {
                guard isVisibleTrigger else { return }
                feedback.numberFrame = .zero
                feedback.reset()
            }
            .task(id: isVisibleTrigger ? feedback.pulse?.id : nil) {
                guard isVisibleTrigger, !reduceMotion, feedback.pulse != nil else {
                    highlighted = false
                    return
                }
                withAnimation(.easeOut(duration: 0.12)) { highlighted = true }
                do { try await Task.sleep(for: .milliseconds(280)) } catch { return }
                withAnimation(.easeOut(duration: 0.36)) { highlighted = false }
            }
        }
        .font(AppTheme.typography.hierarchy(.supporting, weight: .medium))
        .foregroundStyle(.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(minHeight: 30)
        .fixedSize()
    }
}

struct HomeCompletionMenuLayout {
    // The date bar and the overlay can live in separate SwiftUI hosting views.
    static func localAnchor(slot: CGRect, overlay: CGRect) -> CGRect {
        slot.offsetBy(dx: -overlay.minX, dy: -overlay.minY)
    }

    static let sectionGap: CGFloat = 12
    static let pressInset: CGFloat = 8
    static let pressOpacity = 0.05

    private static func rowFrame(row: Int, width: CGFloat, rowHeight: CGFloat) -> CGRect {
        let y = CGFloat(row) * rowHeight + (row >= 2 ? sectionGap : 0)
        return CGRect(x: 0, y: y, width: width, height: rowHeight)
    }

    static func rowIndex(at point: CGPoint, width: CGFloat, rowHeight: CGFloat, count: Int) -> Int? {
        guard rowHeight > 0, count > 0 else { return nil }
        return (0..<count).first { rowFrame(row: $0, width: width, rowHeight: rowHeight).contains(point) }
    }

    static func pressedFrame(row: Int, width: CGFloat, rowHeight: CGFloat) -> CGRect {
        rowFrame(row: row, width: width, rowHeight: rowHeight).insetBy(dx: pressInset, dy: 0)
    }

    static func expandedFrame(anchor: CGRect, available: CGSize, preferred: CGSize) -> CGRect {
        let inset: CGFloat = 12
        let width = min(preferred.width, max(0, available.width - 2 * inset))
        let height = min(preferred.height, max(0, available.height - inset))
        return CGRect(
            x: max(inset, min(anchor.maxX - width, available.width - inset - width)),
            y: max(0, min(anchor.minY, available.height - inset - height)),
            width: width, height: height
        )
    }
}

// A single reversible timeline. Height leads width, then the capsule settles into menu corners.
struct HomeCompletionMorph {
    // The reverse path starts with the corners. Move through that segment quickly
    // so the shrinking width and height share more of the available frames.
    static let collapseDuration = 0.28
    static let collapseCurve = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.18, y: 0.52),
        endControlPoint: UnitPoint(x: 0.52, y: 0.70)
    )

    let frame: CGRect
    let radius: CGFloat
    let labelOpacity: Double
    let glassOpacity: Double
    let contentOpacity: Double

    init(anchor: CGRect, menu: CGRect, progress: CGFloat) {
        func ramp(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
            let t = min(1, max(0, (progress - start) / (end - start)))
            return t * t * (3 - 2 * t)
        }

        let x = ramp(0, 0.78)
        let y = ramp(0, 0.52)
        let width = anchor.width + (menu.width - anchor.width) * x
        let trailing = anchor.maxX + (menu.maxX - anchor.maxX) * x
        let top = anchor.minY + (menu.minY - anchor.minY) * y
        // Let the top edge settle last without pushing the bottom through the safe inset.
        let bottom = anchor.maxY + (menu.maxY - anchor.maxY) * y
        let drop = min(8, max(0, menu.height - anchor.height) * 0.06)
        let originY = top + drop * (y - ramp(0.40, 0.93))
        let height = bottom - originY
        frame = CGRect(x: trailing - width, y: originY, width: width, height: height)
        let rounded = min(width, height) / 2
        radius = rounded + (min(34, rounded) - rounded) * ramp(0.48, 1)
        labelOpacity = 1 - ramp(0, 0.26)
        glassOpacity = ramp(0, 0.38)
        contentOpacity = ramp(0.27, 0.75)
    }
}

struct CompletionMenuTouchFeedback {
    private var lastRow: Int?
    private(set) var didChangeRow = false

    // A divider or the area outside the menu clears the highlight, not the last valid row.
    mutating func moved(to row: Int?) -> Bool {
        guard let row, row != lastRow else { return false }
        defer { lastRow = row }
        guard lastRow != nil else { return false }
        didChangeRow = true
        return true
    }
}

private nonisolated enum CompletionSource: Hashable, Sendable { case menu }

extension View {
    @ViewBuilder
    func homeCompletionZoom(in namespace: Namespace.ID, reduceMotion: Bool) -> some View {
        if reduceMotion {
            navigationTransition(.automatic)
        } else {
            navigationTransition(.zoom(sourceID: CompletionSource.menu, in: namespace))
        }
    }
}

// Keep the actual trigger and the menu in one coordinate space for both directions of travel.
private struct CompletionMorphSurface<Trigger: View, Contents: View>: View, Animatable {
    var progress: CGFloat
    let anchor: CGRect
    let menu: CGRect
    let transition: Namespace.ID
    let isPresented: Bool
    let blursRows: Bool
    @ViewBuilder let trigger: Trigger
    @ViewBuilder let contents: Contents
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let morph = HomeCompletionMorph(anchor: anchor, menu: menu, progress: progress)
        let shape = RoundedRectangle(cornerRadius: morph.radius, style: .continuous)

        ZStack {
            if isPresented { contents }
        }
        .frame(width: menu.width, height: menu.height)
        // Fade the rows on the way back without filtering the entire panel over live glass.
        .blur(radius: blursRows ? 5 * (1 - morph.contentOpacity) : 0)
        .opacity(morph.contentOpacity)
        .frame(width: morph.frame.width, height: morph.frame.height)
        .contentShape(shape)
        .background {
            if reduceTransparency {
                shape.fill(Color(uiColor: .secondarySystemGroupedBackground))
            }
        }
        // Zoom the full panel within its rounded bounds. Keep the live glass and its
        // shadow out of the rectangular snapshot used during the return transition.
        .matchedTransitionSource(id: CompletionSource.menu, in: transition) {
            $0.clipShape(shape)
        }
        .glassEffect(isPresented && !reduceTransparency ? .regular : .identity, in: shape)
        .opacity(morph.glassOpacity)
        .background {
            shape.fill(Color(uiColor: .tertiarySystemFill))
                .opacity(1 - morph.glassOpacity)
        }
        .frame(minHeight: 44)
        .overlay {
            trigger
                .blur(radius: 3 * (1 - morph.labelOpacity))
                .opacity(morph.labelOpacity)
        }
        .position(x: morph.frame.midX, y: morph.frame.midY)
    }
}

struct HomeCompletionMenu: View {
    private enum Phase { case idle, opening, open, closing, reversingOpening }

    private enum Action: Hashable {
        case scope(HomeCompletionScope), review

        var icon: HomeActionIcon {
            switch self {
            case .scope(.today): .today
            case .scope(.week): .week
            case .review: .review
            }
        }

        var identifier: String {
            switch self {
            case .scope(let scope): "together.completion.\(scope.rawValue)"
            case .review: "together.completion.review"
            }
        }
    }

    private static let options: [Action] = [.scope(.today), .scope(.week), .review]

    let viewModel: HomeViewModel
    let globalSlot: CGRect
    @Binding var isPresented: Bool
    let dismissRevision: Int
    let transition: Namespace.ID
    let onExecutionReview: () -> Void
    let onRecords: (HomeCompletionScope) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var phase: Phase = .idle
    @ScaledMetric(relativeTo: .body) private var preferredWidth: CGFloat = 256
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 52
    @ScaledMetric(relativeTo: .body) private var textSize: CGFloat = 19
    @ScaledMetric(relativeTo: .body) private var symbolWidth: CGFloat = 24
    @AccessibilityFocusState private var triggerFocused: Bool
    @AccessibilityFocusState private var focus: Action?
    @State private var queuedAction: (action: Action, didChangeRow: Bool)?
    @State private var lastSelection: Action?

    private var height: CGFloat { max(44, rowHeight.rounded(.up)) }

    var body: some View {
        GeometryReader { proxy in
            let anchor = HomeCompletionMenuLayout.localAnchor(slot: globalSlot, overlay: proxy.frame(in: .global))
            let frame = HomeCompletionMenuLayout.expandedFrame(
                anchor: anchor, available: proxy.size,
                preferred: CGSize(
                    width: max(214, preferredWidth),
                    height: height * CGFloat(Self.options.count) + 16 + HomeCompletionMenuLayout.sectionGap
                )
            )
            if isPresented {
                // A tinted overlay would shrink with the source page during interactive Zoom.
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(.rect)
                    .onTapGesture { close() }
                    .accessibilityHidden(true)
            }

            CompletionMorphSurface(
                progress: phase == .opening || phase == .open ? 1 : 0,
                anchor: anchor, menu: frame, transition: transition,
                isPresented: isPresented, blursRows: phase == .opening || phase == .reversingOpening
            ) {
                trigger
            } contents: {
                panel
                    .allowsHitTesting(phase == .opening || phase == .open)
                    .accessibilityHidden(phase != .open)
            }
        }
        .onChange(of: dismissRevision) { _, _ in close() }
        .onChange(of: isPresented, initial: true) { wasPresented, presented in
            if presented {
                open()
            } else {
                phase = .idle
                queuedAction = nil
                if wasPresented { triggerFocused = true }
            }
        }
        .onAppear {
            if phase == .open { focus = lastSelection ?? .scope(.today) }
        }
    }

    private var trigger: some View {
        Button {
            guard !isPresented else { return }
            HomeInteractionFeedback.selection()
            isPresented = true
        } label: {
            HomeCompletionLabel(count: viewModel.completionCounts[.today], isVisibleTrigger: !isPresented)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isPresented)
        .accessibilityHidden(isPresented)
        .accessibilityLabel("已完成")
        .accessibilityValue(viewModel.completionCounts[.today].map { "今天已完成 \($0) 项" } ?? "今日数量暂不可用")
        .accessibilityHint("查看今天、本周已完成任务和执行回顾")
        .accessibilityIdentifier("together.completion.menu")
        .accessibilityFocused($triggerFocused)
    }

    private func open() {
        guard phase == .idle else { return }
        withAnimation(reduceMotion ? nil : .linear(duration: 0.35), completionCriteria: .removed) {
            phase = .opening
        } completion: {
            guard isPresented, phase == .opening else { return }
            phase = .open
            if let queuedAction {
                self.queuedAction = nil
                select(queuedAction.action, didChangeRow: queuedAction.didChangeRow)
            } else {
                focus = .scope(.today)
            }
        }
    }

    private var panel: some View {
        ViewThatFits(in: .vertical) {
            // Only use equal-height hit testing when every row fits at its requested font size.
            VStack(spacing: 0) {
                ForEach(Self.options, id: \.self) { action in
                    if action == .review { divider }
                    label(action)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { select(action) }
                        .accessibilityFocused($focus, equals: action)
                        .accessibilityIdentifier(action.identifier)
                }
            }
            .overlay {
                CompletionTouchSurface(count: Self.options.count) { index, didChangeRow in
                    select(Self.options[index], didChangeRow: didChangeRow)
                }
                .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .fixedSize(horizontal: false, vertical: true)

            // Leave scrolling and cancellation to native buttons when the rows do not fit.
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Self.options, id: \.self) { action in
                        if action == .review { divider }
                        Button { select(action) } label: { label(action) }
                            .buttonStyle(CompletionRowStyle())
                            .accessibilityFocused($focus, equals: action)
                            .accessibilityIdentifier(action.identifier)
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .font(.body)
        .foregroundStyle(.primary)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
    }

    private var divider: some View {
        Divider()
            .padding(.horizontal, 24)
            .frame(height: HomeCompletionMenuLayout.sectionGap)
            .accessibilityHidden(true)
    }

    private func label(_ action: Action) -> some View {
        HStack(spacing: 16) {
            action.icon
                .scaleEffect(symbolWidth / 24 * (22.0 / 24))
                .frame(width: symbolWidth, height: symbolWidth)
                .accessibilityHidden(true)
            switch action {
            case .scope(let scope):
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    Text(scope.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(viewModel.completionCounts[scope].map(String.init) ?? "–")
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            case .review:
                Text("执行回顾")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.system(size: textSize))
        .frame(minHeight: height)
        .padding(.horizontal, 24)
        .contentShape(.rect)
    }

    private func select(_ action: Action, didChangeRow: Bool = false) {
        guard isPresented, phase == .opening || phase == .open else { return }
        if phase == .opening {
            queuedAction = (action, didChangeRow)
            return
        }
        if !didChangeRow { HomeInteractionFeedback.selection() }
        lastSelection = action
        switch action {
        case .scope(let scope): onRecords(scope)
        case .review: onExecutionReview()
        }
    }

    private func close() {
        guard phase == .opening || phase == .open else { return }
        queuedAction = nil
        // If interrupted, unwind the in-flight blur instead of snapping to sharp text.
        let closingPhase: Phase = phase == .opening ? .reversingOpening : .closing
        let animation = Animation.timingCurve(
            HomeCompletionMorph.collapseCurve, duration: HomeCompletionMorph.collapseDuration
        )
        withAnimation(reduceMotion ? nil : animation, completionCriteria: .removed) {
            phase = closingPhase
        } completion: {
            guard phase == closingPhase else { return }
            isPresented = false
        }
    }
}

// Track touch-down directly. The feedback view exists before the first touch and
// moves without waiting for gesture recognition or a SwiftUI layout transaction.
private struct CompletionTouchSurface: UIViewRepresentable {
    let count: Int
    let onSelect: (Int, Bool) -> Void

    func makeUIView(context: Context) -> Control { Control() }

    func updateUIView(_ control: Control, context: Context) {
        control.count = count
        control.onSelect = onSelect
    }

    final class Control: UIControl {
        var count = 0
        var onSelect: ((Int, Bool) -> Void)?
        private let pill = UIView()
        private let selectionFeedback = UISelectionFeedbackGenerator()
        private var feedback = CompletionMenuTouchFeedback()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = false
            pill.isUserInteractionEnabled = false
            pill.backgroundColor = .label.withAlphaComponent(HomeCompletionMenuLayout.pressOpacity)
            pill.isHidden = true
            addSubview(pill)
        }

        required init?(coder: NSCoder) { nil }

        private var rowHeight: CGFloat { (bounds.height - HomeCompletionMenuLayout.sectionGap) / CGFloat(max(1, count)) }

        private func row(at touch: UITouch) -> Int? {
            HomeCompletionMenuLayout.rowIndex(
                at: touch.location(in: self), width: bounds.width, rowHeight: rowHeight, count: count
            )
        }

        private func preview(_ touch: UITouch) {
            let index = row(at: touch)
            if feedback.moved(to: index) {
                selectionFeedback.selectionChanged()
                selectionFeedback.prepare()
            }
            guard let index else {
                pill.isHidden = true
                return
            }
            UIView.performWithoutAnimation {
                pill.frame = HomeCompletionMenuLayout.pressedFrame(row: index, width: bounds.width, rowHeight: rowHeight)
                pill.layer.cornerRadius = rowHeight / 2
                pill.isHidden = false
            }
        }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            feedback = CompletionMenuTouchFeedback()
            selectionFeedback.prepare()
            preview(touch)
            return true
        }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            preview(touch)
            return true
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            pill.isHidden = true
            if let touch, let index = row(at: touch) { onSelect?(index, feedback.didChangeRow) }
        }

        override func cancelTracking(with event: UIEvent?) {
            pill.isHidden = true
        }
    }
}

private struct CompletionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background {
            if configuration.isPressed {
                Capsule()
                    .fill(.primary.opacity(HomeCompletionMenuLayout.pressOpacity))
                    .padding(.horizontal, HomeCompletionMenuLayout.pressInset)
            }
        }
    }
}

struct HomeCompletedPage: View {
    let scope: HomeCompletionScope
    let viewModel: HomeViewModel
    let onHistory: () -> Void
    // nil means the first result has not arrived. A loaded empty list is a real zero.
    @State private var items: [Item]?
    @State private var failed = false

    var body: some View {
        List {
            if failed {
                Text("列表暂时无法加载，下拉刷新重试")
            } else if items == nil {
                ProgressView().frame(maxWidth: .infinity).accessibilityLabel("正在加载")
            } else if items?.isEmpty == true {
                Text(scope == .today ? "今天还没有完成任务" : "本周还没有完成任务")
                    .foregroundStyle(.secondary)
            }
            ForEach(days, id: \.key) { day in
                Section {
                    ForEach(day.value) { item in
                        CompletedTaskRow(
                            item: item, subtitle: subtitle(for: item),
                            trailingText: item.completedAt?.formatted(date: .omitted, time: .shortened) ?? "",
                            showsArchivedDate: false, archivedDateText: "",
                            onRestore: {
                                try await viewModel.restoreCompletedItem(item)
                                items?.removeAll { $0.id == item.id }
                            }
                        )
                        .listRowSeparator(.hidden)
                    }
                } header: {
                    if scope == .week { Text(viewModel.weekdayLabel(for: day.key)) }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.colors.background.ignoresSafeArea())
        .applySoftScrollEdgeTransition()
        .task(id: viewModel.reloadRevision) { await refresh() }
        .refreshable { await refresh() }
        .accessibilityIdentifier("together.completion.page.\(scope.rawValue)")
        .navigationTitle(scope.title)
        .navigationSubtitle(failed ? "" : scope.navigationSubtitle(
            menuCounts: viewModel.completionCounts, loadedCount: items?.count
        ))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("查看全部", action: onHistory).frame(minHeight: 44)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var days: [(key: Date, value: [Item])] {
        Dictionary(grouping: items ?? []) { Calendar.current.startOfDay(for: $0.completedAt ?? .distantPast) }
            .sorted { $0.key > $1.key }
    }

    private func subtitle(for item: Item) -> String {
        if !item.subtasks.isEmpty {
            return "\(item.subtasks.filter(\.isCompleted).count)/\(item.subtasks.count) 子任务"
        }
        if let notes = item.notes, !notes.isEmpty { return notes }
        return "已完成"
    }

    private func refresh() async {
        failed = false
        do {
            items = try await viewModel.loadCompletedItems(scope)
        } catch is CancellationError {
            return
        } catch {
            items = nil
            failed = true
        }
    }
}
