import Foundation

// Coordinates match the V1 illustration. Only the view's local render clock advances.
// No view invalidations, per-frame layout, input synthesis, or task data in the renderer.
enum Study: Int, CaseIterable {
    case familiar, quiet, lively, expressive
    var name: String { ["a", "b", "c", "c2"][rawValue] }
}

enum Gesture {
    case rest, curious, smile, hold, write, overdue, think, wink, celebrate
    case look(Float, Float)
}

private typealias V = SIMD4<Float>
private struct Target {
    var gaze = V.zero       // yaw, pitch, curiosity, smile
    var activity = V.zero   // pen, strokes, concern, thinking
    var accent = V.zero     // wink, celebration

    static func blend(_ a: Self, _ b: Self, _ t: Float) -> Self {
        if t <= 0 { return a }
        if t >= 1 { return b }
        let u = t
        let k = u * u * (3 - 2 * u)
        return Self(gaze: a.gaze + (b.gaze - a.gaze) * k,
                    activity: a.activity + (b.activity - a.activity) * k,
                    accent: a.accent + (b.accent - a.accent) * k)
    }
}

struct Frame {
    var canvas: SIMD4<Float>  // width, dark, variant, time
    var gaze, follow, activity, hands, accent, clocks, beats: SIMD4<Float>
}

struct Motion {
    var study: Study
    private var source = Target()
    private var delayedSource = Target()
    private var destination = Target()
    private var start: Float = 0
    private var duration: Float = 0.25
    private var tracking = false
    private var tangent = V.zero
    private var followTangent = V.zero
    private var strokeStart: Float = 0
    private var dropStart: Float = 0
    private var raisedPalm: Float = 0
    private var leapStart: Float = 0
    private var winkStart: Float = 0
    private var thoughtStart: Float = 0
    private var smileStart: Float = 0
    private var curiousStart: Float = 0
    private var penStart: Float = 0
    private var lag: Float { [0, 0.042, 0.084, 0.064][study.rawValue] }

    init(_ study: Study) { self.study = study }

    // A continuing drag inherits angular velocity. The slower body curve
    // starts immediately, so frequent pointer samples cannot postpone it forever.
    private func sample(_ time: Float, delayed: Bool) -> (pose: Target, velocity: V) {
        let length = duration + (delayed && tracking ? lag : 0)
        let u = (time - start - (delayed && !tracking ? lag : 0)) / length
        let from = delayed ? delayedSource : source
        let direction = delayed ? followTangent : tangent
        var value = Target.blend(from, destination, u)
        guard u >= 0 && u < 1 else { return (value, .zero) }
        value.gaze += direction * (u * (1-u) * (1-u))
        let delta = destination.gaze - from.gaze
        let derivative = delta * (6*u*(1-u)) + direction * ((1-u)*(1-3*u))
        return (value, derivative / length)
    }

    mutating func send(_ action: Gesture, at time: Float, over interval: Float, tracking: Bool = false) {
        let front = sample(time,delayed:false)
        let back = sample(time,delayed:true)
        source = front.pose
        delayedSource = back.pose
        self.tracking = tracking
        let xy = V(1,1,0,0)
        tangent = tracking ? front.velocity * xy * interval : .zero
        followTangent = tracking ? back.velocity * xy * (interval+lag) : .zero
        var next = Target()
        switch action {
        case .rest: break
        case let .look(x, y):
            next.gaze = destination.gaze
            next.gaze.x = min(1,max(-1,x))
            next.gaze.y = min(1,max(-1,y))
        case .curious, .smile:
            next.gaze.x = destination.gaze.x
            next.gaze.y = destination.gaze.y
            if case .curious = action {
                next.gaze.z = 1
                if max(source.gaze.z, delayedSource.gaze.z) == 0 { curiousStart = time }
            } else {
                next.gaze.w = 1
                if max(source.gaze.w, delayedSource.gaze.w) == 0 { smileStart = time }
            }
        case .hold: next.activity.x = 1
        case .write:
            next.activity.x = 1
            next.activity.y = 1
            if max(source.activity.y, delayedSource.activity.y) == 0 { strokeStart = time }
        case .overdue:
            next.activity.z = 1
            if max(source.activity.z, delayedSource.activity.z) == 0 {
                dropStart = time
                // A palm already resting under the cheek or beside the pen can
                // rise straight to the temple without disappearing in between.
                raisedPalm = min(1,delayedSource.activity.x+delayedSource.activity.w)
            }
        case .think:
            next.activity.w = 1
            if max(source.activity.w, delayedSource.activity.w) == 0 { thoughtStart = time }
        case .wink:
            next.accent.x = 1
            if source.accent.x == 0 { winkStart = time }
        case .celebrate:
            next.accent.y = 1
            // The star and both catching hands use only the front clock.
            if source.accent.y == 0 { leapStart = time }
        }
        if next.activity.x > 0 && max(source.activity.x, delayedSource.activity.x) == 0 {
            penStart = time
        }
        destination = next
        start = time
        duration = max(0.001, interval)
    }

