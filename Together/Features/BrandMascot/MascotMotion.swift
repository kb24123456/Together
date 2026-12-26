import Foundation

/// Matches OneTwo::Input. The canvas samples this value locally, never via a SwiftUI binding.
nonisolated struct MascotFrame: Equatable, Sendable {
    var canvas: SIMD4<Float>  // pixel width, dark appearance, lifted gaze or scene index, time
    var gaze = SIMD4<Float>.zero
    var follow = SIMD4<Float>.zero
    var activity = SIMD4<Float>.zero
    var hands = SIMD4<Float>.zero
    var accent = SIMD4<Float>.zero
    var clocks = SIMD4<Float>.zero
    var beats = SIMD4<Float>.zero
    var reactions = SIMD4<Float>.zero  // blink, count, relief, rescued pencil
    var moment = SIMD4<Float>.zero     // gesture, age, influence, wrist rest
    var touchEyes = SIMD4<Float>.zero
    var touchBody = SIMD4<Float>.zero
    var touchState = SIMD4<Float>.zero
    var touchJoy = SIMD4<Float>.zero
}

/// Direct contact has its own spring. Its contribution can fade away while
/// the pen, a real completion, or a new touch is already moving into place.
private nonisolated struct MascotHomeContact {
    private var touch = MascotTouch(allowsSleep: false)
    private var from: Float = 0
    private var start: Float = -5
    private var target: Float = 0
    private var releaseAt: Float?

    private func weight(at time: Float) -> Float {
        let amount = from + (target - from) * smooth((time - start) / (target > 0 ? 0.115 : 0.16))
        guard let releaseAt else { return amount }
        return amount * (1 - smooth((time - releaseAt - 0.93) / 0.37))
    }

    func isTap(at time: Float) -> Bool { touch.isTap(at: time) }
    func isHug(at time: Float) -> Bool { touch.isHug(at: time) }

    mutating func press(_ point: SIMD2<Float>, at time: Float) {
        if !touch.held {
            from = weight(at: time)
            start = time
            target = 1
            releaseAt = nil
        }
        touch.touch(point, at: time)
    }

    mutating func release(at time: Float, cancelled: Bool) {
        if cancelled {
            guard target > 0 else { return }
            from = weight(at: time)
            touch.cancel(at: time)
            start = time
            target = 0
            releaseAt = nil
        } else if touch.held {
            // Keep the release alive even for a very short tap.
            touch.release(at: time)
            releaseAt = time
        }
    }

    func apply(to frame: inout MascotFrame, at time: Float) {
        let w = weight(at: time)
        guard w > 0 else { return }
        let live = touch.frame(at: time, size: Int(frame.canvas.x), dark: frame.canvas.y > 0)
        frame.touchEyes = live.gaze
        frame.touchBody = live.follow
        frame.touchState = live.activity
        frame.touchJoy = live.hands
        frame.touchJoy.w = w
    }
}

/// A page cue points the gaze once. Retargeting takes both the eyes' current
/// heading and the slower body's own position, including a mid-turn reversal.
private nonisolated struct MascotAttention {
    private var eyes = MascotSpring(decay: 24, rate: 14)
    private var body = MascotSpring(decay: 12, rate: 10)
    private var release: Float?

    mutating func look(_ point: SIMD2<Float>, at time: Float, for interval: Float) {
        advance(at: time)
        let next = SIMD4<Float>(point.x, point.y, interval > 0 ? 1 : 0, 0)
        eyes.move(next, at: time)
        body.move(next, at: time)
        release = interval > 0 ? time + interval : nil
    }

    mutating func advance(at time: Float) {
        guard let release, time >= release else { return }
        eyes.move(.zero, at: release)
        body.move(.zero, at: release)
        self.release = nil
    }

    func apply(to point: SIMD2<Float>, at time: Float, delayed: Bool) -> SIMD2<Float> {
        let cue = (delayed ? body : eyes).sample(time).position
        return point * (1 - cue.z) + SIMD2(cue.x, cue.y)
    }
}

