import SwiftUI

extension EnvironmentValues {
    @Entry var homeBottomBarTop: CGFloat? = nil
}

// The tabs and add button stay with the source page throughout navigation.
struct HomeBottomBar: ViewModifier {
    let visible: Bool
    let enabled: Bool
    let creationTransition: Namespace.ID
    let create: () -> Void
    @Environment(AppContext.self) private var appContext
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var barTop: CGFloat?

    func body(content: Content) -> some View {
        GeometryReader { geometry in
            content
                .environment(\.homeBottomBarTop, visible ? barTop : nil)
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    if visible {
                        bar(in: geometry)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: {
                                barTop = $0
                            }
                    }
                }
        }
    }

    private func bar(in geometry: GeometryProxy) -> some View {
        let hitDiameter = HomeTabBarLayout.hitDiameter
        let buttonDiameter = HomeTabBarLayout.addButtonDiameter
        var cornerRadius: CGFloat = 0
        if #available(iOS 27.0, *) {
            let bounds = CGRect(origin: .zero, size: geometry.size)
            if let radii = geometry.concentricCornerRadii(in: bounds) {
                cornerRadius = max(radii.bottomLeading, radii.bottomTrailing)
            }
        }
        let compact = verticalSizeClass == .compact
        let topPadding = compact ? AppTheme.hierarchy.spacing.section : AppTheme.hierarchy.spacing.page
        let layout = HomeTabBarLayout(width: geometry.size.width, bottomSafeArea: geometry.safeAreaInsets.bottom,
                                      cornerRadius: cornerRadius, compactHeight: compact)
        let router = appContext.router
        return HStack(spacing: HomeTabBarLayout.spacing) {
            HomeTabBar(layout: layout, selection: router.currentSurface) { target in
                guard enabled else { return }
                router.selectTab(target)
            }
            .frame(width: layout.tabWidth, height: hitDiameter)

            Button(action: create) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: buttonDiameter, height: buttonDiameter)
                    .glassEffect(.regular.tint(.black).interactive(), in: .circle)
                    .matchedTransitionSource(id: TaskCreationTransitionSource.addButton, in: creationTransition) {
                        $0.clipShape(.rect(cornerRadius: buttonDiameter / 2))
                    }
                    .frame(width: hitDiameter, height: hitDiameter)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("together.bottom-toolbar.add")
            .accessibilityLabel(router.currentSurface == .routines ? "新建定期任务" : "新建待办")
        }
        .allowsHitTesting(enabled)
        .accessibilityHidden(!enabled)
        .padding(.bottom, layout.bottomPadding)
        .padding(.top, topPadding)
        .frame(maxWidth: .infinity)
        .background {
            let canvas = AppTheme.colors.gradientBottom
            let backing = canvas.opacity(reduceTransparency ? 1 : 0.98)
            VStack(spacing: 0) {
                LinearGradient(stops: [
                    .init(color: canvas.opacity(0), location: 0),
                    .init(color: canvas.opacity(0.05), location: 0.2),
                    .init(color: canvas.opacity(0.48), location: 0.5),
                    .init(color: canvas.opacity(0.93), location: 0.8),
                    .init(color: backing, location: 1)
                ], startPoint: .top, endPoint: .bottom)
                .frame(height: topPadding + AppTheme.hierarchy.spacing.related)
                backing
            }
            .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
