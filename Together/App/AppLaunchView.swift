import SwiftUI

/// Keep the launch anchor mounted while the real navigation bar lays out beneath it.
struct AppLaunchPresentation: ViewModifier {
    let session: MascotPlaybackSession
    let phase: AppBootstrapper.Phase
    let isCovered: Bool

    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt = ContinuousClock.now
    @State private var finished = false
    @State private var departing = false

    private var isBootstrapping: Bool {
        phase == .idle || phase == .bootstrapping
    }

    private var canRevealHome: Bool { phase == .ready && scenePhase == .active }

    private var showsLaunch: Bool {
        !finished && !isCovered && (isBootstrapping || phase == .ready && !session.isEditing)
    }

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(!showsLaunch)
            .accessibilityHidden(showsLaunch)
            .overlay {
                if showsLaunch {
                    AppLaunchView(session: session, departing: departing)
                        .transition(.opacity)
                        .onAppear {
                            StartupTrace.mark("AppLaunchView.visible")
                            if isBootstrapping {
                                session.updateHomeContext(MascotContext(isVisible: true))
                            }
                        }
                        .task(id: canRevealHome) {
                            guard canRevealHome else { return }
                            await revealHome()
                        }
                }
            }
            .modifier(MascotPlaybackEnvironment(session: session))
            .environment(\.isMascotSurfaceUncovered, !isCovered && (showsLaunch || phase == .ready))
            .onChange(of: showsLaunch) { _, showing in
                if !showing { finished = true }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { finished = true }
            }
    }

    private func revealHome() async {
        // Only the cover waits. Home queries and routing can proceed immediately.
        do {
            try await Task.sleep(until: startedAt + .milliseconds(720), clock: .continuous)
            guard session.animationAllowed else {
                finished = true
                return
            }
            withAnimation(.easeOut(duration: 0.14)) { departing = true }
            try await Task.sleep(for: .milliseconds(65))
        } catch { return }
        guard !Task.isCancelled else { return }
        session.departLaunch()
        withAnimation(.easeInOut(duration: 0.28)) { finished = true }
    }
}

private struct AppLaunchView: View {
    let session: MascotPlaybackSession
    let departing: Bool
    private let diameter: CGFloat = 80

    var body: some View {
        ZStack {
            GradientGridBackground()
            VStack(spacing: 20) {
                // Center the visible sphere and the type as a single composition.
                BrandMascotView(session: session, surface: .launch, diameter: diameter)
                    .frame(width: diameter, height: diameter)

                Text("十有八九，常想一二")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.colors.body)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .opacity(departing ? 0 : 1)
            }
            .padding(.horizontal, 32)
        }
        .ignoresSafeArea()
    }
}
