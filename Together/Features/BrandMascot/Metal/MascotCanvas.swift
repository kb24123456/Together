import MetalKit
import OSLog
import UIKit

/// The display link belongs to MetalKit. UIKit only participates when visibility,
/// size or the requested stage changes. A paused theatre can request a single frame.
@MainActor
final class MascotCanvas: UIView, MTKViewDelegate {
    typealias Sample = (TimeInterval, Int) -> (MascotFrame, MascotFrame?)
    var sample: Sample?
    var storyRun: MascotStoryRun?
    let fallback = UIImageView()
    private(set) var metalView: MTKView?
    private var painter: MascotPainter?
    private var requestedStage: MascotStage?
    private var loadTask: Task<Void, Never>?
    private var enabled = false
    private var continuous = false
    private var keepsLastFrame = false
    private var frameRate = 30
    private var awaitingFirstFrame = false
    private var generation = 0

    var isRendering: Bool {
        enabled && continuous && window != nil && fallback.isHidden && metalView?.isPaused == false
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        fallback.contentMode = .scaleAspectFit
        fallback.frame = bounds
        fallback.autoresizingMask = [.flexibleHeight, .flexibleWidth]
        addSubview(fallback)
    }

    required init?(coder: NSCoder) { nil }

    func prepare(_ stage: MascotStage) {
        guard requestedStage != stage else { return }
        requestedStage = stage
        loadTask?.cancel()
        painter = nil
        showFallback()
        loadTask = Task { [weak self] in
            do {
                let painter = try await MascotPipelines.shared.painter(for: stage)
                guard !Task.isCancelled, let self, requestedStage == stage else { return }
                self.painter = painter
                if metalView == nil { installView(device: painter.queue.device) }
                resizeDrawable()
                updatePlayback()
            } catch {
                guard !Task.isCancelled else { return }
                Logger(subsystem: "com.pigdog.Together", category: "BrandMascot")
                    .error("Mascot using static artwork: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func installView(device: any MTLDevice) {
        let view = MTKView(frame: bounds, device: device)
        view.isPaused = true
        view.autoResizeDrawable = false
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.backgroundColor = .clear
        view.isOpaque = false
        view.layer.isOpaque = false
        view.colorPixelFormat = .bgra8Unorm
        view.delegate = self
        metalView = view
        insertSubview(view, belowSubview: fallback)
    }

    func display(enabled: Bool, continuous: Bool = true, frameRate: Int = 30, keepsLastFrame: Bool = false) {
        guard self.enabled != enabled || self.continuous != continuous || self.frameRate != frameRate
                || self.keepsLastFrame != keepsLastFrame else { return }
        self.enabled = enabled
        self.continuous = continuous
        self.frameRate = frameRate
        self.keepsLastFrame = keepsLastFrame
        updatePlayback()
    }

    private func showFallback() {
        storyRun = nil
        generation &+= 1
        awaitingFirstFrame = false
        metalView?.isPaused = true
        metalView?.isHidden = true
        fallback.isHidden = false
    }

    private func updatePlayback() {
        if !enabled && keepsLastFrame && fallback.isHidden {
            // The confirmation eyes fade in over the exact pose the user saw.
            metalView?.isPaused = true
            return
        }
        guard enabled, painter != nil, let view = metalView else {
            showFallback()
            return
        }
        // A native toolbar transfer can detach and reattach in one transaction.
        // Keep the current texture and resume without flashing the fallback.
        guard window != nil else { view.isPaused = true; return }
        view.preferredFramesPerSecond = frameRate
        view.isHidden = false
        view.isPaused = !continuous
        view.enableSetNeedsDisplay = !continuous
        redrawStill()
    }

    func redrawStill() {
        if enabled && !continuous { metalView?.setNeedsDisplay() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { storyRun = nil }
        resizeDrawable()
        updatePlayback()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        resizeDrawable()
    }

    private func resizeDrawable() {
        guard let view = metalView, !bounds.isEmpty else { return }
        let copies: CGFloat = requestedStage == .mirror ? 2 : 1
        let side = (min(bounds.width / copies, bounds.height) * traitCollection.displayScale).rounded()
        let size = CGSize(width: side * copies, height: side)
        guard side > 0, view.drawableSize != size else { return }
        view.drawableSize = size
        redrawStill()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard enabled, window != nil, let painter, let sample,
              let drawable = view.currentDrawable else { return }
        let (frame, other) = sample(CACurrentMediaTime(), drawable.texture.height)
        guard let command = painter.encode(frame, second: other, into: drawable.texture) else {
            showFallback()
            return
        }
        if !fallback.isHidden && !awaitingFirstFrame {
            awaitingFirstFrame = true
            let generation = generation
            command.addCompletedHandler { [weak self] buffer in
                let success = buffer.status == .completed
                Task { @MainActor [weak self] in
                    guard let self, self.generation == generation else { return }
                    self.awaitingFirstFrame = false
                    if success { self.fallback.isHidden = true }
                    else { self.showFallback() }
                }
            }
        }
        if let storyRun, isRendering, storyRun.needsConfirmation(for: frame.moment) {
            drawable.addPresentedHandler { drawable in
                guard drawable.presentedTime > 0 else { return }
                Task { @MainActor in storyRun.confirmPresentation() }
            }
        }
        command.present(drawable)
        command.commit()
    }
}
