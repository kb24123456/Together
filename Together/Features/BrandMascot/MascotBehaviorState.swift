import Foundation

nonisolated enum MascotStaticPose: String, Equatable, Sendable {
    case idle, holding, concerned, thinking
}

/// Short, self-contained gestures. The first two use the ordinary moving gaze.
/// Other raw values are also the selection keys in Metal/MascotDaily.h.
nonisolated enum MascotIdleExpression: Int, CaseIterable, Sendable {
    case softHappy = 2, curious = 21
    case peek, wave, listen, fingertips, chin, rhythm, stretch, nap, headphones, plane
    case knock = 37, heart

    var duration: TimeInterval {
        switch self {
        case .softHappy: 1.45
        case .curious: 1.18
        case .peek: 1.80
        case .wave: 1.60
        case .listen: 1.38
        case .fingertips: 1.96
        case .chin: 2.64
        case .rhythm: 2.40
        case .stretch: 2.32
        case .nap: 5.60
        case .headphones: 4.80
        case .plane: 4.20
        case .knock: 3.80
        case .heart: 3.60
        }
    }

    var minimumQuietTime: TimeInterval {
        switch self {
        case .softHappy, .curious, .peek, .wave, .listen, .fingertips: 0
        case .chin, .rhythm, .stretch: 15
        case .nap, .headphones, .plane: 42
        case .knock, .heart: .infinity
        }
    }

    var usesDailyPose: Bool { self != .curious && self != .softHappy }
    var requiresTouch: Bool { self == .knock || self == .heart }

    /// Time changes the odds only. A sleepy face never bypasses the quiet
    /// threshold and a morning stretch never interrupts an actual action.
    func suits(hour: Int) -> Bool {
        switch hour {
        case 6..<11: self == .stretch || self == .wave || self == .fingertips
        case 11..<18: self == .rhythm || self == .headphones || self == .plane
        case 18..<22: self == .softHappy || self == .peek || self == .listen
        default: self == .chin || self == .nap || self == .softHappy
        }
    }
}

/// Authored chapters never enter the random idle pool. The raw values also
/// select the home renderings in MascotDaily.h and are stable across launches.
nonisolated enum MascotEpisode: Int, CaseIterable, Codable, Sendable {
    case rain = 32, sprout, bloom, butterfly, gift

    var duration: TimeInterval {
        switch self {
        case .rain: 4.56
        case .sprout: 2.94
        case .bloom: 3.16
        case .butterfly: 5.64
        case .gift: 5.28
        }
    }
}

nonisolated struct MascotFeedback: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case acknowledge, celebrate, noticeResult, count, relief

        var duration: TimeInterval {
            switch self {
            case .celebrate: 1.8
            case .acknowledge, .noticeResult: 0.9
            case .count: 1.08
            case .relief: 1.24
            }
        }
    }

    let id: UUID
    let kind: Kind
}

nonisolated struct MascotContext: Equatable, Sendable {
    var isVisible = false
    var isEditing = false
    var isProcessing = false
    var hasOverdueTasks = false
    var isInteracting = false
    var allowsStories = false
}

nonisolated struct MascotPresentation: Equatable, Sendable {
    var mode = 0
    var expression = 0
    var episode: MascotEpisode?
    var isTyping = false
    var isPlaying = false
    var staticPose: MascotStaticPose = .idle
    var feedback: MascotFeedback?
}

