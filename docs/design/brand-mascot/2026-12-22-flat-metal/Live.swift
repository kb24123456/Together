import Foundation

// Local input for the standalone study. This is deliberately separate from the
// app's MascotBehaviorState, which remains authoritative for real user events.
struct Live {
    enum Action: String, CaseIterable {
        case curious = "好奇", smile = "笑眼", wink = "单眨眼", think = "托腮", overdue = "擦汗", celebrate = "抱星"
    }
    enum Mode: Equatable { case idle, follow, response(Action), hold, writing, sequence }
    private(set) var mode = Mode.idle
    private(set) var motion: Motion
    private var deadline: Float = 0.85
    private var looking = false
    private var lastLook: Float = -1
    private var lastAction: Float = -2
    private var queued: Action?
    private var sequenceStart: Float = 0
    private var isStory = false
    private var nextCue = 0
    init(study: Study) { motion = Motion(study) }

    mutating func select(_ study: Study) {
        motion.study = study
    }

    mutating func rest(_ time: Float) {
        motion.send(.rest, at: time, over: 0.34)
        mode = .idle
        looking = false
        queued = nil
        deadline = time+2.7
    }

    mutating func edit(_ time: Float, writing: Bool) {
        let next: Mode = writing ? .writing : .hold
        if mode != next {
            motion.send(writing ? .write : .hold, at: time,
                        over: mode == .hold || mode == .writing ? 0.17 : 0.34)
        }
        queued = nil
        mode = next
        deadline = writing ? time+0.9 : .infinity
    }

    mutating func respond(_ action: Action, at time: Float) {
        if mode == .response(action), time-lastAction < 0.16 { return }
        if action == .celebrate && mode == .response(.celebrate) { return }
        // A tap while this prop is receding can replay once it has gone.
        // A different action cancels any pending replay.
        if motion.study == .expressive || action == .celebrate {
            if engaged(action,time) {
                if mode == .response(action) || mode == .sequence || mode == .follow {
                    motion.send(.rest,at:time,over:0.16)
                    mode = .idle
                    deadline = time+2.7
                }
                queued = action
                return
            }
        }
        queued = nil
        lastAction = time
        mode = .response(action)
        let pose: Gesture, duration: Float, hold: Float
        switch action {
        case .curious: pose = .curious; duration = 0.25; hold = 1.35
        case .smile: pose = .smile; duration = 0.30; hold = 1.32
        case .wink: pose = .wink; duration = 0.19; hold = motion.study == .expressive ? 0.68 : 0.56
        case .think: pose = .think; duration = 0.36; hold = 2.35
        case .overdue: pose = .overdue; duration = 0.25; hold = 2.05
        case .celebrate: pose = .celebrate; duration = 0.18; hold = 1.5
        }
        motion.send(pose, at: time, over: duration)
        deadline = time+hold
    }

    private func engaged(_ action: Action, _ time: Float) -> Bool {
        let f = motion.frame(at:time,size:512,dark:false)
        switch action {
        case .celebrate: return f.accent.y > 0
        case .wink: return f.accent.x > 0
        case .smile: return max(f.gaze.w,f.follow.w) > 0
        case .curious: return max(f.gaze.z,f.follow.z) > 0
        case .overdue: return max(f.activity.z,f.hands.z) > 0
        case .think: return max(f.activity.w,f.hands.w) > 0
        }
    }

    mutating func follow(x: Float, y: Float, at time: Float) {
        let smooth = motion.study == .expressive
        guard time-lastLook > (smooth ? 0.032 : 0.115) else { return }
        lastLook = time
        queued = nil
        mode = .follow
        motion.send(.look(x,y),at:time,over:smooth ? 0.155 : 0.19,tracking:smooth)
        deadline = time+0.85
    }

    private var cues: [Reel.Cue] { isStory ? Reel.story : Reel.sequence }

    mutating func playSequence(_ time: Float, story: Bool = false) {
        rest(time)
        mode = .sequence
        isStory = story
        sequenceStart = time
        nextCue = 0
        deadline = time + cues[0].time
    }

    mutating func advance(_ time: Float) {
        if let queued, !engaged(queued,time) {
            respond(queued,at:time)
            return
        }
        guard time >= deadline else { return }
        switch mode {
        case .sequence:
            while nextCue < cues.count, time >= sequenceStart + cues[nextCue].time {
                let cue = cues[nextCue]
                motion.send(cue.action, at:sequenceStart+cue.time, over:cue.duration)
                nextCue += 1
            }
            let length = Float(isStory ? Reel.storyCount : Reel.count) / Float(Reel.fps)
            if time >= sequenceStart+length { rest(time); return }
            deadline = sequenceStart+(nextCue < cues.count ? cues[nextCue].time : length)
        case .writing: edit(time,writing:false)
        case .hold: break
        case .idle where !looking:
            let directions: [Gesture] = [.look(0,0.92),.look(0,-0.79),.look(-0.85,0.74),
                                         .look(0.76,0.70),.look(0.85,-0.74)]
            motion.send(directions.randomElement()!, at: time, over: 0.49)
            deadline = time + Float.random(in: 1.45...2.3)
            looking = true
        default: rest(time)
        }
    }
}
