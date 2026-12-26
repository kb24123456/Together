import Foundation

/// The rain, flower and butterfly share a clock. A selected chapter can still
/// begin at its own boundary without replaying the earlier action.
nonisolated enum MascotStory: String, CaseIterable, Identifiable, Sendable {
    case knock, headphones, plane, rain, flower, butterfly, heart, visitor, mirror

    var id: Self { self }
    var asset: String { "MascotStory-\(rawValue)" }
    var title: String {
        switch self {
        case .knock: "叩叩"
        case .headphones: "漏了一拍"
        case .plane: "纸飞机"
        case .rain: "躲雨"
        case .flower: "开花"
        case .butterfly: "阿嚏"
        case .heart: "藏心"
        case .visitor: "回礼"
        case .mirror: "镜子慢了半拍"
        }
    }

    /// A frame number is a time coordinate, independent of the display's refresh rate.
    var segment: (first: Int, length: Int, poster: Int, scene: Int, offset: Int) {
        switch self {
        case .knock:      (0,   114, 76,  0, 0)
        case .headphones: (114, 144, 48,  1, 0)
        case .plane:      (258, 126, 86,  2, 0)
        case .rain:       (384, 114, 65,  3, 0)
        case .flower:     (498, 108, 78,  3, 114)
        case .butterfly:  (606, 132, 101, 3, 222)
        case .heart:      (738, 108, 67,  4, 0)
        case .visitor:    (846, 144, 122, 5, 0)
        case .mirror:     (990, 384, 358, 0, 0)
        }
    }

    static let film = allCases.filter { $0 != .mirror }

    func frames(at position: Float, side: Int, dark: Bool) -> (MascotFrame, MascotFrame?) {
        let scene = segment
        let time = (position + Float(scene.offset)) / 30
        let mirror = self == .mirror
        var frame = MascotFrame(canvas: SIMD4(Float(side), !mirror && dark ? 1 : 0, Float(scene.scene), time))
        frame.beats.w = 1
        guard mirror else { return (frame, nil) }
        var right = frame
        right.canvas.y = 1
        right.beats.z = Float(side)
        return (frame, right)
    }
}

nonisolated enum MascotPerformance: Equatable, Sendable {
    case touch, film, story(MascotStory)

    var duration: TimeInterval {
        switch self {
        case .touch: .infinity
        case .film: Double(MascotStory.mirror.segment.first) / 30
        case .story(let story): Double(story.segment.length) / 30
        }
    }

    var stage: MascotStage { self == .story(.mirror) ? .mirror : .theatre }
    var poster: String {
        switch self {
        case .touch: "MascotIdle"
        case .film: MascotStory.knock.asset
        case .story(let story): story.asset
        }
    }

    func frames(at time: Float, side: Int, dark: Bool) -> (MascotFrame, MascotFrame?) {
        let position = max(0, time * 30)
        switch self {
        case .touch:
            return (MascotTouch().frame(at: time, size: side, dark: dark), nil)
        case .film:
            let story = MascotStory.film.last { position >= Float($0.segment.first) } ?? .knock
            let local = min(position - Float(story.segment.first), Float(story.segment.length - 1))
            return story.frames(at: local, side: side, dark: dark)
        case .story(let story):
            return story.frames(at: min(position, Float(story.segment.length - 1)), side: side, dark: dark)
        }
    }
}

/// Switching apps or pausing preserves elapsed time. Finishing a story holds
/// its last frame until the viewer asks to replay it.
nonisolated struct MascotTheatreClock {
    private(set) var selection = MascotPerformance.story(.knock)
    private(set) var paused = false
    private(set) var active = false
    private(set) var ended = false
    private var anchor: TimeInterval = 0
    private var offset: TimeInterval = 0

    var advancing: Bool { active && !paused && !ended }

    func elapsed(_ now: TimeInterval) -> TimeInterval {
        min(selection.duration, offset + (advancing ? max(0, now - anchor) : 0))
    }

    mutating func setActive(_ value: Bool, at now: TimeInterval) {
        guard value != active else { return }
        offset = elapsed(now)
        anchor = now
        active = value
    }

    mutating func play(_ selection: MascotPerformance, at now: TimeInterval) {
        self.selection = selection
        paused = false
        ended = false
        anchor = now
        offset = 0
    }

    mutating func togglePause(at now: TimeInterval) {
        guard selection != .touch else { return }
        if ended { play(selection, at: now); return }
        offset = elapsed(now)
        anchor = now
        paused.toggle()
    }

    mutating func finishIfNeeded(at now: TimeInterval) {
        guard advancing, elapsed(now) >= selection.duration else { return }
        offset = selection.duration
        ended = true
    }
}
