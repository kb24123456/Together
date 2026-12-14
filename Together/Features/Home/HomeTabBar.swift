import SwiftUI

extension RootSurface {
    var tabTitle: String {
        switch self {
        case .today: "待办"
        case .routines: "定期"
        case .screenshots: "截图"
        }
    }
}

// Only the outgoing page is retained. The router always owns the latest destination.
enum HomeTabMotion: Equatable {
    case idle
    case leaving(RootSurface)
    case entering

    func page(for selection: RootSurface) -> RootSurface {
        if case .leaving(let page) = self { return page }
        return selection
    }

    func selecting(_ target: RootSurface, from selection: RootSurface) -> Self {
        let visible = page(for: selection)
        if target == visible { return .idle }
        // Retarget an in-flight switch without flashing the intermediate page.
        if self != .idle { return self }
        return .leaving(visible)
    }

    func offset(reduceMotion: Bool) -> CGFloat {
        guard !reduceMotion else { return 0 }
        switch self {
        case .idle: return 0
        case .leaving: return -4
        case .entering: return 8
        }
    }

    func duration(reduceMotion: Bool) -> TimeInterval {
        switch self {
        case .leaving: reduceMotion ? 0.05 : 0.08
        case .entering: 0
        case .idle: reduceMotion ? 0.10 : 0.18
        }
    }
}

struct HomeTabBarLayout {
    static let diameter: CGFloat = 62
    static let spacing: CGFloat = 12

    let tabWidth: CGFloat
    let bottomPadding: CGFloat

    init(width: CGFloat, bottomSafeArea: CGFloat, cornerRadius: CGFloat, compactHeight: Bool) {
        // safeAreaBar already reserves the bottom inset. Align the add button
        // with the corner without entering the home gesture area.
        let available = width - Self.diameter - Self.spacing
        let minimumMargin: CGFloat = 20
        let maxMargin = max(0, (available - 3 * 44) / 2)
        let margin = compactHeight ? minimumMargin
            : min(maxMargin, max(minimumMargin, bottomSafeArea, cornerRadius - Self.diameter / 2))
        let widthForTabs = max(0, available - 2 * margin)
        tabWidth = compactHeight ? min(276, widthForTabs) : widthForTabs
        bottomPadding = max(0, margin - bottomSafeArea)
    }

    var itemWidth: CGFloat { tabWidth / CGFloat(RootSurface.allCases.count) }

    // Logical positions run from 0 at the first icon to 2 at the last.
    func position(at x: CGFloat, rightToLeft: Bool) -> CGFloat {
        let distance = rightToLeft ? tabWidth - x : x
        return min(CGFloat(RootSurface.allCases.count - 1), max(0, distance / max(1, itemWidth) - 0.5))
    }

    nonisolated static func indicatorFrame(position: CGFloat, itemWidth: CGFloat) -> CGRect {
        // Stretch between centers, then contract as the trailing edge catches up.
        let position = min(2, max(0, position))
        let progress = abs(position - position.rounded()) * 2
        let width = min(68, itemWidth) + 0.36 * itemWidth * progress * (2 - progress)
        let center = (position + 0.5) * itemWidth
        return CGRect(x: center - width / 2, y: 0, width: width, height: 44)
    }
}

struct HomeTabTouch {
    let started: Date
    let initialSelection: RootSurface
    var position: CGFloat
    var isScrubbing = false

    var target: RootSurface { RootSurface.allCases[Int(position.rounded())] }

    mutating func move(to position: CGFloat, translation: CGFloat) {
        self.position = position
        if abs(translation) >= 6 { isScrubbing = true }
    }

    // Only a deliberate tap on the active tab requests a scroll to the top.
    func destination(selection: RootSurface, insideBar: Bool) -> RootSurface? {
        guard insideBar, selection == initialSelection else { return nil }
        return isScrubbing && target == selection ? nil : target
    }
}

private struct HomeTabIndicator: Shape {
    var position: CGFloat
    let itemWidth: CGFloat

