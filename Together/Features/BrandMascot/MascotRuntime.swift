import UIKit

/// One local pose clock per visible surface. Navigation reparents this canvas,
/// preserving the clock. A covered or suspended character discards old events.
@MainActor
final class MascotRuntime {
    let canvas = MascotCanvas()
    private var motion = MascotMotion()
    private var epoch = CACurrentMediaTime()
    private var state = MascotPresentation()
    private var dark = false
    private var active = false
    private var wiped = false
    private var recovering = false
    private var suppressedFeedback: UUID?
    private var direct = false
    private var playedEpisode: MascotEpisode?
    private var settle: Task<Void, Never>?
    private var time: Float { Float(CACurrentMediaTime() - epoch) }

    init() {
        canvas.sample = { [weak self] now, size in
            guard let self else { return (MascotFrame(canvas: .zero), nil) }
            let frame = self.motion.frame(at: Float(now - self.epoch), size: size, dark: self.dark)
            if let episode = self.state.episode, self.playedEpisode == nil,
               frame.moment.x == Float(episode.rawValue), frame.moment.y >= Float(episode.duration) - 0.38 {
                self.playedEpisode = episode
            }
            return (frame, nil)
        }
    }

    func observeNoOverdueTasks() { wiped = false }
    func recoverPencil() { recovering = true }

    func didPlay(_ episode: MascotEpisode) -> Bool {
        active && canvas.isRendering && playedEpisode == episode
    }

    func land() {
        motion.land(at: time)
    }

    func look(_ point: SIMD2<Float>, duration: Float) {
        guard active, state.feedback == nil else { return }
        motion.look(point, at: time, for: duration)
    }

    func press(_ point: SIMD2<Float>, began: Bool) {
        guard active else { return }
        if began {
            settle?.cancel()
            direct = true
            canvas.display(enabled: true, frameRate: 60)
        }
        motion.press(point, at: time)
    }

    var isTap: Bool { active && motion.isTap(at: time) }
    var isHug: Bool { active && motion.isHug(at: time) }

    func release(cancelled: Bool) {
        guard active else { return }
        motion.release(at: time, cancelled: cancelled)
        settle?.cancel()
        settle = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(cancelled ? 200 : 1300)) } catch { return }
            guard let self, !Task.isCancelled, self.active else { return }
            self.direct = false
            self.canvas.display(enabled: true)
        }
    }

    func synchronize(_ presentation: MascotPresentation, isDark: Bool) {
        dark = isDark
        if state.episode != presentation.episode { playedEpisode = nil }
        state = presentation
        if state.isPlaying { canvas.prepare(.companion) }
    }

    func display(_ visible: Bool, underneathConfirmation: Bool = false) {
        let shouldPlay = visible && state.isPlaying
        if visible && !state.isPlaying && state.staticPose == .concerned {
            // A static first appearance counts too. Do not wipe late when power policy changes.
            wiped = true
        }
        if shouldPlay {
            if !active {
                epoch = CACurrentMediaTime()
                motion = MascotMotion()
            }
            let wipe = state.staticPose == .concerned && !wiped
            if wipe { wiped = true }
            // A reaction that began while a native face covered the canvas is stale.
            var current = state
            if !active { suppressedFeedback = current.feedback?.id }
            if current.feedback?.id == suppressedFeedback { current.feedback = nil }
            if !active && current.staticPose == .holding {
                // Resume a visible still pose without putting the pencil away first.
                motion.update(current, at: -3)
            }
            motion.update(current, at: Float(CACurrentMediaTime() - epoch),
                          wipeSweat: wipe, recoverPen: recovering)
        }
        if !shouldPlay {
            settle?.cancel()
            direct = false
            playedEpisode = nil
        }
        recovering = false
        active = shouldPlay
        canvas.display(enabled: shouldPlay, frameRate: direct ? 60 : 30,
                       keepsLastFrame: underneathConfirmation && state.isPlaying)
    }
}