/// Presentation policy only. The task repositories remain the source of business state.
/// Time values are monotonic seconds, supplied by the owner so boundary tests need no sleeps.
nonisolated struct MascotBehaviorState {
    static let typingPause: TimeInterval = 0.9
    static let idleExpressionDelay: ClosedRange<TimeInterval> = 6...11
    static let feedbackCooldown: TimeInterval = 4

    private(set) var context = MascotContext()
    private(set) var playbackAllowed = false
    private var idleExpression: MascotIdleExpression?
    private var episode: MascotEpisode?
    private var lastTap: TimeInterval?
    private var recent: [MascotIdleExpression] = []
    private var nextLongMoment: TimeInterval = 0
    private var quietSince: TimeInterval = 0
    private var idleExpressionDeadline: TimeInterval?
    private var typingUntil: TimeInterval?
    private var feedbackUntil: TimeInterval?
    private var feedbackAllowedAfter: TimeInterval = 0
    private var feedback: MascotFeedback?

    private var isPlaying: Bool { context.isVisible && playbackAllowed }
    private var canShowIdleExpression: Bool {
        isPlaying && !context.isEditing && !context.isProcessing && !context.isInteracting
    }

    mutating func updateContext(_ newContext: MascotContext, at now: TimeInterval) {
        var nextContext = newContext
        if !nextContext.isVisible { nextContext.isInteracting = false }
        guard nextContext != context else { return }
        let previous = context
        context = nextContext
        if !context.isVisible || context.isEditing || context.isProcessing
            || previous.allowsStories != context.allowsStories { lastTap = nil }
        if previous.isVisible != context.isVisible || previous.isEditing != context.isEditing {
            typingUntil = nil
        }
        // Changing the persistent goal invalidates a short-lived response to the previous goal.
        feedback = nil
        feedbackUntil = nil
        if !context.isVisible { typingUntil = nil }
        resetIdleExpression(at: now)
    }

    mutating func setPlaybackAllowed(_ allowed: Bool, at now: TimeInterval) {
        guard playbackAllowed != allowed else { return }
        playbackAllowed = allowed
        lastTap = nil
        if !allowed { context.isInteracting = false }
        resetIdleExpression(at: now)
        typingUntil = nil
        feedback = nil
        feedbackUntil = nil
    }

    mutating func recordUserActivity(at now: TimeInterval, changedPage: Bool = false) {
        guard context.isVisible else { return }
        if changedPage {
            feedback = nil
            feedbackUntil = nil
        }
        lastTap = nil
        resetIdleExpression(at: now)
    }

    /// An episode competes for the same single deadline as idle expressions.
    /// Only the gift, an immediate response to a real completion, can cut in.
    func isStoryOpportunity(at now: TimeInterval) -> Bool {
        context.allowsStories && canShowIdleExpression && idleExpression == nil && episode == nil
            && idleExpressionDeadline.map { now >= $0 } == true && presentation(at: now).feedback == nil
    }

    @discardableResult
    mutating func beginEpisode(_ next: MascotEpisode, at now: TimeInterval) -> Bool {
        guard context.allowsStories, canShowIdleExpression, presentation(at: now).feedback == nil,
              next == .gift || isStoryOpportunity(at: now) else { return false }
        idleExpression = nil
        episode = next
        idleExpressionDeadline = now + next.duration
        nextLongMoment = now + 90
        return true
    }

    func finishedEpisode(at now: TimeInterval) -> MascotEpisode? {
        guard canShowIdleExpression, context.allowsStories,
              idleExpressionDeadline.map({ now >= $0 }) == true else { return nil }
        return episode
    }

    mutating func recordTextInput(at now: TimeInterval) {
        guard isPlaying, context.isEditing else { return }
        typingUntil = now + Self.typingPause
    }

    mutating func stopTyping() {
        typingUntil = nil
    }

    /// A light tap can be the spring's wink or one of the authored hellos.
    /// Two quick taps invite an answering knock without delaying the first.
    mutating func answerTap<R: RandomNumberGenerator>(at now: TimeInterval, using random: inout R) -> Bool {
        guard canShowIdleExpression, presentation(at: now).feedback == nil else { return false }
        if let lastTap, (0...0.52).contains(now - lastTap) {
            return answerContact(.knock, at: now)
        }
        lastTap = now
        let greetings: [MascotIdleExpression] = [.peek, .wave, .fingertips, .softHappy]
        guard Int.random(in: 0..<3, using: &random) != 0,
              let next = greetings.filter({ !recent.contains($0) }).randomElement(using: &random) else {
            return false
        }
        start(next, at: now)
        return true
    }

    mutating func answerContact(_ reply: MascotIdleExpression, at now: TimeInterval) -> Bool {
        guard reply.requiresTouch, canShowIdleExpression, presentation(at: now).feedback == nil else { return false }
        lastTap = nil
        start(reply, at: now)
        return true
    }

    @discardableResult
    mutating func requestFeedback(_ kind: MascotFeedback.Kind, at now: TimeInterval) -> Bool {
        let current = presentation(at: now)
        guard current.isPlaying, !context.isInteracting, now >= feedbackAllowedAfter else { return false }
        switch kind {
        case .acknowledge, .relief:
            guard current.mode == 0 else { return false }
        case .celebrate, .noticeResult, .count:
            guard current.mode == 0 || current.mode == 2 else { return false }
        }
        feedback = MascotFeedback(id: UUID(), kind: kind)
        lastTap = nil
        feedbackUntil = now + kind.duration
        feedbackAllowedAfter = now + Self.feedbackCooldown
        if kind != .noticeResult {
            resetIdleExpression(at: now)
        }
        return true
    }

    /// Advances only at a visible state boundary. The owner supplies randomness so tests
    /// can follow real deadlines without sleeping; missed intervals are never replayed.
    mutating func advanceIdleExpression<R: RandomNumberGenerator>(
        at now: TimeInterval, localHour: @autoclosure () -> Int? = nil, using random: inout R
    ) {
        let feedbackIsActive = feedbackUntil.map { now < $0 } == true
        let isNoticingResult = feedbackIsActive && feedback?.kind == .noticeResult
        guard canShowIdleExpression, !feedbackIsActive || isNoticingResult else {
            resetIdleExpression(at: now)
            return
        }
        guard let deadline = idleExpressionDeadline else {
            idleExpressionDeadline = max(now, max(quietSince, feedbackAllowedAfter))
                + Double.random(in: Self.idleExpressionDelay, using: &random)
            return
        }
        guard now >= deadline else { return }
        // A result glance layers over the current face. Let that face finish on its
        // original deadline, but do not start a new expression during the glance.
        if idleExpression != nil || episode != nil || isNoticingResult {
            let delay: ClosedRange<TimeInterval> = episode != nil || (idleExpression?.minimumQuietTime ?? 0) > 0
                ? 11...18 : Self.idleExpressionDelay
            episode = nil
            idleExpression = nil
            idleExpressionDeadline = now + Double.random(in: delay, using: &random)
        } else {
            // Prefer small expressions. Save the more elaborate ones for real
            // stretches of quiet, even across successive visits to this tab.
            let quiet = now - quietSince
            let choices = MascotIdleExpression.allCases.filter {
                quiet >= $0.minimumQuietTime && !recent.contains($0)
                    && ($0.minimumQuietTime < 42 || now >= nextLongMoment)
            }
            var weights = choices + choices.filter { $0.minimumQuietTime == 0 }
            if let hour = localHour() { weights += choices.filter { $0.suits(hour: hour) } }
            if let next = weights.randomElement(using: &random) {
                start(next, at: now)
            }
        }
    }

    private mutating func start(_ expression: MascotIdleExpression, at now: TimeInterval) {
        episode = nil
        if recent.count == 3 { recent.removeFirst() }
        recent.append(expression)
        if expression.minimumQuietTime >= 42 { nextLongMoment = now + 90 }
        idleExpression = expression
        idleExpressionDeadline = now + expression.duration
    }

    private mutating func resetIdleExpression(at now: TimeInterval) {
        episode = nil
        idleExpression = nil
        idleExpressionDeadline = nil
        quietSince = now
    }

    func presentation(at now: TimeInterval) -> MascotPresentation {
        let mode: Int
        let pose: MascotStaticPose
        if context.isEditing {
            (mode, pose) = (1, .holding)
        } else if context.isProcessing {
            (mode, pose) = (3, .thinking)
        } else if context.hasOverdueTasks {
            (mode, pose) = (2, .concerned)
        } else {
            (mode, pose) = (0, .idle)
        }
        let performing = canShowIdleExpression && idleExpressionDeadline.map { now < $0 } == true
        return MascotPresentation(
            mode: mode,
            expression: performing ? (idleExpression?.rawValue ?? 0) : 0,
            episode: performing ? episode : nil,
            isTyping: isPlaying && mode == 1 && typingUntil.map { now < $0 } == true,
            isPlaying: isPlaying,
            staticPose: pose,
            feedback: isPlaying && feedbackUntil.map { now < $0 } == true ? feedback : nil
        )
    }

    func nextDeadline(after now: TimeInterval) -> TimeInterval? {
        guard isPlaying else { return nil }
        return [typingUntil, feedbackUntil, canShowIdleExpression ? idleExpressionDeadline : nil]
            .compactMap { $0 }.filter { $0 > now }.min()
    }
}