/// When interrupted, hold the exact hand/prop pose and ease its influence
/// back to zero. The incoming page or feedback starts moving immediately.
private nonisolated struct MascotMomentMotion {
    private typealias V = SIMD4<Float>
    private var expression: MascotIdleExpression?
    private var episode: MascotEpisode?
    private var start: Float = 0
    private var interrupted = V.zero
    private var interruptedAt: Float = -1
    private static let release: Float = 0.17

    mutating func update(_ next: MascotIdleExpression?, episode: MascotEpisode?, at t: Float) {
        guard next != expression || self.episode != episode else { return }
        let current = sample(t)
        if current.z > 0 && t >= start {
            interrupted = current
            interruptedAt = t
        }
        expression = next
        self.episode = episode
        start = max(t, interruptedAt + Self.release)
    }

    func sample(_ t: Float) -> SIMD4<Float> {
        if t < start {
            var pose = interrupted
            pose.z *= 1 - smooth((t - interruptedAt) / Self.release)
            return pose
        }
        guard let key = episode?.rawValue ?? expression?.rawValue,
              let duration = episode?.duration ?? expression?.duration else { return .zero }
        let age = t - start
        let remaining = Float(duration) - age
        guard remaining > 0 else { return .zero }
        let enter: Float = episode == nil ? 0.18 : 0.35
        let exit: Float = episode == nil ? 0.23 : 0.42
        return V(Float(key), age, smooth(age / enter) * smooth(remaining / exit), 0)
    }
}

