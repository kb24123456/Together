import Foundation

/// The small theatre has its own clock, independent of task events in the app.
/// All elapsed time, including the idle nap, freezes when the window resigns.
struct Playback {
    enum Selection: Equatable {
        case pet, film, duet, single(Int)
        var first: Int {
            if case .single(let i) = self { return Programme.start(i) }
            return 0
        }
        var length: Int {
            if case .single(let i) = self { return Programme.chapters[i].length }
            return self == .duet ? Programme.duetFrames : Programme.frames
        }
    }

    private(set) var selection = Selection.pet
    private(set) var paused = false
    private(set) var active = false
    private(set) var reduced = false
    private(set) var slow = false
    private var anchor: Double = 0
    private var offset: Double = 0

    var advancing: Bool { active && !paused && !reduced }
    private var speed: Double { slow && selection != .pet ? 0.5 : 1 }

    func time(at now: Double) -> Float {
        Float(offset + (advancing ? max(0, now-anchor)*speed : 0))
    }

    func finished(at now: Double) -> Bool {
        selection != .pet && time(at: now)*30 >= Float(selection.length)
    }

    func position(at now: Double) -> Float {
        if reduced {
            if selection == .duet { return Float(Programme.duetPoster) }
            let i = if case .single(let index) = selection { index } else { 0 }
            return Float(Programme.start(i) + Programme.chapters[i].poster)
        }
        return Float(selection.first) + min(Float(selection.length-1), time(at: now)*30)
    }

    private mutating func pin(_ now: Double) {
        offset = Double(time(at: now))
        anchor = now
    }

    mutating func setActive(_ value: Bool, reduced: Bool, at now: Double) {
        pin(now)
        active = value
        if self.reduced != reduced {
            self.reduced = reduced
            offset = 0
            paused = false
        }
    }

    mutating func play(_ next: Selection, at now: Double) {
        selection = next
        paused = false
        offset = 0
        anchor = now
    }

    mutating func pause(_ value: Bool, at now: Double) {
        pin(now)
        if !value && finished(at: now) { offset = 0 }
        paused = value
    }

    mutating func changeSpeed(at now: Double) {
        pin(now)
        slow.toggle()
    }
}
