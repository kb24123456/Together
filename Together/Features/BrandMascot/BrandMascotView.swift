import SwiftUI
#if DEBUG
import OSLog
#endif

extension EnvironmentValues {
    @Entry var isMascotSurfaceUncovered = true
    @Entry var allowsMascotMotion = false
}

struct BrandMascotView: View {
    let session: MascotPlaybackSession
    let surface: MascotSurface
    let diameter: CGFloat

    var body: some View {
        let canvas = MascotTransferGeometry.canvas(centeredAt: .zero, diameter: diameter)
        MascotAnchor(session: session, surface: surface)
            .frame(width: canvas.width, height: canvas.height)
            .offset(y: canvas.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MascotAnchor: UIViewRepresentable {
    let session: MascotPlaybackSession
    let surface: MascotSurface

    func makeUIView(context: Context) -> MascotAnchorView {
        let view = MascotAnchorView(surface: surface)
        view.attach(to: session)
        return view
    }

    func updateUIView(_ view: MascotAnchorView, context: Context) {
        session.anchorChanged(view)
    }

    static func dismantleUIView(_ view: MascotAnchorView, coordinator: ()) {
        view.detach()
    }
}

/// Native toolbars own placement and accessibility; this anchor never draws a second ball.
final class MascotAnchorView: UIView {
    let registrationID = UUID()
    let surface: MascotSurface
    private weak var session: MascotPlaybackSession?

    init(surface: MascotSurface) {
        self.surface = surface
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        session?.anchorChanged(self)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        session?.anchorChanged(self)
    }

    func attach(to session: MascotPlaybackSession) {
        guard self.session !== session else { return }
        detach()
        self.session = session
        session.register(self)
    }

    func detach() {
        session?.unregister(self)
        session = nil
    }
}

// Keep the gallery artwork in its toolbar slot beneath the floating preview.
struct GalleryMascotHost: UIViewRepresentable {
    let session: MascotPlaybackSession

    func makeUIView(context: Context) -> GalleryMascotContainer {
        let view = GalleryMascotContainer()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        view.onLayout = { [weak session] host in session?.galleryHostChanged(host) }
        return view
    }

    func updateUIView(_ view: GalleryMascotContainer, context: Context) {}
}

final class GalleryMascotContainer: UIView {
    var onLayout: ((GalleryMascotContainer) -> Void)?
    private var viewport: CGRect?
    private var restingFrame: CGRect?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onLayout?(self)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if viewport != safeAreaLayoutGuide.layoutFrame { onLayout?(self) }
    }

    func placement(from anchor: MascotAnchorView?) -> CGRect? {
        let area = safeAreaLayoutGuide.layoutFrame
        if viewport == area, let restingFrame { return restingFrame }
        guard !area.isEmpty, let window, let anchor, anchor.window === window,
              !anchor.bounds.isEmpty else { return restingFrame }
        let frame = anchor.convert(anchor.bounds, to: self)
        guard bounds.intersects(frame) else { return restingFrame }
        viewport = area
        restingFrame = frame
        return frame
    }
}

/// Energy and accessibility policy belongs to the root, not to either toolbar's lifetime.
struct MascotPlaybackEnvironment: ViewModifier {
    let session: MascotPlaybackSession?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isMascotSurfaceUncovered) private var isSurfaceUncovered
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var thermalState = ProcessInfo.processInfo.thermalState

    private var playbackAllowed: Bool {
        scenePhase == .active && isSurfaceUncovered && !reduceMotion && !isLowPower
            && thermalState != .serious && thermalState != .critical
    }

    private var surfaceVisible: Bool { scenePhase == .active && isSurfaceUncovered }

    func body(content: Content) -> some View {
        content
            .environment(\.allowsMascotMotion, playbackAllowed)
            .onAppear {
                updateEnergyState()
                updatePlayback()
            }
            .onChange(of: playbackAllowed) { _, _ in updatePlayback() }
            .onChange(of: surfaceVisible) { _, _ in updatePlayback() }
            .onChange(of: colorScheme) { _, _ in updatePlayback() }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                updateEnergyState()
            }
            .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                updateEnergyState()
            }
    }

    private func updatePlayback() {
        #if DEBUG
        Logger(subsystem: "com.pigdog.Together", category: "Motion").notice(
            "[Motion] mascot policy allowed=\(playbackAllowed) visible=\(surfaceVisible) active=\(scenePhase == .active) uncovered=\(isSurfaceUncovered) reduceMotion=\(reduceMotion) lowPower=\(isLowPower) thermal=\(thermalState.rawValue) liveThermal=\(ProcessInfo.processInfo.thermalState.rawValue)"
        )
        #endif
        session?.setEnvironment(
            animationAllowed: playbackAllowed, isDark: colorScheme == .dark, surfaceVisible: surfaceVisible
        )
    }

    private func updateEnergyState() {
        isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        thermalState = ProcessInfo.processInfo.thermalState
    }
}