/// Time since the start of the current visible performance, in seconds.
/// Both the eyes and the delayed body start each transition at their actual pose.
nonisolated struct MascotMotion {
    private typealias V = SIMD4<Float>

    private struct Pose {
        var face = V.zero       // free gaze, glance, curious, happy
        var activity = V.zero   // holding, writing, concerned, thinking
        var accent = V.zero     // wink, catch, follow count, exhale

        static func blend(_ a: Self, _ b: Self, _ u: Float) -> Self {
            if u <= 0 { return a }
            if u >= 1 { return b }
            return Self(face: a.face + (b.face - a.face) * u,
                        activity: a.activity + (b.activity - a.activity) * u,
                        accent: a.accent + (b.accent - a.accent) * u)
        }
    }

    private var gaze = MascotGaze()
    private var moment = MascotMomentMotion()
    private var contact = MascotHomeContact()
    private var attention = MascotAttention()
    private var front = Pose()
    private var back = Pose()
    private var destination = Pose()
    private var start: Float = 0
    private var duration: Float = 0.25
    private var stroke: Float = 0
    private var wipe: Float = -3
    private var raisedPalm: Float = 0
    private var thought: Float = 0
    private var smile: Float = 0
    private var curiosity: Float = 0
    private var pen: Float = 0
    private var pause: Float = 0
    private var wrist: Float = -2
    private var recovery: Float = -1
    private var response: Float = -3
    private var responseID: UUID?
    private var landing: Float = -1
    private var lag: Float { 0.064 }

    mutating func land(at time: Float) { landing = time }
    mutating func press(_ point: SIMD2<Float>, at time: Float) { contact.press(point, at: time) }
    func isTap(at time: Float) -> Bool { contact.isTap(at: time) }
    func isHug(at time: Float) -> Bool { contact.isHug(at: time) }
    mutating func release(at time: Float, cancelled: Bool = false) {
        contact.release(at: time, cancelled: cancelled)
    }

    mutating func look(_ point: SIMD2<Float>, at time: Float, for interval: Float) {
        attention.look(point, at: time, for: interval)
    }

    mutating func update(_ state: MascotPresentation, at time: Float,
                         wipeSweat: Bool = false, recoverPen: Bool = false) {
        var next = Pose()
        var interval: Float = 0.32
        switch state.staticPose {
        case .idle, .concerned:
            next.face.x = 1
            if state.staticPose == .concerned {
                next.activity.z = 1
                interval = 0.25
            }
            if state.expression == MascotIdleExpression.curious.rawValue {
                next.face.z = 1
                interval = 0.25
            } else if state.expression == MascotIdleExpression.softHappy.rawValue {
                next.face.w = 1
                interval = 0.30
            }
        case .holding:
            next.activity.x = 1
            next.activity.y = state.isTyping ? 1 : 0
            interval = destination.activity.x > 0 ? 0.17 : 0.37
        case .thinking:
            next.activity.w = 1
            interval = 0.36
        }

        if let feedback = state.feedback {
            if feedback.id != responseID {
                response = time
                responseID = feedback.id
            }
            switch feedback.kind {
            case .celebrate:
                next = Pose(accent: V(0, 1, 0, 0))
                interval = 0.18
            case .acknowledge:
                next = Pose(accent: V(1, 0, 0, 0))
                interval = 0.19
            case .noticeResult: next.face.y = 1
            case .count: next.accent.z = 1
            case .relief: next.accent.w = 1
            }
        }

        let idle = MascotIdleExpression(rawValue: state.expression)
        moment.update(next.face.x > 0 && idle?.usesDailyPose == true ? idle : nil,
                      episode: next.face.x > 0 ? state.episode : nil, at: time)
        if next.face.x == 0 || state.feedback != nil {
            contact.release(at: time, cancelled: true)
            attention.look(.zero, at: time, for: 0)
        }
        if recoverPen && state.staticPose == .holding { recovery = time }
        guard next.face != destination.face || next.activity != destination.activity
                || next.accent != destination.accent || wipeSweat else { return }

        let current = sample(time)
        let following = sample(time - lag, body: true)
        // A cancelled return may still have both palms on screen. Keep the
        // original pick-up and glance clocks until the pencil is fully stowed.
        if next.activity.x > 0 && max(current.activity.x, following.activity.x) == 0 {
            pen = time
            pause = time + 0.48
        }
        if next.activity.y > 0 && max(current.activity.y, following.activity.y) == 0 { stroke = time }
        if next.activity.y == 0 && destination.activity.y > 0 && current.activity.y == current.activity.x {
            pause = time
            if time - stroke > 7.2 && next.activity.x > 0 { wrist = time }
        }
        if next.activity.z > 0 && wipeSweat {
            wipe = time
            raisedPalm = min(1, following.activity.x + following.activity.w)
        } else if next.activity.z > 0 && max(current.activity.z, following.activity.z) == 0 {
            // Keep an interrupted wipe continuous until both the bead and palm
            // are gone. A later return must not replay it.
            wipe = time - 3
            raisedPalm = 0
        }
        if next.activity.w > 0 && destination.activity.w == 0 { thought = time }
        if next.face.z > 0 && destination.face.z == 0 { curiosity = time }
        if next.face.w > 0 && destination.face.w == 0 { smile = time }

        front = current
        back = following
        destination = next
        start = time
        duration = interval
    }

    private func sample(_ t: Float, body: Bool = false) -> Pose {
        let from = body ? back : front
        return Pose.blend(from, destination, smooth((t - start) / duration))
    }

    mutating func frame(at time: Float, size: Int, dark: Bool) -> MascotFrame {
        let age = max(0, time - response)
        var eyes = sample(time)
        var body = sample(time - lag, body: true)
        // The capsule can persist all day. Only the first wipe borrows the
        // face. Keep the actual overdue state for feedback and static fallback.
        eyes.activity.z *= 1 - smooth((time - wipe - 1.76) / 0.58)
        body.activity.z *= 1 - smooth((time - lag - wipe - 1.76) / 0.58)
        eyes.face.x *= 1 - eyes.activity.z
        body.face.x *= 1 - body.activity.z
        // Ease out inside the existing event window, including the last star glint.
        let release = smooth((age - 1.5) / 0.3)
        eyes.accent.y *= 1 - release
        eyes.accent.x *= 1 - smooth((age - 0.68) / 0.22)
        attention.advance(at: time)
        let look = gaze.sample(at: time)
        let glance = smooth(age / 0.20) * (1 - smooth((age - 0.57) / 0.31))
        let lift = smooth((age - 0.12) / 0.43)
        let count = pulse(age, 0.36, 0.64, 1.01) * eyes.accent.z
        let exhale = pulse(age, 0.08, 0.49, 1.13) * eyes.accent.w
        let slip = pulse(time - recovery, 0.04, 0.22, 0.47)
        let settle = pulse(time - landing, 0, 0.105, 0.30)

        func face(_ pose: Pose, _ direction: SIMD2<Float>) -> V {
            let aim = direction * pose.face.x
            let target = SIMD2<Float>(-0.48, -0.78 + 0.44 * lift * pose.accent.z)
            let strength = glance * (pose.face.y + pose.accent.z)
            let point = aim + (target - aim) * strength
            return V(point.x, point.y, pose.face.z, pose.face.w)
        }
        // Once the arms are down the ordinary face resumes from the same gaze path.
        body.accent = eyes.accent
        var frame = MascotFrame(
            canvas: V(Float(size), dark ? 1 : 0, smooth((time - pause - 0.06) / 0.32), time),
            gaze: face(eyes, attention.apply(to: look.eyes, at: time, delayed: false)),
            follow: face(body, attention.apply(to: look.body, at: time, delayed: true)),
            activity: eyes.activity, hands: body.activity,
            accent: V(eyes.accent.x, eyes.accent.y, time - thought, raisedPalm),
            clocks: V(time - stroke, time - wipe, age, age),
            beats: V(time - smile, time - curiosity, time - pen, settle),
            reactions: V(look.blink, count, exhale, slip),
            moment: moment.sample(time)
        )
        let rest = time - wrist
        if rest >= 0 && rest < 1 {
            frame.moment.w = (pulse(rest, 0.10, 0.34, 0.54) - 0.75 * pulse(rest, 0.46, 0.64, 0.93))
                * max(0, body.activity.x - body.activity.y)
        }
        contact.apply(to: &frame, at: time)
        return frame
    }
}