    var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors(in: .rightToLeft) }

    nonisolated func path(in rect: CGRect) -> Path {
        let frame = HomeTabBarLayout.indicatorFrame(position: position, itemWidth: itemWidth)
        return Capsule().path(in: frame.offsetBy(dx: rect.minX, dy: rect.midY - frame.midY))
    }
}

struct HomeTabBar: View {
    let layout: HomeTabBarLayout
    let selection: RootSurface
    let onSelect: (RootSurface) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 22
    @GestureState private var tracking = false
    @State private var touch: HomeTabTouch?
    @State private var activations: [RootSurface: UInt] = [:]

    private var preview: HomeTabTouch? { touch?.isScrubbing == true ? touch : nil }
    private var highlighted: RootSurface { touch?.target ?? selection }
    private var hintOffset: CGFloat {
        let index = reduceMotion ? position.rounded() : position
        return (index - 1) * layout.itemWidth * (direction == .rightToLeft ? -1 : 1)
    }

    private var position: CGFloat {
        preview?.position ?? CGFloat(RootSurface.allCases.firstIndex(of: highlighted) ?? 0)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RootSurface.allCases, id: \.self) { surface in
                icon(surface)
            }
        }
        .frame(width: layout.tabWidth, height: HomeTabBarLayout.diameter)
        .background {
            if !reduceMotion {
                HomeTabIndicator(position: position, itemWidth: layout.itemWidth)
                    .fill(Color(.secondarySystemFill))
                    .animation(preview == nil ? .spring(duration: 0.32, bounce: 0.12)
                               : .interactiveSpring(duration: 0.12), value: position)
            }
        }
        .overlay(alignment: .top) {
            if let preview {
                Text(preview.target.tabTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .fixedSize()
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(.black, in: Capsule())
                    .alignmentGuide(.top) { $0[.bottom] }
                    .offset(x: hintOffset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: preview != nil)
        .contentShape(Rectangle())
        .gesture(tabGesture)
        .task(id: touch?.started) {
            guard let started = touch?.started else { return }
            do { try await Task.sleep(for: .milliseconds(280)) } catch { return }
            if touch?.started == started { touch?.isScrubbing = true }
        }
        .onChange(of: tracking) { _, active in
            // System cancellation skips onEnded.
            if !active { touch = nil }
        }
        .onDisappear { touch = nil }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityIdentifier("together.home.tabs")
    }

    private func icon(_ surface: RootSurface) -> some View {
        let active = surface == highlighted
        return HomeTabIcon(surface: surface, active: active, activation: activations[surface, default: 0])
            .scaleEffect(min(30, max(20, iconSize)) / 24)
            .foregroundStyle(active ? Color.primary : Color.secondary)
            .frame(width: layout.itemWidth, height: HomeTabBarLayout.diameter)
            .background {
                if reduceMotion {
                    Capsule()
                        .fill(Color(.secondarySystemFill))
                        .frame(width: min(68, layout.itemWidth), height: 44)
                        .opacity(active ? 1 : 0)
                }
            }
            .animation(.easeOut(duration: 0.12), value: active)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(surface.tabTitle)
            .accessibilityRemoveTraits(.isImage)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(selection == surface ? .isSelected : [])
            .accessibilityAction { activate(surface) }
    }

    private func activate(_ surface: RootSurface) {
        // A preview or programmatic tab change must never replay a tap.
        if !reduceMotion { activations[surface, default: 0] &+= 1 }
        onSelect(surface)
    }

    private var tabGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($tracking) { _, active, _ in active = true }
            .onChanged { value in touch = updatedTouch(value) }
            .onEnded { value in
                let final = updatedTouch(value)
                let bounds = CGRect(x: 0, y: 0, width: layout.tabWidth, height: HomeTabBarLayout.diameter)
                touch = nil
                if let target = final.destination(selection: selection, insideBar: bounds.contains(value.location)) {
                    activate(target)
                }
            }
    }

    private func updatedTouch(_ value: DragGesture.Value) -> HomeTabTouch {
        let position = layout.position(at: value.location.x, rightToLeft: direction == .rightToLeft)
        var result = touch ?? HomeTabTouch(started: value.time, initialSelection: selection, position: position)
        result.move(to: position, translation: value.translation.width)
        return result
    }
}
