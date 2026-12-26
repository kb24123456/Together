import Foundation
import Observation

@MainActor
@Observable
final class MascotController {
    private(set) var presentation = MascotPresentation()

    var mode: Int { presentation.mode }
    var expression: Int { presentation.expression }
    var isTyping: Bool { presentation.isTyping }
    var isPlaying: Bool { presentation.isPlaying }
    var staticPose: MascotStaticPose { presentation.staticPose }
    var feedback: MascotFeedback? { presentation.feedback }

    @ObservationIgnored private var behavior = MascotBehaviorState()
    @ObservationIgnored private var random = SystemRandomNumberGenerator()
    @ObservationIgnored private var deadlineTask: Task<Void, Never>?
    @ObservationIgnored var onPresentationChange: (() -> Void)?
    @ObservationIgnored private let stories: MascotStoryBook?
    @ObservationIgnored var canPlayStory: (() -> Bool)?
    @ObservationIgnored var didPlayStory: ((MascotEpisode) -> Bool)?

    init(stories: MascotStoryBook? = nil) {
        self.stories = stories
    }

    func updateContext(
        isVisible: Bool,
        isEditing: Bool = false,
        isProcessing: Bool = false,
        hasOverdueTasks: Bool = false,
        isInteracting: Bool = false,
        allowsStories: Bool = false
    ) {
        behavior.updateContext(
            MascotContext(
                isVisible: isVisible,
                isEditing: isEditing,
                isProcessing: isProcessing,
                hasOverdueTasks: hasOverdueTasks,
                isInteracting: isInteracting,
                allowsStories: allowsStories
            ),
            at: Self.now
        )
        refresh()
    }

    func setPlaybackAllowed(_ allowed: Bool) {
        behavior.setPlaybackAllowed(allowed, at: Self.now)
        refresh()
    }

    func recordUserActivity(changedPage: Bool = false) {
        behavior.recordUserActivity(at: Self.now, changedPage: changedPage)
        refresh()
    }

    func recordTextInput(at inputTime: TimeInterval? = nil) {
        behavior.recordTextInput(at: inputTime ?? Self.now)
        refresh()
    }

    func stopTyping() {
        behavior.stopTyping()
        refresh()
    }

    func requestFeedback(_ kind: MascotFeedback.Kind) {
        behavior.requestFeedback(kind, at: Self.now)
        refresh()
    }

    func answerTap() -> Bool {
        guard behavior.answerTap(at: Self.now, using: &random) else { return false }
        refresh()
        return true
    }

    @discardableResult
    func answerContact(_ reply: MascotIdleExpression) -> Bool {
        guard behavior.answerContact(reply, at: Self.now) else { return false }
        refresh()
        return true
    }

    func offerGift() {
        let now = Self.now
        guard let stories, canPlayStory?() == true, stories.canGiveGift(at: .now),
              behavior.beginEpisode(.gift, at: now) else { return }
        stories.began(at: now)
        refresh()
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func refresh() {
        deadlineTask?.cancel()
        deadlineTask = nil
        let now = Self.now
        if let stories {
            if let finished = behavior.finishedEpisode(at: now) {
                if didPlayStory?(finished) == true { stories.finish(finished, at: .now) }
            } else if behavior.isStoryOpportunity(at: now), canPlayStory?() == true,
                      let next = stories.nextChapter(at: .now, uptime: now),
                      behavior.beginEpisode(next, at: now) {
                stories.began(at: now)
            }
        }
        behavior.advanceIdleExpression(at: now, localHour: Calendar.current.component(.hour, from: .now), using: &random)
        let next = behavior.presentation(at: now)
        if next != presentation {
            presentation = next
            onPresentationChange?()
        }
        guard let deadline = behavior.nextDeadline(after: now) else { return }
        deadlineTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(max(0, deadline - now)))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }
}
