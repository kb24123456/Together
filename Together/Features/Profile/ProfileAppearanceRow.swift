import SwiftUI
import UIKit

struct ProfileAppearanceRow: View {
    @Environment(AppContext.self) private var context
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isScreenshotEditorPresented) private var editingScreenshot
    @State private var transition = AppearanceTransition()

    private var canAnimate: Bool {
        phase == .active && !reduceMotion && !editingScreenshot
            && !context.sessionStore.isAppLocked && context.router.isProfilePresented
    }

    var body: some View {
        let manager = context.appearanceManager
        let selection = Binding(
            get: { transition.pending ?? manager.mode },
            set: { transition.select($0, manager: manager, animated: canAnimate) }
        )
        ProfileFlatOptionRow(
            title: "外观",
            value: selection.wrappedValue.title,
            icon: .appearance,
            menuAnchor: ProfileMenuAnchor { transition.anchor = $0 }
        ) {
            Picker("外观", selection: selection) {
                ForEach(AppearanceMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
        }
        .onChange(of: canAnimate) { _, enabled in
            if !enabled { transition.finish(manager) }
        }
        .onDisappear { transition.finish(manager) }
    }
}

// Measure the native menu itself only when it has collapsed, including after scrolling.
struct ProfileMenuAnchor: UIViewRepresentable {
    let attach: (UIView) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { attach(view) }
}

@MainActor
@Observable
private final class AppearanceTransition {
    private(set) var pending: AppearanceMode?
    @ObservationIgnored weak var anchor: UIView?
    @ObservationIgnored private var playback: Task<Void, Never>?
    @ObservationIgnored private var cover: UIView?

    func select(_ mode: AppearanceMode, manager: AppearanceManager, animated: Bool) {
        guard mode != (pending ?? manager.mode) else { return }
        cancelPlayback()
        pending = mode
        guard animated, let anchor, let scene = anchor.window?.windowScene,
              let target = mode.revealTarget(
                current: ColorScheme(anchor.traitCollection.userInterfaceStyle),
                system: ColorScheme(scene.traitCollection.userInterfaceStyle)
              ) else {
            finish(manager)
            return
        }

        playback = Task { [weak self] in
            // Give the system Menu time to return its label before covering the window.
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self else { return }
            defer {
                if !Task.isCancelled {
                    cover?.removeFromSuperview()
                    cover = nil
                    playback = nil
                }
            }
            guard let anchor = self.anchor, let window = anchor.window,
                  window.windowScene?.activationState == .foregroundActive,
                  let root = window.rootViewController?.view, root.window === window,
                  root.bounds.size == window.bounds.size,
                  window.rootViewController?.presentedViewController == nil,
                  let origin = AppearanceReveal.origin(
                    menu: anchor.convert(anchor.bounds, to: window), bounds: window.bounds
                  ) else {
                applyPending(manager)
                return
            }

            let curtain = AppearanceCurtain(frame: window.bounds)
            curtain.backgroundColor = .black
            curtain.accessibilityElementsHidden = true
            window.addSubview(curtain)
            cover = curtain
            applyPending(manager)

            // The SwiftUI preference must reach the native navigation bar and controls first.
            try? await Task.sleep(for: .milliseconds(55))
            guard !Task.isCancelled, !curtain.isHidden, anchor.window === window,
                  ColorScheme(anchor.traitCollection.userInterfaceStyle) == target,
                  window.bounds == curtain.frame, root.bounds.size == window.bounds.size,
                  window.rootViewController?.presentedViewController == nil,
                  let image = snapshot(root) else { return }

            let surface = UIHostingConfiguration {
                AppearanceReveal(image: image, origin: origin)
            }.margins(.all, 0).makeContentView()
            surface.frame = curtain.bounds
            curtain.addSubview(surface)
            try? await Task.sleep(for: .seconds(AppearanceReveal.duration))
        }
    }

    func finish(_ manager: AppearanceManager) {
        cancelPlayback()
        applyPending(manager)
    }

    private func applyPending(_ manager: AppearanceManager) {
        if let pending, pending != manager.mode {
            manager.mode = pending
        }
        pending = nil
    }

    private func cancelPlayback() {
        playback?.cancel()
        playback = nil
        cover?.removeFromSuperview()
        cover = nil
    }

    // The curtain is a sibling of the root view, so it cannot enter the snapshot.
    private func snapshot(_ root: UIView) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = root.traitCollection.displayScale
        format.opaque = true
        var captured = false
        let image = UIGraphicsImageRenderer(bounds: root.bounds, format: format).image { _ in
            captured = root.drawHierarchy(in: root.bounds, afterScreenUpdates: true)
        }
        return captured ? image : nil
    }
}

// A new touch must reach the live controls, even during the reveal.
private final class AppearanceCurtain: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if event?.type == .touches { isHidden = true }
        return nil
    }
}

extension AppearanceMode {
    func revealTarget(current: ColorScheme?, system: ColorScheme?) -> ColorScheme? {
        guard let current, let target = colorScheme ?? system, current != target else { return nil }
        return target
    }
}

struct AppearanceReveal: View {
    static let duration = 0.8
    let image: UIImage
    let origin: CGPoint
    private let start = Date.now

    static func origin(menu: CGRect, bounds: CGRect) -> CGPoint? {
        let center = CGPoint(x: menu.midX, y: menu.midY)
        guard !menu.isEmpty, bounds.contains(center) else { return nil }
        return CGPoint(x: center.x - bounds.minX, y: center.y - bounds.minY)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { tick in
            let progress = tick.date.timeIntervalSince(start) / Self.duration
            Image(uiImage: image)
                .resizable()
                .layerEffect(
                    ShaderLibrary.appearanceReveal(
                        .float2(image.size), .float2(origin), .float(Float(progress))
                    ),
                    maxSampleOffset: CGSize(width: 12, height: 12)
                )
        }
        .ignoresSafeArea()
    }
}
