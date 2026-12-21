import Foundation
import Testing
@testable import Together

struct HomeCompletionFeedbackTests {
    private let day = Date(timeIntervalSince1970: 0)

    @Test func rapidChecksHoldTheOriginalCountUntilTheLastStroke() {
        let first = HomeCompletionBatch(previous: nil, baseline: 9, day: day, from: 0, to: 1)
        let second = HomeCompletionBatch(previous: first, baseline: 10, day: day, from: 1, to: 2)
        #expect(second.baseline == 9)
        #expect(second.revision == 2)
        #expect(second.increment(total: 11, today: day) == 2)
        #expect(second.increment(total: 10, today: day) == 1)
    }

    @Test func sameFrameCompletionsCapTheLiftEvenAfterSynchronization() {
        let batch = HomeCompletionBatch(previous: nil, baseline: 99, day: day, from: 4, to: 6)
        #expect(batch.increment(total: 111, today: day) == 2)
        #expect(batch.increment(total: 99, today: day) == 0)
        #expect(batch.increment(total: 98, today: day) == 0)
        #expect(batch.increment(total: nil, today: day) == 0)
    }

    @Test func crossingMidnightDiscardsEarlierCompletions() {
        let yesterday = day.addingTimeInterval(-86400)
        let last = HomeCompletionBatch(previous: nil, baseline: 0, day: yesterday, from: 1, to: 2)
        #expect(last.increment(total: 1, today: day) == 0)
        let next = HomeCompletionBatch(previous: last, baseline: 1, day: day, from: 2, to: 3)
        #expect(next.baseline == 1)
        #expect(next.increment(total: 3, today: day) == 1)
    }
}
