import Foundation
import Testing
@testable import Together

@MainActor
struct MascotStoryTests {
    @Test(arguments: MascotEpisode.allCases)
    func bookmarkRequiresContinuousFramesAndAConfirmedEnding(_ episode: MascotEpisode) {
        let run = MascotStoryRun(episode)
        let missingMiddle = MascotStoryRun(episode)
        let retry = MascotStoryRun(episode)
        var requests = 0
        for tick in 0..<Int(episode.duration * 30) {
            let age = Float(tick) / 30
            let moment = SIMD4<Float>(Float(episode.rawValue), age, 1, 0)
            if run.needsConfirmation(for: moment) { requests += 1 }
            if age < 0.5 || age > 1.5 {
                #expect(!missingMiddle.needsConfirmation(for: moment))
            }
            if age > 1.5 { #expect(!retry.needsConfirmation(for: moment)) }
        }
        #expect(requests == 1)
        #expect(!run.presented)
        run.confirmPresentation()
        #expect(run.presented)
        #expect(!missingMiddle.presented && !retry.presented)
    }

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private func instant(_ hour: Int, _ minute: Int = 0, day: Int = 1) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour, minute: minute))!
    }

    @Test func visitsAdvanceByOneWithoutSkippingOrReplayingChapters() {
        var bookmark = MascotStoryProgress()
        #expect(bookmark.chapter(at: instant(10, 50), calendar: calendar) == .rain)
        bookmark.finish(.rain, at: instant(10, 50))
        #expect(bookmark.chapter(at: instant(11, 9), calendar: calendar) == nil)
        #expect(bookmark.chapter(at: instant(11, 10), calendar: calendar) == .sprout)
        #expect(bookmark.chapter(at: instant(16, day: 8), calendar: calendar) == .sprout)
        bookmark.finish(.sprout, at: instant(11, 10))
        #expect(bookmark.chapter(at: instant(13, 9), calendar: calendar) == nil)
        #expect(bookmark.chapter(at: instant(13, 10), calendar: calendar) == .bloom)
        bookmark.finish(.bloom, at: instant(13, 10))
        #expect(bookmark.chapter(at: instant(14), calendar: calendar) == .butterfly)
        bookmark.finish(.butterfly, at: instant(14))
        #expect(bookmark.chapter(at: instant(23), calendar: calendar) == nil)
        #expect(bookmark.chapter(at: instant(0, day: 2), calendar: calendar) == .rain)
        bookmark.finish(.butterfly, at: instant(23, 55))
        #expect(bookmark.chapter(at: instant(0, 6, day: 2), calendar: calendar) == nil)
        #expect(bookmark.chapter(at: instant(7, 55, day: 2), calendar: calendar) == .rain)
    }

    @Test func giftHasItsOwnDayAndDoesNotAdvanceTheGarden() {
        var bookmark = MascotStoryProgress()
        bookmark.finish(.rain, at: instant(12))
        #expect(bookmark.canGiveGift(at: instant(13), calendar: calendar))
        bookmark.finish(.gift, at: instant(13))
        #expect(!bookmark.canGiveGift(at: instant(23, 59), calendar: calendar))
        #expect(bookmark.canGiveGift(at: instant(0, day: 2), calendar: calendar))
        #expect(bookmark.chapter(at: instant(14), calendar: calendar) == .sprout)
    }

    @Test func localCalendarAndClockCorrectionsDoNotSkipAChapter() {
        var bookmark = MascotStoryProgress()
        bookmark.finish(.sprout, at: instant(10, 25, day: 5))
        #expect(bookmark.chapter(at: instant(10, 20, day: 5), calendar: calendar) == nil)
        #expect(bookmark.chapter(at: instant(10, 55, day: 5), calendar: calendar) == nil)
        #expect(bookmark.chapter(at: instant(11, 1, day: 5), calendar: calendar) == .bloom)
        var shifted = calendar
        shifted.timeZone = TimeZone(secondsFromGMT: 3600)!
        #expect(bookmark.chapter(at: instant(11, 1, day: 5), calendar: shifted) == nil)
        #expect(bookmark.chapter(at: instant(9), calendar: calendar) == .bloom)
    }

    @Test func bookmarkIsLocalAndInterruptionsOnlySetAShortRetryDelay() throws {
        let name = "Together.MascotStoryTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let book = MascotStoryBook(defaults: defaults)
        book.began(at: 12)
        #expect(book.nextChapter(at: instant(9), uptime: 101, calendar: calendar) == nil)
        #expect(book.nextChapter(at: instant(9), uptime: 102, calendar: calendar) == .rain)
        #expect(defaults.persistentDomain(forName: name)?.isEmpty != false)
        book.finish(.rain, at: instant(9))
        book.finish(.gift, at: instant(10))
        let reopened = MascotStoryBook(defaults: defaults)
        #expect(reopened.nextChapter(at: instant(12), uptime: 1, calendar: calendar) == .sprout)
        #expect(!reopened.canGiveGift(at: instant(12), calendar: calendar))
        #expect(defaults.persistentDomain(forName: name)?.count == 1)
    }

    @Test(arguments: MascotEpisode.allCases)
    func chapterUsesOneDeadlineAndSettlesOnce(_ episode: MascotEpisode) throws {
        var random = SystemRandomNumberGenerator()
        var state = MascotBehaviorState()
        state.setPlaybackAllowed(true, at: 0)
        state.updateContext(.init(isVisible: true, allowsStories: true), at: 0)
        state.advanceIdleExpression(at: 0, using: &random)
        let start = try #require(state.nextDeadline(after: 0))
        #expect(!state.isStoryOpportunity(at: start - 0.01))
        #expect(state.isStoryOpportunity(at: start))
        #expect(state.beginEpisode(episode, at: start) == true)
        state.advanceIdleExpression(at: start, using: &random)
        #expect(state.presentation(at: start).episode == episode)
        #expect(state.presentation(at: start).expression == 0)
        let end = try #require(state.nextDeadline(after: start))
        #expect(abs(end - start - episode.duration) < 0.000_001)
        #expect(state.finishedEpisode(at: end - 0.001) == nil)
        #expect(state.finishedEpisode(at: end) == episode)
        state.advanceIdleExpression(at: end, using: &random)
        #expect(state.presentation(at: end).episode == nil)
        #expect(state.finishedEpisode(at: end) == nil)
        #expect(!state.isStoryOpportunity(at: end))
        let next = try #require(state.nextDeadline(after: end))
        #expect((11...18).contains(next - end))
    }

    @Test(arguments: ["hidden", "disabled", "editor", "touch", "feedback", "otherTab", "scroll", "processing"])
    func interruptedEpisodeNeverAdvancesOrReturns(_ interruption: String) throws {
        var random = SystemRandomNumberGenerator()
        var state = MascotBehaviorState()
        let context = MascotContext(isVisible: true, allowsStories: true)
        state.setPlaybackAllowed(true, at: 0)
        state.updateContext(context, at: 0)
        state.advanceIdleExpression(at: 0, using: &random)
        let start = try #require(state.nextDeadline(after: 0))
        #expect(state.beginEpisode(.sprout, at: start) == true)
        let t = start + 1
        switch interruption {
        case "hidden": state.updateContext(.init(), at: t)
        case "disabled": state.setPlaybackAllowed(false, at: t)
        case "editor": state.updateContext(.init(isVisible: true, isEditing: true), at: t)
        case "touch": state.recordUserActivity(at: t)
        case "feedback": state.requestFeedback(.count, at: t)
        case "otherTab": state.updateContext(.init(isVisible: true), at: t)
        case "scroll": state.updateContext(.init(isVisible: true, isInteracting: true, allowsStories: true), at: t)
        default: state.updateContext(.init(isVisible: true, isProcessing: true), at: t)
        }
        #expect(state.presentation(at: t).episode == nil)
        #expect(state.beginEpisode(.gift, at: t) == (interruption == "touch"))
        state.recordUserActivity(at: t)
        state.setPlaybackAllowed(true, at: t + 12)
        state.updateContext(context, at: t + 12)
        #expect(state.finishedEpisode(at: t + 12) == nil)
        #expect(!state.isStoryOpportunity(at: t + 12))
    }
}
