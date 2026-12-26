import Observation
import UIKit

/// Only the controls observe selection and clock boundaries. Finger movement
/// updates a small analytic spring, sampled by the canvas without view updates.
@MainActor @Observable
final class MascotTheatrePlayer {
    private(set) var clock = MascotTheatreClock()
    @ObservationIgnored private weak var screen: MascotTheatreScreen?
    @ObservationIgnored private var touch = MascotTouch()
    @ObservationIgnored private var finishTask: Task<Void, Never>?
    @ObservationIgnored private var rubTask: Task<Void, Never>?
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    @ObservationIgnored private var introduction = true
    @ObservationIgnored private var dark = false
    @ObservationIgnored private var now: TimeInterval { CACurrentMediaTime() }

    func attach(to screen: MascotTheatreScreen) {
        self.screen = screen
        screen.player = self
        screen.canvas.sample = { [weak self] time, side in
            guard let self else { return (MascotFrame(canvas: .zero), nil) }
            let elapsed = Float(self.clock.elapsed(time))
            if self.clock.selection == .touch {
                return (self.touch.frame(at: elapsed, size: side, dark: self.dark), nil)
            }
            return self.clock.selection.frames(at: elapsed, side: side, dark: self.dark)
        }
        refresh()
    }

    func detach(_ screen: MascotTheatreScreen) {
        screen.canvas.display(enabled: false)
        guard self.screen === screen else { return }
        self.screen = nil
        finishTask?.cancel()
        cancelTouch()
    }

    func update(active: Bool, dark: Bool) {
        let changed = self.dark != dark
        self.dark = dark
        if clock.active != active {
            if !active { cancelTouch() }
            clock.setActive(active, at: now)
            refresh()
        } else if changed {
            screen?.canvas.redrawStill()
        }
    }

    func select(_ performance: MascotPerformance) {
        introduction = false
        cancelTouch()
        touch = MascotTouch()
        clock.play(performance, at: now)
        refresh()
    }

    func pauseOrReplay() {
        introduction = false
        clock.togglePause(at: now)
        refresh()
    }

    func press(_ point: SIMD2<Float>) {
        guard clock.active else { return }
        if clock.selection != .touch { select(.touch) }
        if rubTask != nil { cancelTouch() }
        if !touch.held {
            settleTask?.cancel()
            screen?.canvas.display(enabled: true, frameRate: 60)
        }
        touch.touch(point, at: Float(clock.elapsed(now)))
    }

    func release() {
        guard clock.active, clock.selection == .touch, touch.held else { return }
        touch.release(at: Float(clock.elapsed(now)))
        // Keep direct tracking and the release spring responsive. The quiet
        // breathing and dozing that follow can run at the ordinary story rate.
        settleTask?.cancel()
        settleTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(1250)) } catch { return }
            guard !Task.isCancelled, let self, clock.advancing, clock.selection == .touch else { return }
            screen?.canvas.display(enabled: true)
        }
    }

    func cancelTouch() {
        rubTask?.cancel()
        rubTask = nil
        settleTask?.cancel()
        settleTask = nil
        touch.cancel(at: Float(clock.elapsed(now)))
        if clock.advancing && clock.selection == .touch {
            screen?.canvas.display(enabled: true)
        }
    }

    /// Accessible button equivalents for a gesture that would otherwise need a drag.
    func pet(rub: Bool) {
        guard clock.active else { return }
        if clock.selection != .touch { select(.touch) }
        cancelTouch()
        press(SIMD2(0, -0.61))
        rubTask = Task { @MainActor [weak self] in
            for step in 0..<8 {
                do { try await Task.sleep(for: .milliseconds(85)) } catch { return }
                guard let self, !Task.isCancelled, clock.advancing, clock.selection == .touch else { return }
                if rub {
                    touch.touch(SIMD2(step.isMultiple(of: 2) ? -0.42 : 0.42, -0.50),
                                at: Float(clock.elapsed(now)))
                }
            }
            self?.release()
            self?.rubTask = nil
        }
    }

    private func refresh() {
        finishTask?.cancel()
        finishTask = nil
        guard let screen else { return }
        let selection = clock.selection
        let canvas = screen.canvas
        screen.mirror = selection == .story(.mirror)
        canvas.fallback.image = UIImage(named: selection.poster)
        if clock.active { canvas.prepare(selection.stage) }
        canvas.display(enabled: clock.active, continuous: clock.advancing,
                       frameRate: selection == .touch && touch.held ? 60 : 30)
        canvas.redrawStill()
        guard clock.advancing, selection != .touch else { return }
        let remaining = selection.duration - clock.elapsed(now)
        finishTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            clock.finishIfNeeded(at: now)
            if introduction && clock.ended { select(.touch) }
            else { refresh() }
        }
    }
}

/// Restrict direct manipulation to the square stage. The surrounding native
/// controls and scroll view keep their own gestures and accessibility actions.
final class MascotTheatreScreen: UIView {
    let canvas = MascotCanvas()
    weak var player: MascotTheatrePlayer?
    var mirror = false {
        didSet { if mirror != oldValue { setNeedsLayout() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(canvas)
        canvas.clipsToBounds = true
        canvas.layer.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let aspect: CGFloat = mirror ? 2 : 1
        let height = min(bounds.width / aspect, bounds.height)
        let width = height * aspect
        canvas.frame = CGRect(x: (bounds.width - width) / 2, y: (bounds.height - height) / 2,
                              width: width, height: height)
        canvas.layer.cornerRadius = mirror ? 22 : 0
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        canvas.frame.contains(point)
    }

    private func point(_ touch: UITouch) -> SIMD2<Float> {
        let p = touch.location(in: canvas)
        let side = max(1, canvas.bounds.height)
        return SIMD2(Float((p.x - canvas.bounds.midX) / side), Float(p.y / side - 240 / 512)) * (512 / 184)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        player?.press(point(touch))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        player?.press(point(touch))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { player?.release() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { player?.cancelTouch() }
}