private nonisolated func smooth(_ t: Float) -> Float {
    let x = min(1, max(0, t))
    return x * x * (3 - 2 * x)
}

private nonisolated func pulse(_ t: Float, _ start: Float, _ peak: Float, _ end: Float) -> Float {
    smooth((t - start) / (peak - start)) * (1 - smooth((t - peak) / (end - peak)))
}

/// Five authored glances. Randomness only picks a phrase or the next blink at a boundary.
private nonisolated struct MascotGaze {
    typealias Point = SIMD2<Float>
    private static let directions: [Point] = [
        Point(0, 0.92), Point(0, -0.79), Point(-0.85, 0.74),
        Point(0.76, 0.70), Point(0.85, -0.74)
    ]
    private var start: Float = -10
    private var direction = 0
    private var extra = false
    private var next: Float = 0.72
    private var blink: Float = -2
    private var blinkDue: Float = 2.72
    private var twice = false

    mutating func sample(at t: Float) -> (eyes: Point, body: Point, blink: Float) {
        if t >= next {
            direction = Int.random(in: Self.directions.indices)
            extra = Int.random(in: 0..<5) == 0
            start = t
            next = start + length + (extra ? 2 : 0) + 2.7
        }
        if t >= blinkDue {
            blink = t
            twice = Int.random(in: 0..<6) == 0
            blinkDue = t + Float.random(in: 2.7...5.6)
        }
        let age = t - blink
        let close = pulse(age, 0, 0.085, 0.225) + (twice ? pulse(age, 0.29, 0.365, 0.48) : 0)
        return (position(t - start), position(t - start - 0.064), close)
    }

    private var length: Float { 1.84 + 0.115 * Float(direction) }

    private func position(_ t: Float) -> Point {
        if extra && t > length {
            let phase = t - length
            return Point(-0.79, -0.56) * smooth(phase / 0.39) * (1 - smooth((phase - 1.55) / 0.45))
        }
        let turn = 0.39 + Float(direction) * 0.026
        let finish = 1 - smooth((t - length + 0.47) / 0.47)
        let adjust = 1 - 0.092 * pulse(t, turn, turn + 0.31, length - 0.35)
        return Self.directions[direction] * Point(smooth(t / turn), smooth((t - 0.055) / turn)) * (finish * adjust)
    }
}
