import Foundation

// All input is local to the little stage. Time is monotonic and stops while the
// window is inactive. Targets change on events only, never via a SwiftUI timer.
private typealias V = SIMD4<Float>

nonisolated struct MascotSpring {
    typealias V = SIMD4<Float>
    var position = V.zero
    var velocity = V.zero
    var target = V.zero
    var time: Float = 0
    let decay, rate: Float

    func sample(_ now: Float) -> (position: V, velocity: V) {
        let age = max(0, now - time)
        if age == 0 { return (position, velocity) }
        if age * decay > 16 { return (target, .zero) }
        let c = cos(rate * age), s = sin(rate * age), e = exp(-decay * age)
        let a = position - target
        let b = (velocity + a * decay) / rate
        let x = a * c + b * s
        return (target + x * e, ((b * c - a * s) * rate - x * decay) * e)
    }

    mutating func move(_ destination: V, at now: Float) {
        guard target != destination else { return }
        (position, velocity) = sample(now)
        target = destination
        time = now
    }
}

nonisolated struct MascotTouch {
    private var eyes = MascotSpring(decay: 24, rate: 17)
    private var body = MascotSpring(decay: 12, rate: 17)
    private var start: SIMD2<Float>?
    private var previous = SIMD2<Float>.zero
    private var began: Float = 0
    private var distance: Float = 0
    private var lastInput: Float = 0
    private var lastRelease: Float = -2
    private var strength: Float = 0
    private var side: Float = 1
    private var waking: Float = -2
    private var sleepiness: Float = 0
    private var heldJoy: Float = 0
    private var contactAt: Float = 0
    private var attention: Float = 1
    private var attentionAt: Float = 0
    private let allowsSleep: Bool
    var held: Bool { start != nil }

    init(allowsSleep: Bool = true) {
        self.allowsSleep = allowsSleep
    }

    func isTap(at time: Float) -> Bool {
        held && time - began < 0.22 && distance < 0.45
    }

    func isHug(at time: Float) -> Bool {
        held && time - began >= 1.2 && distance < 0.75
    }

    private func ramp(_ t: Float) -> Float {
        let x = min(1, max(0, t))
        return x*x*(3-2*x)
    }

    private func tired(_ time: Float) -> Float {
        if held || !allowsSleep { return 0 }
        let t = time - lastInput
        let nod: Float = 0.78
        return max(nod * ramp((t-3.6)/0.94) * (1-ramp((t-4.54)/0.31)), ramp((t-5.5)/1.34))
    }

    private func pleasure(_ time: Float) -> Float {
        if held { return heldJoy + (1-heldJoy)*ramp((time-began-0.08)/0.45) }
        return heldJoy*(1-ramp((time-contactAt)/0.39))
    }

    private func watching(_ time: Float) -> Float {
        let focused = attention + (1-attention)*ramp((time-attentionAt)/0.19)
        return held ? focused : focused * (1-ramp((time-lastInput-1.62)/0.73))
    }

    private mutating func notice(_ time: Float) {
        let before = tired(time)
        if before > 0 {
            sleepiness = before
            waking = time
        }
        if time - lastInput > 1.62 {
            attention = watching(time)
            attentionAt = time
        }
        lastInput = time
    }

    private func bounded(_ p: SIMD2<Float>) -> SIMD2<Float> {
        p / max(1, hypot(p.x, p.y))
    }

    mutating func touch(_ point: SIMD2<Float>, at time: Float) {
        if start == nil {
            notice(time)
            heldJoy = pleasure(time)
            start = point
            previous = point
            distance = 0
            began = time
        }
        let delta = point - previous
        distance += min(1.2, hypot(delta.x, delta.y))
        previous = point
        let p = bounded(point)
        let pull = bounded((point - (start ?? point)) * 1.42)
        let joy = ramp((distance - 0.40) / 2.6)
        eyes.move(V(p.x, p.y, 1, joy), at: time)
        body.move(V(pull.x, pull.y, 1, joy), at: time)
    }

    mutating func release(at time: Float) {
        guard held else { return }
        // Keep a still-visible spray intact during a flurry of tiny taps.
        if time - lastRelease > (strength > 0 ? 1.21 : 0.90) {
            lastRelease = time
            let joy = max(0.59 * ramp((time - began - 0.15) / 0.58), ramp((distance-0.48)/2.5))
            strength = joy > 0.06 ? joy : 0
            side = previous.x < 0 ? -1 : 1
        }
        cancel(at: time)
    }

    mutating func cancel(at time: Float) {
        guard held else { return }
        heldJoy = pleasure(time)
        contactAt = time
        start = nil
        lastInput = time
        eyes.move(.zero, at: time)
        body.move(.zero, at: time)
    }

    func frame(at time: Float, size: Int, dark: Bool) -> MascotFrame {
        var frame = MascotFrame(canvas: V(Float(size), dark ? 1 : 0, 6, time))
        frame.beats.w = 1
        frame.gaze = eyes.sample(time).position
        frame.follow = body.sample(time).position
        let age = time - waking
        let sleep = max(tired(time), sleepiness * (1 - ramp(age / 0.24)))
        frame.activity = V(time - lastRelease, strength, side, sleep)
        frame.hands = V(pleasure(time),
                        sleepiness * ramp(age / 0.24) * (1 - ramp((age - 0.24) / 0.37)),
                        watching(time), 0)
        return frame
    }
}