    func frame(at time: Float, size: Int, dark: Bool) -> Frame {
        let front = sample(time,delayed:false).pose
        let back = sample(time,delayed:true).pose
        return Frame(canvas: V(Float(size), dark ? 1 : 0, Float(study.rawValue), time),
                     gaze: front.gaze, follow: back.gaze, activity: front.activity,
                     hands: back.activity, accent: V(front.accent.x, front.accent.y, time - thoughtStart, raisedPalm),
                     clocks: V(time - strokeStart, time - dropStart, time - leapStart, time - winkStart),
                     beats: V(time - smileStart, time - curiousStart, time - penStart, 1))
    }
}

// The comparison deliberately compresses the time between expressions. The app's
// random selector and event cooldowns are not replaced by this demonstration.
enum Reel {
    static let fps = 30
    static let count = 26 * fps
    typealias Cue = (time: Float, action: Gesture, duration: Float)

    // A continuous acting study. The hand supporting the cheek becomes the
    // steadying hand on the desk. The wink clears before the original catch.
    static let storyCount = 354
    static let story: [Cue] = [
        (0.08, .look(-0.52,-0.38), 0.31), (0.40, .think, 0.36),
        (2.32, .hold, 0.41), (2.92, .write, 0.17), (6.32, .hold, 0.17),
        (6.68, .overdue, 0.31), (8.61, .wink, 0.19), (9.22, .rest, 0.23),
        (9.64, .celebrate, 0.18), (11.14, .rest, 0.30)
    ]
    static let sequence: [Cue] = [
        (0.38, .look(0.66, 0.64), 0.49), (1.20, .curious, 0.25),
        (1.70, .look(0.86, 0.53), 0.32), (2.60, .rest, 0.43),
        (3.28, .look(-0.46, -0.28), 0.38), (4.00, .smile, 0.30),
        (4.75, .look(-0.11, 0.14), 0.45), (5.40, .rest, 0.30),
        (5.73, .look(-0.44, -0.62), 0.29),
        (6.00, .hold, 0.35), (6.60, .write, 0.15), (10.20, .hold, 0.18),
        (11.20, .write, 0.16), (12.40, .rest, 0.34),
        (13.20, .overdue, 0.25), (16.20, .think, 0.36), (18.60, .rest, 0.34),
        (19.50, .wink, 0.19), (20.06, .rest, 0.20),
        (20.76, .look(-0.78, 0.80), 0.47), (21.69, .look(-0.58, 0.90), 0.31),
        (22.25, .rest, 0.46), (23.60, .celebrate, 0.18), (25.10, .rest, 0.30)
    ]
    static func resolve(_ study: Study, time: Float, cues: [Cue] = sequence) -> Motion {
        var motion = Motion(study)
        for cue in cues where cue.time <= time {
            motion.send(cue.action, at: cue.time, over: cue.duration)
        }
        return motion
    }
}
