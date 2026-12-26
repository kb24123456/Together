import Foundation
import Testing
@testable import Together

@MainActor
@Suite("子任务接住星光")
struct SubtaskMotionTests {
    @Test func openingOrRefreshingNeverInventsATap() {
        let state = SubtaskMotion().valid(for: [UUID(), UUID()])
        #expect(state.count(completed: 2) == 2)
        #expect(state.impact == nil)
        #expect(!state.celebrates)
    }

    @Test func finalStepWaitsOnlyForItsOwnImpact() throws {
        var state = SubtaskMotion()
        let id = UUID()
        state.record(id, completed: true, isLast: true)
        let token = try #require(state.taps.first?.id)
        #expect(state.count(completed: 12) == 11)
        #expect(!state.celebrates)
        state.land(token)
        #expect(state.count(completed: 12) == 12)
        #expect(state.celebrates)
        state.finish(token)
        #expect(!state.celebrates)
        #expect(state.impact == nil)
        #expect(state.count(completed: 12) == 12)
    }

    @Test func retappingCannotConsumeAStaleArrival() throws {
        var state = SubtaskMotion()
        let id = UUID()
        state.record(id, completed: true, isLast: true)
        let old = try #require(state.taps.first?.id)
        state.record(id, completed: false)
        state.record(id, completed: true, isLast: true)
        state.land(old)
        state.finish(old)
        #expect(state.count(completed: 1) == 0)
        #expect(!state.celebrates)
        #expect(state.taps.count == 1)
    }

    @Test func anOverlappingFlightTargetsTheMovingArc() throws {
        let now = ContinuousClock.now
        var state = SubtaskMotion()
        state.record(UUID(), completed: true, now: now)
        state.record(UUID(), completed: true, now: now + .seconds(SubtaskMotion.sweep / 2))
        state.record(UUID(), completed: true, isLast: true, now: now + .seconds(0.60))
        let taps = state.taps
        #expect(taps.count == 3)
        #expect(state.count(completed: 4) == 1)
        #expect(state.landing(for: taps[0], completed: 4, total: 4) == 0.25)
        #expect(abs(state.landing(for: taps[1], completed: 4, total: 4) - 0.375) < 0.00001)
        #expect(state.landing(for: taps[2], completed: 4, total: 4) == 0.75)
        state.land(taps[0].id)
        state.land(taps[1].id)
        #expect(state.count(completed: 4) == 3)
        #expect(!state.celebrates)
        state.land(taps[2].id)
        state.finish(taps[0].id)
        #expect(state.celebrates)
        state.record(taps[2].subtask, completed: false)
        #expect(state.impact == nil)
        #expect(!state.celebrates)
        #expect(state.count(completed: 3) == 3)
    }

    @Test func failedWriteRollsBackOnlyTheMissingStep() throws {
        let first = UUID(), second = UUID()
        var state = SubtaskMotion()
        state.record(first, completed: true)
        state.record(second, completed: true, isLast: true)
        let old = try #require(state.taps.first?.id)
        state = state.valid(for: [second])
        state.land(old)
        #expect(state.count(completed: 1) == 0)
        #expect(state.taps.map(\.subtask) == [second])
        let token = try #require(state.taps.first?.id)
        state.land(token)
        #expect(state.count(completed: 1) == 1)
        state = state.valid(for: [])
        #expect(state.taps.isEmpty)
        #expect(state.impact == nil)
    }

    @Test func roundedCapsLeaveAnOpeningForTheLastStep() {
        let arc = (0...100).map { SubtaskMotion.visibleArc(Double($0) / 100) }
        #expect(arc.first == 0)
        #expect(arc.last == 1)
        #expect(arc[50] == 0.5)
        #expect(arc[99] < 0.97)
        #expect(arc == arc.sorted())
    }
}
